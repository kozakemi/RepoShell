import SwiftUI
import UIKit
import UniformTypeIdentifiers

enum RepositorySortOrder: String, CaseIterable, Identifiable {
    case name
    case dirtyFirst
    var id: String { rawValue }
}

enum RepositoryListPresentation {
    static func filteredAndSorted(
        _ repos: [RepoSummary],
        query: String,
        dirtyOnly: Bool,
        sortOrder: RepositorySortOrder
    ) -> [RepoSummary] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matching = repos.filter { repo in
            if dirtyOnly && (repo.unavailable || !repo.isDirty) {
                return false
            }
            guard !trimmed.isEmpty else { return true }
            return [repo.name, repo.branch ?? "", repo.origin ?? ""].contains {
                $0.localizedStandardContains(trimmed)
            }
        }
        return matching.sorted { lhs, rhs in
            if sortOrder == .dirtyFirst {
                let lhsDirty = !lhs.unavailable && lhs.isDirty
                let rhsDirty = !rhs.unavailable && rhs.isDirty
                if lhsDirty != rhsDirty { return lhsDirty }
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }
    }

    static func dirtyCount(in repos: [RepoSummary]) -> Int {
        repos.count { !$0.unavailable && $0.isDirty }
    }

    static func remoteHost(for repo: RepoSummary) -> String? {
        repo.origin.flatMap { GitClient.host(of: $0) }
    }

    static func initialSelection(stored: String, repos: [RepoSummary], isRegularWidth: Bool) -> String? {
        guard isRegularWidth, !repos.isEmpty else { return nil }
        if !stored.isEmpty, repos.contains(where: { $0.name == stored }) {
            return stored
        }
        return repos.first?.name
    }

    static func filesLocationText(usesProviderLocation: Bool, isPad: Bool, locale: Locale = .current) -> String {
        if usesProviderLocation {
            return String(localized: "Choose a folder in the Files app when cloning, or turn on the RepoShell location.", locale: locale)
        }
        if isPad {
            return String(localized: "Repositories are available in the Files app under On My iPad → RepoShell.", locale: locale)
        }
        return String(localized: "Repositories are available in the Files app under On My iPhone → RepoShell.", locale: locale)
    }
}

struct RepoListView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
#if compiler(>=6.4.1)
    @Environment(\.self) private var environment
#endif
    @EnvironmentObject private var store: RepoStore
    @State private var selection: String?
    @SceneStorage("reposhell.selectedRepository") private var storedSelection = ""
    @AppStorage("reposhell.repoSortOrder") private var sortOrderRaw = RepositorySortOrder.name.rawValue
    @AppStorage("reposhell.repoDirtyOnly") private var showDirtyOnly = false
    @State private var didRestoreInitialSelection = false
    @State private var showAdd = false
    @State private var showSettings = false
    @State private var pendingDelete: String?
    @State private var searchQuery = ""

    private var sortOrder: RepositorySortOrder {
        RepositorySortOrder(rawValue: sortOrderRaw) ?? .name
    }

    private var sortOrderBinding: Binding<RepositorySortOrder> {
        Binding(
            get: { sortOrder },
            set: { sortOrderRaw = $0.rawValue }
        )
    }

    private var usesVerticalEdgeToolbar: Bool {
#if compiler(>=6.4.1)
        if #available(iOS 27.1, *), environment.toolbarVerticalEdge != nil { return true }
#endif
        return false
    }

    private var usesNativeBottomToolbarAdd: Bool {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) { return true }
#endif
        return usesVerticalEdgeToolbar
    }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                Section {
                    ForEach(filteredRepos) { repo in
                        NavigationLink(value: repo.name) {
                            RepoListRow(repo: repo)
                        }
                        .swipeActions {
                            Button("Delete") {
                                pendingDelete = repo.name
                            }
                            .tint(.red)
                            .disabled(store.isBusy)
                        }
                        .contextMenu {
                            if !repo.unavailable, let origin = repo.origin, !origin.isEmpty {
                                Button("Fetch", systemImage: "arrow.triangle.2.circlepath") {
                                    store.fetch(name: repo.name, username: "", secret: "")
                                }
                                .disabled(store.isBusy)
                                Button("Copy Remote URL", systemImage: "link") {
                                    UIPasteboard.general.string = origin
                                }
                            }
                            Button("Refresh Status", systemImage: "arrow.clockwise") {
                                Task { await store.reload(repository: repo.name, waitForStatus: false) }
                            }
                            .disabled(store.isBusy)
                            Divider()
                            Button("Delete", systemImage: "trash", role: .destructive) {
                                pendingDelete = repo.name
                            }
                            .disabled(store.isBusy)
                        }
                    }
                } header: {
                    // Sits between the large title and the first row, so it is seen without scrolling.
                    if !store.repos.isEmpty {
                        let dirtyCount = RepositoryListPresentation.dirtyCount(in: store.repos)
                        HStack {
                            Text(repoCountText)
                            Spacer(minLength: 8)
                            if dirtyCount > 0 || showDirtyOnly {
                                Button {
                                    showDirtyOnly.toggle()
                                } label: {
                                    Text(String(format: String(localized: "%d changed"), dirtyCount))
                                        .font(.caption.weight(.medium))
                                        .textCase(nil)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .foregroundStyle(showDirtyOnly ? Color("AccentForeground") : Color("AccentText"))
                                        .background(
                                            showDirtyOnly ? Color("AccentColor") : Color("AccentColor").opacity(0.14),
                                            in: Capsule()
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .contentMargins(.top, 4, for: .scrollContent)
            .contentMargins(.bottom, (!usesNativeBottomToolbarAdd && !store.repos.isEmpty) ? 88 : 0, for: .scrollContent)
            .modifier(HomeScrollEdgeModifier())
            .overlay {
                if store.repos.isEmpty && !store.hasLoadedInitialRepos {
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Loading repositories…")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                } else if store.repos.isEmpty {
                    ContentUnavailableView {
                        Label("No repositories yet", systemImage: "folder")
                    } description: {
                        Text("Clone or create a repository, then use native Git or open its Shell.")
                    } actions: {
                        Button {
                            showAdd = true
                        } label: {
                            Text("Add repository").foregroundStyle(Color("AccentForeground"))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color("AccentColor"))
                        .disabled(store.isBusy)
                    }
                } else if filteredRepos.isEmpty && showDirtyOnly && searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ContentUnavailableView {
                        Label("No repositories with pending changes", systemImage: "checkmark.circle")
                    } description: {
                        Text("Show all repositories to see clean ones as well.")
                    } actions: {
                        Button("Show All Repositories") {
                            showDirtyOnly = false
                        }
                        .buttonStyle(.bordered)
                    }
                } else if filteredRepos.isEmpty {
                    ContentUnavailableView(
                        "No repositories found",
                        systemImage: "magnifyingglass",
                        description: Text("Try a different name or branch.")
                    )
                }
            }
            .overlay(alignment: .bottomTrailing) {
                FloatingAddRepositoryButton(
                    visible: !usesNativeBottomToolbarAdd && !store.repos.isEmpty,
                    disabled: store.isBusy
                ) {
                    showAdd = true
                }
            }
            .refreshable { await store.reload(waitForStatus: false) }
            .navigationSplitViewColumnWidth(min: 240, ideal: 280, max: 340)
            .background(Color(.systemGroupedBackground))
            .navigationTitle("RepoShell")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchQuery, prompt: Text("Search repositories"))
            .modifier(HomeSearchBehaviorModifier())
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if store.isBusy {
                        ProgressView()
                    }
                    if !store.repos.isEmpty {
                        Menu {
                            Picker("Sort", selection: sortOrderBinding) {
                                Text("Name").tag(RepositorySortOrder.name)
                                Text("Changes First").tag(RepositorySortOrder.dirtyFirst)
                            }
                            Toggle("Changes Only", isOn: $showDirtyOnly)
                            if showDirtyOnly || sortOrder != .name {
                                Divider()
                                Button("Clear Filter") {
                                    showDirtyOnly = false
                                    sortOrderRaw = RepositorySortOrder.name.rawValue
                                }
                            }
                        } label: {
                            Label(
                                "Sort & Filter",
                                systemImage: showDirtyOnly || sortOrder != .name
                                    ? "line.3.horizontal.decrease.circle.fill"
                                    : "line.3.horizontal.decrease.circle"
                            )
                        }
                    }
                    Button("Settings", systemImage: "gearshape") { showSettings = true }
                }
#if compiler(>=6.2)
                if #available(iOS 26.0, *) {
                    if !usesVerticalEdgeToolbar && horizontalSizeClass == .compact {
                        DefaultToolbarItem(kind: .search, placement: .bottomBar)
                    }
                    if !usesVerticalEdgeToolbar {
                        ToolbarSpacer(.flexible, placement: .bottomBar)
                    }
                    if !store.repos.isEmpty {
                        ToolbarItem(placement: .bottomBar) {
                            Button {
                                showAdd = true
                            } label: {
                                Image(systemName: "plus")
                                    .foregroundStyle(Color("AccentForeground"))
                            }
                            .buttonStyle(.glassProminent)
                            .tint(Color("AccentColor"))
                            .disabled(store.isBusy)
                            .accessibilityLabel(Text("Add repository"))
                        }
                    }
                }
#endif
            }
        } detail: {
            let visibleSelection = selection.flatMap { name in
                store.repos.contains(where: { $0.name == name }) ? name : nil
            }
            RepositoryDetailNavigation(selection: visibleSelection) {
                if let visibleSelection {
                    RepoDetailView(name: visibleSelection)
                } else {
                    ContentUnavailableView {
                        Label("Select a repository", systemImage: "folder")
                    } description: {
                        Text(detailDescription)
                    } actions: {
                        Button {
                            showAdd = true
                        } label: {
                            Text("Add repository").foregroundStyle(Color("AccentForeground"))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color("AccentColor"))
                        .disabled(store.isBusy)
                        Button("Settings") {
                            showSettings = true
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
        .onAppear { restoreInitialSelectionIfNeeded() }
        .onChange(of: store.hasLoadedInitialRepos) { _, _ in
            restoreInitialSelectionIfNeeded()
        }
        .onChange(of: selection) { _, newValue in
            if let newValue { storedSelection = newValue }
        }
        .onChange(of: store.focusName) { _, name in
            if let name {
                selection = name
                storedSelection = name
            }
        }
        .onChange(of: store.repos.map(\.name)) { _, names in
            if let selection, !names.contains(selection) { self.selection = nil }
            if !storedSelection.isEmpty && !names.contains(storedSelection) { storedSelection = "" }
            restoreInitialSelectionIfNeeded()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.revision += 1
                Task { await store.reload(waitForStatus: false) }
            }
        }
        .sheet(isPresented: $showAdd) { AddRepoSheet() }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
        .confirmationDialog(
            "Delete Repository?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let pendingDelete {
                    store.delete(name: pendingDelete)
                }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("This removes the local copy from this app.")
        }
        .alert(
            "RepoShell",
            isPresented: Binding(
                get: { store.alert != nil },
                set: { if !$0 { store.alert = nil } }
            )
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(store.alert ?? "")
        }
        .overlay {
            if store.isBusy, let progress = store.operationProgress {
                OperationProgressOverlay(state: progress)
            }
        }
    }

    private func restoreInitialSelectionIfNeeded() {
        guard !didRestoreInitialSelection, store.hasLoadedInitialRepos else { return }
        didRestoreInitialSelection = true
        guard selection == nil else { return }
        selection = RepositoryListPresentation.initialSelection(
            stored: storedSelection,
            repos: store.repos,
            isRegularWidth: horizontalSizeClass == .regular
        )
    }

    private var detailDescription: String {
        RepositoryListPresentation.filesLocationText(
            usesProviderLocation: FileProviderRegistration.usesProviderLocation,
            isPad: UIDevice.current.userInterfaceIdiom == .pad
        )
    }

    private var filteredRepos: [RepoSummary] {
        RepositoryListPresentation.filteredAndSorted(
            store.repos,
            query: searchQuery,
            dirtyOnly: showDirtyOnly,
            sortOrder: sortOrder
        )
    }

    private var repoCountText: String {
        let count = store.repos.count
        if count == 1 {
            return String(localized: "1 repository")
        }
        return String(format: String(localized: "%d repositories"), count)
    }

    private func subtitle(_ repo: RepoSummary) -> String { RepositoryListLabels.subtitle(repo) }
}

private struct RepoListRow: View {
    let repo: RepoSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(repo.name)
                    .font(.headline)
                    .lineLimit(1)
                Spacer(minLength: 4)
                statusIndicator
            }
            HStack(spacing: 4) {
                Image(systemName: repo.unavailable ? "exclamationmark.triangle" : "arrow.triangle.branch")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                Text(RepositoryListLabels.subtitle(repo))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            if let host = RepositoryListPresentation.remoteHost(for: repo) {
                Text(host)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var statusIndicator: some View {
        if repo.unavailable {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.orange)
        } else if repo.statusState == .checking {
            ProgressView()
                .controlSize(.mini)
        } else if repo.statusState == .unavailable {
            Image(systemName: "questionmark.circle")
                .font(.caption)
                .foregroundStyle(.secondary)
        } else if repo.isDirty {
            Circle()
                .fill(Color.orange)
                .frame(width: 8, height: 8)
        }
    }
}

private struct FloatingAddRepositoryButton: View {
    @Environment(\.isSearching) private var isSearching
    let visible: Bool
    let disabled: Bool
    let action: () -> Void

    var body: some View {
        if visible && !isSearching {
            Button(action: action) {
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color("AccentForeground"))
                    .frame(width: 56, height: 56)
                    .background(Circle().fill(Color("AccentColor")))
                    .shadow(color: .black.opacity(0.22), radius: 8, y: 4)
            }
            .buttonStyle(.plain)
            .disabled(disabled)
            .accessibilityLabel(Text("Add repository"))
            .padding(.trailing, 20)
            .padding(.bottom, 20)
            .ignoresSafeArea(.keyboard)
        }
    }
}

private struct HomeSearchBehaviorModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 17.1, *) {
            content.searchPresentationToolbarBehavior(.avoidHidingContent)
        } else {
            content
        }
    }
}

private struct HomeScrollEdgeModifier: ViewModifier {
    func body(content: Content) -> some View {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            content.scrollEdgeEffectStyle(.soft, for: [.top, .bottom])
        } else {
            content
        }
#else
        content
#endif
    }
}

enum RepositoryListLabels {
    static func subtitle(_ repo: RepoSummary, locale: Locale = .current) -> String {
        if repo.unavailable { return String(localized: "Not a Git repository", locale: locale) }
        if repo.branch == nil && repo.statusState == .unavailable {
            return String(localized: "Status unavailable", locale: locale)
        }
        let branch = repo.branch ?? String(localized: repo.statusState == .checking ? "Loading repository…" : "No commits yet", locale: locale)
        let state: String
        switch repo.statusState {
        case .checking: state = String(localized: "Checking status…", locale: locale)
        case .unavailable: state = String(localized: "Status unavailable", locale: locale)
        default: state = repo.isDirty ? String(localized: "Changes pending", locale: locale) : String(localized: "Clean", locale: locale)
        }
        return "\(branch) · \(state)"
    }
}

private struct AddRepoSheet: View {
    @EnvironmentObject private var store: RepoStore
    @Environment(\.dismiss) private var dismiss
    @State private var kind = 1
    @State private var source = "manual"
    @State private var url = ""
    @State private var name = ""
    @State private var username = ""
    @State private var secret = ""
    @State private var folderBookmark: Data?
    @State private var folderLabel: WorktreeLink.FolderLabel?
    @State private var pickFolder = false
    @State private var repoQuery = ""
    @State private var sshKeyID = ""
    @State private var importBookmark: Data?
    @State private var importFolderName: String?
    @State private var initialBranch = GitClient.defaultInitialBranch

    var body: some View {
        NavigationStack {
            Form {
                Picker("Action", selection: $kind) {
                    Text("New Local Repository").tag(1)
                    Text("Clone").tag(0)
                    Text("Copy Import").tag(2)
                }
                if kind == 2 {
                    Section("Import Source") {
                        Button("Choose Repository Folder") { pickFolder = true }
                        if let importFolderName { LabeledContent("Source Folder", value: importFolderName) }
                        TextField("Local Name", text: $name).textInputAutocapitalization(.never).autocorrectionDisabled()
                        Text("Copies the working files and complete Git data into RepoShell. The source folder stays unchanged.")
                            .font(.footnote).foregroundStyle(.secondary)
                        Text("Choose a self-contained repository or a bare repository. External Git directories and shared object stores are not supported.")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else if kind == 0 {
                    Section("Repository Source") {
                        Picker("Account", selection: $source) {
                            Text("Enter URL manually").tag("manual")
                            ForEach(store.accounts) { account in
                                Text(account.accountLabel).tag(account.id.uuidString)
                            }
                        }
                        if let selectedAccount {
                            LabeledContent("Instance", value: selectedAccount.detail)
                        }
                    }
                    if let selectedAccount {
                        Section("Your Repositories") {
                            remoteProjects(for: selectedAccount)
                        }
                        if !url.isEmpty {
                            Section("Selected Repository") {
                                LabeledContent("Remote URL", value: url)
                                TextField("Local Name", text: Binding(
                                    get: { resolvedName },
                                    set: { name = $0 }
                                ))
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            }
                        }
                    } else {
                        Section("Repository") {
                            TextField("Remote URL", text: $url)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .keyboardType(.URL)
                            TextField("Local Name", text: $name)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            TextField("Username", text: $username)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                            SecureField("Password or Token", text: $secret)
                            if secret.isEmpty, let savedAccount {
                                Text(String(format: String(localized: "Saved account %@ is used when these fields are empty."), savedAccount))
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } else {
                    Section("Repository") {
                        TextField("Local Name", text: $name)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        TextField("Initial Branch", text: $initialBranch)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                if kind == 0, selectedAccount == nil, SSHURL.isSSH(url) {
                    Section("SSH") {
                        Picker("SSH Key", selection: $sshKeyID) {
                            Text("Password or none").tag("")
                            ForEach(store.sshKeys) { key in
                                Text(key.name).tag(key.id.uuidString)
                            }
                        }
                        if store.sshKeys.isEmpty {
                            Text("Import an SSH key in Settings.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                if kind != 2 {
                    Section("Working Folder") {
                        if let folderLabel {
                            let repoName = kind == 0 ? resolvedName : name.trimmingCharacters(in: .whitespacesAndNewlines)
                            let location = folderLabel.needsDisplayName
                                ? String(localized: "Folder selected")
                                : folderLabel.workspace(repoName: repoName)
                            LabeledContent("Files Location", value: location)
                            if folderLabel.needsDisplayName {
                                Group {
                                    if repoName.isEmpty {
                                        Text("A subfolder will be created using the repository name.")
                                    } else if let subfolder = folderLabel.subfolderName(repoName: repoName) {
                                        Text("A subfolder named \(subfolder) will be created.")
                                    } else {
                                        Text("The repository will use the selected folder directly.")
                                    }
                                }
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                            }
                            Button("Change Folder") { pickFolder = true }
                            Button("Inside RepoShell") {
                                folderBookmark = nil
                                self.folderLabel = nil
                            }
                        } else {
                            Button("Choose Folder") { pickFolder = true }
                        }
                        Text("Git data for this repository stays in RepoShell.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .listSectionSpacing(18)
            .navigationTitle(kind == 2 ? String(localized: "Copy Import") : (kind == 0 ? String(localized: "Clone") : String(localized: "New Local Repository")))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(kind == 2 ? String(localized: "Import") : String(localized: "Create")) { submit() }
                        .disabled(!canSubmit)
                }
            }
            .onChange(of: source) { _, newValue in
                url = ""
                name = ""
                repoQuery = ""
                guard newValue != "manual", let account = selectedAccount else {
                    store.clearRemoteProjects()
                    return
                }
                store.loadRemoteProjects(for: account)
            }
            .fileImporter(isPresented: $pickFolder, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let bookmark = try WorktreeLink.bookmark(for: url)
                        if kind == 2 {
                            importBookmark = bookmark
                            importFolderName = url.lastPathComponent
                            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                name = url.lastPathComponent.hasSuffix(".git") ? String(url.lastPathComponent.dropLast(4)) : url.lastPathComponent
                            }
                        } else {
                            folderBookmark = bookmark
                            folderLabel = WorktreeLink.FolderLabel(folder: url)
                        }
                    } catch {
                        store.alert = String(localized: "Could not use that folder.")
                    }
                case .failure(let error):
                    let cocoa = error as NSError
                    if cocoa.domain == NSCocoaErrorDomain && cocoa.code == CocoaError.userCancelled.rawValue { return }
                    store.alert = String(localized: "Could not use that folder.")
                }
            }
        }
    }

    private var selectedAccount: RemoteAccount? {
        guard source != "manual", let id = UUID(uuidString: source) else { return nil }
        return store.account(id: id)
    }

    @ViewBuilder
    private func remoteProjects(for account: RemoteAccount) -> some View {
        if store.isLoadingRemoteProjects && store.remoteProjectsAccountID == account.id {
            ProgressView()
        } else if store.remoteProjectsAccountID == account.id {
            TextField("Search repositories", text: $repoQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            ForEach(filteredRemoteProjects) { project in
                Button {
                    if url != project.cloneURL { name = "" }
                    url = project.cloneURL
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(project.fullName)
                            if !project.description.isEmpty {
                                Text(project.description)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Text(projectDetail(project))
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer(minLength: 4)
                        if url == project.cloneURL {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.tint)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            if let message = store.remoteProjectsMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var filteredRemoteProjects: [RemoteProject] {
        let query = repoQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return store.remoteProjects }
        return store.remoteProjects.filter {
            $0.fullName.localizedStandardContains(query)
                || $0.description.localizedStandardContains(query)
        }
    }

    private func projectDetail(_ project: RemoteProject) -> String {
        var parts: [String] = []
        if project.stars > 0 { parts.append("★ \(project.stars)") }
        if !project.language.isEmpty { parts.append(project.language) }
        if parts.isEmpty { parts.append(project.provider.title) }
        return parts.joined(separator: " · ")
    }

    private var savedAccount: String? {
        guard secret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let account = store.account(for: url) else { return nil }
        return account.username
    }

    private var canSubmit: Bool {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if kind == 2 { return importBookmark != nil && !trimmedName.isEmpty }
        if kind == 1 {
            return !trimmedName.isEmpty && GitClient.isValidBranchName(initialBranch.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !resolvedName.isEmpty
    }

    private var resolvedName: String {
        let project = selectedAccount == nil ? nil : store.remoteProjects.first { $0.cloneURL == url }
        return GitRemoteURL.localName(name, remoteURL: url, projectName: project?.name)
    }

    private func submit() {
        if kind == 2 {
            guard let importBookmark else { return }
            store.importRepository(name: name, sourceBookmark: importBookmark)
        } else if kind == 0 {
            store.clone(
                url: url,
                name: resolvedName,
                username: username.trimmingCharacters(in: .whitespacesAndNewlines),
                secret: secret,
                accountID: selectedAccount?.id,
                sshKeyID: selectedAccount == nil ? UUID(uuidString: sshKeyID) : nil,
                worktreeBookmark: folderBookmark
            )
        } else {
            store.create(name: name, initialBranch: initialBranch, worktreeBookmark: folderBookmark)
        }
        dismiss()
    }
}

private struct SettingsSheet: View {
    @EnvironmentObject private var store: RepoStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var filesInfo: String?
    @State private var showGitLabAccount = false
    @State private var showSSHImport = false
    @State private var pendingDeleteSSHKey: SSHKey?
    @State private var pendingDeleteAccount: RemoteAccount?

    var body: some View {
        NavigationStack {
            Form {
                Section("Git user name") {
                    TextField("Name", text: $store.userName)
                        .textInputAutocapitalization(.words)
                    TextField("Email", text: $store.userEmail)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.emailAddress)
                }
                sshKeysSection
                accountsSection
                TerminalResetSection()
                Section("Files") {
                    Button("Show in Files") {
                        Task {
                            filesInfo = await store.filesLocationExplanation()
                        }
                    }
                    Group {
                        if !FileProviderRegistration.usesProviderLocation {
                            Text(RepositoryListPresentation.filesLocationText(
                                usesProviderLocation: false,
                                isPad: UIDevice.current.userInterfaceIdiom == .pad
                            ))
                        } else {
                            Text("In the Files app, open Browse, tap the More button, tap Edit, and turn on RepoShell.")
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
                Section("About") {
                    Text("One Repo, Two Modes")
                        .font(.headline)
                    Text("Native Git and a persistent Linux shell, sharing one repository workspace.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    LabeledContent("RepoShell") {
                        Text(version)
                    }
                    NavigationLink("Open Source Licenses") {
                        OpenSourceLicensesView()
                    }
                    Text("GPLv3. Git operations use libgit2 (GPL-2.0 with Linking Exception).")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .listSectionSpacing(18)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .alert(
                "RepoShell",
                isPresented: Binding(
                    get: { filesInfo != nil },
                    set: { if !$0 { filesInfo = nil } }
                )
            ) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(filesInfo ?? "")
            }
            .sheet(isPresented: $showGitLabAccount) {
                GitLabAccountSheet()
            }
            .sheet(isPresented: $showSSHImport) {
                SSHKeyImportSheet()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") {
                        store.saveIdentity()
                        dismiss()
                    }
                }
            }
            .confirmationDialog(
                "Remove SSH Key?",
                isPresented: Binding(
                    get: { pendingDeleteSSHKey != nil },
                    set: { if !$0 { pendingDeleteSSHKey = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    if let key = pendingDeleteSSHKey {
                        store.removeSSHKey(key)
                    }
                    pendingDeleteSSHKey = nil
                }
                Button("Cancel", role: .cancel) { pendingDeleteSSHKey = nil }
            } message: {
                Text("This deletes the key from the Keychain.")
            }
            .confirmationDialog(
                "Remove Account?",
                isPresented: Binding(
                    get: { pendingDeleteAccount != nil },
                    set: { if !$0 { pendingDeleteAccount = nil } }
                ),
                titleVisibility: .visible
            ) {
                Button("Remove", role: .destructive) {
                    if let account = pendingDeleteAccount {
                        store.removeAccount(account)
                    }
                    pendingDeleteAccount = nil
                }
                Button("Cancel", role: .cancel) { pendingDeleteAccount = nil }
            } message: {
                Text("Saved credentials for this account will be removed from the Keychain.")
            }
        }
    }

    @ViewBuilder
    private var sshKeysSection: some View {
        Section("SSH Keys") {
            if store.sshKeys.isEmpty {
                Text("No SSH keys yet. Import a private key to clone over SSH.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.sshKeys) { key in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(key.name)
                            Text("Stored in Keychain")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(role: .destructive) {
                            pendingDeleteSSHKey = key
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("Remove SSH Key"))
                    }
                }
            }
            Button("Import SSH Key") {
                showSSHImport = true
            }
        }
    }

    @ViewBuilder
    private var accountsSection: some View {
        Section("Accounts") {
            if store.accounts.isEmpty {
                Text("No accounts yet. Add GitHub or GitLab to clone remote repositories.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(store.accounts) { account in
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(account.displayName)
                            Text(account.accountLabel)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(account.detail)
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        Spacer(minLength: 4)
                        Button(role: .destructive) {
                            pendingDeleteAccount = account
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(Text("Remove Account"))
                    }
                }
            }

            if let prompt = store.githubPrompt {
                Text(prompt.userCode)
                    .font(.title.monospaced())
                    .textSelection(.enabled)
                Text(String(format: String(localized: "Approve the sign-in in your browser. Your code is %@."), prompt.userCode))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("Open Verification Page") { openURL(prompt.url) }
                Button("Cancel") { store.cancelGitHub() }
            } else {
                Button("Add GitHub Account") {
                    store.connectGitHub { openURL($0) }
                }
                .disabled(store.githubBusy)
            }
            Button("Add GitLab Account") {
                showGitLabAccount = true
            }
            if store.githubBusy {
                ProgressView()
            }
            if let message = store.githubMessage {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0"
    }
}
private struct GitLabAccountSheet: View {
    @EnvironmentObject private var store: RepoStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var baseURL = "https://gitlab.com"
    @State private var token = ""
    @State private var displayName = ""
    @State private var isConnecting = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("GitLab Instance") {
                    TextField("GitLab instance URL", text: $baseURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    Text("Use the instance root, for example https://gitlab.example.com or https://gitlab.com.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text("HTTP sends tokens in clear text. Use it only on a trusted network.")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                    TextField("Display Name (optional)", text: $displayName)
                        .textInputAutocapitalization(.words)
                }
                Section("Personal Access Token") {
                    SecureField("Personal Access Token", text: $token)
                    Text("Create a token with read_api, read_user, read_repository, and write_repository.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    if let tokenSettingsURL {
                        Button("Open GitLab Token Settings") {
                            openURL(tokenSettingsURL)
                        }
                    }
                }
                if let error {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Add GitLab Account")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isConnecting)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isConnecting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isConnecting {
                        ProgressView()
                    } else {
                        Button("Connect") { connect() }
                            .disabled(baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                || token.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }
        }
    }

    private var tokenSettingsURL: URL? {
        guard let base = InstanceURL.canonical(baseURL) else { return nil }
        var components = URLComponents(
            url: base.appendingPathComponent("-/user_settings/personal_access_tokens"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            URLQueryItem(
                name: "scopes",
                value: "read_api,read_user,read_repository,write_repository"
            ),
        ]
        return components?.url
    }

    private func connect() {
        isConnecting = true
        error = nil
        Task {
            do {
                _ = try await store.connectGitLab(
                    baseURL: baseURL,
                    token: token,
                    displayName: displayName
                )
                dismiss()
            } catch {
                self.error = error.localizedDescription
                isConnecting = false
            }
        }
    }
}


private struct SSHKeyImportSheet: View {
    @EnvironmentObject private var store: RepoStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var passphrase = ""
    @State private var privateKey = ""
    @State private var fileName = ""
    @State private var error: String?
    @State private var isImporting = false
    @State private var pickFile = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Private Key") {
                    Button("Choose Private Key File") { pickFile = true }
                    if !fileName.isEmpty {
                        Text(fileName)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    Text("Import an existing private key. Generated keys and key export are not available yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Section("Name") {
                    TextField("Key Name", text: $name)
                        .textInputAutocapitalization(.words)
                }
                Section("Passphrase") {
                    SecureField("Passphrase (optional)", text: $passphrase)
                    Text("The passphrase is stored in the Keychain and used when the key is unlocked.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if let error {
                    Section {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Import SSH Key")
            .navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(isImporting)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isImporting)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") { importKey() }
                        .disabled(privateKey.isEmpty || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .fileImporter(isPresented: $pickFile, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first else { return }
                    let accessing = url.startAccessingSecurityScopedResource()
                    defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                    do {
                        let data = try Data(contentsOf: url)
                        guard data.count <= 128 * 1024,
                              let text = String(data: data, encoding: .utf8),
                              text.contains("PRIVATE KEY-----") else {
                            error = String(localized: "Could not read that private key.")
                            return
                        }
                        privateKey = text
                        fileName = url.lastPathComponent
                        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            name = url.deletingPathExtension().lastPathComponent
                        }
                        error = nil
                    } catch {
                        self.error = String(localized: "Could not read that private key.")
                    }
                case .failure:
                    error = String(localized: "Could not read that private key.")
                }
            }
        }
    }

    private func importKey() {
        isImporting = true
        guard store.addSSHKey(name: name, privateKey: privateKey, passphrase: passphrase) != nil else {
            error = String(localized: "Could not read that private key.")
            isImporting = false
            return
        }
        dismiss()
    }
}
