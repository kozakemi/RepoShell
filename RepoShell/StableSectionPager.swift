import SwiftUI
import UIKit

/// Keep both sides alive until UIKit finishes the transition. Replacing every
/// non-selected TabView page with Color.clear removed the outgoing/incoming
/// content in the middle of its animation.
struct StableSectionPager<Value: Hashable>: UIViewControllerRepresentable {
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    // Pass the selected value so a picker tap invalidates the representable.
    // The coordinator reports swipe selections back through the callback.
    var selection: Value
    let onSelect: (Value) -> Void
    let values: [Value]
    var identifier = "file.inspect.pages"
    let content: (Value) -> AnyView

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> SectionPagerController {
        let controller = SectionPagerController()
        controller.view.accessibilityIdentifier = identifier
        controller.view.semanticContentAttribute = .forceLeftToRight
        context.coordinator.controller = controller
        controller.loadViewIfNeeded()
        // One directional recognizer owns paging; nested scrollers keep their
        // vertical input without competing with an interactive UIKit pager.
        controller.view.addGestureRecognizer(context.coordinator.pan)
        controller.onHorizontalPan = { [weak coordinator = context.coordinator] translation, velocity, state in
            coordinator?.track(translation: translation, velocity: velocity, state: state)
        }
        context.coordinator.scheduleUpdate(animated: false)
        return controller
    }
    func updateUIViewController(_ controller: SectionPagerController, context: Context) {
        context.coordinator.parent = self
        context.coordinator.scheduleUpdate(animated: controller.view.window != nil)
    }
    static func dismantleUIViewController(_ controller: SectionPagerController, coordinator: Coordinator) {
        coordinator.removing = true
        controller.onHorizontalPan = nil
        // Removing a focused hosting root also changes SwiftUI's focus graph.
        // Perform teardown after the representable's removal transaction.
        DispatchQueue.main.async {
            controller.view.endEditing(true)
            coordinator.detach()
        }
    }

    @MainActor final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: StableSectionPager
        weak var controller: SectionPagerController?
        private var pages: [Int: UIHostingController<AnyView>] = [:]
        private var active: Set<Int> = []
        private var current = 0
        private var transitioning = false
        private var tracking = false
        private var suppressTracking = false
        private var selectionWhenTracking: Value?
        private var dragNeighbor: Int?
        private var updateScheduled = false
        private var animateScheduledUpdate = false
        private var keyboardVisible = false
        private var waitingForKeyboard = false
        private var pendingPan: (translation: CGPoint, velocity: CGPoint, state: UIGestureRecognizer.State)?
        private var pendingSelection: Value?
        private var keyboardObservers: [NSObjectProtocol] = []
        var removing = false
        init(_ parent: StableSectionPager) {
            self.parent = parent
            super.init()
            let center = NotificationCenter.default
            keyboardObservers.append(center.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self, self.controller?.view.window?.isKeyWindow == true else { return }
                self.keyboardVisible = true
            })
            keyboardObservers.append(center.addObserver(forName: UIResponder.keyboardDidHideNotification, object: nil, queue: .main) { [weak self] _ in
                guard let self else { return }
                self.keyboardVisible = false
                DispatchQueue.main.async { [weak self] in self?.resumePendingPan() }
            })
        }
        deinit { for observer in keyboardObservers { NotificationCenter.default.removeObserver(observer) } }

        lazy var pan: UIPanGestureRecognizer = {
            let recognizer = UIPanGestureRecognizer(target: self, action: #selector(swiped(_:)))
            recognizer.delegate = self
            return recognizer
        }()
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var view = touch.view
            while let candidate = view, candidate !== controller?.view {
                // The terminal owns its surface pan. A nested inspector owns
                // its pager; the repository must not also change tabs.
                if candidate is PagedTerminalView || candidate.accessibilityIdentifier == "file.inspect.pages" { return false }
                view = candidate.superview
            }
            return true
        }
        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            let velocity = pan.velocity(in: pan.view)
            // Keep edge-back navigation available; a middle-of-page swipe
            // belongs to the tabs, including iOS 27's full-width back gesture.
            if velocity.x > 0, pan.location(in: pan.view).x < 24 { return false }
            return abs(velocity.x) > abs(velocity.y) * 1.5
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let surface = pan.view, let ancestor = otherGestureRecognizer.view,
                  otherGestureRecognizer is UIPanGestureRecognizer,
                  !(otherGestureRecognizer is UIScreenEdgePanGestureRecognizer) else { return false }
            return surface !== ancestor && surface.isDescendant(of: ancestor)
        }
        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let surface = pan.view, let child = otherGestureRecognizer.view else { return false }
            return child !== surface && child.isDescendant(of: surface)
        }
        @objc private func swiped(_ recognizer: UIPanGestureRecognizer) {
            track(translation: recognizer.translation(in: recognizer.view), velocity: recognizer.velocity(in: recognizer.view), state: recognizer.state)
        }

        /// Move the settled page with the finger. Selection changes when the
        /// gesture ends, so a SwiftUI refresh cannot start a second slide.
        func track(translation: CGPoint, velocity: CGPoint, state: UIGestureRecognizer.State) {
            if waitingForKeyboard {
                pendingPan = (translation, velocity, state)
                return
            }
            if state == .began, keyboardVisible, !transitioning, !removing {
                waitingForKeyboard = true
                pendingSelection = parent.selection
                pendingPan = (translation, velocity, state)
                controller?.view.window?.endEditing(true)
                return
            }
            switch state {
            case .began:
                beginTracking()
            case .changed:
                guard !suppressTracking else { return }
                if !tracking { beginTracking() }
                guard tracking else { return }
                follow(translation)
            case .ended:
                guard tracking else { suppressTracking = false; return }
                finishTracking(translation: translation, velocity: velocity, commit: true)
            case .cancelled, .failed:
                guard tracking else { suppressTracking = false; return }
                finishTracking(translation: translation, velocity: velocity, commit: false)
            default:
                break
            }
        }

        private func resumePendingPan() {
            let pan = pendingPan, selection = pendingSelection
            waitingForKeyboard = false
            pendingPan = nil
            pendingSelection = nil
            guard !removing else { return }
            if let pan, selection == parent.selection {
                beginTracking()
                if tracking {
                    follow(pan.translation)
                    if pan.state == .ended || pan.state == .cancelled || pan.state == .failed {
                        finishTracking(translation: pan.translation, velocity: pan.velocity, commit: pan.state == .ended)
                    }
                }
            }
            scheduleUpdate(animated: true)
        }

        private func beginTracking() {
            suppressTracking = false
            guard !removing, !transitioning, !tracking, let controller, parent.values.indices.contains(current) else {
                suppressTracking = true
                return
            }
            if let shown = controller.viewControllers?.first, let index = index(of: shown), index != current {
                suppressTracking = true
                return
            }
            tracking = true
            transitioning = true
            selectionWhenTracking = parent.selection
            dragNeighbor = nil
            activate(current)
            controller.updateInteractive(base: page(current), neighbor: nil, fraction: 0, side: 0)
        }

        private func follow(_ translation: CGPoint) {
            guard let controller else { return }
            let placement = SectionSwipe.dragPlacement(
                translationX: translation.x,
                width: controller.view.bounds.width,
                canRetreat: current > 0,
                canAdvance: current + 1 < parent.values.count)
            let neighborIndex = placement.neighborOffset.map { current + $0 }
            if dragNeighbor != neighborIndex {
                if let dragNeighbor { deactivate(dragNeighbor) }
                dragNeighbor = neighborIndex
                if let neighborIndex { activate(neighborIndex) }
            }
            controller.updateInteractive(
                base: page(current),
                neighbor: neighborIndex.map { page($0) },
                fraction: placement.fraction,
                side: placement.side)
        }

        private func finishTracking(translation: CGPoint, velocity: CGPoint, commit: Bool) {
            follow(translation)
            let externalChange = parent.selection != selectionWhenTracking
            let decided: Int? = {
                guard commit, !externalChange, parent.values.indices.contains(current) else { return nil }
                guard let next = SectionSwipe.interactiveDestination(
                    from: parent.values[current],
                    values: parent.values,
                    translation: CGSize(width: translation.x, height: translation.y),
                    velocity: velocity),
                      let index = parent.values.firstIndex(of: next), index != current else { return nil }
                return index
            }()
            if let decided {
                if dragNeighbor != decided {
                    if let dragNeighbor { deactivate(dragNeighbor) }
                    dragNeighbor = decided
                    activate(decided)
                    let side: CGFloat = decided > current ? 1 : -1
                    controller?.updateInteractive(base: page(current), neighbor: page(decided), fraction: side > 0 ? -0.001 : 0.001, side: side)
                }
                parent.selection = parent.values[decided]
                parent.onSelect(parent.selection)
            }
            tracking = false
            suppressTracking = false
            let settled = decided
            guard let controller else {
                dragNeighbor = nil
                transitioning = false
                return
            }
            // A picker change during the drag wins. Snap the finger slide closed
            // and let the pending selection animate on its own.
            controller.endInteractive(commit: settled != nil, animated: settled != nil || !externalChange) { [weak self] _ in
                guard let self else { return }
                self.dragNeighbor = nil
                self.transitioning = false
                guard self.controller != nil, !self.removing else { return }
                if let settled { self.current = settled }
                self.trim()
                let selectionMoved = self.parent.values.indices.contains(self.current) && self.parent.values[self.current] != self.parent.selection
                self.scheduleUpdate(animated: selectionMoved)
            }
        }

        func scheduleUpdate(animated: Bool) {
            animateScheduledUpdate = animateScheduledUpdate || animated
            guard !updateScheduled, !removing else { return }
            updateScheduled = true
            // UIKit removes the old first responder while changing pages.
            // Doing this inside SwiftUI's updateUIViewController transaction
            // re-enters its focus graph when the terminal keyboard is open.
            DispatchQueue.main.async { [weak self] in
                guard let self, !self.removing, let controller = self.controller else { return }
                self.updateScheduled = false
                let animated = self.animateScheduledUpdate
                self.animateScheduledUpdate = false
                if self.parent.values.firstIndex(of: self.parent.selection) != self.current {
                    if self.keyboardVisible {
                        // Finish the keyboard's viewport/focus transition
                        // before sliding the old and new page contents.
                        controller.view.window?.endEditing(true)
                        return
                    }
                    controller.view.endEditing(true)
                }
                self.show(self.parent.selection, animated: animated)
                self.refreshVisibleContent()
            }
        }

        func detach() {
            // Cached hosting roots and the parent content closure can retain
            // the repository's terminal model after navigation is removed.
            // Drop both immediately, including during an unfinished animation.
            let selection = parent.selection
            parent = StableSectionPager(selection: selection, onSelect: { _ in }, values: [], content: { _ in AnyView(Color.clear) })
            tracking = false
            transitioning = false
            waitingForKeyboard = false
            pendingPan = nil
            pendingSelection = nil
            dragNeighbor = nil
            controller?.cancelInteractiveImmediately()
            for page in pages.values { page.rootView = AnyView(Color.clear) }
            pages.removeAll(); active.removeAll()
            controller = nil
        }

        private func page(_ index: Int) -> UIHostingController<AnyView> {
            if let page = pages[index] { return page }
            let page = UIHostingController(rootView: AnyView(Color.clear))
            page.view.backgroundColor = .clear
            pages[index] = page
            return page
        }
        private func hosted(_ index: Int) -> AnyView {
            AnyView(parent.content(parent.values[index])
                .environment(\.dynamicTypeSize, parent.textSize)
                .environment(\.locale, parent.locale)
                .environment(\.colorScheme, parent.colorScheme))
        }
        private func activate(_ index: Int) {
            guard parent.values.indices.contains(index), active.insert(index).inserted else { return }
            page(index).rootView = hosted(index)
        }
        private func deactivate(_ index: Int) {
            guard index != current else { return }
            pages[index]?.rootView = AnyView(Color.clear)
            active.remove(index)
        }
        private func trim() {
            for index in active where index != current { pages[index]?.rootView = AnyView(Color.clear) }
            active = [current]
        }
        func refreshVisibleContent() {
            guard !transitioning else { return }
            for index in active where parent.values.indices.contains(index) {
                pages[index]?.rootView = hosted(index)
            }
        }
        func show(_ value: Value, animated: Bool) {
            guard let target = parent.values.firstIndex(of: value), let controller else { return }
            guard !transitioning else { return }
            if let shown = controller.viewControllers?.first, shown === pages[target], current == target { return }
            let direction: UIPageViewController.NavigationDirection = target > current ? .forward : .reverse
            activate(target)
            transitioning = true
            controller.setViewControllers([page(target)], direction: direction, animated: animated) { [weak self] _ in
                guard let self else { return }
                guard self.controller != nil, !self.removing else { return }
                self.current = self.controller?.viewControllers?.first.flatMap { self.index(of: $0) } ?? target
                self.transitioning = false
                self.trim()
                // Apply the latest selection/content after UIKit's completion
                // callback returns, including a status load finishing mid-slide.
                self.scheduleUpdate(animated: self.parent.values[self.current] != self.parent.selection)
            }
        }
        private func index(of viewController: UIViewController) -> Int? {
            pages.first { $0.value === viewController }?.key
        }

    }
}

/// A small container gives every page the same physical animation direction.
/// It also avoids UIPageViewController restoring a canceled nested-scroll page
/// or losing its completion while the terminal keyboard changes the viewport.
final class SectionPagerController: UIViewController {
    private(set) var lastDirection: UIPageViewController.NavigationDirection?
    private(set) var viewControllers: [UIViewController]?
    var onHorizontalPan: ((CGPoint, CGPoint, UIGestureRecognizer.State) -> Void)?
    private struct InteractiveSession {
        weak var base: UIViewController?
        weak var neighbor: UIViewController?
        var fraction: CGFloat
        var side: CGFloat
    }
    private var interactive: InteractiveSession?

    static func containing(_ view: UIView) -> SectionPagerController? {
        var responder: UIResponder? = view
        while let current = responder {
            if let pager = current as? SectionPagerController { return pager }
            responder = current.next
        }
        return nil
    }

    func receiveHorizontalPan(translation: CGPoint, velocity: CGPoint, state: UIGestureRecognizer.State) {
        onHorizontalPan?(translation, velocity, state)
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.clipsToBounds = true
        view.backgroundColor = .clear
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        for child in children { child.view.bounds.size = view.bounds.size; child.view.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY) }
        applyInteractive()
    }

    func updateInteractive(base: UIViewController, neighbor: UIViewController?, fraction: CGFloat, side: CGFloat) {
        loadViewIfNeeded()
        if let previous = interactive?.neighbor, previous !== neighbor, previous !== base { detach(previous) }
        interactive = InteractiveSession(base: base, neighbor: neighbor, fraction: fraction, side: side)
        attach(base)
        if viewControllers?.first !== base { viewControllers = [base] }
        if let neighbor, neighbor !== base { attach(neighbor) }
        applyInteractive()
    }

    func endInteractive(commit: Bool, animated: Bool, completion: @escaping (Bool) -> Void) {
        guard let session = interactive, let base = session.base else { completion(false); return }
        let neighbor = session.neighbor
        let side = session.side
        let width = view.bounds.width
        let committing = commit && neighbor != nil && side != 0 && width > 0
        interactive = nil
        let endBase: CGFloat = committing ? -side * width : 0
        let endNeighbor: CGFloat = committing ? 0 : side * width
        let finish: (Bool) -> Void = { [weak self] finished in
            guard let self else { return }
            if committing, let neighbor {
                self.detach(base)
                neighbor.view.transform = .identity
                self.viewControllers = [neighbor]
                self.lastDirection = side > 0 ? .forward : .reverse
            } else {
                if let neighbor, neighbor !== base { self.detach(neighbor) }
                base.view.transform = .identity
                self.viewControllers = [base]
            }
            completion(finished)
        }
        let distance = abs((committing ? -side * width : 0) - base.view.transform.tx)
        let duration = animated && width > 0 ? min(0.25, max(0.01, Double(distance / width) * 0.25)) : 0
        guard duration > 0 else { finish(true); return }
        UIView.animate(withDuration: duration, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
            base.view.transform = CGAffineTransform(translationX: endBase, y: 0)
            neighbor?.view.transform = CGAffineTransform(translationX: endNeighbor, y: 0)
        } completion: { finish($0) }
    }

    func cancelInteractiveImmediately() {
        guard let session = interactive else { return }
        interactive = nil
        session.base?.view.transform = .identity
        if let neighbor = session.neighbor, neighbor !== session.base { detach(neighbor) }
        if let base = session.base { viewControllers = [base] }
    }

    private func applyInteractive() {
        guard let session = interactive, let base = session.base else { return }
        let width = view.bounds.width
        base.view.transform = CGAffineTransform(translationX: session.fraction * width, y: 0)
        if let neighbor = session.neighbor, session.side != 0 {
            neighbor.view.transform = CGAffineTransform(translationX: (session.fraction + session.side) * width, y: 0)
        }
    }

    private func attach(_ controller: UIViewController) {
        guard controller.parent !== self else { return }
        addChild(controller)
        controller.view.transform = .identity
        controller.view.frame = view.bounds
        view.addSubview(controller.view)
        controller.didMove(toParent: self)
    }

    private func detach(_ controller: UIViewController) {
        guard controller.parent === self else { return }
        controller.willMove(toParent: nil)
        controller.view.removeFromSuperview()
        controller.removeFromParent()
        controller.view.transform = .identity
    }

    func setViewControllers(_ controllers: [UIViewController]?, direction: UIPageViewController.NavigationDirection, animated: Bool, completion: ((Bool) -> Void)? = nil) {
        if interactive != nil { cancelInteractiveImmediately() }
        lastDirection = direction
        guard let next = controllers?.first else { completion?(false); return }
        let previous = viewControllers?.first
        guard previous !== next else { completion?(true); return }
        loadViewIfNeeded()
        addChild(next)
        next.view.frame = view.bounds
        view.addSubview(next.view)
        next.didMove(toParent: self)
        let sign: CGFloat = direction == .forward ? 1 : -1
        let width = view.bounds.width
        let slide = animated && previous != nil && width > 0
        next.view.transform = slide ? CGAffineTransform(translationX: sign * width, y: 0) : .identity
        let finish: (Bool) -> Void = { [weak self] finished in
            guard let self else { return }
            previous?.willMove(toParent: nil)
            previous?.view.removeFromSuperview()
            previous?.removeFromParent()
            previous?.view.transform = .identity
            self.viewControllers = [next]
            completion?(finished)
        }
        if slide {
            UIView.animate(withDuration: 0.25, delay: 0, options: [.curveEaseInOut, .beginFromCurrentState]) {
                previous?.view.transform = CGAffineTransform(translationX: -sign * width, y: 0)
                next.view.transform = .identity
            } completion: { finish($0) }
        } else { finish(true) }
    }
}
