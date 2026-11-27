import UIKit
import XCTest
@testable import RepoShell

@MainActor final class CommitClipboardTests: XCTestCase {
    func testMessageCopyKeepsFullBodyAndTheSelectedCommitAfterHeadMoves() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        try GitClient.initialize(name: "message", root: root)
        let repo = root.appendingPathComponent("message"), file = repo.appendingPathComponent("note.txt")
        try Data("first".utf8).write(to: file)
        try GitClient.stageAll(at: repo)
        let message = "完整提交说明 🚀\n\n正文第一行\n\n第二段：保留空行和 Unicode。"
        try GitClient.commit(at: repo, message: message, name: "QA", email: "qa@example.invalid")
        let oid = try XCTUnwrap(GitClient.history(at: repo).first?.id)
        try Data("second".utf8).write(to: file)
        try GitClient.stageAll(at: repo)
        try GitClient.commit(at: repo, message: "New HEAD", name: "QA", email: "qa@example.invalid")
        let index = try Data(contentsOf: repo.appendingPathComponent(".git/index"))
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        CommitClipboard.copyMessage(try GitClient.commitMessage(at: repo, commit: oid), to: pasteboard)
        XCTAssertEqual(pasteboard.string, message + "\n")
        XCTAssertEqual(try Data(contentsOf: repo.appendingPathComponent(".git/index")), index)
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "second")
        XCTAssertThrowsError(try GitClient.commitMessage(at: repo, commit: String(oid.prefix(7))))
        XCTAssertThrowsError(try GitClient.commitMessage(at: repo, commit: String(repeating: "0", count: 40)))
        XCTAssertEqual(pasteboard.string, message + "\n")
    }

    func testCopiesFullOIDWhenCommitsShareAnAbbreviatedPrefix() {
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        let first = "abcdef0" + String(repeating: "1", count: 33)
        let second = "abcdef0" + String(repeating: "2", count: 33)
        XCTAssertTrue(CommitClipboard.copy(first, to: pasteboard))
        XCTAssertEqual(pasteboard.string, first)
        XCTAssertTrue(CommitClipboard.copy(second, to: pasteboard))
        XCTAssertEqual(pasteboard.string, second)
        XCTAssertEqual(pasteboard.numberOfItems, 1)
        let sha256 = String(repeating: "aF12", count: 16)
        XCTAssertTrue(CommitClipboard.copy(sha256, to: pasteboard))
        XCTAssertEqual(pasteboard.string, sha256)
    }

    func testAbbreviatedOrInvalidOIDCannotReplaceClipboard() {
        let pasteboard = UIPasteboard.withUniqueName()
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        pasteboard.string = "keep"
        for invalid in ["", "abcdef0", "HEAD", String(repeating: "g", count: 40), String(repeating: "a", count: 39) + "\n"] {
            XCTAssertFalse(CommitClipboard.copy(invalid, to: pasteboard))
            XCTAssertEqual(pasteboard.string, "keep")
        }
    }
}
