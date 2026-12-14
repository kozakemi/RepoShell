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
        status = String(localized: "Preparing Git…")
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
                    Text(model.status ?? String(localized: "Preparing Git…"))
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
        .onDisappear {
            DispatchQueue.main.async { [weak model] in _ = model?.surface?.resignFirstResponder() }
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
                    Image(systemName: "stop.circle")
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

/// Vertical pans scroll the terminal. Horizontal pans are left to the system, so
/// edge swipes still pop the navigation stack.
final class PagedTerminalView: TerminalView {
    /// Called when the terminal gains or loses keyboard focus.
    var focusChanged: ((Bool) -> Void)?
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
