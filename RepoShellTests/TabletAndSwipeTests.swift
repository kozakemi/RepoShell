import SwiftUI
import RepoShellIsh
import UIKit
import XCTest
@testable import RepoShell

@MainActor final class TabletAndSwipeTests: XCTestCase {
    func testResetSettingsFitTabletLandscapePortraitAndNarrowColumns() throws {
        for width: CGFloat in [320, 507, 768, 1024, 1366] {
            for size in [DynamicTypeSize.large, .accessibility3] {
                let reset = UIHostingController(rootView: Form { TerminalResetSection() }.environment(\.dynamicTypeSize, size))
                reset.view.frame = CGRect(x: 0, y: 0, width: width, height: 850)
                reset.view.layoutIfNeeded()
                XCTAssertLessThanOrEqual(reset.view.systemLayoutSizeFitting(CGSize(width: width, height: 850)).width, width + 1)
            }
        }
    }

    func testTabletSettingsAndRepositoryScreenshots() async throws {
        // The same flow runs on phones; an iPad additionally exercises the
        // actual split navigation rather than only synthetic width fixtures.
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let name = "Offline Demo"
        try GitClient.initialize(name: name, root: root)
        try Data("# Offline workspace\n\nA local repository for layout verification.\n".utf8).write(to: root.appendingPathComponent(name + "/README.md"))
        try GitClient.stageAll(at: root.appendingPathComponent(name))
        try GitClient.commit(at: root.appendingPathComponent(name), message: "Create offline workspace", name: "RepoShell", email: "qa@example.invalid")
        let store = RepoStore(root: root, reloadOnStart: false)
        await store.reload()
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        var host: UIHostingController<AnyView>? = UIHostingController(rootView: AnyView(RepoListView().environmentObject(store).environment(\.scenePhase, .active)))
        let window = UIWindow(windowScene: scene); window.rootViewController = host
        window.makeKeyAndVisible(); host!.view.layoutIfNeeded()
        defer { window.isHidden = true; window.rootViewController = nil }
        store.focusName = name
        func descendants(_ view: UIView) -> [UIView] { [view] + view.subviews.flatMap { descendants($0) } }
        // SwiftUI's TabView is a UITabBarController. Never hold it in a local: it would outlive the window.
        func selectConsole(in controller: UIViewController) -> Bool {
            if let tabs = controller as? UITabBarController, tabs.tabs.count == 4 {
                tabs.selectedTab = tabs.tabs[3]
                return true
            }
            return controller.children.contains { selectConsole(in: $0) }
        }
        var selected = false
        for _ in 0..<240 {
            if selectConsole(in: host!) { selected = true; break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertTrue(selected, "The repository tab bar never appeared")
        for _ in 0..<300 {
            if descendants(host!.view).contains(where: { $0.accessibilityIdentifier == "terminal.surface" }) { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        host!.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(500))
        capture(host!.view, name: "Repository terminal and split navigation")
        // Invalidate the test's navigation tree before replacing its window.
        // UIKit may retain a removed split controller through scene teardown.
        host?.rootView = AnyView(EmptyView())
        try await Task.sleep(for: .milliseconds(100))
        let settings = UIHostingController(rootView: NavigationStack { Form { TerminalResetSection() }.navigationTitle("Settings") })
        window.rootViewController = settings; host = nil; settings.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(550))
        capture(settings.view, name: "Terminal reset settings")
        window.isHidden = true; window.rootViewController = nil
        for _ in 0..<200 {
            if gp_ish_active_threads() == 0 && (try? RepositoryAccessGate.holdNative()) != nil { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertEqual(gp_ish_active_threads(), 0)
    }
    private func capture(_ view: UIView, name: String) {
        let image = UIGraphicsImageRenderer(bounds: view.bounds).image { _ in view.drawHierarchy(in: view.bounds, afterScreenUpdates: true) }
        let attachment = XCTAttachment(image: image); attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }
}
