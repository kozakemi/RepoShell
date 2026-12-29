import XCTest
@testable import RepoShell

final class StatusPresentationTests: XCTestCase {
    private func entry(_ path: String, staged: Bool = false, unstaged: Bool = false, untracked: Bool = false, conflicted: Bool? = nil) -> StatusEntry {
        StatusEntry(path: path, staged: staged, unstaged: unstaged, untracked: untracked, conflicted: conflicted)
    }

    func testSummaryIsOneLineAndNamesTheNumberOfChangedFiles() {
        XCTAssertEqual(StatusPresentation.summary(for: []), String(localized: "Working tree clean"))
        let two = StatusPresentation.summary(for: [entry("a", staged: true), entry("b", untracked: true)])
        XCTAssertTrue(two.contains("2"), two)
        XCTAssertFalse(two.contains("\n"), "The old text dump had several lines; the summary must not")
    }

    func testAFileStagedAndEditedAgainCountsOnceButAppearsInBothLists() {
        let both = entry("a.txt", staged: true, unstaged: true)
        let changes = [both, entry("new.txt", untracked: true)]
        XCTAssertTrue(StatusPresentation.summary(for: changes).contains("2"))
        XCTAssertEqual(StatusPresentation.staged(changes).map(\.path), ["a.txt"])
        XCTAssertEqual(StatusPresentation.unstaged(changes).map(\.path), ["a.txt", "new.txt"])
    }

    func testUntrackedFilesAreUnstagedAndNeverStaged() {
        let changes = [entry("new.txt", untracked: true)]
        XCTAssertTrue(StatusPresentation.staged(changes).isEmpty)
        XCTAssertEqual(StatusPresentation.unstaged(changes).count, 1)
    }

    func testConflictShortcutOnlyWhenSomeFileIsConflicted() {
        XCTAssertFalse(StatusPresentation.hasConflicts([]))
        XCTAssertFalse(StatusPresentation.hasConflicts([entry("a", unstaged: true), entry("b", staged: true, conflicted: false)]))
        XCTAssertTrue(StatusPresentation.hasConflicts([entry("a", unstaged: true), entry("b", unstaged: true, conflicted: true)]))
    }

    func testFileNameAndFolderHierarchyAndBadges() {
        XCTAssertEqual(StatusPresentation.fileName(for: "RepoShell/RepoDetailView.swift"), "RepoDetailView.swift")
        XCTAssertEqual(StatusPresentation.folderPath(for: "RepoShell/RepoDetailView.swift"), "RepoShell")
        XCTAssertNil(StatusPresentation.folderPath(for: "README.md"))

        let renamed = StatusEntry(path: "New.swift", staged: true, unstaged: false, untracked: false, originalPath: "Old.swift")
        XCTAssertEqual(StatusPresentation.secondaryDetail(for: renamed), "Old.swift")

        XCTAssertEqual(StatusPresentation.changeBadgeText(for: entry("new.txt", untracked: true)), String(localized: "Untracked"))
        XCTAssertEqual(StatusPresentation.changeBadgeText(for: entry("both.txt", staged: true, unstaged: true)), String(localized: "Partial"))
        XCTAssertNil(StatusPresentation.changeBadgeText(for: entry("mod.txt", unstaged: true)))

        XCTAssertEqual(StatusPresentation.commitButtonTitle(stagedCount: 0), String(localized: "Commit"))
        XCTAssertTrue(StatusPresentation.commitButtonTitle(stagedCount: 3).contains("3"))
    }

    func testFileBadgesAndTypeIcons() {
        let map: [String: StatusEntry] = [
            "a.swift": entry("a.swift", staged: true),
            "b.md": entry("b.md", unstaged: true),
            "c.txt": entry("c.txt", untracked: true),
            "d.png": entry("d.png", unstaged: true, conflicted: true),
        ]
        XCTAssertEqual(StatusPresentation.fileBadge(for: "a.swift", in: map), .init(letter: "A", kind: .staged))
        XCTAssertEqual(StatusPresentation.fileBadge(for: "b.md", in: map), .init(letter: "M", kind: .modified))
        XCTAssertEqual(StatusPresentation.fileBadge(for: "c.txt", in: map), .init(letter: "?", kind: .untracked))
        XCTAssertEqual(StatusPresentation.fileBadge(for: "d.png", in: map), .init(letter: "U", kind: .conflicted))
        XCTAssertNil(StatusPresentation.fileBadge(for: "clean.txt", in: map))

        XCTAssertEqual(FileTypeIcon.symbol(for: "src", isDirectory: true), "folder")
        XCTAssertEqual(FileTypeIcon.symbol(for: "App.swift", isDirectory: false), "chevron.left.forwardslash.chevron.right")
        XCTAssertEqual(FileTypeIcon.symbol(for: "README.md", isDirectory: false), "doc.richtext")
        XCTAssertEqual(FileTypeIcon.symbol(for: "photo.HEIC", isDirectory: false), "photo")
        XCTAssertEqual(FileTypeIcon.symbol(for: "archive.zip", isDirectory: false), "doc.zipper")
        XCTAssertEqual(FileTypeIcon.symbol(for: "clip.mp4", isDirectory: false), "film")
        XCTAssertEqual(FileTypeIcon.symbol(for: "song.m4a", isDirectory: false), "waveform")
        XCTAssertEqual(FileTypeIcon.symbol(for: "Package.json", isDirectory: false), "curlybraces")
    }

    func testUncheckedOutRemoteBranchesFiltersHeadAndLocalMatches() {
        let branches = [
            BranchInfo(name: "main", isCurrent: true, isRemote: false, target: "111"),
            BranchInfo(name: "origin/HEAD", isCurrent: false, isRemote: true, target: "111"),
            BranchInfo(name: "origin/main", isCurrent: false, isRemote: true, target: "111"),
            BranchInfo(name: "origin/feature/login", isCurrent: false, isRemote: true, target: "222"),
            BranchInfo(name: "upstream/release", isCurrent: false, isRemote: true, target: "333"),
        ]
        let result = BranchSwitcherPresentation.uncheckedOutRemoteBranches(from: branches)
        XCTAssertEqual(result.map(\.name), ["origin/feature/login", "upstream/release"])
    }
}
