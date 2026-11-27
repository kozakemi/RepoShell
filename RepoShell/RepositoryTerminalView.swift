import SwiftUI
import SwiftTerm
import RepoShellIsh

enum TerminalFont {
    static let storageKey = "terminal.fontSize"
    static let minimum = 10.0
    static let maximum = 24.0
    static let fallback = 10.0
    static func clamped(_ value: Double) -> Double { min(max(value, minimum), maximum) }
}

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
        let view = PagedTerminalView(frame: CGRect(x: 0, y: 0, width: 480, height: 300), font: .monospacedSystemFont(ofSize: CGFloat(TerminalFont.fallback), weight: .regular))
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
    @State private var showFontSize = false
    @AppStorage(TerminalEnvironmentStore.pendingKey) private var resetPending = false
    private var fontSize: CGFloat { CGFloat(TerminalFont.clamped(storedFontSize)) }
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
            }
            if let error = model.error {
                Text(error).font(.caption).foregroundStyle(.red).textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            TerminalSurface(model: model, fontSize: fontSize)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .bottom) { endedBanner }
        }
        .padding(.horizontal, 12).padding(.top, 4).padding(.bottom, 8)
        .onDisappear {
            DispatchQueue.main.async { [weak model] in _ = model?.surface?.resignFirstResponder() }
        }
        .sheet(isPresented: $showFontSize) {
            TerminalFontSizeSheet(size: $storedFontSize)
        }
    }

    @ViewBuilder
    private var endedBanner: some View {
        if model.exited && model.phase == .stopped {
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
            Button { showFontSize = true } label: { Image(systemName: "textformat.size") }
                .accessibilityIdentifier("terminal.font")
                .accessibilityLabel(Text("Terminal Text Size"))
        }.font(.subheadline)
    }
}

struct TerminalFontSizeSheet: View {
    @Binding var size: Double
    @Environment(\.dismiss) private var dismiss
    private var pointSize: CGFloat { CGFloat(TerminalFont.clamped(size)) }
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                TerminalFontPreview(size: pointSize)
                    .frame(maxWidth: .infinity, minHeight: pointSize * 2.4, alignment: .leading)
                HStack(spacing: 12) {
                    Image(systemName: "textformat.size.smaller").accessibilityHidden(true)
                    Slider(value: $size, in: TerminalFont.minimum...TerminalFont.maximum, step: 1)
                        .accessibilityIdentifier("terminal.font.slider")
                        .accessibilityLabel(Text("Terminal Text Size"))
                    Image(systemName: "textformat.size.larger").accessibilityHidden(true)
                }
                Text("\(Int(pointSize)) pt")
                    .font(.caption).foregroundStyle(.secondary)
                    .accessibilityIdentifier("terminal.font.value")
                Spacer(minLength: 0)
            }
            .padding(16)
            .navigationTitle("Terminal Text Size")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.height(280), .medium])
    }
}

/// Live sample of the terminal face. The label is the same monospaced font the
/// PTY uses, so dragging the slider changes this preview immediately.
struct TerminalFontPreview: UIViewRepresentable {
    var size: CGFloat
    func makeUIView(context: Context) -> UILabel {
        let label = UILabel()
        label.accessibilityIdentifier = "terminal.font.preview"
        label.text = "/shared $ git status"
        label.adjustsFontForContentSizeCategory = false
        label.backgroundColor = .secondarySystemGroupedBackground
        label.layer.cornerRadius = 10
        label.clipsToBounds = true
        label.textAlignment = .left
        apply(size, to: label)
        return label
    }
    func updateUIView(_ label: UILabel, context: Context) { apply(size, to: label) }
    private func apply(_ size: CGFloat, to label: UILabel) {
        label.font = .monospacedSystemFont(ofSize: size, weight: .regular)
        label.textColor = .label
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
    override func layoutSubviews() {
        guard bounds.width >= 80, bounds.height >= 40 else { return }
        if abs(font.pointSize - requestedFontSize) > 0.1 {
            font = .monospacedSystemFont(ofSize: requestedFontSize, weight: .regular)
        }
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
    func makeUIView(context: Context) -> TerminalView {
        let view = model.terminalSurface()
        view.terminalDelegate = context.coordinator
        view.isDirectionalLockEnabled = true
        view.alwaysBounceVertical = true
        view.showsVerticalScrollIndicator = true
        view.nativeBackgroundColor = .secondarySystemGroupedBackground
        view.nativeForegroundColor = .label
        // The scroll view otherwise adopts the page safe area and draws the
        // first row below the filled background.
        view.contentInsetAdjustmentBehavior = .never
        view.contentInset = .zero
        view.scrollIndicatorInsets = .zero
        view.automaticallyAdjustsScrollIndicatorInsets = false
        view.backgroundColor = .secondarySystemGroupedBackground
        view.layer.backgroundColor = UIColor.secondarySystemGroupedBackground.cgColor
        view.accessibilityIdentifier = "terminal.surface"
        model.surface = view
        return view
    }
    func updateUIView(_ view: TerminalView, context: Context) {
        (view as? PagedTerminalView)?.requestedFontSize = fontSize
        view.setNeedsLayout()
    }
    static func dismantleUIView(_ view: TerminalView, coordinator: Coordinator) {
        if view.terminalDelegate === coordinator { view.terminalDelegate = nil }
    }
    func makeCoordinator() -> Coordinator { Coordinator(model) }
    @MainActor final class Coordinator: NSObject, @preconcurrency TerminalViewDelegate {
        weak var model: RepositoryTerminalModel?
        init(_ model: RepositoryTerminalModel) { self.model = model }
        func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) { model?.resize(rows: newRows, cols: newCols) }
        func send(source: TerminalView, data: ArraySlice<UInt8>) { model?.send(data) }
        func setTerminalTitle(source: TerminalView, title: String) { /* untrusted title is not used as UI or a path */ }
        func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
        func scrolled(source: TerminalView, position: Double) {}
        func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {}
        func clipboardCopy(source: TerminalView, content: Data) { /* OSC 52 cannot change the host clipboard */ }
        func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
    }
}
