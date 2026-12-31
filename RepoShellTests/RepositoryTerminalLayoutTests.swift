import SwiftUI
import RepoShellIsh
import SwiftTerm
import UIKit
import XCTest
@testable import RepoShell

private final class HorizontalTestPan: UIPanGestureRecognizer {
    override func velocity(in view: UIView?) -> CGPoint { CGPoint(x: 100, y: 5) }
}

private final class FontSelection: ObservableObject {
    @Published var size = 22.0
    @Published var familyID = TerminalFontFamily.system.rawValue
    @Published var themeID = TerminalTheme.system.id
}

private struct FontPreviewHost: View {
    @ObservedObject var selection: FontSelection
    var body: some View {
        TerminalSettingsSheet(
            fontSize: $selection.size,
            fontFamilyID: $selection.familyID,
            themeID: $selection.themeID
        )
    }
}

private final class RepositoryTerminalTestScope: ObservableObject {
    @Published var section = 0
    @Published var terminal: RepositoryTerminalModel?

    init(terminal: RepositoryTerminalModel?) {
        self.terminal = terminal
    }
}

private struct RepositoryTerminalTestHost: View {
    let name: String
    @ObservedObject var scope: RepositoryTerminalTestScope

    var body: some View {
        if let terminal = scope.terminal {
            RepositoryDetailNavigation(selection: name) {
                RepoDetailView(name: name, terminal: terminal, selection: $scope.section)
            }
        }
    }
}

private final class RecordingTerminalDelegate: NSObject, @preconcurrency TerminalViewDelegate {
    var sentPayloads: [[UInt8]] = []

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {}
    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        sentPayloads.append(Array(data))
    }
    func setTerminalTitle(source: TerminalView, title: String) {}
    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}
    func scrolled(source: TerminalView, position: Double) {}
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {}
    func clipboardCopy(source: TerminalView, content: Data) {}
    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}

@MainActor final class RepositoryTerminalLayoutTests: XCTestCase {
    override func setUp() {
        super.setUp()
        UserDefaults.standard.set(TerminalFont.fallback, forKey: TerminalFont.storageKey)
        UserDefaults.standard.set(TerminalFontFamily.system.rawValue, forKey: TerminalFontFamily.storageKey)
        UserDefaults.standard.set(TerminalTheme.system.id, forKey: TerminalTheme.storageKey)
    }

    func testDuoNarrowWideAndKeyboardHeightLayoutsKeepTerminalAndControlsVisible() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for width: CGFloat in [240, 346, 466, 619, 951] {
            for font in [DynamicTypeSize.large, .accessibility3] {
                let model = RepositoryTerminalModel()
                let host = UIHostingController(rootView: RepositoryTerminalView(repo: URL(fileURLWithPath: "/unused"), model: model)
                    .environment(\.dynamicTypeSize, font))
                let window = UIWindow(windowScene: scene)
                window.frame = CGRect(x: 0, y: 0, width: width, height: 560)
                window.rootViewController = host; window.makeKeyAndVisible()
                defer { window.isHidden = true; window.rootViewController = nil }
                for height: CGFloat in [560, 360] {
                    window.frame.size.height = height
                    host.view.setNeedsLayout(); host.view.layoutIfNeeded()
                    let terminal = try XCTUnwrap(model.surface)
                    let frame = terminal.convert(terminal.bounds, to: host.view)
                    let labels = Self.labels(in: host.view)
                    XCTAssertFalse(labels.contains { $0.contains("Offline Shell") || $0.contains("Repository:") || $0.contains("Leaving this page") })
                    XCTAssertGreaterThan(frame.height, height * 0.3, "The explanation block should not shrink the terminal")
                    XCTAssertEqual(terminal.contentInset, .zero)
                    terminal.feed(text: "ready")
                    terminal.layoutIfNeeded()
                    XCTAssertEqual(terminal.contentOffset.y, 0, accuracy: 1)
                    XCTAssertEqual(terminal.caretFrame.minY, 0, accuracy: 1, "Input row should start at the top of the terminal background")
                    XCTAssertGreaterThan(frame.width, 100)
                    XCTAssertGreaterThan(frame.height, 40, "Terminal must remain usable with keyboard and large text")
                    XCTAssertGreaterThanOrEqual(frame.minX, -1)
                    XCTAssertLessThanOrEqual(frame.maxX, width + 1)
                    XCTAssertGreaterThanOrEqual(frame.minY, -1)
                    XCTAssertLessThanOrEqual(frame.maxY, height + 1)
                    XCTAssertGreaterThan(terminal.getTerminal().cols, 1)
                    XCTAssertGreaterThan(terminal.getTerminal().rows, 1)
                }
                XCTAssertFalse(model.active, "Layout must not boot the kernel or acquire a repository lease")
            }
        }
    }

    func testLiveProductionTerminalStreamsAndStopsWithRepositoryLease() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try GitClient.initialize(name: "ui-shell", root: root)
        let repo = root.appendingPathComponent("ui-shell")
        let model = RepositoryTerminalModel()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: RepositoryTerminalView(repo: repo, model: model))
        window.rootViewController = host; window.makeKeyAndVisible(); host.view.layoutIfNeeded()
        defer { model.stop(); window.isHidden = true; window.rootViewController = nil }
        model.start(repo: repo)
        for _ in 0..<3000 {
            if model.phase == .running || !model.active { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(model.phase, .running, model.error ?? "Missing PTY prompt")
        guard model.phase == .running else { return }
        model.send(Array("stty -echo; git --version; printf '__%s__\\n' UI_READY\n".utf8)[...])
        let terminal = try XCTUnwrap(model.surface)
        for _ in 0..<300 {
            if String(decoding: terminal.getTerminal().getBufferAsData(), as: UTF8.self).contains("__UI_READY__") { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        let text = String(decoding: terminal.getTerminal().getBufferAsData(), as: UTF8.self)
        XCTAssertTrue(text.contains("__UI_READY__"), text)
        XCTAssertTrue(text.contains("git version"), text)
        XCTAssertThrowsError(try GitClient.status(at: repo))
        for cycle in 0..<8 {
            model.send(Array("printf '__BACKGROUND_\(cycle)__\\n'\n".utf8)[...])
            model.setForeground(false)
            for _ in 0..<200 { if model.phase == .suspended { break }; try await Task.sleep(for: .milliseconds(50)) }
            XCTAssertEqual(model.phase, .suspended)
            XCTAssertNoThrow(try GitClient.status(at: repo))
            model.setForeground(true)
            for _ in 0..<200 { if model.phase == .running { break }; try await Task.sleep(for: .milliseconds(50)) }
            XCTAssertEqual(model.phase, .running)
        }
        host.view.layoutIfNeeded()
        // CoreText rendering is scheduled for the next display frame after
        // the PTY bytes enter the emulator; capture the rendered output.
        try await Task.sleep(for: .milliseconds(250))
        let image = UIGraphicsImageRenderer(bounds: host.view.bounds).image { _ in host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true) }
        let screenshot = XCTAttachment(image: image)
        screenshot.name = "Production offline PTY terminal"
        screenshot.lifetime = .keepAlways
        add(screenshot)
        model.stop()
        for _ in 0..<240 {
            if !model.active { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertFalse(model.active)
        XCTAssertNil(model.error)
        XCTAssertNoThrow(try GitClient.status(at: repo))
    }

    func testStartWaitsWhileNativeGitHoldsTheRepository() async throws {
        let hold = try RepositoryAccessGate.holdNative()
        defer { withExtendedLifetime(hold) {} }
        let model = RepositoryTerminalModel()
        model.start(repo: URL(fileURLWithPath: "/tmp/reposhell-terminal-wait"))
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(model.phase, .starting)
        XCTAssertNil(model.error)
        XCTAssertEqual(model.status, String(localized: "Preparing offline shell…"))
        model.stop()
        for _ in 0..<40 {
            if !model.active { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(model.phase, .stopped)
        XCTAssertNil(model.error)
    }

    func testExitedShellRestartsOnTheNextConsoleSelection() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try GitClient.initialize(name: "restart", root: root)
        let repo = root.appendingPathComponent("restart"), model = RepositoryTerminalModel()
        defer { model.stop() }
        model.ensureStarted(repo: repo, visible: false)
        XCTAssertEqual(model.phase, .stopped)
        for _ in 0..<2 {
            model.ensureStarted(repo: repo, visible: true)
            for _ in 0..<3000 {
                if model.phase == .running || !model.active { break }
                try await Task.sleep(for: .milliseconds(50))
            }
            XCTAssertEqual(model.phase, .running, model.error ?? "Console must restart its exited shell")
            model.send(Array("exit\n".utf8)[...])
            for _ in 0..<240 { if !model.active { break }; try await Task.sleep(for: .milliseconds(50)) }
            XCTAssertEqual(model.phase, .stopped)
            XCTAssertTrue(model.nativeAccessReady)
            model.ensureStarted(repo: repo, visible: false)
            XCTAssertEqual(model.phase, .stopped)
        }
    }

    func testExitedIsSetWhenTheShellEndsAndClearedWhenANewOneStarts() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try GitClient.initialize(name: "ended", root: root)
        let repo = root.appendingPathComponent("ended"), model = RepositoryTerminalModel()
        defer { model.stop() }
        XCTAssertFalse(model.exited, "A shell that has not started yet has not ended")
        model.ensureStarted(repo: repo, visible: true)
        XCTAssertFalse(model.exited)
        for _ in 0..<3000 { if model.phase == .running { break }; try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(model.phase, .running, model.error ?? "shell must start")
        XCTAssertFalse(model.exited, "A live shell has not ended")
        model.send(Array("exit\n".utf8)[...])
        for _ in 0..<240 { if !model.active { break }; try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(model.phase, .stopped)
        XCTAssertTrue(model.exited, "The page needs this to say the session ended")
        model.start(repo: repo)
        XCTAssertFalse(model.exited, "Starting again clears it at once")
        for _ in 0..<3000 { if model.phase == .running { break }; try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(model.phase, .running, model.error ?? "restart must work")
        // Stopping is asynchronous; leave nothing running for the next test to trip over.
        model.stop()
        for _ in 0..<240 { if !model.active { break }; try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(model.active)
    }

    func testRepositoryStartsOnlyOnConsoleAndPreservesShellAcrossSections() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let name = "automatic-" + UUID().uuidString
        try GitClient.initialize(name: name, root: root)
        let store = RepoStore(root: root, reloadOnStart: false)
        let model = RepositoryTerminalModel()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let scope = RepositoryTerminalTestScope(terminal: model)
        let host = UIHostingController(rootView: RepositoryTerminalTestHost(name: name, scope: scope)
            .environmentObject(store).environment(\.scenePhase, .active))
        let window = UIWindow(windowScene: scene); window.rootViewController = host
        window.makeKeyAndVisible(); host.view.layoutIfNeeded()
        defer { model.stop(); window.isHidden = true; window.rootViewController = nil }
        try await Task.sleep(for: .milliseconds(500))
        XCTAssertEqual(model.phase, .stopped, "Files must not boot a terminal or wait for it to park")
        XCTAssertTrue(model.nativeAccessReady)
        XCTAssertNoThrow(try GitClient.status(at: root.appendingPathComponent(name)))
        scope.section = 3
        for _ in 0..<200 {
            if model.phase == .running { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(model.phase, .running)
        let emulator = model.terminalSurface()
        model.send(Array("stty -echo; export TAB_MEMORY=kept; printf '__%s__\\n' TAB_READY\n".utf8)[...])
        for _ in 0..<200 {
            if String(decoding: emulator.getTerminal().getBufferAsData(), as: UTF8.self).contains("__TAB_READY__") { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        scope.section = 2
        for _ in 0..<200 {
            if model.phase == .suspended { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(model.phase, .suspended)
        XCTAssertTrue(model.active)
        XCTAssertNoThrow(try GitClient.status(at: root.appendingPathComponent(name)))
        scope.section = 3
        for _ in 0..<200 {
            if model.phase == .running { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(model.surface === emulator)
        model.send(Array("printf '__%s__\\n' \"$TAB_MEMORY\"\n".utf8)[...])
        for _ in 0..<200 {
            if String(decoding: emulator.getTerminal().getBufferAsData(), as: UTF8.self).contains("__kept__") { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(String(decoding: emulator.getTerminal().getBufferAsData(), as: UTF8.self).contains("__kept__"))
        model.stop()
        for _ in 0..<200 { if !model.active { break }; try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertFalse(model.active)
    }

    func testDroppingRepositoryScopeCancelsGuestWithoutRetainingItsModel() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let name = "scope"
        try GitClient.initialize(name: name, root: root)
        let finished = expectation(description: "Terminal session finished cleaning up after its owner was released")
        var model: RepositoryTerminalModel? = RepositoryTerminalModel()
        model?.didFinish = { safe in
            XCTAssertTrue(safe, "Native access must be restored after the guest exits")
            finished.fulfill()
        }
        weak let released = model
        model?.start(repo: root.appendingPathComponent(name))
        for _ in 0..<3000 { if model?.phase == .running { break }; try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(model?.phase, .running)
        model?.setForeground(false)
        model = nil
        XCTAssertNil(released, "Worker callbacks must not retain a repository's UI scope")
        // Guest threads can reach zero while the host is still closing the
        // session and unmounting its shares. Completion follows lease release.
        await fulfillment(of: [finished], timeout: 10)
        XCTAssertEqual(gp_ish_active_threads(), 0)
        XCTAssertNoThrow(try RepositoryAccessGate.holdNative())
        XCTAssertNoThrow(try RepositoryAccessGate.holdBinding(repoName: name, guest: false))
    }

    func testLeavingRepositoryNavigationScopeReleasesTheParkedSession() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let name = "leave-" + UUID().uuidString
        try GitClient.initialize(name: name, root: root)
        let store = RepoStore(root: root, reloadOnStart: false)
        let scope = RepositoryTerminalTestScope(terminal: RepositoryTerminalModel())
        weak let released = scope.terminal
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        let host = UIHostingController(rootView: RepositoryTerminalTestHost(name: name, scope: scope)
            .environmentObject(store).environment(\.scenePhase, .active))
        defer { released?.stop(); window.isHidden = true; window.rootViewController = nil }
        window.rootViewController = host; window.makeKeyAndVisible(); host.view.layoutIfNeeded()
        scope.section = 3
        for _ in 0..<3000 { if released?.phase == .running { break }; try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(released?.phase, .running, released?.error ?? "Console must start on selection")
        scope.section = 2
        for _ in 0..<3000 { if released?.phase == .suspended { break }; try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(released?.phase, .suspended)
        let parkedRevision = store.revision
        // Remove an active navigation subtree while the scene stays mounted.
        scope.terminal = nil
        for _ in 0..<240 {
            if released == nil && gp_ish_active_threads() == 0 && store.revision > parkedRevision && (try? RepositoryAccessGate.holdNative()) != nil { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertGreaterThan(store.revision, parkedRevision, "Sidebar and cached pages must refresh even after the session owner is deallocated")
        XCTAssertNil(released, "Completion closures and terminal coordinators must not retain the repository scope")
        XCTAssertEqual(gp_ish_active_threads(), 0)
        XCTAssertNoThrow(try RepositoryAccessGate.holdNative())
    }

    func testFontSizePreviewUsesTheSelectedSize() throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let selection = FontSelection()
        let host = UIHostingController(rootView: FontPreviewHost(selection: selection))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 500)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        defer { window.isHidden = true; window.rootViewController = nil }
        let preview = try XCTUnwrap(Self.control(identifier: "terminal.font.preview", in: host.view) as? UILabel)
        XCTAssertEqual(preview.font.pointSize, 22, accuracy: 0.5)
        XCTAssertEqual(preview.text, "\u{e725} main  /shared $ git status")
        selection.size = 16
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        XCTAssertEqual(preview.font.pointSize, 16, accuracy: 0.5, "The sample should follow the slider while it is moving")
        selection.size = 1
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        XCTAssertEqual(preview.font.pointSize, 1, accuracy: 0.5, "The sample should support the 1pt minimum font size")
        XCTAssertGreaterThanOrEqual(preview.bounds.height, 1)
    }

    func testTerminalFontMinimumAndClamping() {
        XCTAssertEqual(TerminalFont.minimum, 1.0)
        XCTAssertEqual(TerminalFont.maximum, 24.0)
        XCTAssertEqual(TerminalFont.clamped(0.0), 1.0)
        XCTAssertEqual(TerminalFont.clamped(-5.0), 1.0)
        XCTAssertEqual(TerminalFont.clamped(1.0), 1.0)
        XCTAssertEqual(TerminalFont.clamped(12.0), 12.0)
        XCTAssertEqual(TerminalFont.clamped(30.0), 24.0)
    }

    func testTerminalFontFamilyResolutionAndSizing() {
        XCTAssertEqual(TerminalFontFamily.resolved(id: "system"), .system)
        XCTAssertEqual(TerminalFontFamily.resolved(id: "mesloLGSNF"), .mesloLGSNF)
        XCTAssertEqual(TerminalFontFamily.resolved(id: "jetbrainsMonoNF"), .jetbrainsMonoNF)
        XCTAssertEqual(TerminalFontFamily.resolved(id: "hackNF"), .hackNF)
        XCTAssertEqual(TerminalFontFamily.resolved(id: "unknown-family"), .system)

        for family in TerminalFontFamily.allCases {
            let onePt = family.font(size: 1.0)
            XCTAssertEqual(onePt.pointSize, 1.0, accuracy: 0.1, "\(family.rawValue) must support 1pt")
            let clamped = family.font(size: 0.2)
            XCTAssertEqual(clamped.pointSize, CGFloat(TerminalFont.minimum), accuracy: 0.1, "\(family.rawValue) must clamp below 1pt")
        }
    }

    func testTerminalThemeResolutionAndApplicationOnSurface() throws {
        XCTAssertEqual(TerminalTheme.all.count, 8)
        XCTAssertEqual(TerminalTheme.resolved(id: "unknown-theme"), .system)
        for theme in TerminalTheme.all {
            XCTAssertEqual(theme.ansiColors.count, 16, "\(theme.id) must define 16 ANSI colors")
        }

        let paged = PagedTerminalView(frame: CGRect(x: 0, y: 0, width: 346, height: 400))
        paged.requestedFontSize = 1.0
        paged.requestedFontFamily = .mesloLGSNF
        paged.layoutSubviews()
        XCTAssertEqual(paged.font.pointSize, 1.0, accuracy: 0.1)

        UserDefaults.standard.set(TerminalFont.minimum, forKey: TerminalFont.storageKey)
        UserDefaults.standard.set(TerminalFontFamily.jetbrainsMonoNF.rawValue, forKey: TerminalFontFamily.storageKey)
        UserDefaults.standard.set(TerminalTheme.oneDark.id, forKey: TerminalTheme.storageKey)

        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let model = RepositoryTerminalModel()
        let host = UIHostingController(rootView: RepositoryTerminalView(repo: URL(fileURLWithPath: "/unused"), model: model))
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 500)
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.setNeedsLayout()
        host.view.layoutIfNeeded()
        defer { window.isHidden = true; window.rootViewController = nil }

        let surface = try XCTUnwrap(model.surface)
        XCTAssertEqual(surface.font.pointSize, 1.0, accuracy: 0.1)
        XCTAssertEqual(surface.nativeBackgroundColor, TerminalTheme.oneDark.background)
        XCTAssertEqual(surface.nativeForegroundColor, TerminalTheme.oneDark.foreground)
        XCTAssertEqual(surface.caretColor, TerminalTheme.oneDark.cursor)
    }

    func testTerminalHorizontalPanYieldsToSystemNavigation() {
        let model = RepositoryTerminalModel()
        let terminal = model.terminalSurface()
        terminal.frame = CGRect(x: 0, y: 0, width: 346, height: 500)
        let pan = HorizontalTestPan()
        terminal.addGestureRecognizer(pan)
        XCTAssertFalse(terminal.gestureRecognizerShouldBegin(pan), "Horizontal input must reach the navigation stack's edge swipe")
        terminal.removeGestureRecognizer(pan)
    }

    func testTransientPageSizesDoNotSplitTheInitialPromptAndScrollbackStaysPut() throws {
        let model = RepositoryTerminalModel()
        let terminal = try XCTUnwrap(model.terminalSurface() as? PagedTerminalView)
        let initialCols = terminal.getTerminal().cols
        terminal.frame = .zero; terminal.layoutSubviews()
        XCTAssertEqual(terminal.getTerminal().cols, initialCols)
        terminal.frame = CGRect(x: 0, y: 0, width: 12, height: 20); terminal.layoutSubviews()
        XCTAssertEqual(terminal.getTerminal().cols, initialCols)
        terminal.feed(text: "/shared # ")
        terminal.frame = CGRect(x: 0, y: 0, width: 346, height: 400); terminal.layoutSubviews()
        let text = String(decoding: terminal.getTerminal().getBufferAsData(), as: UTF8.self)
        XCTAssertTrue(text.contains("/shared # "), text)
        terminal.feed(text: (0..<150).map { "line \($0)\r\n" }.joined())
        terminal.layoutSubviews()
        XCTAssertGreaterThan(terminal.contentSize.height, terminal.bounds.height)
        terminal.contentOffset = CGPoint(x: 0, y: 50)
        terminal.feed(text: "more output\r\n")
        XCTAssertEqual(terminal.contentOffset.y, 50, accuracy: 1, "Streaming output must not drag the reader back to the bottom")
        terminal.requestedFontSize = 18; terminal.layoutSubviews()
        XCTAssertEqual(terminal.font.pointSize, 18)
    }

    func testSplitUTF8ANSIAndTerminalInputAreRenderedByEmulator() throws {
        let terminal = TerminalView(frame: CGRect(x: 0, y: 0, width: 400, height: 300))
        let bytes = Array("\u{1b}[31m你好\u{1b}[0m\r\nready".utf8)
        for byte in bytes { terminal.feed(byteArray: [byte][...]) }
        let text = String(decoding: terminal.getTerminal().getBufferAsData(), as: UTF8.self).replacingOccurrences(of: "\0", with: "")
        XCTAssertTrue(text.contains("你好"), text)
        XCTAssertTrue(text.contains("ready"), text)
        XCTAssertFalse(text.contains("[31m"))
        XCTAssertTrue(terminal.canBecomeFirstResponder)
    }

    func testTerminalKeyEncoderExtraKeyByteSequences() {
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .escape), [0x1B])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .tab), [0x09])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .control), [])

        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .up, applicationCursor: false), [0x1B, 0x5B, 0x41])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .down, applicationCursor: false), [0x1B, 0x5B, 0x42])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .right, applicationCursor: false), [0x1B, 0x5B, 0x43])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .left, applicationCursor: false), [0x1B, 0x5B, 0x44])

        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .up, applicationCursor: true), [0x1B, 0x4F, 0x41])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .down, applicationCursor: true), [0x1B, 0x4F, 0x42])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .right, applicationCursor: true), [0x1B, 0x4F, 0x43])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .left, applicationCursor: true), [0x1B, 0x4F, 0x44])

        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .pipe), [0x7C])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .slash), [0x2F])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .tilde), [0x7E])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .minus), [0x2D])
        XCTAssertEqual(TerminalKeyEncoder.bytes(for: .colon), [0x3A])
    }

    func testTerminalKeyEncoderControlLatchAndAutoReset() {
        var encoder = TerminalKeyEncoder()
        XCTAssertFalse(encoder.isControlLatched)
        XCTAssertEqual(encoder.encodeInput("c"), [0x63])

        let expectedPairs: [(String, UInt8)] = [
            ("a", 0x01), ("A", 0x01),
            ("c", 0x03), ("C", 0x03),
            ("d", 0x04), ("D", 0x04),
            ("l", 0x0C), ("L", 0x0C),
            ("z", 0x1A), ("Z", 0x1A),
            ("[", 0x1B),
            ("\\", 0x1C),
            ("]", 0x1D),
            ("^", 0x1E), ("6", 0x1E),
            ("_", 0x1F),
            (" ", 0x00), ("@", 0x00),
            ("?", 0x7F),
        ]

        for (input, expectedByte) in expectedPairs {
            encoder.toggleControl()
            XCTAssertTrue(encoder.isControlLatched, "CTRL should latch for \(input)")
            XCTAssertEqual(encoder.encodeInput(input), [expectedByte], "CTRL+\(input) mismatch")
            XCTAssertFalse(encoder.isControlLatched, "CTRL must auto-reset after \(input)")
        }

        // Subsequent unlatched key passes through normally.
        XCTAssertEqual(encoder.encodeInput("c"), [0x63])

        // Non-control characters still clear the one-shot latch and emit UTF-8.
        encoder.toggleControl()
        XCTAssertTrue(encoder.isControlLatched)
        XCTAssertEqual(encoder.encodeInput("1"), Array("1".utf8))
        XCTAssertFalse(encoder.isControlLatched)

        // Toggling twice disarms CTRL without sending anything.
        encoder.toggleControl()
        XCTAssertTrue(encoder.isControlLatched)
        encoder.toggleControl()
        XCTAssertFalse(encoder.isControlLatched)
    }

    func testPagedTerminalViewAttachesExtraKeysBarAndHandlesControlLatch() throws {
        let paged = PagedTerminalView(frame: CGRect(x: 0, y: 0, width: 390, height: 400))
        let delegate = RecordingTerminalDelegate()
        paged.terminalDelegate = delegate

        let accessory = try XCTUnwrap(paged.inputAccessoryView as? TerminalExtraKeysBar)
        XCTAssertTrue(accessory === paged.extraKeysBar)
        XCTAssertGreaterThanOrEqual(accessory.intrinsicContentSize.height, 44)

        for key in TerminalExtraKey.allCases {
            let button = try XCTUnwrap(accessory.button(for: key), "Missing extra key button for \(key.rawValue)")
            XCTAssertEqual(button.accessibilityIdentifier, key.accessibilityIdentifier)
        }

        // Latch CTRL, verify visual state, then send 'c' -> 0x03 and verify reset.
        paged.handleExtraKeyTap(.control)
        XCTAssertTrue(paged.keyEncoder.isControlLatched)
        XCTAssertTrue(paged.controlModifier)
        XCTAssertTrue(accessory.button(for: .control)?.isSelected == true)

        paged.insertText("c")
        XCTAssertFalse(paged.keyEncoder.isControlLatched)
        XCTAssertFalse(paged.controlModifier)
        XCTAssertFalse(accessory.button(for: .control)?.isSelected == true)
        XCTAssertEqual(delegate.sentPayloads.last, [0x03])

        // Extra key taps send expected bytes and reset any latched CTRL.
        paged.handleExtraKeyTap(.control)
        XCTAssertTrue(paged.keyEncoder.isControlLatched)
        paged.handleExtraKeyTap(.escape)
        XCTAssertFalse(paged.keyEncoder.isControlLatched)
        XCTAssertEqual(delegate.sentPayloads.last, [0x1B])

        paged.handleExtraKeyTap(.tab)
        XCTAssertEqual(delegate.sentPayloads.last, [0x09])

        paged.handleExtraKeyTap(.up)
        XCTAssertEqual(delegate.sentPayloads.last, [0x1B, 0x5B, 0x41])

        paged.handleExtraKeyTap(.colon)
        XCTAssertEqual(delegate.sentPayloads.last, [0x3A])

        // Keyboard appearance propagates to the accessory bar.
        paged.applyExtraKeysAppearance(.dark)
        XCTAssertEqual(accessory.overrideUserInterfaceStyle, .dark)
        paged.applyExtraKeysAppearance(.light)
        XCTAssertEqual(accessory.overrideUserInterfaceStyle, .light)
    }

    private static func labels(in view: UIView) -> [String] {
        var result: [String] = []
        if let label = view as? UILabel, let text = label.text { result.append(text) }
        for child in view.subviews { result.append(contentsOf: labels(in: child)) }
        return result
    }

    private static func control(identifier: String, in root: UIView) -> UIView? {
        if root.accessibilityIdentifier == identifier { return root }
        for child in root.subviews {
            if let found = control(identifier: identifier, in: child) { return found }
        }
        return nil
    }
}
