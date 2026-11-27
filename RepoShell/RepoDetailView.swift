import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct RepoDetailView: View {
    @EnvironmentObject private var store: RepoStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var textSize
    let name: String

    @State private var restorePlan: FileRestorePlan?
    @State private var preparingRestore = false
    @State private var pendingSubmodules = false
    @State private var detachedOID: String?
    @State private var operation: GitOperationSnapshot?
    @State private var section = 0
    @State private var branch = ""
    @State private var origin = ""
    @State private var upstream: String?
    @State private var files: [WorkEntry] = []
    @State private var history: [CommitInfo] = []
    @State private var historyHasMore = false
    @State private var historyResetNeeded = true
    @State private var cachedHistories: [String: [CommitInfo]] = [:]
    @State private var isLoadingHistory = false
    @State private var isLoadingStatus = false
    @State private var statusLoaded = false
    @State private var isLoadingMoreHistory = false
    private let historyPageSize = 300
    @State private var changes: [StatusEntry] = []
    @State private var username = ""
    @State private var secret = ""
    @State private var savedAccount: String?
    @State private var message = ""
    @State private var loadError: String?
    @State private var linkedFolder: WorktreeLink.Location?
    @State private var pickFolder = false
    @State private var allBranches = true
    @State private var selectedBranch: String?
    @State private var branches: [BranchInfo] = []
    @State private var remotes: [RemoteInfo] = []
    @State private var sync: SyncCounts?
    @State private var statusText = ""
    @State private var showOperations = false
    @State private var selectedRemote = ""
    @State private var spinnerLoads = 0
    @State private var loadGeneration = 0
    @State private var cacheRestored = false
    @StateObject private var terminal: RepositoryTerminalModel
    @State private var refreshTask: Task<Void, Never>?
    @ScaledMetric(relativeTo: .body) private var commitRowHeight: CGFloat = 56

    init(name: String, terminal: RepositoryTerminalModel? = nil) {
        self.name = name
        _terminal = StateObject(wrappedValue: terminal ?? RepositoryTerminalModel())
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                if let detachedOID {
                    DetachedHeadNotice(oid: detachedOID)
                    NavigationLink("Create Branch to Keep Work") { DetachedBranchPage(name: name) }
                        .font(.footnote)
                } else if !branch.isEmpty {
                    Text(branch)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let linkedFolder {
                    VStack(alignment: .leading, spacing: 2) {
                        if let path = linkedFolder.path {
                            Text("Working folder is \(path).")
                        } else {
                            Text("The workspace is linked to an external folder.")
                            if let subfolder = linkedFolder.subfolder {
                                Text("Repository subfolder \(subfolder)")
                            }
                        }
                    }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if let operation, operation.needsAttention {
                    NavigationLink {
                        ConflictResolutionPage(name: name)
                    } label: {
                        Label(operation.kind?.title ?? String(localized: "Resolve conflicts"), systemImage: "exclamationmark.triangle")
                            .font(.subheadline)
                    }
                }
                if pendingSubmodules {
                    NavigationLink("Resume Submodule Update") { SubmodulePage(name: name) }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 4)

            TabView(selection: $section) {
                Tab("Files", systemImage: "folder", value: 0) {
                    FileBrowser(repo: repoURL, directory: "", terminal: terminal).environmentObject(store)
                }
                Tab("Commits", systemImage: "clock.arrow.circlepath", value: 1) {
                    historyList.environmentObject(store)
                }
                Tab("Status", systemImage: "plus.forwardslash.minus", value: 2) {
                    statusView.environmentObject(store)
                }
                .badge(statusLoaded ? changeCount : 0)
                Tab("Console", systemImage: "terminal", value: 3) {
                    consoleView.environmentObject(store)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let loadError {
                Text(loadError)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
        .overlay {
            if !store.isBusy && (spinnerLoads > 0 || preparingRestore) {
                ZStack {
                    Color.black.opacity(0.12)
                        .ignoresSafeArea()
                    ProgressView()
                        .controlSize(.large)
                        .padding(24)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                }
                .transition(.opacity)
                .allowsHitTesting(true)
            }
        }
        .animation(.easeInOut(duration: 0.15), value: spinnerLoads > 0 || store.isBusy)
        .background(Color(.systemGroupedBackground))
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if section == 1 {
                NavigationLink {
                    let ref = selectedBranchInfo.map { ($0.isRemote ? "refs/remotes/" : "refs/heads/") + $0.name }
                    HistorySearchPage(repo: repoURL, scope: allBranches ? ref.map { .reference($0) } ?? .all : .current, selectedReference: ref)
                } label: { Label("Search History", systemImage: "magnifyingglass") }
                NavigationLink { CommitComparisonPage(repo: repoURL) } label: {
                    Label("Compare Commits", systemImage: "arrow.left.arrow.right")
                }.accessibilityIdentifier("comparison.open")
            } else if section == 0 {
                NavigationLink { FileSearchPage(repo: repoURL) } label: { Label("Search Files", systemImage: "magnifyingglass") }
            }
            Menu {
                Section {
                    Button("Fetch", systemImage: "arrow.triangle.2.circlepath") {
                        store.fetch(name: name, username: username, secret: secret, remoteName: remoteChoice)
                    }
                    Button("Pull", systemImage: "arrow.down.circle") {
                        store.pull(name: name, username: username, secret: secret)
                    }
                    Button("Push", systemImage: "arrow.up.circle") {
                        store.push(name: name, username: username, secret: secret, remoteName: remoteChoice)
                    }
                }
                .disabled(!canSync)
                Button("Repository", systemImage: "slider.horizontal.3") {
                    if branches.isEmpty {
                        requestLoad(showSpinner: true)
                    }
                    showOperations = true
                }
            } label: {
                Label("Operations", systemImage: "ellipsis.circle")
            }
            .disabled(store.isBusy || !terminal.nativeAccessReady)
        }
        .sheet(item: $restorePlan) { plan in
            FileRestoreConfirmation(plan: plan, external: linkedFolder != nil, busy: store.isBusy) {
                restorePlan = nil
                store.restoreFile(name: name, plan: plan)
            }
        }
        .sheet(isPresented: $showOperations) {
            RepoOperationsSheet(
                name: name,
                branch: branch,
                origin: origin,
                upstream: upstream,
                branches: branches,
                remotes: remotes,
                username: $username,
                secret: $secret,
                selectedRemote: $selectedRemote,
                savedAccount: savedAccount,
                linked: linkedFolder != nil,
                onLink: {
                    showOperations = false
                    pickFolder = true
                },
                isLoading: spinnerLoads > 0
            )
        }
        .fileImporter(isPresented: $pickFolder, allowedContentTypes: [.folder], allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else {
                if case .failure(let error) = result {
                    let cocoa = error as NSError
                    if cocoa.domain == NSCocoaErrorDomain && cocoa.code == CocoaError.userCancelled.rawValue { return }
                }
                store.alert = String(localized: "Could not use that folder.")
                return
            }
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            do {
                let bookmark = try WorktreeLink.bookmark(for: url)
                store.link(name: name, bookmark: bookmark)
            } catch {
                store.alert = String(localized: "Could not use that folder.")
            }
        }
        .task(id: store.revision) {
            refreshTask?.cancel()
            if !cacheRestored {
                cacheRestored = true
                if let cached = RepoDetailCache.load(name) {
                    applyCache(cached)
                } else {
                    historyResetNeeded = true
                }
            } else {
                historyResetNeeded = true
            }
            await load(showSpinner: false)
        }
        .onDisappear { refreshTask?.cancel(); terminal.setTerminalVisible(false) }
        .onAppear {
            terminal.setTerminalVisible(section == 3)
            terminal.setForeground(scenePhase == .active)
            let repositoryName = name
            terminal.didFinish = { [weak store = store] safe in
                guard safe, let store else { return }
                Task { await store.refreshAfterTerminal(repository: repositoryName) }
            }
            terminal.ensureStarted(repo: repoURL, visible: section == 3)
        }
        .onChange(of: scenePhase) { _, phase in
            terminal.setForeground(phase == .active)
            if phase == .active { terminal.ensureStarted(repo: repoURL, visible: section == 3) }
        }
        .onChange(of: terminal.nativeAccessReady) { _, ready in
            if ready && section != 3 {
                historyResetNeeded = true
                if terminal.phase == .suspended {
                    // Pausing preserves the shell, but its writes have changed
                    // both the file tree and mutable diffs. Revision restarts
                    // readers that were blocked before the tree was parked.
                    store.invalidateTerminalViews(repository: name)
                } else { requestLoad(showSpinner: false) }
            }
        }
        .onChange(of: allBranches) { _, isAll in
            if isAll {
                showCachedHistory()
                requestLoad(showSpinner: false)
            } else {
                let sameAsCurrent = selectedBranch == branch
                if selectedBranch != nil { selectedBranch = nil }
                if !sameAsCurrent {
                    showCachedHistory()
                    requestLoad(showSpinner: false)
                }
            }
        }
        .onChange(of: selectedBranch) { _, _ in
            guard allBranches else { return }
            showCachedHistory()
            requestLoad(showSpinner: false)
        }
        .onChange(of: section) { _, newSection in
            terminal.ensureStarted(repo: repoURL, visible: newSection == 3)
            if newSection == 1 {
                requestLoad(showSpinner: false)
            } else if newSection == 2 {
                requestLoad(showSpinner: false)
            }
        }
    }

    private var repoURL: URL { store.repoURL(name) }
    private var changeCount: Int { changes.count }
    private var canSync: Bool { !store.isBusy && terminal.nativeAccessReady && !remotes.isEmpty }
    private var remoteChoice: String? { selectedRemote.isEmpty ? nil : selectedRemote }

    private var selectedBranchInfo: BranchInfo? {
        guard let selectedBranch else { return nil }
        return branches.first { $0.name == selectedBranch }
    }

    private func checkout(_ branch: BranchInfo) {
        if branch.isRemote {
            let localName = branch.name
                .split(separator: "/", maxSplits: 1)
                .dropFirst()
                .joined(separator: "/")
            store.checkoutRemote(name: name, branch: branch.name)
            if !localName.isEmpty { selectedBranch = localName }
        } else {
            store.checkout(name: name, branch: branch.name)
        }
    }

    private var historyList: some View {
        let rows = CommitGraph.rows(from: history)
        return Group {
            if isLoadingHistory && rows.isEmpty {
                VStack {
                    Spacer()
                    historyLoadingBar
                        .padding(.bottom, 18)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if rows.isEmpty {
                ContentUnavailableView("No commits yet", systemImage: "clock")
            } else {
                List {
                    Section {
                        Picker("Branches", selection: $allBranches) {
                            Text("This branch").tag(false)
                            Text("All branches").tag(true)
                        }
                        .pickerStyle(.segmented)
                        if allBranches {
                            HStack {
                                Text("Branch")
                                Spacer()
                                Menu {
                                    Button {
                                        selectedBranch = nil
                                    } label: {
                                        Label(
                                            "All branches",
                                            systemImage: selectedBranch == nil ? "checkmark" : "rectangle.stack"
                                        )
                                    }
                                    let localBranches = branches.filter { !$0.isRemote }
                                    if !localBranches.isEmpty {
                                        Section("Local branches") {
                                            ForEach(localBranches) { item in
                                                Button {
                                                    selectedBranch = item.name
                                                } label: {
                                                    Label(
                                                        item.name,
                                                        systemImage: selectedBranch == item.name
                                                            ? "checkmark"
                                                            : "arrow.triangle.branch"
                                                    )
                                                }
                                            }
                                        }
                                    }
                                    let remoteBranches = branches.filter {
                                        $0.isRemote && !$0.name.hasSuffix("/HEAD")
                                    }
                                    if !remoteBranches.isEmpty {
                                        Section("Remote branches") {
                                            ForEach(remoteBranches) { item in
                                                Button {
                                                    selectedBranch = item.name
                                                } label: {
                                                    Label(
                                                        item.name,
                                                        systemImage: selectedBranch == item.name
                                                            ? "checkmark"
                                                            : "cloud"
                                                    )
                                                }
                                            }
                                        }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(selectedBranch ?? String(localized: "All branches"))
                                            .lineLimit(1)
                                        Image(systemName: "chevron.up.chevron.down")
                                    }
                                    .foregroundStyle(.tint)
                                }
                            }
                            if let selected = selectedBranchInfo, !selected.isCurrent {
                                Button {
                                    checkout(selected)
                                } label: {
                                    Label("Checkout", systemImage: "arrow.triangle.branch")
                                }
                            }
                        }
                    }
                    Section {
                        ForEach(rows) { row in
                            HStack(spacing: 4) {
                                NavigationLink {
                                    CommitDetailView(repo: repoURL, commit: row.commit)
                                } label: {
                                    CommitHistoryLabel(row: row, minimumHeight: commitRowHeight) {
                                        branchChips(for: row.commit.id)
                                    }
                                }

                            }
                            .commitCopyActions(repo: repoURL, oid: row.commit.id)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 12))
                            .listRowSeparator(.hidden)
                        }
                        if historyHasMore {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("Loading more…")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .listRowSeparator(.hidden)
                            .id(history.count)
                            .onAppear {
                                Task { await loadMoreHistory() }
                            }
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 4, for: .scrollContent)
            }
        }
    }

    private var historyLoadingBar: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Loading history…")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(.regularMaterial, in: Capsule())
    }

    private func branchRefs(for commitID: String) -> [BranchInfo] {
        branches
            .filter { $0.target == commitID }
            .sorted { lhs, rhs in
                if lhs.isCurrent != rhs.isCurrent { return lhs.isCurrent }
                if lhs.isRemote != rhs.isRemote { return !lhs.isRemote }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
    }

    @ViewBuilder
    private func branchChips(for commitID: String) -> some View {
        let refs = branchRefs(for: commitID)
        if !refs.isEmpty {
            HStack(spacing: 3) {
                ForEach(refs.prefix(2)) { ref in
                    if ref.isCurrent {
                        CommitRefChip(text: "HEAD", kind: .head)
                    }
                    CommitRefChip(text: ref.name, kind: ref.isRemote ? .remote : .local)
                }
                if refs.count > 2 {
                    CommitRefChip(text: "+\(refs.count - 2)", kind: .more)
                }
            }
            .layoutPriority(1)
        }
    }

    private var statusView: some View {
        List {
            Section("Status") {
                NavigationLink("Resolve conflicts") { ConflictResolutionPage(name: name) }
                if isLoadingStatus && !statusLoaded { ProgressView() }
                Text(statusLoaded ? (statusText.isEmpty ? String(localized: "No changes") : statusText) : "")
                    .accessibilityIdentifier("repository.status.summary")
                    .font(.body.monospaced())
                    .textSelection(.enabled)
                if let sync, statusLoaded, sync.ahead > 0 || sync.behind > 0 {
                    Text(String(format: String(localized: "Your branch is %@ ahead and %@ behind."), "\(sync.ahead)", "\(sync.behind)"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            Section {
                if statusLoaded && changes.filter(\.staged).isEmpty {
                    Text("No changes").foregroundStyle(.secondary)
                }
                ForEach(changes.filter(\.staged)) { entry in
                    statusRow(entry, staged: true)
                }
            } header: {
                bulkHeader("Staged Changes", action: "Unstage All", enabled: changes.contains(where: \.staged)) {
                    store.unstageAll(name: name)
                }
            }
            Section {
                if statusLoaded && !changes.contains(where: { $0.unstaged || $0.untracked }) {
                    Text("No changes").foregroundStyle(.secondary)
                }
                ForEach(changes.filter { $0.unstaged || $0.untracked }) { entry in
                    statusRow(entry, staged: false)
                }
            } header: {
                bulkHeader("Unstaged Changes", action: "Stage All", enabled: changes.contains(where: { $0.unstaged || $0.untracked })) {
                    store.stageAll(name: name)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 4, for: .scrollContent)
        .safeAreaInset(edge: .bottom, spacing: 0) { commitComposer }
    }

    /// Section title with a trailing bulk action, the way Settings and Mail pair a header with a button.
    private func bulkHeader(_ title: LocalizedStringKey, action: LocalizedStringKey, enabled: Bool, perform: @escaping () -> Void) -> some View {
        HStack {
            Text(title)
            Spacer()
            Button(action, action: perform)
                .textCase(nil)
                .font(.footnote)
                .disabled(!enabled || store.isBusy || !terminal.nativeAccessReady)
        }
    }

    /// The commit field stays above the tab bar so committing never needs a trip through a menu.
    private var commitComposer: some View {
        VStack(spacing: 8) {
            TextField("Commit message", text: $message, axis: .vertical)
                .lineLimit(1...4)
                .padding(10)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
            Button {
                store.commit(name: name, message: message)
                message = ""
            } label: {
                Text("Commit").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || store.isBusy || !terminal.nativeAccessReady)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    @ViewBuilder
    private func statusRow(_ entry: StatusEntry, staged: Bool) -> some View {
        if entry.conflicted == true {
            NavigationLink {
                ConflictResolutionPage(name: name)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.path).font(.body.monospaced())
                    Label("Resolve conflicts", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
        } else {
            ordinaryStatusRow(entry, staged: staged)
        }
    }

    private func ordinaryStatusRow(_ entry: StatusEntry, staged: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            NavigationLink {
                DiffPage(repo: repoURL, path: entry.path, scope: staged ? .staged : .worktree)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.path).font(.body.monospaced())
                    Text(label(entry)).font(.caption).foregroundStyle(.secondary)
                }
            }
            FileStatusActions(staged: staged,
                              canRestore: !staged && !entry.untracked && operation?.needsAttention != true,
                              busy: store.isBusy || preparingRestore,
                              onStage: {
                if staged { store.unstage(name: name, entry: entry) }
                else { store.stage(name: name, entry: entry) }
            }, onRestore: { prepareRestore(entry.path) })
        }
    }

    private func prepareRestore(_ path: String) {
        guard !store.isBusy, !preparingRestore else { return }
        preparingRestore = true
        let url = repoURL
        Task {
            defer { preparingRestore = false }
            do {
                restorePlan = try await Task.detached(priority: .userInitiated) {
                    try GitClient.prepareFileRestore(at: url, path: path)
                }.value
            } catch { store.alert = error.localizedDescription }
        }
    }

    private var consoleView: some View {
        RepositoryTerminalView(repo: repoURL, model: terminal)
    }

    private func label(_ entry: StatusEntry) -> String {
        if entry.conflicted == true { return String(localized: "Conflicted") }
        if entry.untracked { return String(localized: "Untracked") }
        if entry.staged && entry.unstaged { return String(localized: "Staged and unstaged") }
        if entry.staged { return String(localized: "Staged") }
        return String(localized: "Unstaged")
    }

    private func applyCache(_ cached: RepoDetailSnapshot) {
        detachedOID = cached.detachedOID
        branch = cached.branch
        origin = cached.origin
        branches = cached.branches
        remotes = cached.remotes
        cachedHistories = cached.histories
        if cachedHistories[RepoDetailCache.allHistoryKey] == nil, !cached.history.isEmpty {
            cachedHistories[RepoDetailCache.allHistoryKey] = cached.history
        }
        showCachedHistory()
        statusLoaded = cached.statusLoaded
        if statusLoaded {
            changes = cached.changes
            statusText = cached.statusText
            sync = cached.sync
        }
        savedAccount = store.accountUsername(for: cached.origin, repoName: name)
            ?? GitClient.host(of: cached.origin).flatMap { KeychainStore.load(host: $0)?.username }
        linkedFolder = cached.linkedFolder
        upstream = cached.upstream
    }

    /// Show the saved page for the current filter. A missing page stays empty
    /// until its own read finishes; the previously visible filter stays cached.
    private func showCachedHistory() {
        let key = RepoDetailCache.historyKey(allBranches: allBranches, selectedBranch: selectedBranch)
        if let rows = cachedHistories[key] {
            history = rows
            historyHasMore = rows.count >= historyPageSize
        } else {
            history = []
            historyHasMore = false
        }
        historyResetNeeded = true
        isLoadingMoreHistory = false
    }

    private func requestLoad(showSpinner: Bool) {
        refreshTask?.cancel()
        refreshTask = Task { await load(showSpinner: showSpinner) }
    }

    private func load(showSpinner: Bool) async {
        guard terminal.nativeAccessReady else { return }
        loadGeneration += 1
        let generation = loadGeneration
        let url = repoURL
        let sectionAtStart = section
        isLoadingStatus = sectionAtStart == 2
        let everyBranch = allBranches
        let branchFilter = selectedBranch
        let historyKey = RepoDetailCache.historyKey(allBranches: everyBranch, selectedBranch: branchFilter)
        loadError = nil
        if showSpinner { spinnerLoads += 1 }
        defer {
            if showSpinner { spinnerLoads = max(0, spinnerLoads - 1) }
            if generation == loadGeneration { isLoadingStatus = false }
        }

        let header: RepositoryHeader
        do {
            let loaded = try await Task.detached(priority: .userInitiated) {
                (try GitClient.header(at: url), try GitClient.operation(at: url))
            }.value
            header = loaded.0
            guard generation == loadGeneration, !Task.isCancelled else { return }
            operation = loaded.1
        } catch {
            guard generation == loadGeneration, !Task.isCancelled else { return }
            loadError = error.localizedDescription
            return
        }
        guard generation == loadGeneration, !Task.isCancelled else { return }
        detachedOID = header.detachedOID
        pendingSubmodules = header.pendingSubmodules
        branch = header.branch
        origin = header.origin
        branches = header.branches
        remotes = header.remotes
        savedAccount = store.accountUsername(for: header.origin, repoName: name)
            ?? GitClient.host(of: header.origin).flatMap { KeychainStore.load(host: $0)?.username }
        linkedFolder = header.linkedFolder
        upstream = header.upstream

        var snapshot = RepoDetailCache.load(name) ?? RepoDetailSnapshot()
        snapshot.detachedOID = detachedOID
        snapshot.branch = branch
        snapshot.origin = origin
        snapshot.branches = branches
        snapshot.remotes = remotes
        snapshot.linkedFolder = linkedFolder
        snapshot.upstream = upstream
        snapshot.allBranches = everyBranch
        snapshot.selectedBranch = branchFilter

        if sectionAtStart == 1, history.isEmpty || historyResetNeeded {
            let showHistorySpinner = history.isEmpty
            if showHistorySpinner { isLoadingHistory = true }
            let historyData = await Task.detached { () -> HistoryData in
                do {
                    let commits = try GitClient.history(
                        at: url,
                        limit: historyPageSize,
                        allBranches: everyBranch,
                        ref: everyBranch ? branchFilter : nil
                    )
                    return HistoryData(commits: commits, error: nil)
                } catch {
                    return HistoryData(commits: [], error: error.localizedDescription)
                }
            }.value
            if showHistorySpinner { isLoadingHistory = false }
            guard generation == loadGeneration, !Task.isCancelled else { return }
            loadError = historyData.error
            if historyData.error == nil {
                history = historyData.commits
                historyHasMore = historyData.commits.count >= historyPageSize
                historyResetNeeded = false
                cachedHistories[historyKey] = historyData.commits
                snapshot.histories = cachedHistories
                if historyKey == RepoDetailCache.allHistoryKey { snapshot.history = historyData.commits }
            }
        }

        if sectionAtStart == 2 {
            let branchName = branch
            let detached = detachedOID
            let statusData = await Task.detached(priority: .userInitiated) { () -> StatusData in
                do {
                    let changes = try GitClient.status(at: url)
                    let sync = GitClient.syncCounts(at: url)
                    let text = GitClient.statusText(entries: changes, branch: branchName, sync: sync, detachedOID: detached)
                    return StatusData(changes: changes, sync: sync, text: text, error: nil)
                } catch {
                    return StatusData(changes: [], sync: nil, text: "", error: error.localizedDescription)
                }
            }.value
            guard generation == loadGeneration, !Task.isCancelled else { return }
            if let error = statusData.error {
                loadError = error
                return
            }
            changes = statusData.changes
            sync = statusData.sync
            statusText = statusData.text
            statusLoaded = true
            snapshot.changes = statusData.changes
            snapshot.sync = statusData.sync
            snapshot.statusText = statusData.text
            snapshot.statusLoaded = true
        }

        snapshot.savedAt = Date()
        RepoDetailCache.save(snapshot, for: name)
    }

    private func loadMoreHistory() async {
        guard !isLoadingMoreHistory, historyHasMore else { return }
        isLoadingMoreHistory = true
        let offset = history.count
        let url = repoURL
        let everyBranch = allBranches
        let branchFilter = selectedBranch
        let page = await Task.detached { () -> HistoryData in
            do {
                let commits = try GitClient.history(
                    at: url,
                    limit: historyPageSize,
                    allBranches: everyBranch,
                    ref: everyBranch ? branchFilter : nil,
                    offset: offset
                )
                return HistoryData(commits: commits, error: nil)
            } catch {
                return HistoryData(commits: [], error: error.localizedDescription)
            }
        }.value
        isLoadingMoreHistory = false
        guard offset == history.count,
              everyBranch == allBranches,
              branchFilter == selectedBranch else { return }
        loadError = page.error
        if page.error == nil {
            if page.commits.isEmpty {
                historyHasMore = false
            } else {
                history.append(contentsOf: page.commits)
                historyHasMore = page.commits.count >= historyPageSize
                let key = RepoDetailCache.historyKey(allBranches: everyBranch, selectedBranch: branchFilter)
                cachedHistories[key] = history
                if var snapshot = RepoDetailCache.load(name) {
                    snapshot.histories = cachedHistories
                    if key == RepoDetailCache.allHistoryKey { snapshot.history = history }
                    snapshot.savedAt = Date()
                    RepoDetailCache.save(snapshot, for: name)
                }
            }
        }
    }

    private struct HistoryData {
        var commits: [CommitInfo]
        var error: String?
    }

    private struct StatusData {
        var changes: [StatusEntry]
        var sync: SyncCounts?
        var text: String
        var error: String?
    }
}

private struct FileBrowser: View {
    @EnvironmentObject private var store: RepoStore
    let repo: URL
    let directory: String
    @ObservedObject var terminal: RepositoryTerminalModel
    @State private var entries: [WorkEntry] = []
    @State private var error: String?
    @State private var loaded = false

    var body: some View {
        Group {
            if let error {
                ContentUnavailableView("Files", systemImage: "doc", description: Text(error))
            } else if entries.isEmpty && !loaded {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if entries.isEmpty {
                ContentUnavailableView("Empty folder", systemImage: "doc")
            } else {
                List(entries) { entry in
                    if entry.isDirectory {
                        NavigationLink {
                            FileBrowser(repo: repo, directory: entry.path, terminal: terminal)
                                .navigationTitle(entry.name)
                        } label: {
                            Label(entry.name, systemImage: "folder")
                        }
                    } else {
                        NavigationLink {
                            FilePreview(repo: repo, relative: entry.path, name: entry.name)
                        } label: {
                            Label(entry.name, systemImage: "doc.text")
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 4, for: .scrollContent)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .task(id: "\(repo.path):\(directory):\(store.revision):\(terminal.nativeAccessReady)") {
            guard terminal.nativeAccessReady else { return }
            if directory.isEmpty, !loaded, let cached = RepoDetailCache.load(repo.lastPathComponent)?.rootEntries {
                entries = cached
                loaded = true
            }
            await load()
        }
    }

    private func load() async {
        let repo = repo
        let directory = directory
        do {
            let loadedEntries = try await Task.detached(priority: .userInitiated) {
                try GitClient.entries(at: repo, directory: directory)
            }.value
            guard !Task.isCancelled else { return }
            entries = loadedEntries
            loaded = true
            error = nil
            if directory.isEmpty {
                var snapshot = RepoDetailCache.load(repo.lastPathComponent) ?? RepoDetailSnapshot()
                snapshot.rootEntries = loadedEntries
                snapshot.savedAt = Date()
                RepoDetailCache.save(snapshot, for: repo.lastPathComponent)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if entries.isEmpty { self.error = error.localizedDescription }
            loaded = true
        }
    }
}

private struct CommitRefChip: View {
    enum Kind {
        case head
        case local
        case remote
        case more
    }

    let text: String
    let kind: Kind

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .foregroundStyle(foreground)
            .background(background, in: Capsule())
    }

    private var foreground: Color {
        switch kind {
        case .head: return Color("AccentForeground")
        case .local: return Color("AccentText")
        case .remote, .more: return .secondary
        }
    }

    private var background: Color {
        switch kind {
        case .head: return Color("AccentColor")
        case .local: return Color("AccentColor").opacity(0.14)
        case .remote, .more: return Color(.secondarySystemFill)
        }
    }
}

struct DiffTextView: UIViewRepresentable {
    let text: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func makeUIView(context: Context) -> UITextView {
        let view = UITextView()
        view.isEditable = false
        view.isSelectable = true
        view.adjustsFontForContentSizeCategory = false
        view.backgroundColor = .clear
        view.textAlignment = .left
        view.textContainerInset = UIEdgeInsets(top: 16, left: 16, bottom: 16, right: 16)
        view.textContainer.lineFragmentPadding = 0
        view.alwaysBounceVertical = true
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            view.bottomEdgeEffect.isHidden = true
        }
#endif
        let font = Self.font(for: dynamicTypeSize)
        view.font = font
        view.attributedText = DiffStyler.attributed(text, font: font)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        let font = Self.font(for: dynamicTypeSize)
        if view.attributedText.string != text || view.font?.pointSize != font.pointSize {
            view.font = font
            view.attributedText = DiffStyler.attributed(text, font: font)
        }
    }

    private static func font(for size: DynamicTypeSize) -> UIFont {
        let category: UIContentSizeCategory
        switch size {
        case .xSmall: category = .extraSmall
        case .small: category = .small
        case .medium: category = .medium
        case .large: category = .large
        case .xLarge: category = .extraLarge
        case .xxLarge: category = .extraExtraLarge
        case .xxxLarge: category = .extraExtraExtraLarge
        case .accessibility1: category = .accessibilityMedium
        case .accessibility2: category = .accessibilityLarge
        case .accessibility3: category = .accessibilityExtraLarge
        case .accessibility4: category = .accessibilityExtraExtraLarge
        case .accessibility5: category = .accessibilityExtraExtraExtraLarge
        @unknown default: category = size.isAccessibilitySize ? .accessibilityExtraExtraExtraLarge : .large
        }
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        let pointSize = UIFont.preferredFont(forTextStyle: .caption1, compatibleWith: traits).pointSize
        return UIFont.monospacedSystemFont(ofSize: pointSize, weight: .regular)
    }
}

private enum DiffStyler {
    static func attributed(_ text: String, font: UIFont) -> NSAttributedString {
        let result = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: UIColor.label,
            ]
        )
        let ns = text as NSString
        var location = 0
        var inPatch = false
        while location < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            let line = ns.substring(with: lineRange).trimmingCharacters(in: .newlines)
            if line.hasPrefix("diff --git ")
                || line.hasPrefix("diff --cc ")
                || line.hasPrefix("diff --combined ") {
                inPatch = true
            }
            guard inPatch else {
                location = NSMaxRange(lineRange)
                continue
            }

            var color: UIColor?
            var bold = false
            if line.hasPrefix("@@") {
                color = .systemBlue
                bold = true
            } else if line.hasPrefix("+++") || line.hasPrefix("---") {
                color = .secondaryLabel
            } else if line.hasPrefix("diff --git")
                || line.hasPrefix("index ")
                || line.hasPrefix("new file mode ")
                || line.hasPrefix("deleted file mode ")
                || line.hasPrefix("old mode ")
                || line.hasPrefix("new mode ")
                || line.hasPrefix("similarity index ")
                || line.hasPrefix("rename from ")
                || line.hasPrefix("rename to ")
                || line.hasPrefix("Binary files ") {
                color = .secondaryLabel
            } else if line.hasPrefix("+") {
                color = .systemGreen
            } else if line.hasPrefix("-") {
                color = .systemRed
            } else if line.hasPrefix("\\ No newline ") {
                color = .secondaryLabel
            }

            if let color {
                result.addAttribute(.foregroundColor, value: color, range: lineRange)
            }
            if bold {
                result.addAttribute(
                    .font,
                    value: UIFont.monospacedSystemFont(ofSize: font.pointSize, weight: .semibold),
                    range: lineRange
                )
            }
            location = NSMaxRange(lineRange)
        }
        return result
    }
}

struct CommitDetailView: View {
    let repo: URL
    let commit: CommitInfo
    @State private var text: String
    @State private var error: String?
    @State private var isLoading = false

    init(repo: URL, commit: CommitInfo) {
        self.repo = repo
        self.commit = commit
        _text = State(initialValue: RenderedGitCache.commit(repo: repo, oid: commit.id) ?? "")
    }

    var body: some View {
        Group {
            if let error, text.isEmpty {
                ContentUnavailableView("Commits", systemImage: "clock", description: Text(error))
            } else if text.isEmpty {
                Text(commit.summary)
                    .font(.body.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            } else {
                DiffTextView(text: text)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .ignoresSafeArea(.container, edges: .bottom)
            }
        }
        .navigationTitle(String(commit.id.prefix(7)))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) { CommitReferenceLabel(repo: repo, oid: commit.id).font(.subheadline) }
        }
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
                error = nil
            } catch {
                guard !Task.isCancelled else { return }
                if text.isEmpty { self.error = error.localizedDescription }
            }
        }
    }
}

/// Repository management. Fetch, Pull and Push live in the toolbar menu, and Stage All and
/// Commit live on the Status tab, so this sheet is a short index of grouped pages.
private struct RepoOperationsSheet: View {
    @EnvironmentObject private var store: RepoStore
    @Environment(\.dismiss) private var dismiss
    let name: String
    let branch: String
    let origin: String
    let upstream: String?
    let branches: [BranchInfo]
    let remotes: [RemoteInfo]
    @Binding var username: String
    @Binding var secret: String
    @Binding var selectedRemote: String
    let savedAccount: String?
    let linked: Bool
    let onLink: () -> Void
    let isLoading: Bool

    @State private var newBranch = ""
    @State private var mergeTarget = ""
    @State private var rebaseTarget = ""
    @State private var cherryPickCommit = ""
    @State private var confirmUnlink = false
    @State private var remoteName = ""
    @State private var remoteURL = ""
    @State private var itemName = ""
    @State private var itemIsDirectory = false
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { ConflictResolutionPage(name: name) } label: {
                        Label("Resolve conflicts", systemImage: "exclamationmark.triangle")
                    }
                    NavigationLink { DiffPage(repo: store.repoURL(name)) } label: {
                        Label("Diff", systemImage: "plus.forwardslash.minus")
                    }
                    NavigationLink { StashPage(name: name) } label: {
                        Label("Stash", systemImage: "tray.and.arrow.down")
                    }
                    NavigationLink { SubmodulePage(name: name) } label: {
                        Label("Submodules", systemImage: "shippingbox")
                    }
                    NavigationLink { TagsPage(name: name) } label: {
                        Label("Tags", systemImage: "tag")
                    }
                }
                Section {
                    NavigationLink {
                        List { branchesContent }
                            .navigationTitle("Branches")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        LabeledContent {
                            Text(branch).foregroundStyle(.secondary)
                        } label: {
                            Label("Branches", systemImage: "arrow.triangle.branch")
                        }
                    }
                    NavigationLink {
                        List { remotesContent }
                            .navigationTitle("Remotes")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("Remotes", systemImage: "network")
                    }
                    NavigationLink {
                        List { filesContent }
                            .navigationTitle("Files")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("New File", systemImage: "doc.badge.plus")
                    }
                }
                Section("Repository") {
                    if linked {
                        Button("Unlink Folder", role: .destructive) { confirmUnlink = true }
                    } else {
                        Button("Link Folder") {
                            dismiss()
                            onLink()
                        }
                    }
                    NavigationLink("Raw config") {
                        ConfigPage(repo: store.repoURL(name))
                    }
                    Button("Reset (HARD)", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("Repository")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog("Unlink this folder?", isPresented: $confirmUnlink, titleVisibility: .visible) {
                Button("Unlink Folder", role: .destructive) {
                    store.unlink(name: name)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("RepoShell keeps the repository. The files stay in the folder you chose.")
            }
            .confirmationDialog("Reset (HARD)?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reset (HARD)", role: .destructive) {
                    store.resetHard(name: name)
                    dismiss()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This discards every uncommitted change in the working folder.")
            }
        }
        // Covers pushed pages too, so a running operation blocks every control beneath it.
        .overlay {
            if isLoading || store.isBusy {
                if let progress = store.operationProgress, store.isBusy {
                    OperationProgressOverlay(state: progress)
                } else {
                    ZStack {
                        Color.black.opacity(0.12)
                            .ignoresSafeArea()
                        ProgressView()
                            .controlSize(.large)
                            .padding(24)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))
                    }
                    .allowsHitTesting(true)
                }
            }
        }
        .animation(.easeInOut(duration: 0.15), value: isLoading || store.isBusy)
    }

    @ViewBuilder
    private var branchesContent: some View {
        Section {
            NavigationLink("Manage Branches and Upstream") { BranchManagementPage(name: name) }
            ForEach(branches) { item in
                Button {
                    guard !item.isCurrent else { return }
                    if item.isRemote {
                        store.checkoutRemote(name: name, branch: item.name)
                    } else {
                        store.checkout(name: name, branch: item.name)
                    }
                    dismiss()
                } label: {
                    LabeledContent(item.name) {
                        if item.isCurrent { Text("Current") }
                        else if item.isRemote { Text("Checkout as Local") }
                    }
                }
                .disabled(item.isCurrent)
            }
        }
        Section("Create Branch") {
            TextField("New Branch", text: $newBranch)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Create Branch") {
                store.createBranch(name: name, branch: newBranch)
                dismiss()
            }
            .disabled(newBranch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        if branches.contains(where: { !$0.isRemote && !$0.isCurrent }) {
            Section("Combine") {
                Picker("Merge", selection: $mergeTarget) {
                    Text("Choose a branch").tag("")
                    ForEach(branches.filter { !$0.isRemote && !$0.isCurrent }) { item in
                        Text(item.name).tag(item.name)
                    }
                }
                Button("Merge") {
                    store.merge(name: name, branch: mergeTarget)
                    dismiss()
                }
                .disabled(mergeTarget.isEmpty)
                Picker("Rebase onto", selection: $rebaseTarget) {
                    Text("Choose a branch").tag("")
                    ForEach(branches.filter { !$0.isRemote && !$0.isCurrent }) { item in
                        Text(item.name).tag(item.name)
                    }
                }
                Button("Rebase") {
                    store.rebase(name: name, onto: rebaseTarget)
                    dismiss()
                }
                .disabled(rebaseTarget.isEmpty)
            }
        }
        Section("Cherry-pick") {
            TextField("Commit to cherry-pick", text: $cherryPickCommit)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Cherry-pick") {
                store.cherryPick(name: name, commit: cherryPickCommit)
                dismiss()
            }
            .disabled(cherryPickCommit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    @ViewBuilder
    private var remotesContent: some View {
        Section("Sync") {
            accountFields
            Picker("Remote", selection: $selectedRemote) {
                Text("Automatic (upstream)").tag("")
                ForEach(remotes) { remote in Text(remote.name).tag(remote.name) }
            }
            LabeledContent("Upstream", value: upstream ?? String(localized: "None"))
            Text("Pull follows the upstream branch.").font(.caption).foregroundStyle(.secondary)
        }
        Section("Remotes") {
            ForEach(remotes) { remote in
                VStack(alignment: .leading, spacing: 2) {
                    Text(remote.name)
                    Text(remote.url).font(.caption).foregroundStyle(.secondary)
                }
                .swipeActions {
                    Button("Remove", role: .destructive) {
                        store.removeRemote(name: name, remote: remote.name)
                        dismiss()
                    }
                }
            }
            TextField("Remote name", text: $remoteName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            TextField("Remote URL", text: $remoteURL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            Button("Add Remote") {
                store.addRemote(name: name, remote: remoteName, url: remoteURL)
                dismiss()
            }
            .disabled(remoteName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || remoteURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    @ViewBuilder
    private var filesContent: some View {
        Section {
            TextField("File name", text: $itemName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Toggle("Directory", isOn: $itemIsDirectory)
            Button("Create") {
                store.createWorkItem(name: name, itemName: itemName, directory: itemIsDirectory)
                dismiss()
            }
            .disabled(itemName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var accountFields: some View {
        Group {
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
}

private struct DiffPage: View {
    @EnvironmentObject private var store: RepoStore
    let repo: URL
    let path: String?
    @State private var scope: GitClient.DiffScope
    @State private var text: String
    @State private var error: String?
    @State private var isLoading: Bool

    init(repo: URL, path: String? = nil, scope: GitClient.DiffScope = .worktree) {
        self.repo = repo
        self.path = path
        _scope = State(initialValue: scope)
        _text = State(initialValue: "")
        _isLoading = State(initialValue: true)
    }

    var body: some View {
        DiffPanelLayout {
            DiffScopePicker(scope: $scope).padding(.horizontal)
        } content: {
            if isLoading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            else if let error { Text(error).padding() }
            else if text.isEmpty { Text("No changes").foregroundStyle(.secondary).padding() }
            else { DiffTextView(text: text).frame(maxWidth: .infinity, maxHeight: .infinity) }
        }
        .navigationTitle(path ?? String(localized: "Diff"))
        .navigationBarTitleDisplayMode(.inline)
        .task(id: "\(scope.rawValue):\(store.revision)") {
            let revision = store.revision
            let repo = repo
            let path = path
            let selectedScope = scope
            if let cached = RenderedGitCache.diff(repo: repo, path: path, scope: selectedScope.rawValue, revision: revision) {
                text = cached
                error = nil
                isLoading = false
            } else {
                text = ""
                error = nil
                isLoading = true
            }
            do {
                let value = try await Task.detached(priority: .userInitiated) {
                    try GitClient.diff(at: repo, scope: selectedScope, path: path)
                }.value
                guard !Task.isCancelled else { return }
                text = value.count > 80_000 ? String(value.prefix(80_000)) : value
                error = nil
                RenderedGitCache.storeDiff(text, repo: repo, path: path, scope: selectedScope.rawValue, revision: revision)
            } catch {
                guard !Task.isCancelled else { return }
                text = ""
                self.error = error.localizedDescription
                RenderedGitCache.invalidateDiffs(repo: repo)
            }
            isLoading = false
        }
    }
}

private struct ConfigPage: View {
    let repo: URL
    @State private var text = ""

    var body: some View {
        ScrollView {
            Text(text.isEmpty ? String(localized: "Could not open repository") : text)
                .font(.caption.monospaced())
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
        }
        .navigationTitle("Raw config")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let repo = repo
            let loaded = await Task.detached(priority: .userInitiated) { GitClient.configText(at: repo) }.value
            guard !Task.isCancelled else { return }
            text = loaded
        }
    }
}
