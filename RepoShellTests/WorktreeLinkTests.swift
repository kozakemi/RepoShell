import Foundation
import XCTest
@testable import RepoShell

final class WorktreeLinkTests: XCTestCase {
    private let containerID = "12345678-1234-1234-1234-123456789ABC"

    func testWorkspaceUsesTheSelectedFolderDisplayNameWhenAvailable() {
        let folder = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(containerID)/Documents", isDirectory: true)
        let label = WorktreeLink.FolderLabel(folder: folder, localizedName: "Workspace Fixture")

        XCTAssertEqual(label.workspace(repoName: ""), "Workspace Fixture")
        XCTAssertEqual(label.workspace(repoName: "project"), "Workspace Fixture/project")
        XCTAssertEqual(label.location(repoName: "project"), .init(path: "Workspace Fixture/project", subfolder: "project"))
    }

    func testWorkspaceHidesBackingContainerNamesWithoutDisplayMetadata() {
        let roots = [
            "/var/mobile/Containers/Data/Application/\(containerID)/Documents",
            "/var/mobile/Containers/Shared/AppGroup/\(containerID)/File Provider Storage",
        ]
        for path in roots {
            let folder = URL(fileURLWithPath: path, isDirectory: true)
            let label = WorktreeLink.FolderLabel(folder: folder)
            XCTAssertTrue(label.needsDisplayName)
            XCTAssertNil(label.subfolderName(repoName: ""))
            XCTAssertNil(label.subfolderName(repoName: folder.lastPathComponent))
            XCTAssertEqual(label.subfolderName(repoName: "project"), "project")
            XCTAssertEqual(label.location(repoName: "project"), .init(path: nil, subfolder: "project"))
            XCTAssertEqual(label.location(repoName: folder.lastPathComponent), .init(path: nil, subfolder: nil))
            XCTAssertEqual(label.workspace(repoName: "project"), String(localized: "Selected folder") + "/project")
            XCTAssertEqual(label.workspace(repoName: "project", preferredName: "Workspace Fixture"), "Workspace Fixture/project")
        }
    }

    func testNamedBookmarkPreservesTheActualWorkspaceAndItsDisplayName() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let raw = try WorktreeLink.bookmark(for: folder)
        let named = try JSONSerialization.data(withJSONObject: [
            "bookmark": raw.base64EncodedString(),
            "displayName": "Workspace Fixture",
        ])
        let access = try WorktreeLink.makeAccess(from: named, repoName: "project")
        defer { access.stop() }
        XCTAssertEqual(access.url.resolvingSymlinksInPath().path, folder.appendingPathComponent("project").resolvingSymlinksInPath().path)
        XCTAssertEqual(WorktreeLink.displayName(for: access), "Workspace Fixture/project")
        XCTAssertEqual(WorktreeLink.location(for: access), .init(path: "Workspace Fixture/project", subfolder: "project"))
    }

    func testWorkspaceShowsRealFolderNamesAndDoesNotRepeatAnExistingRepositoryFolder() {
        let folder = URL(fileURLWithPath: "/var/mobile/Containers/Data/Application/\(containerID)/Documents/Documents", isDirectory: true)
        let label = WorktreeLink.FolderLabel(folder: folder)

        XCTAssertEqual(label.workspace(repoName: "project"), "Documents/project")
        XCTAssertEqual(label.workspace(repoName: "Documents"), "Documents")
        XCTAssertEqual(WorktreeLink.workDirectory(parent: folder, repoName: "Documents"), folder)
    }
}
