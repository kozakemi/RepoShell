import SwiftUI
import SwiftTerm
import RepoShellIsh

@MainActor final class RepositoryTerminalModel: ObservableObject {
    enum Phase { case stopped, starting, running, suspended, stopping }
    @Published private(set) var phase: Phase = .stopped
    @Published private(set) var requiresRestart = false
    /// True from the moment a shell finishes until the next one starts, so the page can say so
    /// instead of leaving the old output on screen as if it were still live.
    @Published private(set) var exited = false
    /// Whether the terminal holds keyboard focus. Fed by the surface itself: with a hardware keyboard,
    /// or after the software keyboard was minimised, the terminal can be focused with no keyboard
    /// notification at all.
    @Published private(set) var keyboardFocused = false
    @Published private(set) var error: String?
    @Published private(set) var status: String?
    @Published private(set) var nativeAccessReady = true
    var active: Bool { phase != .stopped }
    // A page may be unloaded by TabView. Keep the same emulator and scrollback.
    var surface: TerminalView?
    private var job: TerminalSessionJob?
    private var rows = 24, cols = 80
    private var visible = true, foreground = true
    private var backgroundTask: UIBackgroundTaskIdentifier = .invalid
    var didFinish: ((Bool) -> Void)?
    deinit {
        job?.cancel()
        let identifier = backgroundTask
        if identifier != .invalid {
            DispatchQueue.main.async { UIApplication.shared.endBackgroundTask(identifier) }
        }
    }

    func ensureStarted(repo: URL, visible: Bool) {
        setTerminalVisible(visible)
        guard visible, foreground, !active else { return }
        start(repo: repo)
    }
    func start(repo: URL) {
        guard !active, !requiresRestart, !TerminalRuntime.isRestartSuppressed(repo.lastPathComponent) else { return }
        let invocation = TerminalSessionJob()
        job = invocation
        invocation.suspend(!visible || !foreground)
        phase = .starting; nativeAccessReady = false; error = nil; exited = false
        status = String(localized: "Preparing offline shell…")
        let scopeDidFinish = didFinish
        invocation.run(repo: repo, rows: rows, cols: cols, output: { [weak self] data in
            DispatchQueue.main.async {
                guard let self, self.job === invocation else { return }
                if self.phase == .starting { self.phase = .running; self.status = nil }
                invocation.suspend(!self.visible || !self.foreground)
                // Create the emulator even before its tab first becomes visible.
                self.terminalSurface().feed(byteArray: Array(data)[...])
            }
        }, suspension: { [weak self] paused in
            DispatchQueue.main.async {
                guard let self, self.job === invocation else { return }
                self.nativeAccessReady = paused && self.phase != .stopping
                if self.phase != .stopping { self.phase = paused ? .suspended : .running }
                self.status = nil
                if paused { self.endBackgroundTask() }
            }
        }, completion: { [weak self] result in
            DispatchQueue.main.async {
                let safe: Bool
                if case .failure(let error)? = result { safe = (error as? TerminalRuntime.Failure)?.retainLease != true }
                else { safe = true }
                guard let self, self.job === invocation else { scopeDidFinish?(safe); return }
                self.phase = .stopped; self.status = nil; self.exited = true
                self.endBackgroundTask()
                if let result {
                    switch result {
                    case .failure(let error):
                        self.requiresRestart = (error as? TerminalRuntime.Failure)?.retainLease == true || (error as? TerminalRuntime.Failure)?.restartRequired == true
                        self.error = error.localizedDescription
                    case .success(let code):
                        if code < 0 { self.error = String(localized: "Could not start the offline shell.") + " (\(code))" }
                        else if code != 0 && code != 130 && code != 137 { self.error = String(localized: "Shell exited.") + " (\(code))" }
                    }
                }
                self.nativeAccessReady = safe
                _ = self.surface?.resignFirstResponder()
                self.job = nil
                scopeDidFinish?(safe)
            }
        })
    }
    /// Brings the keyboard up or puts it away, based on whether the terminal really has focus.
    func toggleKeyboard() {
        guard let surface else { return }
        if surface.isFirstResponder { _ = surface.resignFirstResponder() }
        else if phase == .running { _ = surface.becomeFirstResponder() }
    }

    func setTerminalVisible(_ value: Bool) {
        guard visible != value else { return }
        visible = value
        if value && foreground && active { nativeAccessReady = false }
        job?.suspend(!visible || !foreground)
        if !value {
            DispatchQueue.main.async { [weak self] in _ = self?.surface?.resignFirstResponder() }
        }
    }
    func setForeground(_ value: Bool) {
        guard foreground != value else { return }
        foreground = value
        if !value && active && phase != .suspended { beginBackgroundTask() }
        if value && visible && active { nativeAccessReady = false }
        job?.suspend(!visible || !foreground)
    }
    private func beginBackgroundTask() {
        guard backgroundTask == .invalid else { return }
        backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "Park repository shell") { [weak self] in
            self?.job?.cancel()
            self?.endBackgroundTask()
        }
    }
    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask); backgroundTask = .invalid
    }
    func stop() {
        guard active, phase != .stopping else { return }
        phase = .stopping; nativeAccessReady = false
        beginBackgroundTask(); job?.cancel()
    }
    func interrupt() {
        guard phase == .running, let id = job?.token else { return }
        TerminalRuntime.input.async { _ = gp_ish_interrupt(id) }
    }
    func clearScreen() {
        if phase == .running {
            send([0x0C][...])
        }
    }
    func pasteFromClipboard() {
        guard phase == .running, let text = UIPasteboard.general.string, !text.isEmpty else { return }
        send(Array(text.utf8)[...])
    }
    func send(_ data: ArraySlice<UInt8>) {
        guard phase == .running, visible, foreground, let id = job?.token else { return }
        let bytes = Array(data)
        TerminalRuntime.input.async {
            for offset in stride(from: 0, to: bytes.count, by: 4096) {
                let chunk = Array(bytes[offset..<min(offset + 4096, bytes.count)])
                if chunk.withUnsafeBufferPointer({ gp_ish_write(id, $0.baseAddress, $0.count) }) != 0 { break }
            }
        }
    }
    func resize(rows: Int, cols: Int) {
        // SwiftUI measures/preloads pages at zero or transient widths. Never
        // send a one-column PTY resize that permanently wraps the first prompt.
        guard rows >= 2, cols >= 10 else { return }
        self.rows = min(rows, 1000); self.cols = min(cols, 1000)
        guard active, let id = job?.token else { return }
        let r = self.rows, c = self.cols
        TerminalRuntime.input.async { _ = gp_ish_resize(id, UInt32(r), UInt32(c)) }
    }
    func terminalSurface() -> TerminalView {
        if let surface { return surface }
        let view = PagedTerminalView(frame: CGRect(x: 0, y: 0, width: 480, height: 300), font: TerminalFontFamily.system.font(size: CGFloat(TerminalFont.fallback)))
        view.focusChanged = { [weak self] focused in
            // Never publish from inside a responder-chain change, which can run during a view update.
            DispatchQueue.main.async { self?.keyboardFocused = focused }
        }
        surface = view
        return view
    }
}

struct RepositoryTerminalView: View {
    let repo: URL
    @ObservedObject var model: RepositoryTerminalModel
    /// Shown at the leading edge of the button row so the branch and the controls share one line.
    var branch: String = ""
    @AppStorage(TerminalFont.storageKey) private var storedFontSize = TerminalFont.fallback
    @AppStorage(TerminalFontFamily.storageKey) private var storedFontFamily = TerminalFontFamily.system.rawValue
    @AppStorage(TerminalTheme.storageKey) private var storedThemeID = TerminalTheme.system.id
    @State private var showTerminalSettings = false
    @State private var endedBannerDismissed = false
    @State private var browser: InAppBrowserDestination?
    @AppStorage(TerminalEnvironmentStore.pendingKey) private var resetPending = false
    @Environment(\.colorScheme) private var colorScheme
    private var fontSize: CGFloat { CGFloat(TerminalFont.clamped(storedFontSize)) }
    private var fontFamily: TerminalFontFamily { TerminalFontFamily.resolved(id: storedFontFamily) }
    private var theme: TerminalTheme { TerminalTheme.resolved(id: storedThemeID) }
    /// A shell that is blocked from restarting (repository being removed, or a failure that needs
    /// the app reopened) must not offer a button that cannot work.
    private var canRestart: Bool {
        !model.requiresRestart && !TerminalRuntime.isRestartSuppressed(repo.lastPathComponent)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            buttons
            if resetPending { Text("Close RepoShell and reopen it to finish resetting the terminal.").font(.footnote) }
            if model.phase == .starting {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(model.status ?? String(localized: "Preparing offline shell…"))
                        .font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityIdentifier("terminal.preparing")
            } else if model.requiresRestart && model.error == nil {
                Text("Close and reopen RepoShell to restart the terminal.")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("terminal.restartRequired")
            }
            if let error = model.error {
                Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            TerminalSurface(
                model: model,
                fontSize: fontSize,
                fontFamily: fontFamily,
                theme: theme,
                onOpenLink: { url in
                    browser = InAppBrowserDestination(url: url)
                }
            )
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(theme.resolvedBackground(for: colorScheme)))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(alignment: .bottom) { endedBanner }
        }
        .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 8)
        .onChange(of: model.exited) { _, exited in
            if !exited { endedBannerDismissed = false }
        }
        .onDisappear { [weak model] in
            DispatchQueue.main.async { _ = model?.surface?.resignFirstResponder() }
        }
        .sheet(isPresented: $showTerminalSettings) {
            TerminalSettingsSheet(
                fontSize: $storedFontSize,
                fontFamilyID: $storedFontFamily,
                themeID: $storedThemeID
            )
        }
        .sheet(item: $browser) { destination in
            InAppBrowser(url: destination.url) { browser = nil }.ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var endedBanner: some View {
        if model.exited && model.phase == .stopped && !endedBannerDismissed {
            HStack(spacing: 12) {
                Label {
                    Text("Session ended").accessibilityIdentifier("terminal.ended")
                } icon: {
                    Image(systemName: "stop.circle").accessibilityHidden(true)
                }
                Spacer(minLength: 8)
                if canRestart {
                    Button("Restart") { model.start(repo: repo) }
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("terminal.restart")
                }
                Button {
                    endedBannerDismissed = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("terminal.ended.dismiss")
                .accessibilityLabel(Text("Dismiss"))
            }
            .padding(12)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            .padding(8)
        }
    }
    private var buttons: some View {
        HStack(spacing: 14) {
            if !branch.isEmpty {
                Text(branch)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    // Match the 16 pt inset the other tabs use for the branch line.
                    .padding(.leading, 4)
                    .accessibilityIdentifier("terminal.branch")
            }
            Spacer(minLength: 8)
            if model.phase == .running {
                Button {
                    model.interrupt()
                } label: {
                    Text(verbatim: "^C")
                        .font(.subheadline.monospaced().weight(.semibold))
                }
                .accessibilityIdentifier("terminal.interrupt")
                .accessibilityLabel(Text("Interrupt"))
            }
            Menu {
                Button {
                    model.pasteFromClipboard()
                } label: {
                    Label("Paste", systemImage: "doc.on.clipboard")
                }
                .disabled(model.phase != .running)
                Button {
                    model.clearScreen()
                } label: {
                    Label("Clear", systemImage: "eraser")
                }
                .disabled(model.phase != .running)
                if model.exited && model.phase == .stopped && canRestart {
                    Divider()
                    Button {
                        model.start(repo: repo)
                    } label: {
                        Label("Restart", systemImage: "arrow.clockwise")
                    }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityIdentifier("terminal.more")
            .accessibilityLabel(Text("Terminal Actions"))
            // The keyboard covers the tab bar while the terminal has focus, and the keyboard's own
            // toggle only switches layouts, so this is the way back to the tabs. With the keyboard
            // away it brings it back, rather than sitting there doing nothing.
            Button {
                model.toggleKeyboard()
            } label: {
                Image(systemName: model.keyboardFocused ? "keyboard.chevron.compact.down" : "keyboard")
            }
            .disabled(!model.keyboardFocused && model.phase != .running)
            .accessibilityIdentifier(model.keyboardFocused ? "terminal.keyboard.hide" : "terminal.keyboard.show")
            .accessibilityLabel(Text(model.keyboardFocused ? "Hide Keyboard" : "Show Keyboard"))
            Button { showTerminalSettings = true } label: { Image(systemName: "gearshape") }
                .accessibilityIdentifier("terminal.settings")
                .accessibilityLabel(Text("Terminal Settings"))
        }.font(.subheadline)
    }
}

/// Keys displayed in the mobile terminal extra-keys accessory bar.
enum TerminalExtraKey: String, CaseIterable, Identifiable {
    case escape
    case tab
    case control
    case up
    case down
    case left
    case right
    case pipe
    case slash
    case tilde
    case minus
    case colon

    var id: String { rawValue }

    var title: String? {
        switch self {
        case .escape: return "ESC"
        case .tab: return "TAB"
        case .control: return "CTRL"
        case .up, .down, .left, .right: return nil
        case .pipe: return "|"
        case .slash: return "/"
        case .tilde: return "~"
        case .minus: return "-"
        case .colon: return ":"
        }
    }

    var systemImageName: String? {
        switch self {
        case .up: return "arrow.up"
        case .down: return "arrow.down"
        case .left: return "arrow.left"
        case .right: return "arrow.right"
        default: return nil
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .escape: return "Escape"
        case .tab: return "Tab"
        case .control: return "Control"
        case .up: return "Up Arrow"
        case .down: return "Down Arrow"
        case .left: return "Left Arrow"
        case .right: return "Right Arrow"
        case .pipe: return "Pipe"
        case .slash: return "Slash"
        case .tilde: return "Tilde"
        case .minus: return "Minus"
        case .colon: return "Colon"
        }
    }

    var accessibilityIdentifier: String {
        "terminal.key.\(rawValue)"
    }

    var repeatsOnHold: Bool {
        switch self {
        case .up, .down, .left, .right: return true
        default: return false
        }
    }
}

/// Pure-Swift encoder for terminal extra-key byte sequences and one-shot `CTRL` latch state.
struct TerminalKeyEncoder: Equatable {
    private(set) var isControlLatched = false

    mutating func toggleControl() {
        isControlLatched.toggle()
    }

    mutating func setControlLatched(_ latched: Bool) {
        isControlLatched = latched
    }

    mutating func resetControl() {
        isControlLatched = false
    }

    /// Returns the ANSI / ASCII byte sequence for an extra key.
    static func bytes(for key: TerminalExtraKey, applicationCursor: Bool = false) -> [UInt8] {
        switch key {
        case .escape:
            return [0x1B]
        case .tab:
            return [0x09]
        case .control:
            return []
        case .up:
            return applicationCursor ? [0x1B, 0x4F, 0x41] : [0x1B, 0x5B, 0x41]
        case .down:
            return applicationCursor ? [0x1B, 0x4F, 0x42] : [0x1B, 0x5B, 0x42]
        case .right:
            return applicationCursor ? [0x1B, 0x4F, 0x43] : [0x1B, 0x5B, 0x43]
        case .left:
            return applicationCursor ? [0x1B, 0x4F, 0x44] : [0x1B, 0x5B, 0x44]
        case .pipe:
            return Array("|".utf8)
        case .slash:
            return Array("/".utf8)
        case .tilde:
            return Array("~".utf8)
        case .minus:
            return Array("-".utf8)
        case .colon:
            return Array(":".utf8)
        }
    }

    /// Converts a single ASCII character into its corresponding control byte (`0x00`...`0x1F`).
    static func controlByte(for character: Character) -> UInt8? {
        guard let ascii = character.asciiValue else { return nil }
        switch character {
        case "A"..."Z":
            return ascii - 0x40
        case "a"..."z":
            return ascii - 0x60
        case "[", "{":
            return 0x1B
        case "\\", "|":
            return 0x1C
        case "]", "}":
            return 0x1D
        case "^", "6", "~":
            return 0x1E
        case "_", "-":
            return 0x1F
        case " ", "@", "2":
            return 0x00
        case "?":
            return 0x7F
        default:
            return nil
        }
    }

    /// Encodes incoming text, applying and resetting the one-shot `CTRL` latch if active.
    mutating func encodeInput(_ text: String) -> [UInt8] {
        guard isControlLatched else {
            return Array(text.utf8)
        }
        defer { isControlLatched = false }
        if text.count == 1, let ch = text.first, let ctrl = Self.controlByte(for: ch) {
            return [ctrl]
        }
        return Array(text.utf8)
    }
}

/// Single-row horizontally scrollable `inputAccessoryView` for mobile terminal extra keys.
final class TerminalExtraKeysBar: UIInputView, UIInputViewAudioFeedback {
    var onKeyTap: ((TerminalExtraKey) -> Void)?

    private let scrollView = UIScrollView()
    private let stackView = UIStackView()
    private var buttonsByKey: [TerminalExtraKey: UIButton] = [:]
    private var repeatDelayTimer: Timer?
    private var repeatIntervalTimer: Timer?
    private var repeatingKey: TerminalExtraKey?
    private let feedbackGenerator = UIImpactFeedbackGenerator(style: .light)
    private var keyboardAppearanceStyle: UIKeyboardAppearance = .default

    var enableInputClicksWhenVisible: Bool { true }

    override init(frame: CGRect, inputViewStyle: UIInputView.Style) {
        super.init(frame: frame, inputViewStyle: inputViewStyle)
        allowsSelfSizing = true
        setupView()
        registerTraitObservers()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        allowsSelfSizing = true
        setupView()
        registerTraitObservers()
    }

    deinit {
        cancelRepeat()
    }

    override func willMove(toWindow newWindow: UIWindow?) {
        super.willMove(toWindow: newWindow)
        if newWindow == nil {
            cancelRepeat()
        }
    }

    override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: preferredBarHeight())
    }

    func setControlActive(_ active: Bool) {
        guard let button = buttonsByKey[.control] else { return }
        button.isSelected = active
        if active {
            button.accessibilityTraits.insert(.selected)
        } else {
            button.accessibilityTraits.remove(.selected)
        }
        button.setNeedsUpdateConfiguration()
    }

    func applyKeyboardAppearance(_ appearance: UIKeyboardAppearance) {
        keyboardAppearanceStyle = appearance
        switch appearance {
        case .dark:
            overrideUserInterfaceStyle = .dark
        case .light:
            overrideUserInterfaceStyle = .light
        default:
            overrideUserInterfaceStyle = .unspecified
        }
        for button in buttonsByKey.values {
            button.setNeedsUpdateConfiguration()
        }
    }

    func button(for key: TerminalExtraKey) -> UIButton? {
        buttonsByKey[key]
    }

    private func preferredBarHeight() -> CGFloat {
        let font = keyFont()
        return min(56, max(44, ceil(font.lineHeight + 22)))
    }

    private func keyFont() -> UIFont {
        let base = UIFont.monospacedSystemFont(ofSize: 13, weight: .medium)
        return UIFontMetrics(forTextStyle: .footnote).scaledFont(for: base, maximumPointSize: 20)
    }

    private func setupView() {
        autoresizingMask = [.flexibleWidth]
        accessibilityIdentifier = "terminal.extraKeysBar"

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.showsVerticalScrollIndicator = false
        scrollView.alwaysBounceHorizontal = true
        scrollView.delaysContentTouches = false
        scrollView.canCancelContentTouches = true
        scrollView.contentInset = UIEdgeInsets(top: 0, left: 8, bottom: 0, right: 8)

        stackView.translatesAutoresizingMaskIntoConstraints = false
        stackView.axis = .horizontal
        stackView.alignment = .center
        stackView.distribution = .fill
        stackView.spacing = 6

        addSubview(scrollView)
        scrollView.addSubview(stackView)

        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor),
            scrollView.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor),
            scrollView.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor),
            scrollView.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor),

            stackView.topAnchor.constraint(equalTo: scrollView.contentLayoutGuide.topAnchor),
            stackView.bottomAnchor.constraint(equalTo: scrollView.contentLayoutGuide.bottomAnchor),
            stackView.leadingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: scrollView.contentLayoutGuide.trailingAnchor),
            stackView.heightAnchor.constraint(equalTo: scrollView.frameLayoutGuide.heightAnchor)
        ])

        for key in TerminalExtraKey.allCases {
            let button = makeButton(for: key)
            buttonsByKey[key] = button
            stackView.addArrangedSubview(button)
        }
    }

    private func registerTraitObservers() {
        registerForTraitChanges([UITraitPreferredContentSizeCategory.self, UITraitUserInterfaceStyle.self]) { (self: TerminalExtraKeysBar, _) in
            self.updateFontsAndSizing()
        }
    }

    private func updateFontsAndSizing() {
        for button in buttonsByKey.values {
            button.setNeedsUpdateConfiguration()
        }
        invalidateIntrinsicContentSize()
        setNeedsLayout()
    }

    private func makeButton(for key: TerminalExtraKey) -> UIButton {
        let button = UIButton(type: .system)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.accessibilityIdentifier = key.accessibilityIdentifier
        button.accessibilityLabel = key.accessibilityLabel

        var config = UIButton.Configuration.filled()
        config.cornerStyle = .medium
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
        if let title = key.title {
            config.title = title
        } else if let symbolName = key.systemImageName {
            config.image = UIImage(systemName: symbolName)
            config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)
        }
        button.configuration = config

        button.configurationUpdateHandler = { [weak self] btn in
            guard let self else { return }
            var updated = btn.configuration ?? UIButton.Configuration.filled()
            let isDark = self.isDarkAppearance()
            let isSelected = btn.isSelected
            let isHighlighted = btn.isHighlighted

            if isSelected {
                updated.baseBackgroundColor = self.tintColor ?? .systemTeal
                updated.baseForegroundColor = .white
            } else {
                let normalBg = isDark
                    ? UIColor(white: 0.25, alpha: 0.95)
                    : UIColor.systemBackground.withAlphaComponent(0.95)
                updated.baseBackgroundColor = isHighlighted ? normalBg.withAlphaComponent(0.65) : normalBg
                updated.baseForegroundColor = isDark ? .white : .label
            }
            updated.background.strokeColor = isDark
                ? UIColor.white.withAlphaComponent(0.14)
                : UIColor.black.withAlphaComponent(0.12)
            updated.background.strokeWidth = 0.5
            updated.background.cornerRadius = 7

            if let title = key.title {
                var attributed = AttributedString(title)
                attributed.font = self.keyFont()
                updated.attributedTitle = attributed
            } else {
                let symbolPointSize = min(18, max(13, self.keyFont().pointSize))
                updated.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: symbolPointSize, weight: .semibold)
            }
            btn.configuration = updated
        }

        NSLayoutConstraint.activate([
            button.widthAnchor.constraint(greaterThanOrEqualToConstant: 36),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 34)
        ])

        if key.repeatsOnHold {
            button.addAction(UIAction { [weak self] _ in
                self?.beginRepeat(for: key)
            }, for: .touchDown)
            for cancelEvent: UIControl.Event in [.touchUpInside, .touchUpOutside, .touchCancel, .touchDragExit] {
                button.addAction(UIAction { [weak self] _ in
                    self?.cancelRepeat()
                }, for: cancelEvent)
            }
        } else {
            button.addAction(UIAction { [weak self] _ in
                self?.emitTap(for: key, haptic: true)
            }, for: .touchUpInside)
        }

        return button
    }

    private func isDarkAppearance() -> Bool {
        switch keyboardAppearanceStyle {
        case .dark:
            return true
        case .light:
            return false
        default:
            return traitCollection.userInterfaceStyle == .dark
        }
    }

    private func emitTap(for key: TerminalExtraKey, haptic: Bool) {
        UIDevice.current.playInputClick()
        if haptic {
            feedbackGenerator.impactOccurred()
        }
        onKeyTap?(key)
    }

    private func beginRepeat(for key: TerminalExtraKey) {
        cancelRepeat()
        repeatingKey = key
        emitTap(for: key, haptic: true)
        repeatDelayTimer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: false) { [weak self] _ in
            guard let self, self.repeatingKey == key else { return }
            self.repeatIntervalTimer = Timer.scheduledTimer(withTimeInterval: 0.09, repeats: true) { [weak self] _ in
                guard let self, self.repeatingKey == key else { return }
                self.emitTap(for: key, haptic: false)
            }
        }
    }

    private func cancelRepeat() {
        repeatingKey = nil
        repeatDelayTimer?.invalidate()
        repeatDelayTimer = nil
        repeatIntervalTimer?.invalidate()
        repeatIntervalTimer = nil
    }
}

/// Vertical pans scroll the terminal. Horizontal pans are left to the system, so
/// edge swipes still pop the navigation stack.
final class PagedTerminalView: TerminalView {
    /// Called when the terminal gains or loses keyboard focus.
    var focusChanged: ((Bool) -> Void)?
    private(set) var keyEncoder = TerminalKeyEncoder()
    private(set) lazy var extraKeysBar: TerminalExtraKeysBar = {
        let bar = TerminalExtraKeysBar(frame: CGRect(x: 0, y: 0, width: bounds.width, height: 44), inputViewStyle: .keyboard)
        bar.onKeyTap = { [weak self] key in
            self?.handleExtraKeyTap(key)
        }
        return bar
    }()
    private var controlResetObserver: NSObjectProtocol?

    override init(frame: CGRect, font: UIFont?) {
        super.init(frame: frame, font: font)
        commonInit()
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit {
        if let controlResetObserver {
            NotificationCenter.default.removeObserver(controlResetObserver)
        }
    }

    private func commonInit() {
        inputAssistantItem.leadingBarButtonGroups = []
        inputAssistantItem.trailingBarButtonGroups = []
        inputAccessoryView = extraKeysBar
        controlResetObserver = NotificationCenter.default.addObserver(
            forName: .terminalViewControlModifierReset,
            object: self,
            queue: .main
        ) { [weak self] _ in
            self?.keyEncoder.resetControl()
            self?.extraKeysBar.setControlActive(false)
        }
    }

    func applyExtraKeysAppearance(_ appearance: UIKeyboardAppearance) {
        extraKeysBar.applyKeyboardAppearance(appearance)
    }

    func handleExtraKeyTap(_ key: TerminalExtraKey) {
        switch key {
        case .control:
            keyEncoder.toggleControl()
            let active = keyEncoder.isControlLatched
            controlModifier = active
            extraKeysBar.setControlActive(active)
        default:
            if keyEncoder.isControlLatched {
                keyEncoder.resetControl()
                controlModifier = false
                extraKeysBar.setControlActive(false)
            }
            let bytes = TerminalKeyEncoder.bytes(for: key, applicationCursor: getTerminal().applicationCursor)
            if !bytes.isEmpty {
                send(bytes)
            }
        }
    }

    override func insertText(_ text: String) {
        if keyEncoder.isControlLatched {
            let encoded = keyEncoder.encodeInput(text)
            controlModifier = false
            extraKeysBar.setControlActive(false)
            if !encoded.isEmpty {
                send(encoded)
            }
            return
        }
        super.insertText(text)
    }

    override func becomeFirstResponder() -> Bool {
        let accepted = super.becomeFirstResponder()
        if accepted { focusChanged?(true) }
        return accepted
    }
    override func resignFirstResponder() -> Bool {
        let resigned = super.resignFirstResponder()
        if resigned { focusChanged?(false) }
        return resigned
    }
    var requestedFontSize: CGFloat = CGFloat(TerminalFont.fallback)
    var requestedFontFamily: TerminalFontFamily = .system
    private var appliedFontFamily: TerminalFontFamily = .system
    private var pinchBaseFontSize: CGFloat?
    private lazy var pinchGesture: UIPinchGestureRecognizer = {
        UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
    }()

    func installPinchGestureIfNeeded() {
        if pinchGesture.view !== self {
            addGestureRecognizer(pinchGesture)
        }
    }

    @objc private func handlePinch(_ recognizer: UIPinchGestureRecognizer) {
        switch recognizer.state {
        case .began:
            pinchBaseFontSize = requestedFontSize
        case .changed, .ended:
            let base = pinchBaseFontSize ?? requestedFontSize
            let scaled = TerminalFont.clamped(Double((base * recognizer.scale).rounded()))
            if abs(Double(requestedFontSize) - scaled) >= 0.5 {
                requestedFontSize = CGFloat(scaled)
                applyRequestedFontIfNeeded()
                UserDefaults.standard.set(scaled, forKey: TerminalFont.storageKey)
            }
            if recognizer.state == .ended { pinchBaseFontSize = nil }
        case .cancelled, .failed:
            pinchBaseFontSize = nil
        default:
            break
        }
    }

    func applyRequestedFontIfNeeded() {
        let clampedSize = max(requestedFontSize, CGFloat(TerminalFont.minimum))
        if abs(font.pointSize - clampedSize) > 0.1 || appliedFontFamily != requestedFontFamily {
            font = requestedFontFamily.font(size: clampedSize)
            appliedFontFamily = requestedFontFamily
        }
    }

    override func layoutSubviews() {
        guard bounds.width >= 80, bounds.height >= 40 else { return }
        applyRequestedFontIfNeeded()
        super.layoutSubviews()
    }

    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if let pan = gestureRecognizer as? UIPanGestureRecognizer {
            let velocity = pan.velocity(in: self)
            let motion = velocity == .zero ? pan.translation(in: self) : velocity
            if abs(motion.x) > abs(motion.y) { return false }
            if pan === panGestureRecognizer, abs(motion.y) > abs(motion.x) { return true }
        }
        return super.gestureRecognizerShouldBegin(gestureRecognizer)
    }
}

struct TerminalSurface: UIViewRepresentable {
    @ObservedObject var model: RepositoryTerminalModel
    var fontSize: CGFloat
    var fontFamily: TerminalFontFamily = .system
    var theme: TerminalTheme = .system
    var onOpenLink: ((URL) -> Void)?
    @Environment(\.colorScheme) private var colorScheme

    func makeUIView(context: Context) -> TerminalView {
        let view = model.terminalSurface()
        view.terminalDelegate = context.coordinator
        context.coordinator.onOpenLink = onOpenLink
        view.isDirectionalLockEnabled = true
        view.alwaysBounceVertical = true
        view.showsVerticalScrollIndicator = true
        // The scroll view otherwise adopts the page safe area and draws the
        // first row below the filled background.
        view.contentInsetAdjustmentBehavior = .never
        view.contentInset = .zero
        view.scrollIndicatorInsets = .zero
        view.automaticallyAdjustsScrollIndicatorInsets = false
        view.accessibilityIdentifier = "terminal.surface"
        if let paged = view as? PagedTerminalView {
            paged.requestedFontSize = fontSize
            paged.requestedFontFamily = fontFamily
            paged.installPinchGestureIfNeeded()
            paged.applyRequestedFontIfNeeded()
        }
        applyTheme(to: view)
        context.coordinator.appliedThemeID = theme.id
        context.coordinator.appliedColorScheme = colorScheme
        model.surface = view
        return view
    }
    func updateUIView(_ view: TerminalView, context: Context) {
        context.coordinator.onOpenLink = onOpenLink
        if let paged = view as? PagedTerminalView {
            paged.requestedFontSize = fontSize
            paged.requestedFontFamily = fontFamily
            if paged.bounds.width >= 80, paged.bounds.height >= 40 {
                paged.applyRequestedFontIfNeeded()
            }
        }
        if context.coordinator.appliedThemeID != theme.id
            || (theme.isSystem && context.coordinator.appliedColorScheme != colorScheme) {
            applyTheme(to: view)
            context.coordinator.appliedThemeID = theme.id
            context.coordinator.appliedColorScheme = colorScheme
        }
        view.setNeedsLayout()
    }
    private func applyTheme(to view: TerminalView) {
        let bg = theme.resolvedBackground(for: colorScheme)
        let fg = theme.resolvedForeground(for: colorScheme)
        let cursor = theme.resolvedCursor(for: colorScheme)
        view.nativeBackgroundColor = bg
        view.nativeForegroundColor = fg
        view.backgroundColor = bg
        view.layer.backgroundColor = bg.cgColor
        view.caretColor = cursor
        view.installColors(theme.resolvedAnsiColors(for: colorScheme))
        let appearance = theme.resolvedKeyboardAppearance(for: colorScheme)
        (view as? PagedTerminalView)?.applyExtraKeysAppearance(appearance)
        if view.keyboardAppearance != appearance {
            view.keyboardAppearance = appearance
            if view.isFirstResponder {
                view.reloadInputViews()
            }
        }
    }
    static func dismantleUIView(_ view: TerminalView, coordinator: Coordinator) {
        coordinator.onOpenLink = nil
        if view.terminalDelegate === coordinator { view.terminalDelegate = nil }
    }
    func makeCoordinator() -> Coordinator { Coordinator(model) }
    @MainActor final class Coordinator: NSObject, @preconcurrency TerminalViewDelegate {
        weak var model: RepositoryTerminalModel?
        var appliedThemeID: String?
        var appliedColorScheme: ColorScheme?
        var onOpenLink: ((URL) -> Void)?
        init(_ model: RepositoryTerminalModel) { self.model = model }
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) { model?.resize(rows: newRows, cols: newCols) }
        func send(source: TerminalView, data: ArraySlice<UInt8>) { model?.send(data) }
        func setTerminalTitle(source: TerminalView, title: String) { /* untrusted title is not used as UI or a path */ }
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func scrolled(source: TerminalView, position: Double) {}
        func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
            guard let url = URL(string: link),
                  let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else { return }
            onOpenLink?(url)
        }
        func clipboardCopy(source: TerminalView, content: Data) { /* OSC 52 cannot change the host clipboard */ }
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    }
}
