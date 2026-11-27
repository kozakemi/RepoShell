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
}
