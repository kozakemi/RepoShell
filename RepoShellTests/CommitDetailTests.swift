import XCTest
import SwiftUI
import Clibgit2
@testable import RepoShell

final class CommitDetailTests: XCTestCase {
    private struct Fixture {
        var repo: URL
        var first: CommitInfo
        var second: CommitInfo
    }

    private func write(_ text: String, _ repo: URL, path: String) throws {
        try text.write(to: repo.appendingPathComponent(path), atomically: true, encoding: .utf8)
    }

    private func commit(_ repo: URL, _ message: String) throws -> CommitInfo {
        try GitClient.stageAll(at: repo)
        try GitClient.commit(at: repo, message: message, name: "Detail Test", email: "detail@example.invalid")
        return try GitClient.history(at: repo, limit: 1)[0]
    }

    /// first: a.txt. second: a.txt edited (-1 +3), c.txt added (+1), blob.bin added.
    private func fixture() throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let name = "detail-" + UUID().uuidString
        try GitClient.initialize(name: name, root: root)
        let repo = root.appendingPathComponent(name)
        addTeardownBlock { try? FileManager.default.removeItem(at: root); WorktreeLink.remove(repoName: name) }
        try write("one\ntwo\nthree\n", repo, path: "a.txt")
        let first = try commit(repo, "first commit")
        try write("one\nTWO\nthree\nfour\nfive\n", repo, path: "a.txt")
        try write("x\n", repo, path: "c.txt")
        try Data([0, 1, 2, 0, 255]).write(to: repo.appendingPathComponent("blob.bin"))
        let second = try commit(repo, "second commit\n\nbody line one\nbody line two")
        return Fixture(repo: repo, first: first, second: second)
    }

    private func endpoint(_ info: CommitInfo) -> ComparisonEndpoint {
        ComparisonEndpoint(oid: info.id, input: info.id, source: .oidPrefix,
                           summary: info.summary, author: info.author, date: info.date)
    }

    private func withRepo<T>(_ url: URL, _ body: (OpaquePointer) throws -> T) throws -> T {
        var repo: OpaquePointer?
        XCTAssertEqual(git_repository_open(&repo, url.path), 0)
        let opened = try XCTUnwrap(repo)
        defer { git_repository_free(opened) }
        return try body(opened)
    }

    func testOverviewReturnsFullMessageAndParentsWithTheirOwnParents() throws {
        let f = try fixture()
        let overview = try GitClient.commitOverview(at: f.repo, commit: f.second.id)
        XCTAssertEqual(overview.commit.summary, "second commit")
        XCTAssertTrue(overview.message.contains("body line two"))
        XCTAssertEqual(overview.commit.parents, [f.first.id])
        XCTAssertEqual(overview.parents.map(\.id), [f.first.id])
        XCTAssertEqual(overview.parents[0].summary, "first commit")
        XCTAssertEqual(overview.parents[0].parents, [], "A parent must carry its own parent IDs to open its own page")

        let root = try GitClient.commitOverview(at: f.repo, commit: f.first.id)
        XCTAssertTrue(root.parents.isEmpty)
        XCTAssertThrowsError(try GitClient.commitOverview(at: f.repo, commit: "not-an-oid"))
    }

    func testFileStatsCountAddedAndRemovedLinesAndFlagBinary() throws {
        let f = try fixture()
        let comparison = CommitComparison(base: endpoint(f.first), target: endpoint(f.second))
        let stats = try GitClient.commitFileStats(at: f.repo, comparison: comparison)
        XCTAssertEqual(stats["a.txt"], CommitFileStat(insertions: 3, deletions: 1, binary: false))
        XCTAssertEqual(stats["c.txt"], CommitFileStat(insertions: 1, deletions: 0, binary: false))
        XCTAssertEqual(try XCTUnwrap(stats["blob.bin"]).binary, true)

        // Every counted path must be one the file list can look up by `ComparisonFile.path`.
        let files = try GitClient.comparisonFiles(at: f.repo, comparison: comparison).files
        XCTAssertEqual(Set(files.map(\.path)), Set(stats.keys))
    }

    func testFileStatsRespectTheFileCap() throws {
        let f = try fixture()
        let comparison = CommitComparison(base: endpoint(f.first), target: endpoint(f.second))
        XCTAssertEqual(try GitClient.commitFileStats(at: f.repo, comparison: comparison, maximumFiles: 1).count, 1)
        let token = SearchCancellation()
        token.cancel()
        XCTAssertThrowsError(try GitClient.commitFileStats(at: f.repo, comparison: comparison, cancellation: token))
    }

    func testTagsGroupByPeeledCommitAndSkipNothingReachable() throws {
        let f = try fixture()
        try withRepo(f.repo) { raw in
            var target = git_oid(), object: OpaquePointer?, result = git_oid()
            XCTAssertEqual(git_oid_fromstr(&target, f.second.id), 0)
            XCTAssertEqual(git_object_lookup(&object, raw, &target, GIT_OBJECT_COMMIT), 0)
            defer { git_object_free(object) }
            XCTAssertEqual(git_tag_create_lightweight(&result, raw, "v1", object, 0), 0)
            var signature: UnsafeMutablePointer<git_signature>?
            XCTAssertEqual(git_signature_now(&signature, "Tagger", "tagger@example.invalid"), 0)
            defer { git_signature_free(signature) }
            XCTAssertEqual(git_tag_create(&result, raw, "release/2", object, signature, "notes\n", 0), 0)
        }
        let tags = try GitClient.commitTags(at: f.repo)
        XCTAssertEqual(tags[f.second.id], ["release/2", "v1"], "An annotated tag must be peeled to its commit")
        XCTAssertNil(tags[f.first.id])
    }

    func testRelativeDateOnlyForTheLastWeek() {
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let recent = CommitHistoryLabel<EmptyView>.when(now.addingTimeInterval(-3 * 3600), now: now)
        let old = CommitHistoryLabel<EmptyView>.when(now.addingTimeInterval(-30 * 24 * 3600), now: now)
        XCTAssertNotEqual(recent, old)
        XCTAssertFalse(old.contains(":"), "Older commits show a calendar date without a time")
    }

    func testCommitDetailSummaryTotals() {
        XCTAssertEqual(CommitDetailSummary.totals(from: [:]).insertions, 0)
        XCTAssertEqual(CommitDetailSummary.totals(from: [:]).deletions, 0)

        let stats: [String: CommitFileStat] = [
            "a.txt": CommitFileStat(insertions: 3, deletions: 1, binary: false),
            "c.txt": CommitFileStat(insertions: 10, deletions: 4, binary: false),
            "blob.bin": CommitFileStat(insertions: 99, deletions: 88, binary: true)
        ]
        let totals = CommitDetailSummary.totals(from: stats)
        XCTAssertEqual(totals.insertions, 13)
        XCTAssertEqual(totals.deletions, 5)
    }

    func testCommitDetailSummaryFilteredFiles() {
        func makeFile(_ path: String, oldPath: String? = nil, change: ComparisonChangeKind = .modified) -> ComparisonFile {
            ComparisonFile(
                baseOID: "0000000000000000000000000000000000000001",
                targetOID: "0000000000000000000000000000000000000002",
                change: change,
                oldPath: oldPath,
                newPath: path,
                oldMode: nil,
                newMode: nil,
                oldOID: nil,
                newOID: nil,
                oldSize: nil,
                newSize: nil,
                oldContent: .unknown,
                newContent: .unknown,
                similarity: nil
            )
        }

        let files = [
            makeFile("Sources/App/CommitDetailView.swift"),
            makeFile("Sources/App/RepoDetailView.swift"),
            makeFile("Tests/CommitDetailTests.swift"),
            makeFile("Docs/new-name.md", oldPath: "Docs/legacy-guide.md", change: .renamed)
        ]

        XCTAssertEqual(CommitDetailSummary.filteredFiles(files, query: ""), files)
        XCTAssertEqual(CommitDetailSummary.filteredFiles(files, query: "   \n "), files)

        XCTAssertEqual(
            CommitDetailSummary.filteredFiles(files, query: "commitdetail").map(\.path),
            ["Sources/App/CommitDetailView.swift", "Tests/CommitDetailTests.swift"]
        )
        XCTAssertEqual(
            CommitDetailSummary.filteredFiles(files, query: "legacy").map(\.path),
            ["Docs/new-name.md"]
        )
        XCTAssertTrue(CommitDetailSummary.filteredFiles(files, query: "no-such-file").isEmpty)
    }
}
