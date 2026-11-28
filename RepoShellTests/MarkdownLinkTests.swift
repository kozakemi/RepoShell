import XCTest
@testable import RepoShell

final class MarkdownLinkTests: XCTestCase {
    private let context = MarkdownImageContext(repo: URL(fileURLWithPath: "/unused"), source: .worktree("docs/guide/README.md"))

    private func render(_ source: String, context: MarkdownImageContext? = nil) async throws -> MarkdownDocument {
        try await MarkdownRenderer.shared.render(source, localContext: context)
    }

    /// Every href the page contains: the only things a tap can ever reach.
    private func hrefs(_ body: String) -> [String] {
        body.components(separatedBy: "href=\"").dropFirst().map { String($0.prefix { $0 != "\"" }) }
    }

    func testWebLinksBecomePlaceholdersWithAValidatedTable() async throws {
        let document = try await render("[site](https://example.invalid/a?b=1) and [proto](//example.invalid/c)", context: context)
        let found = hrefs(document.body)
        XCTAssertEqual(found.count, 2)
        for href in found {
            XCTAssertTrue(href.hasPrefix(MarkdownLinkScheme.name + "://document-"), href)
            XCTAssertNotNil(document.links[href])
        }
        XCTAssertFalse(document.body.contains("example.invalid"), "The page never carries the real address")
        let targets = Set(document.links.values)
        XCTAssertTrue(targets.contains(.web(URL(string: "https://example.invalid/a?b=1")!)))
        XCTAssertTrue(targets.contains(.web(URL(string: "https://example.invalid/c")!)), "A protocol-relative link is upgraded to https")
    }

    func testRelativeLinksResolveAgainstTheDocumentAndStayInsideTheRepository() async throws {
        let document = try await render("""
        [a](other.md) [b](../top.md) [c](/root.md) [d](sub/) [e](./x/../y.md#part) [out](../../../escape.md) [git](../../.git/config)
        """, context: context)
        let paths = document.links.values.compactMap { target -> String? in
            if case .path(let path, _) = target { return path } else { return nil }
        }
        XCTAssertEqual(Set(paths), ["docs/guide/other.md", "docs/top.md", "root.md", "docs/guide/sub", "docs/guide/y.md"])
        XCTAssertTrue(document.links.values.contains(.path("docs/guide/sub", directory: true)), "A trailing slash marks a folder")
        XCTAssertTrue(document.links.values.contains(.path("docs/guide/other.md", directory: false)))
        XCTAssertEqual(hrefs(document.body).count, 5, "Links that escape the repository or touch .git stay plain text")
        XCTAssertFalse(document.body.contains("escape.md\""))
    }

    func testUnsafeAndUnsupportedSchemesAreNeverLinks() async throws {
        let document = try await render("""
        [js](javascript:alert(1)) [data](data:text/html,x) [file](file:///private) [mail](mailto:a@example.invalid) [tel](tel:123) [cred](https://u:p@example.invalid/)
        """, context: context)
        XCTAssertTrue(hrefs(document.body).isEmpty, hrefs(document.body).joined(separator: ","))
        XCTAssertTrue(document.links.isEmpty)
        XCTAssertEqual(document.body.components(separatedBy: "class=\"markdown-link\"").count - 1, 6, "Still marked up as links in the page, just with no target")
        for bad in ["javascript:", "file:", "mailto:", "secret", "u:p@"] { XCTAssertFalse(document.body.contains(bad), bad) }
    }

    func testRelativeLinksNeedADocumentToResolveAgainst() async throws {
        let document = try await render("[a](other.md) [web](https://example.invalid/)")
        XCTAssertEqual(hrefs(document.body).count, 1, "Without a repository context only web links work")
        XCTAssertEqual(document.links.count, 1)
    }

    func testRepeatedTargetsShareOnePlaceholderAndTheTableIsBounded() async throws {
        let same = try await render("[a](https://example.invalid/x) [b](https://example.invalid/x)", context: context)
        XCTAssertEqual(same.links.count, 1)
        XCTAssertEqual(Set(hrefs(same.body)).count, 1)
        let many = (0..<400).map { "[l\($0)](https://example.invalid/\($0))" }.joined(separator: " ")
        let bounded = try await render(many, context: context)
        XCTAssertEqual(bounded.links.count, 256, "No document can grow the table without limit")
        XCTAssertEqual(hrefs(bounded.body).count, 256)
    }

    func testPlaceholdersDoNotCarryOverBetweenDocuments() async throws {
        let first = try await render("[a](https://example.invalid/one)", context: context)
        let second = try await render("[a](https://example.invalid/one)", context: context)
        XCTAssertTrue(Set(first.links.keys).isDisjoint(with: second.links.keys), "Each render has its own namespace, so a stale page cannot reach a new table")
    }

    func testHeadingsGetStableAnchorsAndInPageLinksPointAtThem() async throws {
        let document = try await render("""
        # Getting Started
        ## Install & Run!
        ## Install & Run!
        ## 安装 说明
        [one](#getting-started) [two](#Install--Run) [three](#%E5%AE%89%E8%A3%85-%E8%AF%B4%E6%98%8E) [empty](#)
        """, context: context)
        XCTAssertTrue(document.body.contains("<h1 id=\"getting-started\">"))
        XCTAssertTrue(document.body.contains("<h2 id=\"install--run\">"))
        XCTAssertTrue(document.body.contains("<h2 id=\"install--run-1\">"), "A repeated heading is numbered")
        XCTAssertTrue(document.body.contains("<h2 id=\"安装-说明\">"))
        let found = hrefs(document.body)
        XCTAssertTrue(found.contains("#getting-started"))
        XCTAssertTrue(found.contains("#install--run"), "The fragment is lower-cased to match the heading's id: " + found.joined(separator: ","))
        XCTAssertTrue(found.contains("#安装-说明"), "A percent-encoded fragment is decoded")
        XCTAssertEqual(found.filter { $0 == "#" }.count, 0, "An empty fragment is not a link")
    }

    func testHeadingTextCannotInjectIntoItsAnchor() async throws {
        let document = try await render("# a\" onclick=\"evil()\n\n# <b>bold</b> *em*")
        XCTAssertFalse(document.body.contains("onclick=\"evil"))
        XCTAssertTrue(document.body.contains("<h1 id=\"bold-em\">"), document.body)
    }

    func testInAppBrowserOnlyAcceptsWebAddresses() {
        XCTAssertNotNil(InAppBrowserDestination(url: URL(string: "https://example.invalid/a")!))
        XCTAssertNotNil(InAppBrowserDestination(url: URL(string: "http://example.invalid/a")!))
        for bad in ["file:///private", "javascript:alert(1)", "mailto:a@example.invalid", "reposhell-link://document-x/0", "tel:1"] {
            XCTAssertNil(InAppBrowserDestination(url: URL(string: bad)!), bad)
        }
    }
}

extension MarkdownLinkTests {
    func testOnlyRealLinksAreColouredAsLinks() async throws {
        let document = try await MarkdownRenderer.shared.render("[ok](https://example.invalid/) [bad](javascript:x)")
        let html = document.html(pointSize: 17, dark: false, imagesAllowed: false)
        XCTAssertTrue(html.contains("a { color:"), "Anchors carry the link colour")
        XCTAssertTrue(html.contains("span.markdown-link { color: inherit; }"), "A link with no target does not look tappable")
        XCTAssertFalse(html.contains(".markdown-link { color: #0969da"), "The shared rule that made inert links blue is gone")
    }
}
