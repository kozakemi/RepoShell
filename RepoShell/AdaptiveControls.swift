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
        let pathBinding = $path
        // Navigation callbacks need only the path, so they do not keep the repository view alive.
        let openFileRoute = OpenFileRoute { pathBinding.wrappedValue.append($0) }
        NavigationStack(path: pathBinding) {
            content()
                .environment(\.openFileRoute, openFileRoute)
        }
        .environment(\.popToTopLevel, PopToTopLevel { pathBinding.wrappedValue = NavigationPath() })
        .environment(\.openFileRoute, openFileRoute)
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

/// A horizontal swipe on a two-way picker moves to the neighbouring value. Vertical drags do nothing.
enum SectionSwipe {
    static func destination<Value: Equatable>(from value: Value, values: [Value], translation: CGSize) -> Value? {
        guard abs(translation.width) >= 60, abs(translation.width) > abs(translation.height) * 1.5,
              let current = values.firstIndex(of: value) else { return nil }
        let next = current + (translation.width < 0 ? 1 : -1)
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
