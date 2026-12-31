import SwiftUI

/// Pure helpers for summarizing and filtering a commit's changed files.
enum CommitDetailSummary {
    /// Sums insertions and deletions across non-binary file stats.
    static func totals(from stats: [String: CommitFileStat]) -> (insertions: Int, deletions: Int) {
        var insertions = 0
        var deletions = 0
        for stat in stats.values where !stat.binary {
            insertions += stat.insertions
            deletions += stat.deletions
        }
        return (insertions, deletions)
    }

    /// Filters changed files by case-insensitive substring match against `path` (or `oldPath` for renames).
    static func filteredFiles(_ files: [ComparisonFile], query: String) -> [ComparisonFile] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return files }
        return files.filter { file in
            file.path.localizedStandardContains(trimmed)
                || (file.oldPath?.localizedStandardContains(trimmed) ?? false)
        }
    }
}

/// One commit: message, author and parents, then the changed files with their line
/// counts. A file opens its own diff, so a large commit never renders as one long text.
struct CommitDetailView: View {
    let repo: URL
    let commit: CommitInfo

    private struct Loaded: Sendable {
        var overview: CommitOverview
        var comparison: CommitComparison?
        var files: ComparisonListResult?
    }

    @State private var loaded: Loaded?
    @State private var stats: [String: CommitFileStat] = [:]
    @State private var error: String?
    @State private var isLoading = true
    @State private var isLoadingFiles = false
    @State private var selectedParentIndex = 0
    @State private var fileSearchQuery = ""

    var body: some View {
        Group {
            if let error, loaded == nil {
                ContentUnavailableView("Could not load commit", systemImage: "exclamationmark.triangle", description: Text(error))
            } else {
                list
            }
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(String(commit.id.prefix(7)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { CommitReferenceLabel(repo: repo, oid: commit.id).font(.subheadline) }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Copy Commit Message", systemImage: "text.alignleft") {
                        CommitClipboard.copyMessage(fullMessage)
                    }
                    Button("Copy Subject", systemImage: "text.quote") {
                        CommitClipboard.copyMessage(shown.summary)
                    }
                    Button("Copy Short Hash", systemImage: "number") {
                        CommitClipboard.copyMessage(String(shown.id.prefix(7)))
                    }
                    Button("Copy Full Hash", systemImage: "number.square") {
                        CommitClipboard.copy(shown.id)
                    }
                    .disabled(!CommitClipboard.isFullOID(shown.id))
                } label: {
                    Label("Commit Actions", systemImage: "ellipsis.circle")
                }
                .accessibilityIdentifier("commit.detail.actions")
            }
        }
        .task(id: commit.id) { await load() }
        .task(id: selectedParentIndex) { await loadSelectedParentIfNeeded() }
    }

    private var overview: CommitOverview? { loaded?.overview }
    private var shown: CommitInfo { overview?.commit ?? commit }

    private var fullMessage: String {
        guard let message = overview?.message, !message.isEmpty else { return shown.summary }
        return message
    }

    /// The subject is already in `commit`; only the text after the first blank line is new.
    private var messageBody: String {
        guard let message = overview?.message else { return "" }
        let parts = message.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        return parts.count > 1 ? parts[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
    }

    private var list: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text(shown.summary)
                        .font(.title3.weight(.semibold))
                        .textSelection(.enabled)
                    if !messageBody.isEmpty {
                        Text(messageBody)
                            .font(.body)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                    Text("\(shown.author) · \(shown.date.formatted(date: .long, time: .shortened))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
            if let parents = overview?.parents, !parents.isEmpty {
                Section(parents.count > 1 ? "Parents" : "Parent") {
                    ForEach(parents) { parent in
                        NavigationLink {
                            CommitDetailView(repo: repo, commit: parent)
                        } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(String(parent.id.prefix(7)))
                                    .font(.callout.monospaced())
                                    .foregroundStyle(.secondary)
                                    .fixedSize()
                                Text(parent.summary).lineLimit(2)
                            }
                        }
                    }
                }
            }
            filesSection
            Section {
                NavigationLink {
                    CommitPatchPage(repo: repo, commit: shown)
                } label: {
                    Label("View Full Patch", systemImage: "doc.plaintext")
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
    }

    @ViewBuilder
    private var filesSection: some View {
        Section {
            if let parents = overview?.parents, parents.count > 1 {
                Picker("Compare Against", selection: $selectedParentIndex) {
                    ForEach(parents.indices, id: \.self) { index in
                        let parent = parents[index]
                        Text(String(format: String(localized: "Parent %lld (%@)"), index + 1, String(parent.id.prefix(7))))
                            .tag(index)
                    }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("commit.detail.parentPicker")
            }
            if isLoadingFiles {
                HStack { Spacer(); ProgressView(); Spacer() }
            } else if let files = loaded?.files, let comparison = loaded?.comparison {
                if files.files.count >= 8 {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(.secondary)
                            .accessibilityHidden(true)
                        TextField("Filter changed files", text: $fileSearchQuery)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .accessibilityIdentifier("commit.detail.fileFilter")
                        if !fileSearchQuery.isEmpty {
                            Button {
                                fileSearchQuery = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Clear filter")
                        }
                    }
                }
                let displayedFiles = CommitDetailSummary.filteredFiles(files.files, query: fileSearchQuery)
                if files.files.isEmpty {
                    Text("No file changes").foregroundStyle(.secondary)
                } else if displayedFiles.isEmpty {
                    Text("No matching files").foregroundStyle(.secondary)
                } else {
                    ForEach(displayedFiles) { file in
                        NavigationLink {
                            ComparisonFileDetailPage(repo: repo, comparison: comparison, file: file)
                        } label: {
                            CommitFileRow(file: file, stat: stats[file.path])
                        }
                    }
                }
            } else if loaded != nil {
                Text("This is the first commit. Open the full patch to see its contents.")
                    .foregroundStyle(.secondary)
            } else if isLoading {
                HStack { Spacer(); ProgressView(); Spacer() }
            }
        } header: {
            HStack(spacing: 8) {
                Text("Changed Files").accessibilityIdentifier("commit.detail.files")
                Spacer()
                if !stats.isEmpty {
                    let totals = CommitDetailSummary.totals(from: stats)
                    if totals.insertions > 0 || totals.deletions > 0 {
                        HStack(spacing: 4) {
                            if totals.insertions > 0 {
                                Text("+\(totals.insertions)").foregroundStyle(.green)
                            }
                            if totals.deletions > 0 {
                                Text("\u{2212}\(totals.deletions)").foregroundStyle(.red)
                            }
                        }
                        .font(.caption.monospacedDigit())
                        .accessibilityLabel(String(format: String(localized: "%lld additions · %lld deletions"), totals.insertions, totals.deletions))
                    }
                }
                if let count = loaded?.files?.files.count {
                    Text("\(count)").monospacedDigit()
                }
            }
        } footer: {
            if loaded?.files?.truncated == true {
                Text("Only part of the file list is shown. Open the full patch for everything.")
            } else if (overview?.parents.count ?? 0) > 1 {
                if selectedParentIndex == 0 {
                    Text("This is a merge commit. Changes are shown against its first parent.")
                } else {
                    Text(String(format: String(localized: "This is a merge commit. Changes are shown against parent %lld."), selectedParentIndex + 1))
                }
            }
        }
    }

    private func load() async {
        isLoading = true
        isLoadingFiles = false
        error = nil
        stats = [:]
        selectedParentIndex = 0
        fileSearchQuery = ""
        let repo = repo, id = commit.id
        do {
            let result = try await Task.detached(priority: .userInitiated) { () -> Loaded in
                let overview = try GitClient.commitOverview(at: repo, commit: id)
                guard let first = overview.parents.first else {
                    return Loaded(overview: overview, comparison: nil, files: nil)
                }
                func endpoint(_ info: CommitInfo) -> ComparisonEndpoint {
                    ComparisonEndpoint(oid: info.id, input: info.id, source: .oidPrefix,
                                       summary: info.summary, author: info.author, date: info.date)
                }
                let comparison = CommitComparison(base: endpoint(first), target: endpoint(overview.commit))
                let files = try GitClient.comparisonFiles(at: repo, comparison: comparison)
                return Loaded(overview: overview, comparison: comparison, files: files)
            }.value
            guard !Task.isCancelled else { return }
            loaded = result
            isLoading = false
            // Counts arrive after the list so the page is usable while they are computed.
            if let comparison = result.comparison {
                let counted = try? await Task.detached(priority: .utility) {
                    try GitClient.commitFileStats(at: repo, comparison: comparison)
                }.value
                guard !Task.isCancelled else { return }
                stats = counted ?? [:]
            }
        } catch {
            guard !Task.isCancelled else { return }
            isLoading = false
            self.error = error.localizedDescription
        }
    }

    private func loadSelectedParentIfNeeded() async {
        guard let current = loaded,
              current.overview.parents.indices.contains(selectedParentIndex) else { return }
        let parent = current.overview.parents[selectedParentIndex]
        guard current.comparison?.base.oid != parent.id else { return }
        isLoadingFiles = true
        stats = [:]
        let repo = repo
        let target = current.overview.commit
        do {
            let (comparison, files) = try await Task.detached(priority: .userInitiated) { () -> (CommitComparison, ComparisonListResult) in
                func endpoint(_ info: CommitInfo) -> ComparisonEndpoint {
                    ComparisonEndpoint(oid: info.id, input: info.id, source: .oidPrefix,
                                       summary: info.summary, author: info.author, date: info.date)
                }
                let comparison = CommitComparison(base: endpoint(parent), target: endpoint(target))
                let files = try GitClient.comparisonFiles(at: repo, comparison: comparison)
                return (comparison, files)
            }.value
            guard !Task.isCancelled else { return }
            loaded?.comparison = comparison
            loaded?.files = files
            isLoadingFiles = false
            let counted = try? await Task.detached(priority: .utility) {
                try GitClient.commitFileStats(at: repo, comparison: comparison)
            }.value
            guard !Task.isCancelled else { return }
            stats = counted ?? [:]
        } catch {
            guard !Task.isCancelled else { return }
            isLoadingFiles = false
            self.error = error.localizedDescription
        }
    }
}

private struct CommitFileRow: View {
    let file: ComparisonFile
    let stat: CommitFileStat?

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .imageScale(.large)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text((file.path as NSString).lastPathComponent)
                    .font(.body)
                    .lineLimit(2)
                    .truncationMode(.middle)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }
            Spacer(minLength: 8)
            counts
        }
        .accessibilityElement(children: .combine)
    }

    /// Folder, or for a rename the previous path.
    private var detail: String? {
        if file.change == .renamed, let old = file.oldPath { return old }
        let folder = (file.path as NSString).deletingLastPathComponent
        return folder.isEmpty ? nil : folder
    }

    @ViewBuilder
    private var counts: some View {
        // Rename detection is not run for the counts, so a renamed file would read as all-new.
        if file.change != .renamed, let stat {
            if stat.binary {
                Text("Binary or large").font(.caption).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 6) {
                    if stat.insertions > 0 { Text("+\(stat.insertions)").foregroundStyle(.green) }
                    if stat.deletions > 0 { Text("\u{2212}\(stat.deletions)").foregroundStyle(.red) }
                }
                .font(.caption.monospacedDigit())
                .accessibilityLabel(String(format: String(localized: "%lld additions · %lld deletions"), stat.insertions, stat.deletions))
            }
        }
    }

    private var symbol: String {
        switch file.change {
        case .added: return "plus.circle.fill"
        case .deleted: return "minus.circle.fill"
        case .modified: return "pencil.circle.fill"
        case .renamed: return "arrow.right.circle.fill"
        case .typeChanged, .modeChanged, .other: return "circle.dashed"
        }
    }

    private var tint: Color {
        switch file.change {
        case .added: return .green
        case .deleted: return .red
        case .modified: return .orange
        case .renamed: return .blue
        case .typeChanged, .modeChanged, .other: return .secondary
        }
    }
}

/// The whole commit as one patch text, kept for copying or reading it top to bottom.
struct CommitPatchPage: View {
    let repo: URL
    let commit: CommitInfo
    @State private var text: String
    @State private var error: String?

    init(repo: URL, commit: CommitInfo) {
        self.repo = repo
        self.commit = commit
        _text = State(initialValue: RenderedGitCache.commit(repo: repo, oid: commit.id) ?? "")
    }

    var body: some View {
        Group {
            if let error, text.isEmpty {
                ContentUnavailableView("Could not load commit", systemImage: "exclamationmark.triangle", description: Text(error))
            } else if text.isEmpty {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                DiffTextView(text: text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .navigationTitle("Full Patch")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: commit.id) {
            error = nil
            do {
                let repo = repo
                let id = commit.id
                // Diff formatting and libgit2 walking can take seconds on a large commit.
                // Never do that on the main actor, or the navigation push appears frozen.
                let result = try await Task.detached(priority: .userInitiated) {
                    try GitClient.show(at: repo, commit: id)
                }.value
                guard !Task.isCancelled else { return }
                text = result
                RenderedGitCache.storeCommit(result, repo: repo, oid: id)
            } catch {
                guard !Task.isCancelled else { return }
                if text.isEmpty { self.error = error.localizedDescription }
            }
        }
    }
}
