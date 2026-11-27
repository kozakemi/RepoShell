import Foundation
import XCTest
#if !HOST_POLICY_TEST
@testable import RepoShell
#endif

final class RenderedGitCacheTests: XCTestCase {
    func testEvictsLeastRecentlyReadEntryAndCountsUTF8Bytes() {
        var cache = BoundedTextCache<String>(maximumCost: 10, maximumCount: 2)
        cache.insert("汉", for: "a")
        cache.insert("1234", for: "b")
        XCTAssertEqual(cache.cost, 7)
        XCTAssertEqual(cache.value(for: "a"), "汉")
        cache.insert("12345", for: "c")
        XCTAssertNil(cache.value(for: "b"))
        XCTAssertEqual(cache.count, 2)
        XCTAssertEqual(cache.cost, 8)
        cache.insert("01234567890", for: "large")
        XCTAssertNil(cache.value(for: "large"))
        cache.insert("1", for: "a")
        XCTAssertEqual(cache.cost, 6)
    }

    func testMutableDiffsAreVersionedAndInvalidationPreservesCommitObjects() {
        let repo = URL(fileURLWithPath: "/offline/repo"), other = URL(fileURLWithPath: "/offline/other")
        defer { RenderedGitCache.removeAll() }
        RenderedGitCache.storeDiff("old", repo: repo, path: "file", scope: "worktree", revision: 1)
        RenderedGitCache.storeDiff("other", repo: other, path: "file", scope: "worktree", revision: 1)
        RenderedGitCache.storeCommit("immutable", repo: repo, oid: "oid")
        XCTAssertNil(RenderedGitCache.diff(repo: repo, path: "file", scope: "worktree", revision: 2))
        RenderedGitCache.invalidateDiffs(repo: repo)
        XCTAssertNil(RenderedGitCache.diff(repo: repo, path: "file", scope: "worktree", revision: 1))
        XCTAssertEqual(RenderedGitCache.commit(repo: repo, oid: "oid"), "immutable")
        XCTAssertEqual(RenderedGitCache.diff(repo: other, path: "file", scope: "worktree", revision: 1), "other")
        RenderedGitCache.remove(repo: repo)
        XCTAssertNil(RenderedGitCache.commit(repo: repo, oid: "oid"))
        RenderedGitCache.removeAll()
        XCTAssertNil(RenderedGitCache.diff(repo: other, path: "file", scope: "worktree", revision: 1))
    }

    func testRepeatedBrowsingStaysWithinTheCacheBudget() {
        var cache = BoundedTextCache<Int>(maximumCost: 1024, maximumCount: 5)
        for index in 0..<1000 {
            cache.insert(String(repeating: "x", count: 300), for: index)
            XCTAssertLessThanOrEqual(cache.cost, 1024)
            XCTAssertLessThanOrEqual(cache.count, 5)
        }
        cache.removeAll()
        XCTAssertEqual(cache.cost, 0)
        XCTAssertEqual(cache.count, 0)
    }
}
