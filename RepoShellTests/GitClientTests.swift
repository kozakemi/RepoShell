import XCTest
@testable import RepoShell

final class GitClientTests: XCTestCase {
    func testConfiguredInitialBranchAppearsBeforeAnyCommit() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let branches = [GitClient.defaultInitialBranch, "release/next"]
        for (index, branch) in branches.enumerated() {
            let name = "local-\(index)"
            try GitClient.initialize(name: name, root: root, initialBranch: branch)
            let repo = root.appendingPathComponent(name)
            let header = try GitClient.header(at: repo)
            XCTAssertEqual(header.branch, branch)
            XCTAssertEqual(header.branches, [BranchInfo(name: branch, isCurrent: true, isRemote: false, target: nil)])
            XCTAssertEqual(GitClient.summaryMetadata(at: repo).branch, branch)
            XCTAssertTrue(try GitClient.history(at: repo).isEmpty)
        }
        XCTAssertThrowsError(try GitClient.initialize(name: "invalid", root: root, initialBranch: "broken..branch"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: root.appendingPathComponent("invalid").path))
    }

    func testCreatingAndRenamingInitialBranchPreservesStagedFilesUntilFirstCommit() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try GitClient.initialize(name: "empty", root: root)
        let repo = root.appendingPathComponent("empty")
        let original = try GitClient.header(at: repo).branch
        let file = repo.appendingPathComponent("note.txt")
        try "staged text\n".write(to: file, atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: repo)

        XCTAssertThrowsError(try GitClient.createBranch(at: repo, name: "side", checkout: false))
        XCTAssertEqual(try GitClient.header(at: repo).branch, original)
        try GitClient.createBranch(at: repo, name: "feature/first", checkout: true)
        XCTAssertEqual(try GitClient.header(at: repo).branch, "feature/first")
        XCTAssertNil(try GitClient.branches(at: repo).first?.target)
        try GitClient.renameBranch(at: repo, branch: "feature/first", to: "feature/renamed")
        XCTAssertEqual(try GitClient.header(at: repo).branch, "feature/renamed")
        XCTAssertTrue(try GitClient.history(at: repo).isEmpty)
        XCTAssertTrue(try GitClient.status(at: repo).contains { $0.path == "note.txt" && $0.staged })
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "staged text\n")

        try GitClient.commit(at: repo, message: "First commit", name: "Test", email: "test@example.invalid")
        let first = try XCTUnwrap(GitClient.history(at: repo).first)
        XCTAssertTrue(first.parents.isEmpty)
        XCTAssertEqual(try GitClient.branches(at: repo), [
            BranchInfo(name: "feature/renamed", isCurrent: true, isRemote: false, target: first.id),
        ])
    }

    func testCreateAndCloneThroughPrivateDirectoryAlias() throws {
        #if targetEnvironment(simulator)
        // Foundation strips /private from an existing parent, but can keep it
        // for a child that does not exist yet. This matches on-device storage.
        let root = URL(fileURLWithPath: "/private/tmp", isDirectory: true)
            .appendingPathComponent("reposhell-alias-" + UUID().uuidString, isDirectory: true)
        #else
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("reposhell-alias-" + UUID().uuidString, isDirectory: true)
        #endif
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try GitClient.initialize(name: "source", root: root)
        let source = root.appendingPathComponent("source")
        try "alias fixture\n".write(to: source.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: source)
        try GitClient.commit(at: source, message: "fixture", name: "Test", email: "test@example.com")
        try GitClient.clone(url: source.absoluteString, name: "copy", root: root, username: "", secret: "")
        XCTAssertEqual(try GitClient.readText(at: root.appendingPathComponent("copy"), relative: "note.txt"), "alias fixture\n")
        try GitClient.importRepository(from: source, name: "imported", root: root)
        XCTAssertEqual(try GitClient.readText(at: root.appendingPathComponent("imported"), relative: "note.txt"), "alias fixture\n")
        for invalid in ["", "../escape", "nested/repo", "nested\\repo", ".hidden", "bad\0name"] {
            XCTAssertThrowsError(try GitClient.initialize(name: invalid, root: root))
        }
    }

    func testCloneIntoApplicationRepositoryStorage() throws {
        let root = RepoStorage.repositoriesRoot()
        let sourceName = "clone-source-" + UUID().uuidString
        let cloneName = "clone-destination-" + UUID().uuidString
        let source = root.appendingPathComponent(sourceName, isDirectory: true)
        let destination = root.appendingPathComponent(cloneName, isDirectory: true)
        defer {
            try? FileManager.default.removeItem(at: source)
            try? FileManager.default.removeItem(at: destination)
        }
        try GitClient.initialize(name: sourceName, root: root)
        try "storage fixture\n".write(to: source.appendingPathComponent("note.txt"), atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: source)
        try GitClient.commit(at: source, message: "fixture", name: "Test", email: "test@example.com")
        try GitClient.clone(url: source.absoluteString, name: cloneName, root: root, username: "", secret: "")
        XCTAssertEqual(try GitClient.readText(at: destination, relative: "note.txt"), "storage fixture\n")
    }

    func testInitCommitCloneAndPush() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("reposhell-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try GitClient.initialize(name: "remote", root: root, bare: true)
        try GitClient.initialize(name: "local", root: root)
        let local = root.appendingPathComponent("local")
        let remote = root.appendingPathComponent("remote")
        try GitClient.addRemote(at: local, url: remote.absoluteURL.absoluteString)

        try "hello\n".write(to: local.appendingPathComponent("note.md"), atomically: true, encoding: .utf8)
        let pending = try GitClient.status(at: local)
        XCTAssertEqual(pending.count, 1)
        XCTAssertTrue(pending[0].untracked)

        try GitClient.stageAll(at: local)
        let staged = try GitClient.status(at: local)
        XCTAssertTrue(staged[0].staged)
        try GitClient.unstageAll(at: local)
        XCTAssertFalse(try GitClient.status(at: local)[0].staged)

        try GitClient.stageAll(at: local)
        try GitClient.commit(at: local, message: "add note", name: "Test", email: "test@example.com")
        XCTAssertEqual(try GitClient.history(at: local).count, 1)
        XCTAssertTrue(try GitClient.status(at: local).isEmpty)
        XCTAssertEqual(try GitClient.readText(at: local, relative: "note.md"), "hello\n")

        try GitClient.push(at: local, username: "", secret: "")
        try GitClient.clone(url: remote.absoluteURL.absoluteString, name: "other", root: root, username: "", secret: "")
        let other = root.appendingPathComponent("other")
        XCTAssertEqual(try GitClient.readText(at: other, relative: "note.md"), "hello\n")

        try "more\n".write(to: local.appendingPathComponent("note.md"), atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: local)
        try GitClient.commit(at: local, message: "edit note", name: "Test", email: "test@example.com")
        try GitClient.push(at: local, username: "", secret: "")
        try GitClient.pull(at: other, username: "", secret: "", name: "Test", email: "test@example.com")
        XCTAssertEqual(try GitClient.readText(at: other, relative: "note.md"), "more\n")
        XCTAssertEqual(try GitClient.history(at: other).count, 2)
    }

    func testLinkedFolderReceivesTheWorktreeWithoutGitMetadata() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("reposhell-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try GitClient.initialize(name: "local", root: root)
        let local = root.appendingPathComponent("local")
        try "hello\n".write(to: local.appendingPathComponent("note.md"), atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: local)
        try GitClient.commit(at: local, message: "add note", name: "Test", email: "test@example.com")

        let vault = root.appendingPathComponent("vault", isDirectory: true)
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        try "keep\n".write(to: vault.appendingPathComponent("other.txt"), atomically: true, encoding: .utf8)
        let bookmark = try vault.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil)
        try GitClient.link(at: local, bookmark: bookmark)

        let project = vault.appendingPathComponent("local")
        XCTAssertEqual(try String(contentsOf: project.appendingPathComponent("note.md"), encoding: .utf8), "hello\n")
        XCTAssertFalse(FileManager.default.fileExists(atPath: vault.appendingPathComponent("note.md").path))
        XCTAssertEqual(try String(contentsOf: vault.appendingPathComponent("other.txt"), encoding: .utf8), "keep\n")
        XCTAssertFalse(FileManager.default.fileExists(atPath: project.appendingPathComponent(".git").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: local.appendingPathComponent("note.md").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: local.appendingPathComponent(".git").path))
        XCTAssertEqual(GitClient.linkedFolderName(at: local), "vault/local")
        XCTAssertEqual(try GitClient.readText(at: local, relative: "note.md"), "hello\n")
        XCTAssertTrue(try GitClient.entries(at: local, directory: "").contains { $0.name == "note.md" })

        try "edited\n".write(to: project.appendingPathComponent("note.md"), atomically: true, encoding: .utf8)
        let changed = try GitClient.status(at: local)
        XCTAssertEqual(changed.map(\.path), ["note.md"])

        try GitClient.unlink(at: local)
        XCTAssertEqual(try String(contentsOf: local.appendingPathComponent("note.md"), encoding: .utf8), "edited\n")
        XCTAssertEqual(try String(contentsOf: project.appendingPathComponent("note.md"), encoding: .utf8), "edited\n")
        XCTAssertNil(GitClient.linkedFolderName(at: local))
    }

    func testRebaseAndCherryPick() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("reposhell-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try GitClient.initialize(name: "local", root: root)
        let local = root.appendingPathComponent("local")
        try "a\n".write(to: local.appendingPathComponent("a.txt"), atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: local)
        try GitClient.commit(at: local, message: "base", name: "Test", email: "test@example.com")

        try GitClient.createBranch(at: local, name: "feature", checkout: true)
        try "b\n".write(to: local.appendingPathComponent("b.txt"), atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: local)
        try GitClient.commit(at: local, message: "feature", name: "Test", email: "test@example.com")

        try GitClient.checkout(at: local, branch: "master")
        try "c\n".write(to: local.appendingPathComponent("c.txt"), atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: local)
        try GitClient.commit(at: local, message: "master", name: "Test", email: "test@example.com")

        try GitClient.checkout(at: local, branch: "feature")
        try GitClient.rebase(at: local, onto: "master", name: "Test", email: "test@example.com")
        XCTAssertEqual(try GitClient.readText(at: local, relative: "b.txt"), "b\n")
        XCTAssertEqual(try GitClient.readText(at: local, relative: "c.txt"), "c\n")
        XCTAssertEqual(try GitClient.history(at: local).count, 3)

        try "d\n".write(to: local.appendingPathComponent("d.txt"), atomically: true, encoding: .utf8)
        try GitClient.stageAll(at: local)
        try GitClient.commit(at: local, message: "picked", name: "Test", email: "test@example.com")
        let picked = try GitClient.history(at: local)[0].id

        try GitClient.checkout(at: local, branch: "master")
        try GitClient.cherryPick(at: local, commit: picked, name: "Test", email: "test@example.com")
        XCTAssertEqual(try GitClient.readText(at: local, relative: "d.txt"), "d\n")
        XCTAssertFalse(FileManager.default.fileExists(atPath: local.appendingPathComponent("b.txt").path))
        let history = try GitClient.history(at: local)
        XCTAssertEqual(history.first?.summary, "picked")
        let master = history.first { $0.summary == "master" }?.id
        XCTAssertEqual(history.first?.parents, master.map { [$0] })
    }
}
