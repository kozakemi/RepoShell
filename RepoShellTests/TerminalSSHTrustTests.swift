import Foundation
import XCTest
#if !HOST_POLICY_TEST
@testable import RepoShell
#endif

final class TerminalSSHTrustTests: XCTestCase {
    func testPreparingAnotherShellPreservesExistingHostKeys() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try TerminalSSHTrust.prepare(base: root)
        let hosts = first.appendingPathComponent("known_hosts")
        let pins = "example.invalid ssh-ed25519 saved-public-key\n"
        try Data(pins.utf8).write(to: hosts)
        let second = try TerminalSSHTrust.prepare(base: root)
        XCTAssertEqual(first, second)
        XCTAssertEqual(try String(contentsOf: second.appendingPathComponent("known_hosts"), encoding: .utf8), pins)
        let mode = try FileManager.default.attributesOfItem(atPath: hosts.path)[.posixPermissions] as? NSNumber
        XCTAssertEqual(mode?.intValue, 0o600)
    }

    func testTrustFileCannotBeRedirectedToAnotherFile() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let directory = try TerminalSSHTrust.prepare(base: root)
        let target = root.appendingPathComponent("unrelated")
        try Data("keep".utf8).write(to: target)
        let hosts = directory.appendingPathComponent("known_hosts")
        try FileManager.default.removeItem(at: hosts)
        try FileManager.default.createSymbolicLink(at: hosts, withDestinationURL: target)
        XCTAssertThrowsError(try TerminalSSHTrust.prepare(base: root))
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "keep")
        try FileManager.default.removeItem(at: hosts)
        try FileManager.default.linkItem(at: target, to: hosts)
        XCTAssertThrowsError(try TerminalSSHTrust.prepare(base: root))
        XCTAssertEqual(try String(contentsOf: target, encoding: .utf8), "keep")
    }
}
