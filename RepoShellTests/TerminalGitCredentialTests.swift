import XCTest
#if !HOST_POLICY_TEST
@testable import RepoShell
#endif

final class TerminalGitCredentialTests: XCTestCase {
    private let github = RemoteAccount(id: UUID(), provider: .github, baseURL: "https://github.com", username: "octo", displayName: "octo", createdAt: .now)
    private let other = RemoteAccount(id: UUID(), provider: .github, baseURL: "https://github.com", username: "other", displayName: "other", createdAt: .now)
    private let gitlab = RemoteAccount(id: UUID(), provider: .gitlab, baseURL: "https://gitlab.example.com:8443", username: "dev", displayName: "dev", createdAt: .now)

    func testLinkedAccountAndGitLabTokenAreSelectedWithoutExposingAnotherHost() {
        let secrets = [github.id: "github-token", other.id: "other-token", gitlab.id: "gitlab-token"]
        let links = ["Demo": github.id]
        let request = "protocol=https\nhost=github.com\npath=octo/demo.git\n\n"
        let answer = TerminalGitCredentials.answer(request: request, repoName: "Demo", accounts: [other, github], links: links, secret: { secrets[$0] }, legacy: { _ in nil })
        XCTAssertEqual(answer, .init(username: "octo", secret: "github-token"))
        let gitlabRequest = "protocol=https\nhost=gitlab.example.com:8443\npath=group/repo.git\n\n"
        let gitlabAnswer = TerminalGitCredentials.answer(request: gitlabRequest, repoName: "Demo", accounts: [gitlab], links: [:], secret: { secrets[$0] }, legacy: { _ in nil })
        XCTAssertEqual(gitlabAnswer, .init(username: "oauth2", secret: "gitlab-token"))
        XCTAssertNil(TerminalGitCredentials.answer(request: "protocol=https\nhost=example.invalid\n\n", repoName: "Demo", accounts: [github], links: links, secret: { secrets[$0] }, legacy: { _ in nil }))
        XCTAssertNil(TerminalGitCredentials.answer(request: "protocol=ssh\nhost=github.com\n\n", repoName: "Demo", accounts: [github], links: links, secret: { secrets[$0] }, legacy: { _ in nil }))
    }

    func testRequestedUsernameAndLegacyHostFallback() {
        let secrets = [other.id: "other-token"]
        let asked = TerminalGitCredentials.answer(
            request: "protocol=https\nhost=github.com\nusername=other\n\n",
            repoName: "Demo",
            accounts: [github, other],
            links: ["Demo": github.id],
            secret: { secrets[$0] },
            legacy: { _ in nil })
        XCTAssertEqual(asked?.username, "other")
        let legacy = TerminalGitCredentials.answer(
            request: "protocol=https\nhost=legacy.example\n\n",
            repoName: "Demo",
            accounts: [],
            links: [:],
            secret: { _ in nil },
            legacy: { host in host == "legacy.example" ? .init(username: "saved", secret: "saved-token") : nil })
        XCTAssertEqual(legacy, .init(username: "saved", secret: "saved-token"))
        XCTAssertNil(TerminalGitCredentials.answer(
            request: "protocol=https\nhost=github.com\n\n",
            repoName: "Demo",
            accounts: [github],
            links: [:],
            secret: { _ in "bad\ntoken" },
            legacy: { _ in nil }))
    }

    func testOnlyTheLinkedSSHKeyIsOfferedToTheTerminal() {
        let linked = UUID(), other = UUID()
        let keys = [
            linked: SSHKeyMaterial(privateKey: "linked-key", passphrase: nil),
            other: SSHKeyMaterial(privateKey: "other-key", passphrase: "secret")
        ]
        XCTAssertEqual(TerminalGitCredentials.linkedIdentity(repoName: "Demo", links: ["Demo": linked], material: { keys[$0] })?.privateKey, "linked-key")
        XCTAssertNil(TerminalGitCredentials.linkedIdentity(repoName: "Other", links: ["Demo": linked], material: { keys[$0] }))
    }

    func testUnknownExplicitUsernameDoesNotReadAnotherAccountsSecret() {
        for username in ["missing", "git"] {
            let answer = TerminalGitCredentials.answer(
                request: "protocol=https\nhost=github.com\nusername=\(username)\n\n",
                repoName: "Demo", accounts: [github], links: ["Demo": github.id],
                secret: { _ in XCTFail("An unmatched account must not read the Keychain"); return "token" },
                legacy: { _ in .init(username: "octo", secret: "legacy-token") })
            XCTAssertNil(answer)
        }
    }

    func testMatchingLegacyUsernameCanStillAuthenticate() {
        XCTAssertEqual(TerminalGitCredentials.answer(
            request: "protocol=https\nhost=legacy.example\nusername=saved\n\n",
            repoName: "Demo", accounts: [], links: [:], secret: { _ in nil },
            legacy: { _ in .init(username: "saved", secret: "token") }), .init(username: "saved", secret: "token"))
    }

    func testExplicitUsernameRejectsUnknownLegacyIdentity() {
        for username in ["", "different"] {
            XCTAssertNil(TerminalGitCredentials.answer(
                request: "protocol=https\nhost=legacy.example\nusername=requested\n\n",
                repoName: "Demo", accounts: [], links: [:], secret: { _ in nil },
                legacy: { _ in .init(username: username, secret: "token") }))
        }
    }
}
