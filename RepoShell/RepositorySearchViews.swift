import SwiftUI

struct RepositoryQueryField: View {
    @Binding var query: String
    let prompt: LocalizedStringKey
    @FocusState private var focused: Bool
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
            TextField(prompt, text: $query)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .focused($focused).submitLabel(.search)
                .onSubmit { focused = false }
                .accessibilityIdentifier("repository.search.query")
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(10)
        .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { focused = false }
            }
        }
    }
}

struct RepositorySearchStatus: View {
    let loading: Bool
    let count: Int
    let scanned: Int
    let hasMore: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if loading { Label { Text("Searching…") } icon: { ProgressView() } }
            else {
                Text(String(format: String(localized: "%lld results shown · %lld entries checked"), count, scanned))
                if hasMore { Text("More matches are available. Load the next page to continue.") }
            }
        }
        .font(.footnote).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

struct HistorySearchFilters: View {
    @Binding var field: CommitSearchField
    @Binding var scope: HistorySearchScope
    let selectedReference: String?

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                fieldMenu
                scopeMenu
            }
            VStack(alignment: .leading, spacing: 8) {
                fieldMenu
                scopeMenu
            }
        }
    }

    private var scopeTitle: String {
        switch scope {
        case .current: String(localized: "Current HEAD")
        case .all: String(localized: "All branches and tags")
        case .reference(let reference): reference
        }
    }

    private var fieldMenu: some View {
        Menu {
            Picker("Search field", selection: $field) {
                ForEach(CommitSearchField.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            filterChip(icon: "line.3.horizontal.decrease.circle", title: field.title)
        }
        .accessibilityLabel(Text("Search field"))
        .accessibilityValue(Text(field.title))
    }

    private var scopeMenu: some View {
        Menu {
            Picker("History scope", selection: $scope) {
                Text("Current HEAD").tag(HistorySearchScope.current)
                Text("All branches and tags").tag(HistorySearchScope.all)
                if let selectedReference { Text(selectedReference).tag(HistorySearchScope.reference(selectedReference)) }
            }
        } label: {
            filterChip(icon: "point.3.connected.trianglepath.dotted", title: scopeTitle)
        }
        .accessibilityLabel(Text("History scope"))
        .accessibilityValue(Text(scopeTitle))
    }

    private func filterChip(icon: String, title: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .foregroundStyle(.secondary)
            Text(title)
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color(.tertiarySystemFill), in: Capsule())
    }
}

private struct HistorySearchRequest: Equatable {
    let query: String
    let field: CommitSearchField
    let scope: HistorySearchScope
    let revision: Int
}

struct HistorySearchPage: View {
    @EnvironmentObject private var store: RepoStore
    let repo: URL
    let selectedReference: String?
    @State private var query = ""
    @State private var field = CommitSearchField.all
    @State private var scope: HistorySearchScope
    @StateObject private var model = RepositorySearchModel<CommitInfo>()
    init(repo: URL, scope: HistorySearchScope = .all, selectedReference: String? = nil) {
        self.repo = repo; self.selectedReference = selectedReference
        _scope = State(initialValue: scope)
    }
    var body: some View {
        List {
            Section {
                HistorySearchFilters(field: $field, scope: $scope, selectedReference: selectedReference)
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    .listRowBackground(Color.clear)
            }
            if let error = model.error { Text(error).foregroundStyle(.red) }
            if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { Text("Enter a query to search history.").foregroundStyle(.secondary) }
            else {
                RepositorySearchStatus(loading: model.isLoading, count: model.items.count, scanned: model.scanned, hasMore: model.hasMore)
                if !model.isLoading && model.error == nil && model.items.isEmpty { Text("No matching commits") }
            }
            ForEach(model.items) { commit in
                HStack(spacing: 4) {
                    NavigationLink {
                        CommitDetailView(repo: repo, commit: commit)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(commit.summary)
                            Text(commit.author + " · " + commit.date.formatted()).font(.caption).foregroundStyle(.secondary)
                            Text(String(commit.id.prefix(12))).font(.caption.monospaced()).foregroundStyle(.secondary)
                        }
                    }

                }.commitCopyActions(repo: repo, oid: commit.id)
            }
            if model.hasMore {
                Button("Load More Results") { Task { await model.loadMore() } }.disabled(model.isLoading)
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 4, for: .scrollContent)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: Text("Message, author, or OID prefix"))
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .navigationTitle("Search History")
        .task(id: HistorySearchRequest(query: query, field: field, scope: scope, revision: store.revision)) {
            let query = query, field = field, scope = scope, repo = repo
            await model.search { token in try GitClient.historySearch(at: repo, query: query, field: field, scope: scope, cancellation: token) }
        }
        .onDisappear { model.cancel() }
    }
}

private struct FileSearchRequest: Equatable { let query: String; let revision: Int }

struct FileSearchPage: View {
    @EnvironmentObject private var store: RepoStore
    let repo: URL
    @Environment(\.openFileRoute) private var openFileRoute
    @State private var query = ""
    @State private var searchPresented = false
    @StateObject private var model = RepositorySearchModel<WorkEntry>()
    var body: some View {
        List {
            Section {
                if let error = model.error { Text(error).foregroundStyle(.red) }
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { Text("Enter a query to search files.").foregroundStyle(.secondary) }
                else {
                    RepositorySearchStatus(loading: model.isLoading, count: model.items.count, scanned: model.scanned, hasMore: model.hasMore)
                    if !model.isLoading && model.error == nil && model.items.isEmpty { Text("No matching files") }
                }
            } footer: {
                Text("Searches files throughout the working folder, including hidden and untracked files. Git metadata and symbolic links are excluded.")
            }
            ForEach(model.items) { entry in
                let route = FileRoute.file(path: entry.path, name: entry.name)
                let label = Label { Text(entry.path).font(.body.monospaced()) } icon: { Image(systemName: "doc.text") }
                if let openFileRoute {
                    Button {
                        // Close the search presentation before pushing onto the repository's path.
                        searchPresented = false
                        openFileRoute(route)
                    } label: {
                        HStack {
                            label
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                                .accessibilityHidden(true)
                        }
                        .contentShape(Rectangle())
                    }
                    .foregroundStyle(.primary)
                } else {
                    NavigationLink(value: route) { label }
                }
            }
            if model.hasMore {
                Button("Load More Results") { Task { await model.loadMore() } }.disabled(model.isLoading)
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.top, 4, for: .scrollContent)
        .searchable(text: $query, isPresented: $searchPresented, placement: .navigationBarDrawer(displayMode: .always),
                    prompt: Text("File name or relative path"))
        .autocorrectionDisabled()
        .textInputAutocapitalization(.never)
        .navigationTitle("Search Files")
        .task(id: FileSearchRequest(query: query, revision: store.revision)) {
            let query = query, repo = repo
            await model.search { token in try GitClient.fileSearch(at: repo, query: query, cancellation: token) }
        }
        .onDisappear { model.cancel() }
    }
}
