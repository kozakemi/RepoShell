import SwiftUI

/// Jumps back to the first level of the repository, where the tab bar is visible. Nil outside a
/// repository stack, so pages can hide their button there.
struct PopToTopLevel {
    let action: () -> Void
    func callAsFunction() { action() }
}

private struct PopToTopLevelKey: EnvironmentKey {
    static let defaultValue: PopToTopLevel? = nil
}

extension EnvironmentValues {
    var popToTopLevel: PopToTopLevel? {
        get { self[PopToTopLevelKey.self] }
        set { self[PopToTopLevelKey.self] = newValue }
    }
}

/// Pushes a file or folder page onto the repository stack, for links that leave the page they are on.
/// Nil outside a repository stack, where such links simply do nothing.
struct OpenFileRoute {
    let action: (FileRoute) -> Void
    func callAsFunction(_ route: FileRoute) { action(route) }
}

private struct OpenFileRouteKey: EnvironmentKey {
    static let defaultValue: OpenFileRoute? = nil
}

extension EnvironmentValues {
    var openFileRoute: OpenFileRoute? {
        get { self[OpenFileRouteKey.self] }
        set { self[OpenFileRouteKey.self] = newValue }
    }
}

struct RepositoryDetailNavigation<Content: View>: View {
    let selection: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        RepositoryNavigationHost(content: content)
            // Fold/resize preserves state; choosing another repository resets it, including the path.
            .id(selection)
    }
}

/// Owns the stack's path. It lives inside the `.id` above, so a new repository starts with an empty one.
private struct RepositoryNavigationHost<Content: View>: View {
    @ViewBuilder var content: () -> Content
    @State private var path = NavigationPath()

    var body: some View {
        NavigationStack(path: $path, root: content)
            .environment(\.popToTopLevel, PopToTopLevel { path = NavigationPath() })
            .environment(\.openFileRoute, OpenFileRoute { path.append($0) })
    }
}

/// Keep action titles readable when a folded screen, split column or larger text
/// leaves too little room for a single row. This does not depend on device models.
struct AdaptiveActionGroup<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8, content: content)
                .fixedSize(horizontal: true, vertical: false)
            VStack(alignment: .leading, spacing: 8, content: content)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Tab changes on the selector work even when the content owns horizontal
/// scrolling (source, diff, Markdown tables, images). Vertical drags do nothing.
enum SectionSwipe {
    struct DragPlacement {
        var fraction: CGFloat
        var side: CGFloat
        var neighborOffset: Int?
    }

    static func destination<Value: Equatable>(from value: Value, values: [Value], translation: CGSize) -> Value? {
        guard abs(translation.width) >= 60, abs(translation.width) > abs(translation.height) * 1.5,
              let current = values.firstIndex(of: value) else { return nil }
        let next = current + (translation.width < 0 ? 1 : -1)
        return values.indices.contains(next) ? values[next] : nil
    }

    /// Finger offset while a page is under the finger. `fraction` is in pages
    /// (-1...1). `side` is +1 when the neighbor enters from the right.
    static func dragPlacement(translationX: CGFloat, width: CGFloat, canRetreat: Bool, canAdvance: Bool) -> DragPlacement {
        guard width > 1 else { return DragPlacement(fraction: 0, side: 0, neighborOffset: nil) }
        let advancing = translationX < 0
        let retreating = translationX > 0
        let allowed = (advancing && canAdvance) || (retreating && canRetreat)
        guard allowed else {
            let limit: CGFloat = 0.18
            let fraction = min(max((translationX / width) * 0.22, -limit), limit)
            return DragPlacement(fraction: fraction, side: 0, neighborOffset: nil)
        }
        let fraction = min(max(translationX / width, -1), 1)
        return DragPlacement(fraction: fraction, side: advancing ? 1 : -1, neighborOffset: advancing ? 1 : -1)
    }

    /// Commit only after release. A fast flick can finish a short drag; a fast
    /// reversal returns to the page the drag started on.
    static func interactiveDestination<Value: Equatable>(from value: Value, values: [Value], translation: CGSize, velocity: CGPoint) -> Value? {
        guard let current = values.firstIndex(of: value) else { return nil }
        let horizontal = abs(translation.width) > abs(translation.height) * 1.5 || abs(velocity.x) > abs(velocity.y) * 1.5
        guard horizontal else { return nil }
        if translation.width * velocity.x < 0, abs(velocity.x) > 600 { return nil }
        let distanceCommits = abs(translation.width) >= 60 && abs(translation.width) > abs(translation.height) * 1.5
        let flickCommits = abs(velocity.x) >= 900 && abs(velocity.x) > abs(velocity.y) * 1.5
        let direction: CGFloat
        if distanceCommits { direction = translation.width }
        else if flickCommits { direction = velocity.x }
        else { return nil }
        guard direction != 0 else { return nil }
        let next = current + (direction < 0 ? 1 : -1)
        return values.indices.contains(next) ? values[next] : nil
    }
}
extension View {
    @ViewBuilder
    func withoutBottomScrollEdgeEffect() -> some View {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            scrollEdgeEffectHidden(true, for: .bottom)
        } else {
            self
        }
#else
        self
#endif
    }

    func swipeSelection<Value: Hashable>(_ selection: Binding<Value>, values: [Value]) -> some View {
        highPriorityGesture(DragGesture(minimumDistance: 30).onEnded { gesture in
            if let next = SectionSwipe.destination(from: selection.wrappedValue, values: values, translation: gesture.translation) {
                selection.wrappedValue = next
            }
        })
    }
}

/// Keep heavy Git/preview work lazy. A page starts its readers when it is
/// selected or when a horizontal drag reveals it. Resting on one tab does not
/// preload history, blame, or media.
struct LazySectionPages<Value: Hashable, Content: View>: View {
    @Environment(\.layoutDirection) private var readingDirection
    @Binding var selection: Value
    let values: [Value]
    @ViewBuilder var content: (Value) -> Content
    var body: some View {
        StableSectionPager(selection: selection, onSelect: { selection = $0 }, values: values) { value in
            AnyView(content(value).environment(\.layoutDirection, readingDirection))
        }
    }
}
