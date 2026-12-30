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

/// Rebuilds the repository navigation stack so it ends at the given relative folder path
/// (`""` returns to the root folder). Nil outside a repository stack, where breadcrumbs stay static.
struct NavigateToFolder {
    let action: (String) -> Void
    func callAsFunction(_ directory: String) { action(directory) }

    /// Converts a slash-separated relative path (e.g. `"a/b/c"`) into cumulative `FileRoute.folder` entries.
    static func folderRoutes(for directory: String) -> [FileRoute] {
        let parts = directory.split(separator: "/").map(String.init)
        var current = ""
        return parts.map { part in
            current = current.isEmpty ? part : current + "/" + part
            return .folder(path: current, name: part)
        }
    }
}

private struct NavigateToFolderKey: EnvironmentKey {
    static let defaultValue: NavigateToFolder? = nil
}

extension EnvironmentValues {
    var navigateToFolder: NavigateToFolder? {
        get { self[NavigateToFolderKey.self] }
        set { self[NavigateToFolderKey.self] = newValue }
    }
}

/// Computes left-aligned breadcrumb truncation candidates, ordered from fullest to most compact.
enum BreadcrumbLayout {
    struct Candidate: Equatable {
        /// Whether the root segment (index 0) is shown at the leading edge.
        let showsRoot: Bool
        /// Segment indices (0 = root, 1...count-1 = directory parts) hidden behind the ellipsis menu.
        let hiddenIndices: [Int]
        /// Trailing directory segment indices (subset of 1...count-1) shown after the root or ellipsis.
        let trailingIndices: [Int]
    }

    static func candidates(count: Int) -> [Candidate] {
        guard count > 0 else { return [] }
        if count == 1 {
            return [Candidate(showsRoot: true, hiddenIndices: [], trailingIndices: [])]
        }

        var result: [Candidate] = []
        // 1. Full path: A › B › C › ... › Z
        result.append(Candidate(showsRoot: true, hiddenIndices: [], trailingIndices: Array(1..<count)))

        // 2. Keep root A pinned + ellipsis + longest possible trailing suffix (>= 2 segments: ..., Y, Z).
        if count >= 4 {
            for start in 2...(count - 2) {
                result.append(Candidate(
                    showsRoot: true,
                    hiddenIndices: Array(1..<start),
                    trailingIndices: Array(start..<count)
                ))
            }
        }

        // 3. Cannot fit 3+ visible segments with root: follow priority Current > Parent > Root.
        // Parent + Current (with root & earlier ancestors accessible via leading ellipsis menu).
        if count >= 3 {
            let parentStart = count - 2
            result.append(Candidate(
                showsRoot: false,
                hiddenIndices: Array(0..<parentStart),
                trailingIndices: [parentStart, count - 1]
            ))
        }

        // 4. Current only with leading ellipsis menu for ancestors.
        result.append(Candidate(
            showsRoot: false,
            hiddenIndices: Array(0..<(count - 1)),
            trailingIndices: [count - 1]
        ))

        // 5. Extreme fallback: current folder name alone (middle-truncated if needed).
        result.append(Candidate(
            showsRoot: false,
            hiddenIndices: [],
            trailingIndices: [count - 1]
        ))

        return result
    }
}

struct BreadcrumbStripView: View {
    let rootName: String
    let directory: String
    var onSelectRoot: (() -> Void)? = nil
    var onSelectDirectory: ((String) -> Void)? = nil

    var body: some View {
        let parts = directory.split(separator: "/").map(String.init)
        let segments = [rootName] + parts
        let candidates = BreadcrumbLayout.candidates(count: segments.count)
        return fittingView(candidates: candidates[...], segments: segments)
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.bar)
    }

    private func fittingView(candidates: ArraySlice<BreadcrumbLayout.Candidate>, segments: [String]) -> AnyView {
        guard let first = candidates.first else {
            return AnyView(EmptyView())
        }
        let rest = candidates.dropFirst()
        if rest.isEmpty {
            return AnyView(row(for: first, segments: segments, allowsTruncation: true))
        }
        return AnyView(
            ViewThatFits(in: .horizontal) {
                row(for: first, segments: segments, allowsTruncation: false)
                    .fixedSize(horizontal: true, vertical: false)
                fittingView(candidates: rest, segments: segments)
            }
        )
    }

    private func row(for candidate: BreadcrumbLayout.Candidate, segments: [String], allowsTruncation: Bool) -> some View {
        HStack(spacing: 4) {
            if candidate.showsRoot {
                rootButton(name: segments[0])
            }
            if !candidate.hiddenIndices.isEmpty {
                if candidate.showsRoot {
                    chevron
                }
                ellipsisMenu(hiddenIndices: candidate.hiddenIndices, segments: segments)
            }
            ForEach(Array(candidate.trailingIndices.enumerated()), id: \.offset) { offset, segmentIndex in
                if candidate.showsRoot || !candidate.hiddenIndices.isEmpty || offset > 0 {
                    chevron
                }
                let name = segments[segmentIndex]
                let isCurrent = segmentIndex == segments.count - 1
                if isCurrent {
                    Text(name)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(allowsTruncation ? .middle : .tail)
                } else if let onSelectDirectory {
                    let targetPath = segments[1...segmentIndex].joined(separator: "/")
                    Button {
                        onSelectDirectory(targetPath)
                    } label: {
                        Text(name)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(name)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func rootButton(name: String) -> some View {
        let label = HStack(spacing: 4) {
            Image(systemName: "folder")
                .font(.caption2)
            Text(name)
                .lineLimit(1)
        }
        .contentShape(Rectangle())

        if let onSelectRoot {
            Button(action: onSelectRoot) { label }
                .buttonStyle(.plain)
        } else {
            label
        }
    }

    private var chevron: some View {
        Image(systemName: "chevron.right")
            .font(.caption2)
            .foregroundStyle(.tertiary)
    }

    private func ellipsisMenu(hiddenIndices: [Int], segments: [String]) -> some View {
        Menu {
            ForEach(hiddenIndices, id: \.self) { index in
                let label = segments[index]
                let targetPath = index == 0 ? "" : segments[1...index].joined(separator: "/")
                Button {
                    if index == 0, let onSelectRoot {
                        onSelectRoot()
                    } else if let onSelectDirectory {
                        onSelectDirectory(targetPath)
                    }
                } label: {
                    Label(label, systemImage: "folder")
                }
            }
        } label: {
            Text(verbatim: "…")
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
        let navigateToFolder = NavigateToFolder { directory in
            var next = NavigationPath()
            for route in NavigateToFolder.folderRoutes(for: directory) {
                next.append(route)
            }
            pathBinding.wrappedValue = next
        }
        NavigationStack(path: pathBinding) {
            content()
                .environment(\.openFileRoute, openFileRoute)
                .environment(\.navigateToFolder, navigateToFolder)
        }
        .environment(\.popToTopLevel, PopToTopLevel { pathBinding.wrappedValue = NavigationPath() })
        .environment(\.openFileRoute, openFileRoute)
        .environment(\.navigateToFolder, navigateToFolder)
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
