import SwiftUI
import UIKit

/// What the file page's menu can open besides the file itself. Nil where there is no repository
/// stack to push onto, so the menu simply leaves the entries out.
struct FileInspectLinks {
    let history: () -> Void
    let blame: () -> Void
}

/// Adds the shortcut back to the first level of the repository, where the tab bar is.
private struct TopLevelShortcut: ViewModifier {
    let show: Bool
    @Environment(\.popToTopLevel) private var popToTopLevel

    func body(content: Content) -> some View {
        content.toolbar {
            if show, let popToTopLevel {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Back to Top Level", systemImage: "arrow.up.to.line") { popToTopLevel() }
                        .accessibilityIdentifier("files.top-level")
                }
            }
        }
    }
}

/// The page title with the file name under it, for pages that are about one file but not named after it.
private struct FilePageTitle: ToolbarContent {
    let title: LocalizedStringKey
    let name: String

    var body: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            VStack(spacing: 0) {
                Text(title).font(.headline)
                Text(name).font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// One file. History and blame are not tabs here: they open from the More menu as their own pages,
/// so the contents get the whole screen and nothing has to share horizontal swipes with a table.
struct FilePreview: View {
    let repo: URL
    let relative: String
    let name: String
    @Environment(\.openFileRoute) private var openFileRoute

    private var links: FileInspectLinks? {
        guard let openFileRoute else { return nil }
        return FileInspectLinks(
            history: { openFileRoute(.history(path: relative, name: name)) },
            blame: { openFileRoute(.blame(path: relative, name: name)) }
        )
    }

    var body: some View {
        PreviewContentsPage(repo: repo, source: .worktree(relative), inspectLinks: links)
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .background(Color(.systemGroupedBackground))
            // A file directly in the top folder is one back-tap away; deeper ones get the shortcut.
            .modifier(TopLevelShortcut(show: relative.contains("/")))
    }
}

/// A file's history as its own page.
struct FileHistoryPage: View {
    @EnvironmentObject private var store: RepoStore
    let repo: URL
    let path: String
    let name: String

    var body: some View {
        FileHistoryList(repo: repo, path: path, revision: store.revision)
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { FilePageTitle(title: "File History", name: name) }
            .modifier(TopLevelShortcut(show: path.contains("/")))
    }
}

/// A file's blame as its own page.
struct FileBlamePage: View {
    @EnvironmentObject private var store: RepoStore
    let repo: URL
    let path: String
    let name: String

    var body: some View {
        FileBlameList(repo: repo, path: path, revision: store.revision)
            .background(Color(.systemGroupedBackground))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { FilePageTitle(title: "Blame", name: name) }
            .modifier(TopLevelShortcut(show: path.contains("/")))
    }
}

struct PreviewContentsPage: View {
    let repo: URL
    let source: PreviewSource
    /// Set only for the working-tree file, where History and Blame belong in the menu.
    var inspectLinks: FileInspectLinks? = nil
    @StateObject private var model = WorkspacePreviewModel()
    @StateObject private var find = PreviewFindCoordinator()
    @State private var textActions: PreviewTextActions?
    @State private var shareTask: Task<Void, Never>?
    @State private var shareAsset: PreviewAsset?
    @State private var shareError: String?

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .copying(let progress):
                VStack(spacing: 12) {
                    ProgressView(value: Double(progress.copied), total: Double(max(progress.total, 1)))
                    Text("Copying preview…")
                    Text(PreviewLabels.copying(progress))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .accessibilityIdentifier("file.preview.progress")
            case .text(let state):
                PreviewTextPage(state: state, markdownMode: $model.markdownMode, localContext: .init(repo: repo, source: source)) { encoding in
                    model.choose(encoding)
                }
                .id(PreviewRequestKey(repo: repo, source: source))
            case .image(let data, let caption):
                if let image = UIImage(data: data) {
                    VStack(spacing: 0) {
                        WorkspaceImagePreview(image: image)
                        Text(caption)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                            .accessibilityIdentifier("file.preview.caption")
                    }
                } else {
                    ContentUnavailableView("Files", systemImage: "photo", description: Text("This image is damaged and could not be decoded."))
                        .accessibilityIdentifier("file.preview.notice")
                }
            case .pdf(let url, let caption):
                VStack(spacing: 0) {
                    WorkspacePDFPreview(url: url)
                    Text(caption)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .accessibilityIdentifier("file.preview.caption")
                }
            case .quickLook(let url, let caption):
                VStack(spacing: 0) {
                    WorkspaceQuickLookPreview(url: url)
                    Text(caption)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .accessibilityIdentifier("file.preview.caption")
                }
            case .player(let url, let caption):
                VStack(spacing: 0) {
                    WorkspacePlayerPreview(url: url)
                    Text(caption)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                        .accessibilityIdentifier("file.preview.caption")
                }
            case .archive(let index):
                PreviewArchiveList(index: index)
            case .hex(let page, let loading):
                PreviewHexView(page: page, loading: loading) { direction in
                    Task { await model.moveHexPage(direction) }
                }
            case .notice(let message):
                ContentUnavailableView("Files", systemImage: "doc", description: Text(message))
                    .accessibilityIdentifier("file.preview.notice")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environmentObject(find)
        .onPreferenceChange(PreviewTextActionsKey.self) { textActions = $0 }
        .modifier(PreviewContentsToolbar(actions: textActions, markdownMode: $model.markdownMode, path: source.path,
                                         find: find, inspectLinks: inspectLinks, share: prepareShare,
                                         isPreparingShare: shareTask != nil) { model.choose($0) })
        .sheet(item: $shareAsset) { asset in
            RepositoryShareSheet(asset: asset) { shareAsset = nil }
        }
        .alert("Could Not Share File", isPresented: Binding(
            get: { shareError != nil },
            set: { if !$0 { shareError = nil } }
        )) {
            Button("OK", role: .cancel) { shareError = nil }
        } message: {
            Text(shareError ?? "")
        }
        .task(id: PreviewRequestKey(repo: repo, source: source)) {
            cancelSharePreparation()
            await model.load(repo: repo, source: source)
        }
        .onDisappear {
            model.cancel()
            cancelSharePreparation()
        }
    }

    private func prepareShare() {
        guard shareTask == nil else { return }
        let repo = repo, source = source
        let token = PreviewCancellation()
        shareTask = Task {
            do {
                let asset = try await withTaskCancellationHandler {
                    try await Task.detached(priority: .userInitiated) {
                        try GitClient.shareFile(at: repo, source: source, token: token)
                    }.value
                } onCancel: {
                    token.cancel()
                }
                guard !Task.isCancelled else { return }
                shareAsset = asset
            } catch {
                guard !Task.isCancelled else { return }
                shareError = error.localizedDescription
            }
            shareTask = nil
        }
    }

    private func cancelSharePreparation() {
        shareTask?.cancel()
        shareTask = nil
    }
}

private struct PreviewRequestKey: Hashable {
    let repo: URL
    let source: PreviewSource
}

struct FileHistoryList: View {
    let repo: URL
    let path: String
    let revision: Int
    @StateObject private var model = RepositorySearchModel<FileHistoryEntry>()

    var body: some View {
        List {
            if let error = model.error {
                Section { Text(error).foregroundStyle(.red) }
            } else if !model.isLoading && model.items.isEmpty {
                Section { Text("No commits for this file on the current branch.").foregroundStyle(.secondary) }
            } else {
                Section {
                    ForEach(model.items) { entry in
                        NavigationLink(value: FileRoute.revision(entry)) {
                            FileHistoryRow(entry: entry)
                        }
                        .commitCopyActions(repo: repo, oid: entry.commit.id)
                    }
                    if model.hasMore {
                        Button("Load More History") { Task { await model.loadMore() } }
                            .disabled(model.isLoading)
                    }
                } footer: {
                    // The explanation and the counts are reference material, so they sit under the
                    // list in small type instead of pushing the first commit down the screen.
                    VStack(alignment: .leading, spacing: 4) {
                        Text("History follows HEAD through first parents and similar-file renames.")
                        RepositorySearchStatus(loading: model.isLoading, count: model.items.count, scanned: model.scanned, hasMore: model.hasMore)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .withoutBottomScrollEdgeEffect()
        .task(id: revision) {
            let repo = repo
            let path = path
            await model.search(debounce: false) { token in
                try GitClient.fileHistory(at: repo, path: path, cancellation: token)
            }
        }
        .onDisappear { model.cancel() }
    }
}

/// One commit in a file's history, laid out like a row of the Commits tab: the summary first,
/// then who and when, with the short hash trailing. The kind of change is an icon.
private struct FileHistoryRow: View {
    let entry: FileHistoryEntry

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: FileInspectionLabels.symbol(entry.kind))
                .foregroundStyle(FileInspectionLabels.tint(entry.kind))
                .imageScale(.large)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(entry.commit.summary)
                    .lineLimit(2)
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(entry.commit.author) · \(CommitHistoryLabel<EmptyView>.when(entry.commit.date))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(String(entry.commit.id.prefix(7)))
                        .font(.caption2.monospaced())
                        .foregroundStyle(.tertiary)
                        .fixedSize()
                }
                // A rename names the old path; the other kinds are already told by the icon.
                if entry.kind == .renamed {
                    Text(FileInspectionLabels.change(entry))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(FileInspectionLabels.change(entry)), \(entry.commit.summary)"))
    }
}

struct FileRevisionPage: View {
    let repo: URL
    let entry: FileHistoryEntry
    var body: some View {
        GeometryReader { geometry in
            DiffPanelLayout {
                ComparisonHeaderViewport(maximumHeight: max(100, min(240, geometry.size.height * 0.35))) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.commit.summary).font(.headline)
                        Text(FileInspectionLabels.change(entry)).font(.caption)
                        CommitReferenceLabel(repo: repo, oid: entry.commit.id, full: true).font(.caption.monospaced())
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal)
                }
            } content: {
                PreviewContentsPage(repo: repo, source: .blob(oid: entry.commit.id, path: entry.path))
            }
        }
        .navigationTitle((entry.path as NSString).lastPathComponent)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct FileBlameList: View {
    let repo: URL
    let path: String
    let revision: Int
    @AppStorage("file.preview.lineNumbers") private var lineNumbers = true
    @State private var blocks: [BlameBlock]?
    @State private var widest = 1
    @State private var error: String?
    @Environment(\.openFileRoute) private var openFileRoute

    var body: some View {
        Group {
            if let error {
                ContentUnavailableView("Files", systemImage: "doc", description: Text(error))
            } else if let blocks {
                if blocks.isEmpty {
                    Text("Nothing to blame in this file.")
                        .foregroundStyle(.secondary)
                        .padding(.horizontal)
                } else {
                    let dates = blocks.compactMap(\.span.date)
                    List(blocks) { block in
                        let intensity = BlameAgeHeatmap.intensity(for: block.span.date, in: dates)
                        VStack(alignment: .leading, spacing: 6) {
                            header(block.span)
                                .padding(.horizontal, 16)
                            BlameCodeView(block: block, lineNumbers: lineNumbers, widest: widest)
                        }
                        .padding(.top, 10)
                        .overlay(alignment: .leading) {
                            Rectangle()
                                .fill(ageColor(intensity))
                                .frame(width: 3.5)
                                .accessibilityHidden(true)
                        }
                        // The code view brings its own side padding, so the line-number gutter can
                        // reach the edge of the card.
                        .listRowInsets(EdgeInsets())
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .withoutBottomScrollEdgeEffect()
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .task(id: revision) {
            do {
                let repo = repo
                let path = path
                let key = BlameQueue.Key(repo: repo.standardizedFileURL.path, path: path, revision: revision)
                let loaded = try await BlameQueue.shared.run(key) { token in
                    try GitClient.blame(at: repo, path: path, cancellation: token)
                }
                guard !Task.isCancelled else { return }
                // Highlighting a big file takes a moment, so it runs off the main thread.
                let laidOut = await Task.detached(priority: .userInitiated) { BlameLayout.blocks(for: loaded, path: path) }.value
                guard !Task.isCancelled else { return }
                widest = laidOut.widestLineNumber
                blocks = laidOut.blocks
                error = nil
            } catch is CancellationError {
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription
            }
        }
    }

    @ViewBuilder
    private func header(_ span: BlameSpan) -> some View {
        let headerRow = HStack(alignment: .firstTextBaseline, spacing: 6) {
            if let commitID = span.commitID {
                CommitReferenceLabel(repo: repo, oid: commitID)
                    .font(.caption.monospaced())
                Text(span.author)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Text("Not committed")
                    .font(.caption.monospaced())
            }
            Spacer(minLength: 8)
            Text(String(format: String(localized: "Lines %lld–%lld"), span.startLine, span.startLine + max(span.lineCount, 1) - 1))
                .font(.caption)
                .foregroundStyle(.secondary)
            if span.commit != nil, openFileRoute != nil {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
            }
        }

        if let commit = span.commit, let openFileRoute {
            Button { openFileRoute(.commit(commit)) } label: {
                headerRow.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("View commit"))
        } else {
            headerRow
        }
        if span.originPath != path {
            Text(String(format: String(localized: "Renamed from %@"), span.originPath))
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if span.historyLimited {
            Text("History before this commit was not inspected, so these lines may be older.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func ageColor(_ intensity: Double?) -> Color {
        guard let intensity else { return Color.orange.opacity(0.65) }
        return Color.accentColor.opacity(0.18 + 0.67 * intensity)
    }
}

enum BlameAgeHeatmap {
    /// Returns a normalized age intensity in `0.0...1.0` where `1.0` is the newest commit
    /// in `dates` and `0.0` is the oldest. Returns `nil` when `date` is `nil` (uncommitted).
    static func intensity(for date: Date?, in dates: [Date]) -> Double? {
        guard let date else { return nil }
        guard let oldest = dates.min(), let newest = dates.max() else { return 1.0 }
        let span = newest.timeIntervalSince(oldest)
        guard span > 0 else { return 1.0 }
        let raw = date.timeIntervalSince(oldest) / span
        return min(max(raw, 0), 1)
    }
}

/// One blame block: the same coloured, numbered code as the Contents tab, sized to its text so the
/// list scrolls instead of each block.
private struct BlameCodeView: UIViewRepresentable {
    let block: BlameBlock
    let lineNumbers: Bool
    let widest: Int

    func makeUIView(context: Context) -> NumberedSourceTextView {
        let view = NumberedSourceTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.isScrollEnabled = false
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: 4, left: 16, bottom: 10, right: 16)
        view.textContainer.lineFragmentPadding = 0
        apply(to: view)
        return view
    }

    func updateUIView(_ view: NumberedSourceTextView, context: Context) { apply(to: view) }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: NumberedSourceTextView, context: Context) -> CGSize? {
        let width = proposal.width ?? 320
        let fitted = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        return CGSize(width: width, height: ceil(fitted.height))
    }

    private var font: UIFont {
        UIFont.monospacedSystemFont(ofSize: UIFont.preferredFont(forTextStyle: .footnote).pointSize, weight: .regular)
    }

    private func apply(to view: NumberedSourceTextView) {
        let next = SourceTextView.attributed(text: block.text, spans: block.syntax, font: font)
        if view.attributedText != next { view.attributedText = next }
        view.configureLineNumbers(lineNumbers, pointSize: font.pointSize, firstLine: block.firstLine, widest: widest)
    }
}

enum FileInspectionLabels {
    static func symbol(_ kind: FileChangeKind) -> String {
        switch kind {
        case .added: "plus.circle.fill"
        case .modified: "pencil.circle.fill"
        case .deleted: "minus.circle.fill"
        case .renamed: "arrow.right.circle.fill"
        }
    }

    static func tint(_ kind: FileChangeKind) -> Color {
        switch kind {
        case .added: .green
        case .modified: .orange
        case .deleted: .red
        case .renamed: .blue
        }
    }

    static func change(_ entry: FileHistoryEntry) -> String {
        switch entry.kind {
        case .added: String(localized: "Added")
        case .modified: String(localized: "Modified")
        case .deleted: String(localized: "Deleted")
        case .renamed:
            String(format: String(localized: "Renamed from %@"), entry.previousPath ?? "")
        }
    }
}

struct SourceTextView: UIViewRepresentable {
    let text: String
    let spans: [SyntaxSpan]
    var lineNumbers = false
    @AppStorage(PreviewTextZoom.storageKey) private var fontScale = PreviewTextZoom.defaultScale
    @EnvironmentObject private var find: PreviewFindCoordinator

    func makeUIView(context: Context) -> NumberedSourceTextView {
        // Line numbers use NSLayoutManager; start with it to keep UIKit from
        // swapping text layout engines and resetting the scrollable size during drawing.
        let view = NumberedSourceTextView(usingTextLayoutManager: false)
        view.isEditable = false
        view.isSelectable = true
        view.backgroundColor = .clear
        view.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        view.textContainer.lineFragmentPadding = 0
        view.alwaysBounceVertical = true
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            view.bottomEdgeEffect.isHidden = true
        }
#endif
        view.currentZoomScale = fontScale
        view.onPinchScaleChanged = { next in
            UserDefaults.standard.set(next, forKey: PreviewTextZoom.storageKey)
        }
        view.installPinchGestureIfNeeded()
        view.attributedText = attributed(font: font)
        view.configureLineNumbers(lineNumbers, pointSize: font.pointSize)
        // The system find bar, the same one Notes and Safari use.
        view.isFindInteractionEnabled = true
        find.register(textView: view)
        return view
    }

    func updateUIView(_ view: NumberedSourceTextView, context: Context) {
        view.currentZoomScale = fontScale
        let next = attributed(font: font)
        if view.attributedText != next { view.attributedText = next }
        view.configureLineNumbers(lineNumbers, pointSize: font.pointSize)
    }

    private var font: UIFont {
        let base = UIFont.preferredFont(forTextStyle: .body).pointSize
        let size = PreviewTextZoom.scaledPointSize(base: base, scale: fontScale)
        return UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
    }

    private func attributed(font: UIFont) -> NSAttributedString {
        Self.attributed(text: text, spans: spans, font: font)
    }

    static func attributed(text: String, spans: [SyntaxSpan], font: UIFont) -> NSAttributedString {
        let result = NSMutableAttributedString(string: text, attributes: [
            .font: font,
            .foregroundColor: UIColor.label,
        ])
        for span in spans {
            let range = NSRange(location: span.location, length: span.length)
            guard range.location >= 0, NSMaxRange(range) <= result.length else { continue }
            result.addAttribute(.foregroundColor, value: color(span.kind), range: range)
        }
        return result
    }

    private static func color(_ kind: SyntaxSpan.Kind) -> UIColor {
        switch kind {
        case .keyword: .systemPurple
        case .string: .systemRed
        case .comment: .secondaryLabel
        case .number: .systemTeal
        }
    }
}
