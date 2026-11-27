import SwiftUI

struct RepositoryDetailNavigation<Content: View>: View {
    let selection: String?
    @ViewBuilder var content: () -> Content

    var body: some View {
        NavigationStack(root: content)
            // Fold/resize preserves state; choosing another repository resets it.
            .id(selection)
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

struct RepositorySectionPicker: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var selection: Int

    var body: some View {
        if textSize >= .xxxLarge {
            picker.pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            ViewThatFits(in: .horizontal) {
                picker.pickerStyle(.segmented)
                    .frame(minWidth: 320)
                picker.pickerStyle(.menu)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var picker: some View {
        Picker("Section", selection: $selection) {
            Text("Files").tag(0)
            Text("Commits").tag(1)
            Text("Status").tag(2)
            Text("Console").tag(3)
        }
    }
}

/// The four repository sections, in the same order as the picker. A horizontal
/// swipe in the content area changes the selection; the picker stays in sync.
struct RepositorySectionPages<Files: View, Commits: View, Status: View, Terminal: View>: View {
    @Environment(\.layoutDirection) private var readingDirection
    @Binding var selection: Int
    var pagingEnabled: Bool
    var files: Files
    var commits: Commits
    var status: Status
    var terminal: Terminal

    var body: some View {
        StableSectionPager(selection: selection, onSelect: { selection = $0 }, values: [0, 1, 2, 3], identifier: "repository.sections") { value in
            switch value {
            case 0: return AnyView(files.environment(\.layoutDirection, readingDirection))
            case 1: return AnyView(commits.environment(\.layoutDirection, readingDirection))
            case 2: return AnyView(status.environment(\.layoutDirection, readingDirection))
            default: return AnyView(terminal.environment(\.layoutDirection, readingDirection))
            }
        }
        .background { RepositoryPagingGate(enabled: pagingEnabled) }
    }

}

/// Finds the page scroller created for the section tabs and turns horizontal
/// paging on or off without replacing the pages.
struct RepositoryPagingGate: UIViewRepresentable {
    var enabled: Bool

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        view.accessibilityIdentifier = "repository.sections.gate"
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        DispatchQueue.main.async {
            guard let scroller = Self.pagingScroller(from: view) else { return }
            if scroller.isScrollEnabled != enabled { scroller.isScrollEnabled = enabled }
        }
    }

    static func pagingScroller(from view: UIView) -> UIScrollView? {
        var node: UIView? = view
        for _ in 0..<14 {
            guard let current = node else { return nil }
            if let found = findPager(in: current, depth: 5) { return found }
            node = current.superview
        }
        return nil
    }

    private static func findPager(in view: UIView, depth: Int) -> UIScrollView? {
        if let scroller = view as? UIScrollView, isHorizontalPager(scroller) { return scroller }
        guard depth > 0 else { return nil }
        for child in view.subviews {
            if let found = findPager(in: child, depth: depth - 1) { return found }
        }
        return nil
    }

    private static func isHorizontalPager(_ scroller: UIScrollView) -> Bool {
        scroller.bounds.width > 1 && scroller.contentSize.width > scroller.bounds.width + 1
            && scroller.contentSize.height <= scroller.bounds.height + 1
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
