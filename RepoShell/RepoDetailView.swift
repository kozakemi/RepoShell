import SwiftUI
import PhotosUI
import UIKit
import UniformTypeIdentifiers

/// A folder or file opened from the Files tab. Value-based, so the stack's path can be cleared in one step.
enum FileRoute: Hashable {
    case folder(path: String, name: String)
    case file(path: String, name: String)
    /// A file as it was at one commit, reached from a link in a Markdown file viewed at that commit.
    case revisionFile(oid: String, path: String, name: String)
    /// One commit in a file's history. A value in the path, not a pushed link: a page pushed the
    /// older way is dropped from the stack when a link on it appends to the path.
    case revision(FileHistoryEntry)
    /// A commit opened from a file's blame.
    case commit(CommitInfo)
    /// A file's history and blame, opened from the file page's More menu.
    case history(path: String, name: String)
    case blame(path: String, name: String)
}

/// Pages reached from the repository's toolbar that sit in the same path as the file routes,
/// so one reset clears them together.
enum RepositoryRoute: Hashable {
    case fileSearch
}

struct RepoDetailView: View {
    @EnvironmentObject private var store: RepoStore
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.openFileRoute) private var openFileRoute
    @Environment(\.navigateToFolder) private var navigateToFolder
    let name: String

    @State private var restorePlan: FileRestorePlan?
    @State private var preparingRestore = false
    @State private var pendingSubmodules = false
    @State private var detachedOID: String?
    @State private var operation: GitOperationSnapshot?
    @AppStorage("terminal.initializationConfirmed") private var terminalConfirmed = false
    @State private var localSection = 0
    private let selection: Binding<Int>?
    private var section: Int { sectionBinding.wrappedValue }
    private var sectionBinding: Binding<Int> { selection ?? $localSection }
    @State private var branch = ""
    @State private var origin = ""
    @State private var upstream: String?
    @State private var files: [WorkEntry] = []
    @State private var history: [CommitInfo] = []
    @State private var graphRows: [CommitGraph.Row] = []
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
    @State private var draftRestoredFor: String?
    @State private var pendingCommitMessage: String?
    @State private var stageHapticCount = 0
    @State private var loadError: String?
    @State private var linkedFolder: WorktreeLink.Location?
    @State private var pickFolder = false
    /// Cache key of the branch whose commits `history` currently holds.
    @State private var displayedHistoryKey: String?
    @State private var branches: [BranchInfo] = []
    @State private var remotes: [RemoteInfo] = []
    @State private var sync: SyncCounts?
    @State private var statusText = ""
    @State private var showOperations = false
    @State private var cherryPickTarget: CommitInfo?
    @FocusState private var composerFocused: Bool
    @State private var branchTarget: CommitInfo?
    @State private var newBranchName = ""
    @State private var showNewBranchAlert = false
    @State private var quickNewBranchName = ""
    @State private var showBranchManagement = false
    @State private var checkoutTarget: CommitInfo?
    @State private var compareTarget: CommitInfo?
    @State private var commitTags: [String: [String]] = [:]
    @State private var selectedRemote = ""
    @State private var spinnerLoads = 0
    @State private var loadGeneration = 0
    @State private var cacheRestored = false
    @StateObject private var terminal: RepositoryTerminalModel
    @State private var refreshTask: Task<Void, Never>?
    @ScaledMetric(relativeTo: .body) private var commitRowHeight: CGFloat = 56

    init(name: String, terminal: RepositoryTerminalModel? = nil, selection: Binding<Int>? = nil) {
        self.name = name
        self.selection = selection
        _terminal = StateObject(wrappedValue: terminal ?? RepositoryTerminalModel())
    }

    var body: some View {
        repositoryActions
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
            await loadTags()
        }
        .onDisappear { refreshTask?.cancel(); terminal.setTerminalVisible(false) }
        .onAppear {
            restoreDraftIfNeeded()
            terminal.setTerminalVisible(terminalConfirmed && section == 3)
            terminal.setForeground(scenePhase == .active)
            let repositoryName = name
            terminal.didFinish = { [weak store = store] safe in
                guard safe, let store else { return }
                Task { await store.refreshAfterTerminal(repository: repositoryName) }
            }
            terminal.ensureStarted(repo: repoURL, visible: terminalConfirmed && section == 3)
        }
        .onChange(of: name) { _, _ in
            restoreDraftIfNeeded()
        }
        .onChange(of: message) { _, newValue in
            if draftRestoredFor == name {
                CommitDraftStore.save(newValue, for: name)
            }
        }
        .onChange(of: store.isBusy) { _, busy in
            if !busy, let pending = pendingCommitMessage {
                pendingCommitMessage = nil
                if store.alert == nil {
                    store.commit(name: name, message: pending)
                    clearDraft()
                }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            terminal.setForeground(phase == .active)
            if phase == .active { terminal.ensureStarted(repo: repoURL, visible: terminalConfirmed && section == 3) }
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
        .onChange(of: terminalConfirmed) { _, confirmed in
            terminal.ensureStarted(repo: repoURL, visible: confirmed && section == 3)
        }
        .onChange(of: section) { _, newSection in
            composerFocused = false
            terminal.ensureStarted(repo: repoURL, visible: terminalConfirmed && newSection == 3)
            if newSection == 1 {
                requestLoad(showSpinner: false)
                Task { await loadTags() }
            } else if newSection == 2 {
                requestLoad(showSpinner: false)
            }
        }
    }

    private var repositoryContent: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                if !terminal.nativeAccessReady && section != 3 {
                    HStack(spacing: 8) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Pausing shell…")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                }
                if let detachedOID {
                    DetachedHeadNotice(oid: detachedOID)
                    NavigationLink("Create Branch to Keep Work") { DetachedBranchPage(name: name) }
                        .font(.footnote)
                } else if !branch.isEmpty && section != 3 {
                    // On the Console tab the branch sits in the terminal's own button row.
                    branchSwitcherPill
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

            repositoryTabs
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let loadError {
                Text(loadError)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
            }
        }
    }

    @ViewBuilder
    private var repositoryTabs: some View {
        if #available(iOS 18.0, *) {
            TabView(selection: sectionBinding) {
                Tab("Files", systemImage: "folder", value: 0) { filesTabContent }
                Tab("Commits", systemImage: "clock.arrow.circlepath", value: 1) { commitsTabContent }
                Tab("Status", systemImage: "plus.forwardslash.minus", value: 2) { statusTabContent }
                    .badge(statusLoaded ? changeCount : 0)
                Tab("Console", systemImage: "terminal", value: 3) { consoleTabContent }
            }
        } else {
            TabView(selection: sectionBinding) {
                filesTabContent
                    .tabItem { Label("Files", systemImage: "folder") }
                    .tag(0)
                commitsTabContent
                    .tabItem { Label("Commits", systemImage: "clock.arrow.circlepath") }
                    .tag(1)
                statusTabContent
                    .tabItem { Label("Status", systemImage: "plus.forwardslash.minus") }
                    .tag(2)
                    .badge(statusLoaded ? changeCount : 0)
                consoleTabContent
                    .tabItem { Label("Console", systemImage: "terminal") }
                    .tag(3)
            }
        }
    }

    private var filesTabContent: some View {
        FileBrowser(repo: repoURL, directory: "", terminal: terminal).environmentObject(store)
    }

    private var commitsTabContent: some View {
        historyList.environmentObject(store)
    }

    private var statusTabContent: some View {
        statusView.environmentObject(store)
    }

    private var consoleTabContent: some View {
        consoleView.environmentObject(store)
    }

    private var repositoryNavigation: some View {
        repositoryContent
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
        .navigationDestination(for: RepositoryRoute.self) { route in
            switch route {
            case .fileSearch:
                FileSearchPage(repo: repoURL)
                    .environmentObject(store)
                    .environment(\.openFileRoute, openFileRoute)
            }
        }
        .navigationDestination(for: FileRoute.self) { route in
            Group {
                switch route {
                case .folder(let path, let title):
                    FileBrowser(repo: repoURL, directory: path, terminal: terminal)
                        .environmentObject(store)
                        .navigationTitle(title)
                case .file(let path, let title):
                    FilePreview(repo: repoURL, relative: path, name: title)
                        .environmentObject(store)
                case .revision(let entry):
                    FileRevisionPage(repo: repoURL, entry: entry)
                        .environmentObject(store)
                case .commit(let commit):
                    CommitDetailView(repo: repoURL, commit: commit)
                        .environmentObject(store)
                case .history(let path, let title):
                    FileHistoryPage(repo: repoURL, path: path, name: title)
                        .environmentObject(store)
                case .blame(let path, let title):
                    FileBlamePage(repo: repoURL, path: path, name: title)
                        .environmentObject(store)
                case .revisionFile(let oid, let path, let title):
                    PreviewContentsPage(repo: repoURL, source: .blob(oid: oid, path: path))
                        .environmentObject(store)
                        .navigationTitle(title)
                        .navigationBarTitleDisplayMode(.inline)
                }
            }
            // A split view can present these destinations outside the stack's environment.
            .environment(\.openFileRoute, openFileRoute)
            .environment(\.navigateToFolder, navigateToFolder)
        }
    }

    private var repositoryPages: some View {
        repositoryNavigation
        .alert("New Branch", isPresented: Binding(get: { branchTarget != nil }, set: { if !$0 { branchTarget = nil } })) {
            TextField("Branch name", text: $newBranchName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Create") {
                if let commit = branchTarget {
                    store.createBranch(name: name, branch: newBranchName, startingAt: commit.id)
                }
                branchTarget = nil
            }
            Button("Cancel", role: .cancel) { branchTarget = nil }
        } message: {
            Text(String(format: String(localized: "Start a new branch at “%@” and switch to it."), branchTarget?.summary ?? ""))
        }
        .alert("New Branch", isPresented: $showNewBranchAlert) {
            TextField("Branch name", text: $quickNewBranchName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Create") {
                store.createBranch(name: name, branch: quickNewBranchName)
                quickNewBranchName = ""
            }
            .disabled(quickNewBranchName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { quickNewBranchName = "" }
        } message: {
            Text("Create a new branch from HEAD and switch to it.")
        }
        .navigationDestination(isPresented: $showBranchManagement) {
            BranchManagementPage(name: name)
        }
        .confirmationDialog(
            "Check out this commit?",
            isPresented: Binding(get: { checkoutTarget != nil }, set: { if !$0 { checkoutTarget = nil } }),
            titleVisibility: .visible,
            presenting: checkoutTarget
        ) { commit in
            Button("Check Out Commit") {
                store.checkoutCommit(name: name, commit: commit.id)
                checkoutTarget = nil
            }
            Button("Cancel", role: .cancel) { checkoutTarget = nil }
        } message: { commit in
            Text(String(format: String(localized: "HEAD will point at “%@” and belong to no branch. Create a branch there to keep new work."), commit.summary))
        }
        .navigationDestination(item: $compareTarget) { commit in
            CommitComparisonPage(
                repo: repoURL,
                initialBase: comparisonEndpoint(commit, input: commit.id, source: .oidPrefix),
                initialTarget: history.first.map { comparisonEndpoint($0, input: "HEAD", source: .head) }
            )
        }
        .confirmationDialog(
            "Cherry-pick this commit?",
            isPresented: Binding(get: { cherryPickTarget != nil }, set: { if !$0 { cherryPickTarget = nil } }),
            titleVisibility: .visible,
            presenting: cherryPickTarget
        ) { commit in
            Button("Cherry-pick") {
                store.cherryPick(name: name, commit: commit.id)
                cherryPickTarget = nil
            }
            Button("Cancel", role: .cancel) { cherryPickTarget = nil }
        } message: { commit in
            Text(String(format: String(localized: "Apply “%@” to the current branch."), commit.summary))
        }
    }

    private var repositoryActions: some View {
        repositoryPages
        .toolbar {
            if section == 1 {
                NavigationLink {
                    HistorySearchPage(repo: repoURL, scope: .current)
                } label: { Label("Search History", systemImage: "magnifyingglass") }
                NavigationLink { CommitComparisonPage(repo: repoURL) } label: {
                    Label("Compare Commits", systemImage: "arrow.left.arrow.right")
                }.accessibilityIdentifier("comparison.open")
            } else if section == 0 {
                NavigationLink(value: RepositoryRoute.fileSearch) { Label("Search Files", systemImage: "magnifyingglass") }
                AddFilesMenu(repo: repoURL, directory: "", ready: terminal.nativeAccessReady)
            }
            Menu {
                Section {
                    Button("Fetch", systemImage: "arrow.triangle.2.circlepath") {
                        store.fetch(name: name, username: username, secret: secret, remoteName: remoteChoice)
                    }
                    Button(pullTitle, systemImage: "arrow.down.circle") {
                        store.pull(name: name, username: username, secret: secret)
                    }
                    Button(pushTitle, systemImage: "arrow.up.circle") {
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
                hasConflicts: operation?.needsAttention == true || StatusPresentation.hasConflicts(changes),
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
    }

    private var repoURL: URL { store.repoURL(name) }

    private var pullTitle: String {
        if let sync, sync.behind > 0 {
            return String(format: String(localized: "Pull (%lld)"), sync.behind)
        }
        return String(localized: "Pull")
    }

    private var pushTitle: String {
        if let sync, sync.ahead > 0 {
            return String(format: String(localized: "Push (%lld)"), sync.ahead)
        }
        return String(localized: "Push")
    }

    private var branchSwitcherPill: some View {
        let localBranches = branches.filter { !$0.isRemote }
        let remoteBranches = BranchSwitcherPresentation.uncheckedOutRemoteBranches(from: branches)
        return Menu {
            if !localBranches.isEmpty {
                Section("Branches") {
                    ForEach(localBranches) { item in
                        Button {
                            guard !item.isCurrent else { return }
                            store.checkout(name: name, branch: item.name)
                        } label: {
                            if item.isCurrent {
                                Label(item.name, systemImage: "checkmark")
                            } else {
                                Text(item.name)
                            }
                        }
                    }
                }
            }
            if !remoteBranches.isEmpty {
                Menu("Checkout Remote Branch", systemImage: "arrow.down.to.line") {
                    ForEach(remoteBranches) { item in
                        Button(item.name) {
                            store.checkoutRemote(name: name, branch: item.name)
                        }
                    }
                }
            }
            Section {
                Button("New Branch…", systemImage: "plus") {
                    quickNewBranchName = ""
                    showNewBranchAlert = true
                }
                Button("Manage Branches…", systemImage: "slider.horizontal.3") {
                    showBranchManagement = true
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.branch")
                    .font(.caption)
                Text(branch)
                    .lineLimit(1)
                if let sync, sync.ahead > 0 || sync.behind > 0 {
                    HStack(spacing: 3) {
                        if sync.ahead > 0 { Text(verbatim: "↑\(sync.ahead)") }
                        if sync.behind > 0 { Text(verbatim: "↓\(sync.behind)") }
                    }
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(.secondarySystemFill), in: Capsule())
        }
        .disabled(store.isBusy || !terminal.nativeAccessReady)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private var changeCount: Int { changes.count }
    private var canSync: Bool { !store.isBusy && terminal.nativeAccessReady && !remotes.isEmpty }
    private var remoteChoice: String? { selectedRemote.isEmpty ? nil : selectedRemote }

    private func comparisonEndpoint(_ info: CommitInfo, input: String, source: ComparisonEndpoint.Source) -> ComparisonEndpoint {
        ComparisonEndpoint(oid: info.id, input: input, source: source, summary: info.summary, author: info.author, date: info.date)
    }

    /// The history list walks HEAD, so its first row is the current commit.
    private func isHead(_ commit: CommitInfo) -> Bool { history.first?.id == commit.id }

    @ViewBuilder
    private func commitActions(for commit: CommitInfo) -> some View {
        let idle = !store.isBusy && terminal.nativeAccessReady
        Button("Compare with HEAD", systemImage: "arrow.left.arrow.right") { compareTarget = commit }
            .disabled(isHead(commit) || history.isEmpty)
        Button("New Branch from Here…", systemImage: "arrow.triangle.branch") {
            newBranchName = ""
            branchTarget = commit
        }
        .disabled(!idle)
        Button("Check Out Commit…", systemImage: "arrow.down.to.line") { checkoutTarget = commit }
            .disabled(!idle || (isHead(commit) && detachedOID == nil))
        Button("Cherry-pick", systemImage: "arrow.triangle.pull") { cherryPickTarget = commit }
            .disabled(!idle || isHead(commit))
    }

    /// Pull to refresh re-reads the local repository; it never touches the network.
    private func reload() async {
        historyResetNeeded = true
        await load(showSpinner: false)
    }

    private var historyList: some View {
        let rows = graphRows
        let aheadCount = StatusPresentation.aheadCommitCount(
            sync: sync,
            isCurrentBranchHistory: displayedHistoryKey == currentHistoryKey
        )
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
                        ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                            HStack(spacing: 4) {
                                NavigationLink {
                                    CommitDetailView(repo: repoURL, commit: row.commit)
                                } label: {
                                    CommitHistoryLabel(row: row, minimumHeight: commitRowHeight) {
                                        branchChips(
                                            for: row.commit.id,
                                            isAhead: index < aheadCount,
                                            isMerge: row.commit.parents.count > 1
                                        )
                                    }
                                }

                            }
                            .commitCopyActions(repo: repoURL, oid: row.commit.id) {
                                commitActions(for: row.commit)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .listRowInsets(EdgeInsets(top: 0, leading: 8, bottom: 0, trailing: 12))
                            .listRowSeparator(row.columnCount <= 1 ? .visible : .hidden)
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
                .refreshable { await reload() }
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
    private func branchChips(for commitID: String, isAhead: Bool = false, isMerge: Bool = false) -> some View {
        let refs = branchRefs(for: commitID)
        let tags = commitTags[commitID] ?? []
        if isAhead || isMerge || !refs.isEmpty || !tags.isEmpty {
            let shownRefs = Array(refs.prefix(2))
            let shownTags = Array(tags.prefix(max(0, 3 - shownRefs.count)))
            let hiddenRefs = Array(refs.dropFirst(shownRefs.count))
            let hiddenTags = Array(tags.dropFirst(shownTags.count))
            let hidden = hiddenRefs.count + hiddenTags.count
            HStack(spacing: 3) {
                if isAhead {
                    CommitRefChip(text: "↑", kind: .local)
                        .accessibilityLabel(Text("Unpushed"))
                }
                if isMerge {
                    Image(systemName: "arrow.triangle.merge")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 3)
                        .background(Color(.secondarySystemFill), in: Capsule())
                        .accessibilityLabel(Text("Merge"))
                }
                ForEach(shownRefs) { ref in
                    if ref.isCurrent {
                        CommitRefChip(text: "HEAD", kind: .head)
                    }
                    CommitRefChip(text: ref.name, kind: ref.isRemote ? .remote : .local)
                }
                ForEach(shownTags, id: \.self) { tag in
                    CommitRefChip(text: tag, kind: .tag)
                }
                if hidden > 0 {
                    Menu {
                        if !hiddenRefs.isEmpty {
                            Section("Branches") {
                                ForEach(hiddenRefs) { ref in
                                    Button {
                                        if ref.isRemote {
                                            store.checkoutRemote(name: name, branch: ref.name)
                                        } else if !ref.isCurrent {
                                            store.checkout(name: name, branch: ref.name)
                                        }
                                    } label: {
                                        Label(
                                            ref.name,
                                            systemImage: ref.isCurrent ? "checkmark" : (ref.isRemote ? "cloud" : "arrow.triangle.branch")
                                        )
                                    }
                                    .disabled(ref.isCurrent || store.isBusy || !terminal.nativeAccessReady)
                                }
                            }
                        }
                        if !hiddenTags.isEmpty {
                            Section("Tags") {
                                ForEach(hiddenTags, id: \.self) { tag in
                                    Button {
                                        UIPasteboard.general.string = tag
                                    } label: {
                                        Label(tag, systemImage: "tag.fill")
                                    }
                                }
                            }
                        }
                    } label: {
                        CommitRefChip(text: "+\(hidden)", kind: .more)
                    }
                }
            }
            .layoutPriority(1)
        }
    }

    private func loadTags() async {
        guard terminal.nativeAccessReady else { return }
        let url = repoURL
        if let tags = try? await Task.detached(priority: .utility, operation: { try GitClient.commitTags(at: url) }).value {
            commitTags = tags
        }
    }

    private var statusView: some View {
        let staged = StatusPresentation.staged(changes)
        let unstaged = StatusPresentation.unstaged(changes)
        return List {
            if isLoadingStatus || statusLoaded {
                Section {
                    if isLoadingStatus && !statusLoaded { ProgressView() }
                    if statusLoaded {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 8) {
                                Image(systemName: changes.isEmpty ? "checkmark.circle.fill" : "doc.badge.ellipsis")
                                    .foregroundStyle(changes.isEmpty ? Color.green : Color.secondary)
                                    .accessibilityHidden(true)
                                Text(StatusPresentation.summary(for: changes))
                                    .accessibilityIdentifier("repository.status.summary")
                            }
                            if let sync, sync.ahead > 0 || sync.behind > 0 {
                                HStack(spacing: 8) {
                                    Text(String(format: String(localized: "Your branch is %@ ahead and %@ behind."), "\(sync.ahead)", "\(sync.behind)"))
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                    Spacer(minLength: 4)
                                    if sync.behind > 0 {
                                        Button {
                                            store.pull(name: name, username: username, secret: secret)
                                        } label: {
                                            Label(pullTitle, systemImage: "arrow.down")
                                                .font(.caption.weight(.medium))
                                        }
                                        .buttonStyle(.bordered)
                                        .buttonBorderShape(.capsule)
                                        .controlSize(.small)
                                        .disabled(!canSync)
                                    }
                                    if sync.ahead > 0 {
                                        Button {
                                            store.push(name: name, username: username, secret: secret, remoteName: remoteChoice)
                                        } label: {
                                            Label(pushTitle, systemImage: "arrow.up")
                                                .font(.caption.weight(.medium))
                                        }
                                        .buttonStyle(.bordered)
                                        .buttonBorderShape(.capsule)
                                        .controlSize(.small)
                                        .disabled(!canSync)
                                    }
                                }
                            }
                        }
                    }
                    if StatusPresentation.hasConflicts(changes) {
                        NavigationLink {
                            ConflictResolutionPage(name: name)
                        } label: {
                            Label("Resolve conflicts", systemImage: "exclamationmark.triangle")
                        }
                    }
                }
            }
            if !staged.isEmpty {
                Section {
                    ForEach(staged) { entry in
                        statusRow(entry, staged: true)
                    }
                } header: {
                    bulkHeader(StatusPresentation.stagedSectionTitle(count: staged.count), action: "Unstage All", enabled: true) {
                        store.unstageAll(name: name)
                    }
                }
            }
            if !unstaged.isEmpty {
                Section {
                    ForEach(unstaged) { entry in
                        statusRow(entry, staged: false)
                    }
                } header: {
                    bulkHeader(StatusPresentation.unstagedSectionTitle(count: unstaged.count), action: "Stage All", enabled: true) {
                        store.stageAll(name: name)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 4, for: .scrollContent)
        .refreshable { await reload() }
        .scrollDismissesKeyboard(.interactively)
        .sensoryFeedback(.impact(flexibility: .soft), trigger: stageHapticCount)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if StatusPresentation.shouldShowCommitComposer(statusLoaded: statusLoaded, changes: changes, message: message) {
                commitComposer
            }
        }
    }

    /// Section title with a trailing bulk action, the way Settings and Mail pair a header with a button.
    private func bulkHeader(_ title: String, action: LocalizedStringKey, enabled: Bool, perform: @escaping () -> Void) -> some View {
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
        let stagedCount = StatusPresentation.staged(changes).count
        let unstagedCount = StatusPresentation.unstaged(changes).count
        let trimmedEmpty = message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let busyOrLocked = store.isBusy || !terminal.nativeAccessReady
        let canCommit = stagedCount > 0 && !trimmedEmpty && !busyOrLocked
        return VStack(spacing: 8) {
            TextField("Commit message", text: $message, axis: .vertical)
                .lineLimit(1...4)
                .focused($composerFocused)
                .accessibilityIdentifier("status.commit.message")
                .padding(10)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 10))
                // Return adds a line in a multi-line field, and the keyboard covers the tab bar,
                // so without this there is no way to reach the other tabs.
                .toolbar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Button("Commit") { submitCommit() }
                            .fontWeight(.semibold)
                            .disabled(!canCommit)
                        Spacer()
                        Button("Done") { composerFocused = false }
                    }
                }
            if stagedCount == 0 && unstagedCount > 0 {
                HStack {
                    Text("Stage files above to commit")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button("Stage All & Commit") {
                        pendingCommitMessage = message
                        store.stageAll(name: name)
                        composerFocused = false
                    }
                    .font(.caption.weight(.medium))
                    .disabled(trimmedEmpty || busyOrLocked)
                }
            }
            Button {
                submitCommit()
            } label: {
                Text(StatusPresentation.commitButtonTitle(stagedCount: stagedCount))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!canCommit)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func submitCommit() {
        store.commit(name: name, message: message)
        clearDraft()
        composerFocused = false
    }

    private func restoreDraftIfNeeded() {
        guard draftRestoredFor != name else { return }
        draftRestoredFor = name
        message = CommitDraftStore.load(for: name)
    }

    private func clearDraft() {
        message = ""
        CommitDraftStore.clear(for: name)
    }

    @ViewBuilder
    private func statusRow(_ entry: StatusEntry, staged: Bool) -> some View {
        if entry.conflicted == true {
            NavigationLink {
                ConflictResolutionPage(name: name)
            } label: {
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(StatusPresentation.fileName(for: entry.path))
                            .font(.body)
                            .lineLimit(2)
                            .truncationMode(.middle)
                        if let detail = StatusPresentation.secondaryDetail(for: entry) {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.head)
                        }
                    }
                    Spacer(minLength: 4)
                    Text("Conflicted")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.red)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Color.red.opacity(0.14), in: Capsule())
                }
            }
        } else {
            ordinaryStatusRow(entry, staged: staged)
        }
    }

    private func ordinaryStatusRow(_ entry: StatusEntry, staged: Bool) -> some View {
        let canRestore = !staged && !entry.untracked && operation?.needsAttention != true
        let busy = store.isBusy || preparingRestore
        let toggleTitle = staged ? String(localized: "Unstage") : String(localized: "Stage")
        let toggleSymbol = staged ? "minus.circle" : "plus.circle"
        let buttonSymbol = staged ? "checkmark.circle.fill" : "plus.circle"
        let toggle = {
            stageHapticCount += 1
            if staged { store.unstage(name: name, entry: entry) }
            else { store.stage(name: name, entry: entry) }
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 4) {
                Button(action: toggle) {
                    Image(systemName: buttonSymbol)
                        .foregroundStyle(staged ? Color("AccentText") : .secondary)
                        .imageScale(.large)
                        .frame(minWidth: 40, minHeight: 40)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(busy)
                .accessibilityLabel(toggleTitle)

                NavigationLink {
                    DiffPage(repo: repoURL, path: entry.path, originalPath: entry.originalPath, scope: staged ? .staged : .worktree)
                } label: {
                    HStack(alignment: .center, spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(StatusPresentation.fileName(for: entry.path))
                                .font(.body)
                                .lineLimit(2)
                                .truncationMode(.middle)
                            if let detail = StatusPresentation.secondaryDetail(for: entry) {
                                Text(detail)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.head)
                            }
                        }
                        Spacer(minLength: 4)
                        if let badge = StatusPresentation.changeBadgeText(for: entry) {
                            Text(badge)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(entry.untracked ? Color.secondary : Color.orange)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color(.secondarySystemFill), in: Capsule())
                        }
                    }
                }
            }
            if textSize.isAccessibilitySize {
                // Swipe actions are hard to find and to use at these sizes, so keep visible buttons.
                FileStatusActions(staged: staged, canRestore: canRestore, busy: busy,
                                  onStage: toggle, onRestore: { prepareRestore(entry.path) })
            }
        }
        .swipeActions(edge: .leading) {
            Button(toggleTitle, systemImage: toggleSymbol, action: toggle)
                .tint(staged ? .orange : .green)
                .disabled(busy)
        }
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            // The ellipsis promises a confirmation, which is what this opens.
            if canRestore {
                Button("Discard Changes…", systemImage: "trash", role: .destructive) { prepareRestore(entry.path) }
                    // The app-wide accent colour otherwise turns this teal instead of the system red.
                    .tint(.red)
                    .disabled(busy)
            }
        }
        .contextMenu {
            Button(toggleTitle, systemImage: toggleSymbol, action: toggle).disabled(busy)
            if canRestore {
                Button("Discard Changes…", systemImage: "trash", role: .destructive) { prepareRestore(entry.path) }
                    .disabled(busy)
            }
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

    @ViewBuilder private var consoleView: some View {
        if terminalConfirmed {
            RepositoryTerminalView(repo: repoURL, model: terminal, branch: detachedOID == nil ? branch : "")
        } else {
            TerminalSetupView {
                terminalConfirmed = true
            } cancel: {
                sectionBinding.wrappedValue = 0
            }
        }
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

    private var currentHistoryKey: String {
        RepoDetailCache.currentHistoryKey(branch: branch, detachedOID: detachedOID)
    }

    /// Show the saved page for the checked-out branch. A missing page stays empty until its own
    /// read finishes, so another branch's commits are never left on screen.
    private func showCachedHistory() {
        showCachedHistory(forKey: currentHistoryKey)
    }

    private func showCachedHistory(forKey key: String) {
        displayedHistoryKey = key
        if let rows = cachedHistories[key] {
            history = rows
            historyHasMore = rows.count >= historyPageSize
        } else {
            history = []
            historyHasMore = false
        }
        graphRows = CommitGraph.rows(from: history)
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
        let historyKey = RepoDetailCache.currentHistoryKey(branch: header.branch, detachedOID: header.detachedOID)
        // A checkout changes which commits belong here: drop the previous branch's rows now.
        if displayedHistoryKey != historyKey { showCachedHistory(forKey: historyKey) }

        var snapshot = RepoDetailCache.load(name) ?? RepoDetailSnapshot()
        snapshot.detachedOID = detachedOID
        snapshot.branch = branch
        snapshot.origin = origin
        snapshot.branches = branches
        snapshot.remotes = remotes
        snapshot.linkedFolder = linkedFolder
        snapshot.upstream = upstream

        if sectionAtStart == 1, history.isEmpty || historyResetNeeded {
            let showHistorySpinner = history.isEmpty
            if showHistorySpinner { isLoadingHistory = true }
            let historyData = await Task.detached { () -> HistoryData in
                do {
                    let commits = try GitClient.history(at: url, limit: historyPageSize)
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
                graphRows = CommitGraph.rows(from: history)
                historyHasMore = historyData.commits.count >= historyPageSize
                historyResetNeeded = false
                cachedHistories[historyKey] = historyData.commits
                snapshot.histories = cachedHistories
            }
        }

        let loadedSync = await Task.detached(priority: .utility) { GitClient.syncCounts(at: url) }.value
        guard generation == loadGeneration, !Task.isCancelled else { return }
        sync = loadedSync
        snapshot.sync = loadedSync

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
        let key = displayedHistoryKey
        let page = await Task.detached { () -> HistoryData in
            do {
                let commits = try GitClient.history(at: url, limit: historyPageSize, offset: offset)
                return HistoryData(commits: commits, error: nil)
            } catch {
                return HistoryData(commits: [], error: error.localizedDescription)
            }
        }.value
        isLoadingMoreHistory = false
        guard offset == history.count, let key, key == displayedHistoryKey else { return }
        loadError = page.error
        if page.error == nil {
            if page.commits.isEmpty {
                historyHasMore = false
            } else {
                history.append(contentsOf: page.commits)
                graphRows = CommitGraph.rows(from: history)
                historyHasMore = page.commits.count >= historyPageSize
                cachedHistories[key] = history
                if var snapshot = RepoDetailCache.load(name) {
                    snapshot.histories = cachedHistories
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

private enum WorkingTreeClipboard {
    static func paste(_ clipboard: RepoStore.FileClipboard, to directory: String, repo: URL) async throws {
        try await Task.detached(priority: .userInitiated) {
            let access = try WorktreeLink.beginForFileRestore(repoName: repo.lastPathComponent)
            defer { access?.stop() }
            let workRoot = access?.url ?? repo
            let root = repo.deletingLastPathComponent()
            func identifier(_ path: String) -> String { WorkingTree.identifier(repo: repo.lastPathComponent, relative: path) }
            if clipboard.move {
                _ = try WorkingTree.update(root: root, identifier: identifier(clipboard.path), newName: nil, newParentIdentifier: identifier(directory), contents: nil, workRoot: workRoot)
            } else {
                try WorkingTree.copy(root: root, identifier: identifier(clipboard.path), parentIdentifier: identifier(directory), workRoot: workRoot)
            }
        }.value
    }
}

private struct FileBrowser: View {
    @EnvironmentObject private var store: RepoStore
    let repo: URL
    let directory: String
    @ObservedObject var terminal: RepositoryTerminalModel
    @State private var entries: [WorkEntry] = []
    @State private var statusByPath: [String: StatusEntry] = [:]
    @State private var error: String?
    @State private var loaded = false
    @State private var importError: String?
    @State private var importing = false
    @State private var renameEntry: WorkEntry?
    @State private var renameText = ""
    @State private var deleteEntry: WorkEntry?
    @Environment(\.popToTopLevel) private var popToTopLevel
    @Environment(\.navigateToFolder) private var navigateToFolder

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
                    NavigationLink(value: entry.isDirectory ? FileRoute.folder(path: entry.path, name: entry.name) : FileRoute.file(path: entry.path, name: entry.name)) {
                        HStack(spacing: 10) {
                            Label(entry.name, systemImage: FileTypeIcon.symbol(for: entry.name, isDirectory: entry.isDirectory))
                            Spacer(minLength: 4)
                            if !entry.isDirectory, let badge = StatusPresentation.fileBadge(for: entry.path, in: statusByPath) {
                                Text(badge.letter)
                                    .font(.caption2.monospaced().weight(.bold))
                                    .foregroundStyle(badgeColor(badge.kind))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(badgeColor(badge.kind).opacity(0.14), in: Capsule())
                            }
                        }
                    }
                    .contextMenu {
                        Button("Copy", systemImage: "doc.on.doc") {
                            store.fileClipboard = .init(repository: repo, path: entry.path, move: false)
                        }
                        Button("Cut", systemImage: "scissors") {
                            store.fileClipboard = .init(repository: repo, path: entry.path, move: true)
                        }
                        Button("Rename", systemImage: "pencil") {
                            renameText = entry.name
                            renameEntry = entry
                        }
                        Button("Delete", systemImage: "trash", role: .destructive) { deleteEntry = entry }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .contentMargins(.top, 4, for: .scrollContent)
                .refreshable { await load() }
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if !directory.isEmpty {
                breadcrumbStrip
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let clipboard = store.fileClipboard, clipboard.repository == repo {
                clipboardBar(clipboard)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
        .toolbar {
            // The root folder's copy of this menu sits on the repository's own toolbar: a toolbar
            // item declared inside a tab never reaches the navigation bar.
            if !directory.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    AddFilesMenu(repo: repo, directory: directory, ready: terminal.nativeAccessReady) { await load() }
                }
            }
            // From the second folder down the tab bar is far away, so offer a way straight back to it.
            if directory.contains("/"), let popToTopLevel {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Back to Top Level", systemImage: "arrow.up.to.line") { popToTopLevel() }
                        .accessibilityIdentifier("files.top-level")
                }
            }
        }
        .alert(
            "Rename",
            isPresented: Binding(
                get: { renameEntry != nil },
                set: { if !$0 { renameEntry = nil } }
            ),
            presenting: renameEntry
        ) { entry in
            TextField("File name", text: $renameText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Rename") {
                let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                performFileOperation(.rename(entry.path, trimmed))
                renameEntry = nil
            }
            .disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { renameEntry = nil }
        }
        .confirmationDialog("Delete this item?", isPresented: Binding(get: { deleteEntry != nil }, set: { if !$0 { deleteEntry = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                if let entry = deleteEntry { performFileOperation(.delete(entry.path)) }
                deleteEntry = nil
            }
            Button("Cancel", role: .cancel) { deleteEntry = nil }
        } message: { Text(deleteEntry?.name ?? "") }
        .alert("File Operation Failed", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) { importError = nil }
        } message: { Text(importError ?? "") }
        .task(id: "\(repo.path):\(directory):\(store.revision):\(terminal.nativeAccessReady)") {
            guard terminal.nativeAccessReady else { return }
            if directory.isEmpty, !loaded, let cached = RepoDetailCache.load(repo.lastPathComponent)?.rootEntries {
                entries = cached
                loaded = true
            }
            await load()
        }
    }

    private enum FileOperation {
        case rename(String, String)
        case delete(String)
    }

    private func performFileOperation(_ operation: FileOperation) {
        importing = true
        let repo = repo
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    let access = try WorktreeLink.beginForFileRestore(repoName: repo.lastPathComponent)
                    defer { access?.stop() }
                    let workRoot = access?.url ?? repo
                    let root = repo.deletingLastPathComponent()
                    func identifier(_ path: String) -> String { WorkingTree.identifier(repo: repo.lastPathComponent, relative: path) }
                    switch operation {
                    case .rename(let path, let name):
                        _ = try WorkingTree.update(root: root, identifier: identifier(path), newName: name, newParentIdentifier: nil, contents: nil, workRoot: workRoot)
                    case .delete(let path):
                        try WorkingTree.delete(root: root, identifier: identifier(path), workRoot: workRoot)
                    }
                }.value
                switch operation {
                case .rename(let path, _), .delete(let path):
                    if let clipboard = store.fileClipboard, clipboard.repository == repo,
                       clipboard.path == path || clipboard.path.hasPrefix(path + "/") {
                        store.fileClipboard = nil
                    }
                }
                await store.refreshAfterTerminal(repository: repo.lastPathComponent)
                await load()
            } catch { importError = error.localizedDescription }
            importing = false
        }
    }

    private var breadcrumbStrip: some View {
        BreadcrumbStripView(
            rootName: repo.lastPathComponent,
            directory: directory,
            onSelectRoot: popToTopLevel.map { action in { action() } } ?? navigateToFolder.map { action in { action("") } },
            onSelectDirectory: navigateToFolder.map { action in { action($0) } }
        )
    }

    private func clipboardBar(_ clipboard: RepoStore.FileClipboard) -> some View {
        HStack(spacing: 10) {
            Image(systemName: clipboard.move ? "scissors" : "doc.on.doc")
                .foregroundStyle(.secondary)
            Text(String(format: String(localized: "Clipboard: %@"), (clipboard.path as NSString).lastPathComponent))
                .font(.subheadline)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 4)
            Button(clipboard.move ? String(localized: "Move Item") : String(localized: "Paste Here")) {
                pasteClipboard(clipboard)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
            .disabled(importing || !terminal.nativeAccessReady)
            Button {
                store.fileClipboard = nil
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Cancel"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func pasteClipboard(_ clipboard: RepoStore.FileClipboard) {
        importing = true
        let repo = repo, directory = directory
        Task {
            do {
                try await WorkingTreeClipboard.paste(clipboard, to: directory, repo: repo)
                if clipboard.move { store.fileClipboard = nil }
                await store.refreshAfterTerminal(repository: repo.lastPathComponent)
                await load()
            } catch { importError = error.localizedDescription }
            importing = false
        }
    }

    private func badgeColor(_ kind: StatusPresentation.FileGitBadge.Kind) -> Color {
        switch kind {
        case .untracked: return .secondary
        case .staged: return .green
        case .modified: return .orange
        case .conflicted: return .red
        }
    }

    private func load() async {
        let repo = repo
        let directory = directory
        do {
            let (loadedEntries, loadedStatuses) = try await Task.detached(priority: .userInitiated) {
                let entries = try GitClient.entries(at: repo, directory: directory)
                let statuses = (try? GitClient.status(at: repo)) ?? []
                return (entries, statuses)
            }.value
            guard !Task.isCancelled else { return }
            entries = loadedEntries
            statusByPath = Dictionary(loadedStatuses.map { ($0.path, $0) }, uniquingKeysWith: { first, _ in first })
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

/// Adds files to one folder. The root folder's instance is attached to the repository's own
/// toolbar, because a toolbar item declared inside a tab never reaches the navigation bar; a
/// pushed folder page carries its own instance in the same trailing slot.
private struct AddFilesMenu: View {
    @EnvironmentObject private var store: RepoStore
    let repo: URL
    let directory: String
    let ready: Bool
    var reload: (() async -> Void)? = nil

    @State private var showFiles = false
    @State private var showPhotos = false
    @State private var showCamera = false
    @State private var createKind: CreateKind?
    @State private var newItemName = ""
    @State private var importing = false
    @State private var importError: String?

    private enum CreateKind: Identifiable {
        case file
        case folder
        var id: Int { self == .file ? 0 : 1 }
    }

    var body: some View {
        Menu {
            if let clipboard = store.fileClipboard, clipboard.repository == repo {
                Button(clipboard.move ? "Move Here" : "Paste", systemImage: "doc.on.clipboard") {
                    paste(clipboard)
                }
            }
            Section {
                Button("New Folder", systemImage: "folder.badge.plus") {
                    newItemName = ""
                    createKind = .folder
                }
                Button("New File", systemImage: "doc.badge.plus") {
                    newItemName = ""
                    createKind = .file
                }
            }
            Button("Photo Library", systemImage: "photo.on.rectangle") { showPhotos = true }
            Button("Take Photo or Video", systemImage: "camera") {
                if UIImagePickerController.isSourceTypeAvailable(.camera) { showCamera = true }
                else { importError = String(localized: "Camera is unavailable on this device.") }
            }
            Button("Choose Files", systemImage: "folder") { showFiles = true }
        } label: { Image(systemName: "plus") }
        .accessibilityLabel(Text("Add Files"))
        .disabled(importing || !ready)
        .accessibilityIdentifier("files.add")
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): importFiles(urls)
            case .failure(let error): importError = error.localizedDescription
            }
        }
        .sheet(isPresented: $showPhotos) {
            RepositoryPhotoPicker(imported: { url, name in importTemporary(url, name: name) }, failed: { importError = $0 })
        }
        .fullScreenCover(isPresented: $showCamera) {
            RepositoryCameraPicker(imported: { url, name in importTemporary(url, name: name) }, failed: { importError = $0 })
                .ignoresSafeArea()
        }
        .alert("File Operation Failed", isPresented: Binding(get: { importError != nil }, set: { if !$0 { importError = nil } })) {
            Button("OK", role: .cancel) { importError = nil }
        } message: { Text(importError ?? "") }
        .alert(createKind == .folder ? String(localized: "New Folder") : String(localized: "New File"), isPresented: Binding(get: { createKind != nil }, set: { if !$0 { createKind = nil } })) {
            TextField(createKind == .folder ? String(localized: "Folder name") : String(localized: "File name"), text: $newItemName)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            Button("Create") {
                if let kind = createKind { createItem(kind: kind, name: newItemName) }
                createKind = nil
            }
            .disabled(newItemName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Cancel", role: .cancel) { createKind = nil }
        }
    }

    private func finish() async {
        await store.refreshAfterTerminal(repository: repo.lastPathComponent)
        await reload?()
    }

    private func createItem(kind: CreateKind, name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        importing = true
        let repo = repo, directory = directory
        let isDirectory = (kind == .folder)
        Task {
            do {
                try await Task.detached(priority: .userInitiated) {
                    let access = try WorktreeLink.beginForFileRestore(repoName: repo.lastPathComponent)
                    defer { access?.stop() }
                    let workRoot = access?.url ?? repo
                    let root = repo.deletingLastPathComponent()
                    let parentID = WorkingTree.identifier(repo: repo.lastPathComponent, relative: directory)
                    _ = try WorkingTree.create(
                        root: root,
                        parentIdentifier: parentID,
                        name: trimmed,
                        isDirectory: isDirectory,
                        contents: isDirectory ? nil : Data(),
                        workRoot: workRoot
                    )
                }.value
                await finish()
            } catch { importError = error.localizedDescription }
            importing = false
        }
    }

    private func paste(_ clipboard: RepoStore.FileClipboard) {
        importing = true
        let repo = repo, directory = directory
        Task {
            do {
                try await WorkingTreeClipboard.paste(clipboard, to: directory, repo: repo)
                if clipboard.move { store.fileClipboard = nil }
                await finish()
            } catch { importError = error.localizedDescription }
            importing = false
        }
    }

    private func importFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        importing = true
        Task {
            var failures: [String] = []
            for url in urls {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                do {
                    try await Task.detached(priority: .userInitiated) {
                        var coordinationError: NSError?
                        var result: Result<Void, Error>?
                        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordinationError) { source in
                            result = Result { try GitClient.importWorkFile(at: repo, directory: directory, source: source, name: url.lastPathComponent) }
                        }
                        if let coordinationError { throw coordinationError }
                        guard let result else { throw GitFailure.message(String(localized: "Could not import this file.")) }
                        try result.get()
                    }.value
                } catch { failures.append("\(url.lastPathComponent): \(error.localizedDescription)") }
            }
            importing = false
            await finish()
            if !failures.isEmpty { importError = failures.joined(separator: "\n") }
        }
    }

    private func importTemporary(_ url: URL, name: String) {
        importing = true
        Task {
            defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()); importing = false }
            do {
                try await Task.detached(priority: .userInitiated) {
                    try GitClient.importWorkFile(at: repo, directory: directory, source: url, name: name)
                }.value
                await finish()
            } catch { importError = error.localizedDescription }
        }
    }
}

private struct RepositoryPhotoPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let imported: (URL, String) -> Void
    let failed: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = PHPickerConfiguration()
        configuration.filter = .any(of: [.images, .videos])
        configuration.selectionLimit = 1
        configuration.preferredAssetRepresentationMode = .current
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: RepositoryPhotoPicker
        init(parent: RepositoryPhotoPicker) { self.parent = parent }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.dismiss()
            guard let provider = results.first?.itemProvider,
                  let type = provider.registeredTypeIdentifiers.first(where: { UTType($0)?.conforms(to: .image) == true || UTType($0)?.conforms(to: .movie) == true }) else { return }
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, error in
                guard let url else {
                    DispatchQueue.main.async { self.parent.failed(error?.localizedDescription ?? String(localized: "Could not import this file.")) }
                    return
                }
                let suggested = provider.suggestedName.map { ($0 as NSString).lastPathComponent } ?? url.lastPathComponent
                let name = (suggested as NSString).pathExtension.isEmpty && !url.pathExtension.isEmpty
                    ? suggested + "." + url.pathExtension : suggested
                let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    let copy = folder.appendingPathComponent(name)
                    try FileManager.default.copyItem(at: url, to: copy)
                    DispatchQueue.main.async { self.parent.imported(copy, name) }
                } catch {
                    try? FileManager.default.removeItem(at: folder)
                    DispatchQueue.main.async { self.parent.failed(error.localizedDescription) }
                }
            }
        }
    }
}

private struct RepositoryCameraPicker: UIViewControllerRepresentable {
    @Environment(\.dismiss) private var dismiss
    let imported: (URL, String) -> Void
    let failed: (String) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.mediaTypes = [UTType.image.identifier, UTType.movie.identifier]
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: RepositoryCameraPicker
        init(parent: RepositoryCameraPicker) { self.parent = parent }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.dismiss() }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
            do {
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                let name: String
                let target: URL
                if let video = info[.mediaURL] as? URL {
                    name = "Video-\(UUID().uuidString)." + (video.pathExtension.isEmpty ? "mov" : video.pathExtension)
                    target = folder.appendingPathComponent(name)
                    try FileManager.default.copyItem(at: video, to: target)
                } else if let photo = info[.originalImage] as? UIImage, let data = photo.jpegData(compressionQuality: 0.95) {
                    name = "Photo-\(UUID().uuidString).jpg"
                    target = folder.appendingPathComponent(name)
                    try data.write(to: target)
                } else { throw CocoaError(.fileReadUnknown) }
                parent.dismiss()
                parent.imported(target, name)
            } catch {
                try? FileManager.default.removeItem(at: folder)
                parent.dismiss()
                parent.failed(error.localizedDescription)
            }
        }
    }
}

private struct CommitRefChip: View {
    enum Kind {
        case head
        case local
        case remote
        case tag
        case more
    }

    let text: String
    let kind: Kind

    var body: some View {
        HStack(spacing: 2) {
            if kind == .tag {
                Image(systemName: "tag.fill").font(.system(size: 8))
            }
            Text(text)
        }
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
        case .remote, .tag, .more: return .secondary
        }
    }

    private var background: Color {
        switch kind {
        case .head: return Color("AccentColor")
        case .local: return Color("AccentColor").opacity(0.14)
        case .remote, .tag, .more: return Color(.secondarySystemFill)
        }
    }
}

struct DiffTextView: UIViewRepresentable {
    let text: String
    var wrapLines: Bool = true
    var assumeInPatch: Bool = false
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
        applyWrap(to: view)
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            view.bottomEdgeEffect.isHidden = true
        }
#endif
        let font = Self.font(for: dynamicTypeSize)
        view.font = font
        view.attributedText = DiffStyler.attributed(text, font: font, assumeInPatch: assumeInPatch)
        return view
    }

    func updateUIView(_ view: UITextView, context: Context) {
        applyWrap(to: view)
        let font = Self.font(for: dynamicTypeSize)
        if view.attributedText.string != text || view.font?.pointSize != font.pointSize {
            view.font = font
            view.attributedText = DiffStyler.attributed(text, font: font, assumeInPatch: assumeInPatch)
        }
    }

    private func applyWrap(to view: UITextView) {
        let wrapChanged = view.textContainer.widthTracksTextView != wrapLines
        view.textContainer.widthTracksTextView = wrapLines
        if wrapLines {
            let inset = view.textContainerInset.left + view.textContainerInset.right
            let targetWidth = max(view.bounds.width - inset, 1)
            view.textContainer.size = CGSize(width: targetWidth, height: CGFloat.greatestFiniteMagnitude)
            view.alwaysBounceHorizontal = false
        } else {
            view.textContainer.size = CGSize(width: 100_000, height: CGFloat.greatestFiniteMagnitude)
            view.alwaysBounceHorizontal = true
        }
        if wrapChanged {
            view.layoutManager.ensureLayout(for: view.textContainer)
            view.setNeedsLayout()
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
    static func attributed(_ text: String, font: UIFont, assumeInPatch: Bool = false) -> NSAttributedString {
        let result = NSMutableAttributedString(
            string: text,
            attributes: [
                .font: font,
                .foregroundColor: UIColor.label,
            ]
        )
        let ns = text as NSString
        var location = 0
        var inPatch = assumeInPatch
        while location < ns.length {
            let lineRange = ns.lineRange(for: NSRange(location: location, length: 0))
            let line = ns.substring(with: lineRange).trimmingCharacters(in: .newlines)
            if line.hasPrefix("diff --git ")
                || line.hasPrefix("diff --cc ")
                || line.hasPrefix("diff --combined ")
                || line.hasPrefix("@@") {
                inPatch = true
            }
            guard inPatch else {
                location = NSMaxRange(lineRange)
                continue
            }

            var color: UIColor?
            var background: UIColor?
            var bold = false
            if line.hasPrefix("@@") {
                color = .systemBlue
                background = UIColor.systemBlue.withAlphaComponent(0.10)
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
                background = UIColor.systemGreen.withAlphaComponent(0.12)
            } else if line.hasPrefix("-") {
                color = .systemRed
                background = UIColor.systemRed.withAlphaComponent(0.12)
            } else if line.hasPrefix("\\ No newline ") {
                color = .secondaryLabel
            }

            if let color {
                result.addAttribute(.foregroundColor, value: color, range: lineRange)
            }
            if let background {
                result.addAttribute(.backgroundColor, value: background, range: lineRange)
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
    let hasConflicts: Bool
    let onLink: () -> Void
    let isLoading: Bool

    @State private var newBranch = ""
    @State private var mergeTarget = ""
    @State private var rebaseTarget = ""
    @State private var cherryPickCommit = ""
    @State private var confirmUnlink = false
    @State private var remoteName = ""
    @State private var remoteURL = ""
    @State private var confirmReset = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    if hasConflicts {
                        NavigationLink { ConflictResolutionPage(name: name) } label: {
                            Label("Resolve conflicts", systemImage: "exclamationmark.triangle")
                                .foregroundStyle(.orange)
                        }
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
    let originalPath: String?
    @State private var scope: GitClient.DiffScope
    @State private var images: ImageComparison?
    @State private var rawText: String
    @State private var error: String?
    @State private var isLoading: Bool
    @State private var hideHeader = true
    @State private var wrapLines = true

    init(repo: URL, path: String? = nil, originalPath: String? = nil, scope: GitClient.DiffScope = .worktree) {
        self.repo = repo
        self.path = path
        self.originalPath = originalPath
        _scope = State(initialValue: scope)
        _rawText = State(initialValue: "")
        _isLoading = State(initialValue: true)
    }

    private var formatted: DiffFormatting.Result {
        DiffFormatting.process(rawText, hideHeader: path != nil && hideHeader)
    }

    var body: some View {
        let processed = formatted
        DiffPanelLayout {
            VStack(spacing: 6) {
                DiffScopePicker(scope: $scope).padding(.horizontal)
                if processed.truncated {
                    Label("Diff truncated at 80,000 characters", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal)
                }
            }
        } content: {
            if isLoading { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            else if let error { Text(error).padding() }
            else if let images {
                ImageComparisonView(comparison: images,
                                    beforeTitle: scope == .worktree ? "Index" : "HEAD",
                                    afterTitle: scope == .staged ? "Index" : "Working Tree")
            }
            else if processed.text.isEmpty { Text("No changes").foregroundStyle(.secondary).padding() }
            else {
                DiffTextView(text: processed.text, wrapLines: wrapLines, assumeInPatch: path != nil && hideHeader)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle(path ?? String(localized: "Diff"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let path {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(scope == .worktree ? String(localized: "Stage") : String(localized: "Unstage")) {
                        let entry = StatusEntry(
                            path: path,
                            staged: scope == .staged,
                            unstaged: scope == .worktree,
                            untracked: false,
                            originalPath: originalPath
                        )
                        if scope == .worktree {
                            store.stage(name: repo.lastPathComponent, entry: entry)
                            scope = .staged
                        } else {
                            store.unstage(name: repo.lastPathComponent, entry: entry)
                            scope = .worktree
                        }
                    }
                    .disabled(store.isBusy || isLoading || (processed.text.isEmpty && images == nil))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Toggle("Wrap Lines", isOn: $wrapLines)
                    if path != nil && processed.hasCollapsibleHeader {
                        Toggle("Show Diff Header", isOn: Binding(get: { !hideHeader }, set: { hideHeader = !$0 }))
                    }
                } label: {
                    Label("Display Options", systemImage: "text.alignleft")
                }
            }
        }
        .task(id: "\(scope.rawValue):\(store.revision)") {
            let revision = store.revision
            let repo = repo
            let path = path
            let selectedScope = scope
            let originalPath = originalPath
            images = nil
            if let cached = RenderedGitCache.diff(repo: repo, path: path, scope: selectedScope.rawValue, revision: revision) {
                rawText = cached
                error = nil
                isLoading = path != nil
            } else {
                rawText = ""
                error = nil
                isLoading = true
            }
            let token = PreviewCancellation()
            do {
                let (value, comparison) = try await withTaskCancellationHandler {
                    try await Task.detached(priority: .userInitiated) {
                        let value = try GitClient.diff(at: repo, scope: selectedScope, path: path)
                        let comparison: ImageComparison?
                        if let path, !value.isEmpty {
                            comparison = try? GitClient.worktreeImageComparison(at: repo, scope: selectedScope,
                                                                                path: path, originalPath: originalPath, token: token)
                        } else {
                            comparison = nil
                        }
                        return (value, comparison)
                    }.value
                } onCancel: {
                    token.cancel()
                }
                guard !Task.isCancelled else { return }
                images = comparison
                let bounded = value.count > 80_001 ? String(value.prefix(80_001)) : value
                rawText = bounded
                error = nil
                RenderedGitCache.storeDiff(bounded, repo: repo, path: path, scope: selectedScope.rawValue, revision: revision)
            } catch {
                guard !Task.isCancelled else { return }
                rawText = ""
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
