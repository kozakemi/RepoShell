import Darwin
import XCTest
import Foundation

if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--trust-directory" {
    print(try TerminalSSHTrust.prepare(base: URL(fileURLWithPath: CommandLine.arguments[2])).path)
    exit(0)
}

let suite = XCTestSuite(name: "Host policies")
suite.addTest(RenderedGitCacheTests.defaultTestSuite)
suite.addTest(TerminalSSHTrustTests.defaultTestSuite)
suite.addTest(TerminalGitCredentialTests.defaultTestSuite)
suite.run()
guard let result = suite.testRun, result.executionCount > 0 else {
    fputs("No policy tests were discovered\n", stderr)
    exit(1)
}
print("Host policies: \(result.executionCount) tests, \(result.totalFailureCount) failures")
exit(result.hasSucceeded ? 0 : 1)
