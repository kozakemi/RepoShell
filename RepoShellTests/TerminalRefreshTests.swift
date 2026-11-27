import Foundation
import XCTest
@testable import RepoShell

@MainActor final class TerminalRefreshTests: XCTestCase {
    func testShellCompletionInvalidatesPageRevisionAndCachedHeaderThenRefreshesSummary() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let name = "terminal-refresh-" + UUID().uuidString
        defer { RepoDetailCache.remove(name) }
        try GitClient.initialize(name: name, root: root)
        let repo = root.appendingPathComponent(name)
        try Data("created in shell".utf8).write(to: repo.appendingPathComponent("new.txt"))
        let store = RepoStore(root: root, reloadOnStart: false)
        var stale = RepoDetailSnapshot(); stale.branch = "stale"
        RepoDetailCache.save(stale, for: name)
        let before = store.revision
        await store.refreshAfterTerminal(repository: name)
        XCTAssertEqual(store.revision, before + 1, "FileBrowser's persistent page must reload")
        XCTAssertNil(RepoDetailCache.load(name))
        XCTAssertTrue(try XCTUnwrap(store.repos.first { $0.name == name }).isDirty)
    }

    func testOlderSnapshotsStillDecodeAndHistoryFiltersStaySeparate() throws {
        var snapshot = RepoDetailSnapshot()
        snapshot.branch = "main"
        snapshot.history = [CommitInfo(id: "abc", summary: "s", author: "a", date: .now, parents: [])]
        snapshot.allBranches = true
        let data = try JSONEncoder().encode(snapshot)
        var object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        object.removeValue(forKey: "histories")
        object.removeValue(forKey: "statusLoaded")
        object.removeValue(forKey: "rootEntries")
        let legacy = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(RepoDetailSnapshot.self, from: legacy)
        XCTAssertEqual(decoded.history.first?.id, "abc")
        XCTAssertEqual(decoded.histories[RepoDetailCache.allHistoryKey]?.first?.id, "abc")
        XCTAssertFalse(decoded.statusLoaded)
        XCTAssertNil(decoded.rootEntries)
        // A cached page belongs to one checked-out branch, so switching branches can never reuse it.
        XCTAssertEqual(RepoDetailCache.currentHistoryKey(branch: "main", detachedOID: nil), "branch:main")
        XCTAssertNotEqual(RepoDetailCache.currentHistoryKey(branch: "main", detachedOID: nil),
                          RepoDetailCache.currentHistoryKey(branch: "feature", detachedOID: nil))
        XCTAssertEqual(RepoDetailCache.currentHistoryKey(branch: "main", detachedOID: "abc"), "detached:abc")
        XCTAssertNoThrow(try TerminalRuntime.endingSession(forRepo: "missing-" + UUID().uuidString) {})
    }

    func testLinkedWorkspaceCachePreservesStructuredLocationAndReadsOlderSnapshots() throws {
        let legacy = Data(#"{"linkedFolder":"Selected folder/project"}"#.utf8)
        var snapshot = try JSONDecoder().decode(RepoDetailSnapshot.self, from: legacy)
        XCTAssertEqual(snapshot.linkedFolder, .init(path: nil, subfolder: nil))

        snapshot.linkedFolder = .init(path: nil, subfolder: "project")
        let data = try JSONEncoder().encode(snapshot)
        XCTAssertEqual(try JSONDecoder().decode(RepoDetailSnapshot.self, from: data).linkedFolder, snapshot.linkedFolder)
    }

    func testParkingShellInvalidatesMutablePreviewsAndFileListRevision() {
        let name = "park-" + UUID().uuidString
        let store = RepoStore(root: FileManager.default.temporaryDirectory, reloadOnStart: false)
        let repo = store.repoURL(name)
        defer { RepoDetailCache.remove(name); RenderedGitCache.remove(repo: repo) }
        var snapshot = RepoDetailSnapshot()
        snapshot.rootEntries = []
        RepoDetailCache.save(snapshot, for: name)
        let revision = store.revision
        RenderedGitCache.storeDiff("stale", repo: repo, path: nil, scope: "worktree", revision: revision)
        RenderedGitCache.storeCommit("immutable", repo: repo, oid: "oid")
        store.invalidateTerminalViews(repository: name)
        XCTAssertEqual(store.revision, revision + 1)
        XCTAssertNil(RepoDetailCache.load(name))
        XCTAssertNil(RenderedGitCache.diff(repo: repo, path: nil, scope: "worktree", revision: revision))
        XCTAssertEqual(RenderedGitCache.commit(repo: repo, oid: "oid"), "immutable")
    }
}
