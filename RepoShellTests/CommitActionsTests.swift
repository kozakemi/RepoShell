import XCTest
@testable import RepoShell

final class CommitActionsTests: XCTestCase {
    private struct Fixture { var repo: URL; var first: String; var second: String }

    private func write(_ text: String, _ repo: URL) throws {
        try text.write(to: repo.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
    }
    private func read(_ repo: URL) throws -> String {
        try String(contentsOf: repo.appendingPathComponent("a.txt"), encoding: .utf8)
    }
    private func commit(_ repo: URL, _ message: String) throws -> String {
        try GitClient.stageAll(at: repo)
        try GitClient.commit(at: repo, message: message, name: "Action Test", email: "action@example.invalid")
        return try GitClient.history(at: repo, limit: 1)[0].id
    }

    private func fixture() throws -> Fixture {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let name = "actions-" + UUID().uuidString
        try GitClient.initialize(name: name, root: root)
        let repo = root.appendingPathComponent(name)
        addTeardownBlock { try? FileManager.default.removeItem(at: root); WorktreeLink.remove(repoName: name) }
        try write("one\n", repo)
        let first = try commit(repo, "first")
        try write("two\n", repo)
        let second = try commit(repo, "second")
        return Fixture(repo: repo, first: first, second: second)
    }

    func testBranchFromAnOlderCommitDoesNotMoveHeadUnlessAskedTo() throws {
        let f = try fixture()
        try GitClient.createBranch(at: f.repo, name: "old", checkout: false, startingAt: f.first)
        let header = try GitClient.header(at: f.repo)
        XCTAssertEqual(header.branches.first { $0.name == "old" && !$0.isRemote }?.target, f.first)
        XCTAssertEqual(header.branch, "master", "Creating without checkout must stay on the current branch")
        XCTAssertEqual(try read(f.repo), "two\n")

        try GitClient.createBranch(at: f.repo, name: "old-checked-out", checkout: true, startingAt: f.first)
        XCTAssertEqual(try GitClient.header(at: f.repo).branch, "old-checked-out")
        XCTAssertEqual(try read(f.repo), "one\n", "The working folder must match the commit the branch starts at")
    }

    func testBranchFromACommitRejectsBadInput() throws {
        let f = try fixture()
        XCTAssertThrowsError(try GitClient.createBranch(at: f.repo, name: "x", checkout: false, startingAt: "not-an-oid"))
        XCTAssertThrowsError(try GitClient.createBranch(at: f.repo, name: "x", checkout: false, startingAt: String(repeating: "0", count: 40)))
        XCTAssertThrowsError(try GitClient.createBranch(at: f.repo, name: "bad name", checkout: false, startingAt: f.first))
        XCTAssertThrowsError(try GitClient.createBranch(at: f.repo, name: "master", checkout: false, startingAt: f.first), "An existing branch must not be overwritten")
        XCTAssertFalse(try GitClient.header(at: f.repo).branches.contains { $0.name == "x" })
    }

    func testCheckoutCommitDetachesHeadAndRestoresFiles() throws {
        let f = try fixture()
        try GitClient.checkoutCommit(at: f.repo, commit: f.first)
        XCTAssertEqual(try GitClient.header(at: f.repo).detachedOID, f.first)
        XCTAssertEqual(try read(f.repo), "one\n")
        // Back on the branch tip, nothing was lost.
        try GitClient.checkout(at: f.repo, branch: "master")
        XCTAssertNil(try GitClient.header(at: f.repo).detachedOID)
        XCTAssertEqual(try read(f.repo), "two\n")
    }

    func testCheckoutCommitRefusesUncommittedChangesAndBadInput() throws {
        let f = try fixture()
        try write("unsaved\n", f.repo)
        XCTAssertThrowsError(try GitClient.checkoutCommit(at: f.repo, commit: f.first))
        XCTAssertEqual(try read(f.repo), "unsaved\n", "A refused checkout must leave the edit alone")
        XCTAssertNil(try GitClient.header(at: f.repo).detachedOID)
        XCTAssertThrowsError(try GitClient.checkoutCommit(at: f.repo, commit: "nope"))
        XCTAssertThrowsError(try GitClient.checkoutCommit(at: f.repo, commit: String(repeating: "0", count: 40)))
    }
}
