import SwiftUI

/// Keep the scope control at the top even when the content is an empty/error
/// label rather than a flexible diff view. This fixes the scope-switch jump.
struct DiffPanelLayout<Header: View, Content: View>: View {
    let spacing: CGFloat
    let header: Header
    let content: Content

    init(spacing: CGFloat = 8, @ViewBuilder header: () -> Header, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.header = header()
        self.content = content()
    }

    var body: some View {
        VStack(spacing: spacing) {
            header
            content.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
}

struct DiffScopePicker: View {
    @Environment(\.dynamicTypeSize) private var textSize
    @Binding var scope: GitClient.DiffScope
    var body: some View {
        Group {
            if textSize >= .xxxLarge { picker.pickerStyle(.menu) }
            else {
                ViewThatFits(in: .horizontal) {
                    picker.pickerStyle(.segmented).frame(minWidth: 300)
                    picker.pickerStyle(.menu)
                }
            }
        }.accessibilityIdentifier("diff.scope")
            .swipeSelection($scope, values: [.worktree, .staged])
    }
    private var picker: some View {
        Picker("Diff", selection: $scope) {
            Text("Unstaged Changes").tag(GitClient.DiffScope.worktree)
            Text("Staged Changes").tag(GitClient.DiffScope.staged)
        }
    }
}

enum DiffFormatting {
    struct Result: Equatable {
        let text: String
        let truncated: Bool
        let hasCollapsibleHeader: Bool
    }

    private static let headerPrefixes = [
        "diff --git ",
        "diff --cc ",
        "diff --combined ",
        "index ",
        "old mode ",
        "new mode ",
        "new file mode ",
        "deleted file mode ",
        "similarity index ",
        "rename from ",
        "rename to ",
        "--- ",
        "+++ "
    ]

    static func process(_ diff: String, hideHeader: Bool, maxLength: Int = 80_000) -> Result {
        let truncated = diff.count > maxLength
        let bounded = truncated ? String(diff.prefix(maxLength)) : diff

        var hasHeader = false
        var stripped = bounded
        if let firstHunkRange = firstHunkStart(in: bounded) {
            let prefix = bounded[..<firstHunkRange]
            let prefixLines = prefix.split(separator: "\n", omittingEmptySubsequences: false)
            let isOnlyHeader = !prefix.isEmpty && prefixLines.allSatisfy { line in
                line.isEmpty || headerPrefixes.contains(where: { line.hasPrefix($0) })
            }
            if isOnlyHeader {
                hasHeader = true
                if hideHeader {
                    stripped = String(bounded[firstHunkRange...])
                }
            }
        }

        return Result(text: stripped, truncated: truncated, hasCollapsibleHeader: hasHeader)
    }

    private static func firstHunkStart(in text: String) -> String.Index? {
        var index = text.startIndex
        while index < text.endIndex {
            let lineEnd = text[index...].firstIndex(of: "\n") ?? text.endIndex
            if text[index..<lineEnd].hasPrefix("@@") {
                return index
            }
            if lineEnd == text.endIndex { break }
            index = text.index(after: lineEnd)
        }
        return nil
    }
}
