import SwiftUI
import RepoShellIsh
import UIKit
import XCTest
@testable import RepoShell

private final class InspectSelection: ObservableObject { @Published var value = FileInspectSection.contents }
private final class PageLoads { var values: [FileInspectSection] = [] }
private struct InspectPageMarker: UIViewRepresentable {
    let text: String
    func makeUIView(context: Context) -> UILabel { UILabel() }
    func updateUIView(_ view: UILabel, context: Context) { view.text = text }
}
private struct InspectPagesFixture: View {
    @ObservedObject var selection: InspectSelection
    let loads: PageLoads
    var body: some View {
        VStack {
            FileInspectPicker(section: $selection.value)
            LazySectionPages(selection: $selection.value, values: FileInspectSection.allCases) { page in
                InspectPageMarker(text: String(describing: page)).onAppear { loads.values.append(page) }
            }
        }
    }
}

@MainActor final class TabletAndSwipeTests: XCTestCase {
    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertTrue(condition(), "The hosted fixture must finish appearing before asserting its page state")
    }

    func testInspectorSelectionUsesForwardAndReverseAnimations() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let selection = InspectSelection(), loads = PageLoads()
        let host = UIHostingController(rootView: InspectPagesFixture(selection: selection, loads: loads))
        let window = UIWindow(windowScene: scene); window.rootViewController = host; window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        host.view.layoutIfNeeded()
        try await waitUntil { loads.values.contains(.contents) }
        func controllers(_ controller: UIViewController) -> [UIViewController] {
            [controller] + controller.children.flatMap(controllers)
        }
        let pager = try XCTUnwrap(controllers(host).compactMap { $0 as? SectionPagerController }.first)
        for (value, direction) in [(FileInspectSection.history, UIPageViewController.NavigationDirection.forward),
                                   (.blame, .forward), (.history, .reverse), (.contents, .reverse)] {
            let outgoing = try XCTUnwrap(pager.viewControllers?.first)
            selection.value = value
            try await Task.sleep(for: .milliseconds(70))
            XCTAssertEqual(pager.lastDirection, direction)
            XCTAssertNotNil(outgoing.view.superview, "Keep the outgoing page mounted until its animation finishes")
            if direction == .forward {
                XCTAssertLessThan(outgoing.view.transform.tx, 0, "The previous page must leave to the left when advancing")
            } else {
                XCTAssertGreaterThan(outgoing.view.transform.tx, 0, "The previous page must leave to the right when going back")
            }
            try await Task.sleep(for: .milliseconds(500))
        }
    }

    func testInteractiveDragTracksTheFingerAndSettlesOnRelease() {
        let pager = SectionPagerController()
        pager.view.bounds = CGRect(x: 0, y: 0, width: 400, height: 800)
        pager.view.layoutIfNeeded()
        let current = UIViewController()
        let next = UIViewController()
        pager.setViewControllers([current], direction: .forward, animated: false)
        pager.updateInteractive(base: current, neighbor: next, fraction: -0.25, side: 1)
        XCTAssertEqual(current.view.transform.tx, -100, accuracy: 0.5)
        XCTAssertEqual(next.view.transform.tx, 300, accuracy: 0.5)
        pager.view.frame.size.width = 200
        pager.view.setNeedsLayout()
        pager.view.layoutIfNeeded()
        XCTAssertEqual(current.view.transform.tx, -50, accuracy: 0.5, "A bounds change keeps the same fraction of the page")
        XCTAssertEqual(next.view.transform.tx, 150, accuracy: 0.5)
        let settled = expectation(description: "interactive commit")
        pager.endInteractive(commit: true, animated: false) { finished in
            XCTAssertTrue(finished)
            settled.fulfill()
        }
        wait(for: [settled], timeout: 1)
        XCTAssertIdentical(pager.viewControllers?.first, next)
        XCTAssertNil(current.view.superview)
        XCTAssertEqual(next.view.transform, .identity)
        pager.updateInteractive(base: next, neighbor: current, fraction: 0.4, side: -1)
        let cancelled = expectation(description: "interactive cancel")
        pager.endInteractive(commit: false, animated: false) { _ in cancelled.fulfill() }
        wait(for: [cancelled], timeout: 1)
        XCTAssertIdentical(pager.viewControllers?.first, next)
        XCTAssertNil(current.view.superview)
        XCTAssertEqual(next.view.transform, .identity)
    }

    func testFingerDragRevealsTheNextPageBeforeTheSelectionChanges() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let selection = InspectSelection(), loads = PageLoads()
        let host = UIHostingController(rootView: InspectPagesFixture(selection: selection, loads: loads))
        let window = UIWindow(windowScene: scene)
        window.rootViewController = host
        window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        host.view.layoutIfNeeded()
        try await waitUntil { loads.values.contains(.contents) }
        func controllers(_ controller: UIViewController) -> [UIViewController] {
            [controller] + controller.children.flatMap(controllers)
        }
        let pager = try XCTUnwrap(controllers(host).compactMap { $0 as? SectionPagerController }.first)
        XCTAssertGreaterThan(pager.view.bounds.width, 120)
        pager.receiveHorizontalPan(translation: CGPoint(x: -80, y: 0), velocity: .zero, state: .began)
        pager.receiveHorizontalPan(translation: CGPoint(x: -80, y: 0), velocity: .zero, state: .changed)
        try await waitUntil { loads.values.contains(.history) }
        XCTAssertEqual(selection.value, .contents, "The picker stays on the page under the finger until release")
        pager.view.layoutIfNeeded()
        let moving = pager.children.compactMap { child -> CGFloat? in
            let tx = child.view.transform.tx
            return tx == 0 ? nil : tx
        }
        XCTAssertTrue(moving.contains { abs($0 + 80) < 1 }, "The current page has to move with the finger")
        XCTAssertTrue(moving.contains { abs($0 - (pager.view.bounds.width - 80)) < 1 })
        pager.receiveHorizontalPan(translation: CGPoint(x: -80, y: 0), velocity: .zero, state: .ended)
        XCTAssertEqual(selection.value, .history)
        try await Task.sleep(for: .milliseconds(400))
        XCTAssertEqual(pager.viewControllers?.count, 1)
        XCTAssertEqual(selection.value, .history)
    }

    func testOneGestureSurvivesKeyboardDismissalAndCancellation() async throws {
        for endState in [UIGestureRecognizer.State.ended, .cancelled] {
            let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let selection = InspectSelection(), loads = PageLoads()
            let host = UIHostingController(rootView: InspectPagesFixture(selection: selection, loads: loads))
            let window = UIWindow(windowScene: scene); window.rootViewController = host; window.makeKeyAndVisible()
            defer { window.isHidden = true; window.rootViewController = nil }
            host.view.layoutIfNeeded()
            try await waitUntil { loads.values.contains(.contents) }
            func controllers(_ controller: UIViewController) -> [UIViewController] {
                [controller] + controller.children.flatMap(controllers)
            }
            let pager = try XCTUnwrap(controllers(host).compactMap { $0 as? SectionPagerController }.first)
            NotificationCenter.default.post(name: UIResponder.keyboardWillShowNotification, object: nil)
            pager.receiveHorizontalPan(translation: .zero, velocity: CGPoint(x: -300, y: 0), state: .began)
            pager.receiveHorizontalPan(translation: CGPoint(x: -100, y: 0), velocity: .zero, state: .changed)
            pager.receiveHorizontalPan(translation: CGPoint(x: -100, y: 0), velocity: .zero, state: endState)
            XCTAssertEqual(selection.value, .contents)
            NotificationCenter.default.post(name: UIResponder.keyboardDidHideNotification, object: nil)
            if endState == .ended { try await waitUntil { selection.value == .history } }
            try await Task.sleep(for: .milliseconds(350))
            XCTAssertEqual(selection.value, endState == .ended ? .history : .contents)
            XCTAssertEqual(pager.viewControllers?.count, 1)
        }
    }

    func testFileInspectorPagerDoesNotLoadAdjacentHistoryOrBlame() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let selection = InspectSelection(), loads = PageLoads()
        let host = UIHostingController(rootView: InspectPagesFixture(selection: selection, loads: loads))
        let window = UIWindow(windowScene: scene); window.rootViewController = host
        window.makeKeyAndVisible(); host.view.layoutIfNeeded()
        defer { window.isHidden = true; window.rootViewController = nil }
        try await waitUntil { loads.values.contains(.contents) }
        XCTAssertEqual(Set(loads.values), [.contents])
        selection.value = .history
        try await Task.sleep(for: .milliseconds(550))
        host.view.layoutIfNeeded()
        XCTAssertTrue(loads.values.contains(.history))
        XCTAssertFalse(loads.values.contains(.blame), "A swipe-enabled preview must not eagerly run blame")
        selection.value = .blame
        try await Task.sleep(for: .milliseconds(550))
        XCTAssertTrue(loads.values.contains(.blame))
    }

    func testInspectorKeepsLatestSelectionDuringAnAnimation() async throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let selection = InspectSelection(), loads = PageLoads()
        let host = UIHostingController(rootView: InspectPagesFixture(selection: selection, loads: loads))
        let window = UIWindow(windowScene: scene); window.rootViewController = host; window.makeKeyAndVisible()
        defer { window.isHidden = true; window.rootViewController = nil }
        host.view.layoutIfNeeded()
        try await waitUntil { loads.values.contains(.contents) }
        selection.value = .history
        try await Task.sleep(for: .milliseconds(70))
        selection.value = .blame
        try await Task.sleep(for: .milliseconds(1000))
        func controllers(_ controller: UIViewController) -> [UIViewController] {
            [controller] + controller.children.flatMap(controllers)
        }
        let pager = try XCTUnwrap(controllers(host).compactMap { $0 as? SectionPagerController }.first)
        let visible = try XCTUnwrap(pager.viewControllers?.first?.view)
        func hasBlame(_ view: UIView) -> Bool {
            if (view as? UILabel)?.text == "blame" { return true }
            return view.subviews.contains(where: hasBlame)
        }
        XCTAssertEqual(selection.value, .blame)
        XCTAssertTrue(hasBlame(visible), "A mid-animation selection must reach the actual page, not just the picker")
    }

    func testResetSettingsAndInspectorFitTabletLandscapePortraitAndNarrowColumns() throws {
        for width: CGFloat in [320, 507, 768, 1024, 1366] {
            for size in [DynamicTypeSize.large, .accessibility3] {
                let reset = UIHostingController(rootView: Form { TerminalResetSection() }.environment(\.dynamicTypeSize, size))
                reset.view.frame = CGRect(x: 0, y: 0, width: width, height: 850)
                reset.view.layoutIfNeeded()
                XCTAssertLessThanOrEqual(reset.view.systemLayoutSizeFitting(CGSize(width: width, height: 850)).width, width + 1)
                let inspect = UIHostingController(rootView: FileInspectPicker(section: .constant(.contents)).environment(\.dynamicTypeSize, size))
                let fit = inspect.sizeThatFits(in: CGSize(width: width, height: 500))
                XCTAssertLessThanOrEqual(fit.width, width + 1)
                XCTAssertGreaterThan(fit.height, 20)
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
