import Foundation

struct RepoDetailSnapshot: Codable {
    var branch = ""
    var detachedOID: String?
    var origin = ""
    var linkedFolder: WorktreeLink.Location?
    var upstream: String?
    var branches: [BranchInfo] = []
    var remotes: [RemoteInfo] = []
    var history: [CommitInfo] = []
    var changes: [StatusEntry] = []
    var statusText = ""
    var sync: SyncCounts?
    /// Set only after a status read finishes. An empty status can then stay on screen.
    var statusLoaded = false
    var allBranches = true
    var selectedBranch: String?
    /// History pages keyed by `RepoDetailCache.historyKey`. Missing keys are not loaded yet.
    var histories: [String: [CommitInfo]] = [:]
    /// Nil until the root file list has been read. An empty array is a real empty folder.
    var rootEntries: [WorkEntry]?
    var savedAt = Date()

    private enum CodingKeys: String, CodingKey {
        case branch, detachedOID, origin, linkedFolder, upstream, branches, remotes
        case linkedFolderLocation
        case history, changes, statusText, sync, statusLoaded, allBranches, selectedBranch
        case histories, rootEntries, savedAt
    }

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        branch = try values.decodeIfPresent(String.self, forKey: .branch) ?? ""
        detachedOID = try values.decodeIfPresent(String.self, forKey: .detachedOID)
        origin = try values.decodeIfPresent(String.self, forKey: .origin) ?? ""
        linkedFolder = try values.decodeIfPresent(WorktreeLink.Location.self, forKey: .linkedFolderLocation)
        if linkedFolder == nil, try values.decodeIfPresent(String.self, forKey: .linkedFolder) != nil {
            // Older snapshots contain rendered text. Refresh the path and child name from the bookmark.
            linkedFolder = WorktreeLink.Location(path: nil, subfolder: nil)
        }
        upstream = try values.decodeIfPresent(String.self, forKey: .upstream)
        branches = try values.decodeIfPresent([BranchInfo].self, forKey: .branches) ?? []
        remotes = try values.decodeIfPresent([RemoteInfo].self, forKey: .remotes) ?? []
        history = try values.decodeIfPresent([CommitInfo].self, forKey: .history) ?? []
        changes = try values.decodeIfPresent([StatusEntry].self, forKey: .changes) ?? []
        statusText = try values.decodeIfPresent(String.self, forKey: .statusText) ?? ""
        sync = try values.decodeIfPresent(SyncCounts.self, forKey: .sync)
        statusLoaded = try values.decodeIfPresent(Bool.self, forKey: .statusLoaded) ?? false
        allBranches = try values.decodeIfPresent(Bool.self, forKey: .allBranches) ?? true
        selectedBranch = try values.decodeIfPresent(String.self, forKey: .selectedBranch)
        histories = try values.decodeIfPresent([String: [CommitInfo]].self, forKey: .histories) ?? [:]
        rootEntries = try values.decodeIfPresent([WorkEntry].self, forKey: .rootEntries)
        savedAt = try values.decodeIfPresent(Date.self, forKey: .savedAt) ?? Date()
        if histories[RepoDetailCache.allHistoryKey] == nil, !history.isEmpty, allBranches, selectedBranch == nil {
            histories[RepoDetailCache.allHistoryKey] = history
        }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(branch, forKey: .branch)
        try values.encodeIfPresent(detachedOID, forKey: .detachedOID)
        try values.encode(origin, forKey: .origin)
        try values.encodeIfPresent(linkedFolder, forKey: .linkedFolderLocation)
        try values.encodeIfPresent(upstream, forKey: .upstream)
        try values.encode(branches, forKey: .branches)
        try values.encode(remotes, forKey: .remotes)
        try values.encode(history, forKey: .history)
        try values.encode(changes, forKey: .changes)
        try values.encode(statusText, forKey: .statusText)
        try values.encodeIfPresent(sync, forKey: .sync)
        try values.encode(statusLoaded, forKey: .statusLoaded)
        try values.encode(allBranches, forKey: .allBranches)
        try values.encodeIfPresent(selectedBranch, forKey: .selectedBranch)
        try values.encode(histories, forKey: .histories)
        try values.encodeIfPresent(rootEntries, forKey: .rootEntries)
        try values.encode(savedAt, forKey: .savedAt)
    }
}

enum RepoDetailCache {
    static let allHistoryKey = "all"
    private static let prefix = "reposhell.detailCache.v1."

    /// The Commits tab lists only what is checked out. The key carries the branch (or the detached
    /// commit) so a page cached for one branch is never shown after switching to another.
    static func currentHistoryKey(branch: String, detachedOID: String?) -> String {
        if let detachedOID, !detachedOID.isEmpty { return "detached:" + detachedOID }
        return "branch:" + branch
    }

    static func load(_ repoName: String) -> RepoDetailSnapshot? {
        guard let data = UserDefaults.standard.data(forKey: prefix + repoName) else { return nil }
        return try? JSONDecoder().decode(RepoDetailSnapshot.self, from: data)
    }

    static func save(_ snapshot: RepoDetailSnapshot, for repoName: String) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        UserDefaults.standard.set(data, forKey: prefix + repoName)
    }

    static func remove(_ repoName: String) {
        UserDefaults.standard.removeObject(forKey: prefix + repoName)
    }
}
