import XCTest
@testable import RepoShell

final class BlameLayoutTests: XCTestCase {
    private func span(_ commit: String?, start: Int, _ lines: [String]) -> BlameSpan {
        BlameSpan(commitID: commit, summary: "s", author: "a", date: nil, startLine: start, lineCount: lines.count, lines: lines, originPath: "f.swift")
    }

    private func text(_ block: BlameBlock, _ span: SyntaxSpan) -> String {
        (block.text as NSString).substring(with: NSRange(location: span.location, length: span.length))
    }

    func testEachBlockKeepsItsTextStartLineAndOwnColours() {
        let result = BlameLayout.blocks(for: [
            span("c1", start: 1, ["let a = 1", "let b = 2"]),
            span("c2", start: 3, ["return a"]),
        ], path: "f.swift")
        XCTAssertEqual(result.blocks.map(\.text), ["let a = 1\nlet b = 2", "return a"])
        XCTAssertEqual(result.blocks.map(\.firstLine), [1, 3])
        XCTAssertEqual(result.widestLineNumber, 3)
        // Colours are rebased: offset 0 is the start of the block, whichever block that is.
        let second = result.blocks[1]
        XCTAssertEqual(second.syntax.map { text(second, $0) }, ["return"])
        XCTAssertEqual(second.syntax.first?.kind, .keyword)
        XCTAssertEqual(second.syntax.first?.location, 0)
        let first = result.blocks[0]
        XCTAssertEqual(first.syntax.filter { $0.kind == .keyword }.map { text(first, $0) }, ["let", "let"])
        XCTAssertEqual(first.syntax.filter { $0.kind == .number }.map { text(first, $0) }, ["1", "2"])
    }

    func testABlockCommentThatSpansBlocksIsColouredInBothPieces() {
        // Highlighting each block alone would see "still inside" as code and miss the comment end.
        let result = BlameLayout.blocks(for: [
            span("c1", start: 1, ["let a = 1", "/* start of", "a long comment"]),
            span("c2", start: 4, ["that ends here */", "let b = 2"]),
        ], path: "f.swift")
        let first = result.blocks[0], second = result.blocks[1]
        let firstComment = first.syntax.first { $0.kind == .comment }
        XCTAssertEqual(firstComment.map { text(first, $0) }, "/* start of\na long comment", "The first piece is the part of the comment inside the block")
        let secondComment = second.syntax.first { $0.kind == .comment }
        XCTAssertEqual(secondComment.map { text(second, $0) }, "that ends here */", "The second piece continues it; a block-local highlight would colour this as plain words")
        XCTAssertEqual(second.syntax.filter { $0.kind == .keyword }.map { text(second, $0) }, ["let"])
        XCTAssertEqual(second.syntax.filter { $0.kind == .keyword }.count, 1, "Words inside the comment are not keywords")
    }

    func testBlocksAreLaidOutByLineNumberEvenIfBlameReturnedThemOutOfOrder() {
        let result = BlameLayout.blocks(for: [
            span("c2", start: 3, ["return a"]),
            span("c1", start: 1, ["let a = 1", "let b = 2"]),
        ], path: "f.swift")
        XCTAssertEqual(result.blocks.map(\.firstLine), [1, 3])
        XCTAssertEqual(result.blocks.map(\.text), ["let a = 1\nlet b = 2", "return a"])
        XCTAssertEqual(result.blocks[1].syntax.first.map { text(result.blocks[1], $0) }, "return", "Colours follow the sorted order, not the arrival order")
    }

    func testFilesWithoutALanguageGetNoColoursAndAnEmptyFileHasNoBlocks() {
        let plain = BlameLayout.blocks(for: [span("c", start: 1, ["let a = 1"])], path: "notes.unknownext")
        XCTAssertEqual(plain.blocks.count, 1)
        XCTAssertTrue(plain.blocks[0].syntax.isEmpty)
        let empty = BlameLayout.blocks(for: [], path: "f.swift")
        XCTAssertTrue(empty.blocks.isEmpty)
        XCTAssertEqual(empty.widestLineNumber, 1)
    }

    func testWidestLineNumberCoversTheLastLineSoEveryGutterMatches() {
        let lines = (1...120).map { "let v\($0) = \($0)" }
        let result = BlameLayout.blocks(for: [
            span("c1", start: 1, Array(lines[0..<9])),
            span("c2", start: 10, Array(lines[9..<120])),
        ], path: "f.swift")
        XCTAssertEqual(result.widestLineNumber, 120, "The first block has one-digit numbers but must get the three-digit gutter")
    }

    func testSliceClipsAndRebasesSpansThatStraddleABoundary() {
        let colours = [
            SyntaxSpan(location: 0, length: 3, kind: .keyword),
            SyntaxSpan(location: 10, length: 20, kind: .comment),
            SyntaxSpan(location: 40, length: 2, kind: .number),
        ]
        XCTAssertEqual(BlameLayout.slice(colours, from: 0, length: 5), [SyntaxSpan(location: 0, length: 3, kind: .keyword)])
        XCTAssertEqual(BlameLayout.slice(colours, from: 15, length: 10), [SyntaxSpan(location: 0, length: 10, kind: .comment)], "Inside a long span")
        XCTAssertEqual(BlameLayout.slice(colours, from: 25, length: 20),
                       [SyntaxSpan(location: 0, length: 5, kind: .comment), SyntaxSpan(location: 15, length: 2, kind: .number)], "The tail of one span, then the next")
        XCTAssertTrue(BlameLayout.slice(colours, from: 3, length: 7).isEmpty, "A gap between spans")
        XCTAssertTrue(BlameLayout.slice(colours, from: 0, length: 0).isEmpty)
        XCTAssertTrue(BlameLayout.slice([], from: 0, length: 10).isEmpty)
        XCTAssertTrue(BlameLayout.slice(colours, from: 100, length: 10).isEmpty)
    }

    func testNumberedViewShowsTheFileLineNumbersForABlockFromTheMiddle() {
        let view = NumberedSourceTextView(usingTextLayoutManager: false)
        view.text = "let a = 1\nlet b = 2"
        view.configureLineNumbers(true, pointSize: 13, firstLine: 118, widest: 120)
        XCTAssertEqual(view.firstLineNumber, 118)
        let narrow = NumberedSourceTextView(usingTextLayoutManager: false)
        narrow.text = "let a = 1\nlet b = 2"
        narrow.configureLineNumbers(true, pointSize: 13)
        XCTAssertGreaterThan(view.textContainerInset.left, narrow.textContainerInset.left, "Three-digit numbers need a wider gutter than two lines starting at 1")
        view.configureLineNumbers(false, pointSize: 13, firstLine: 118, widest: 120)
        XCTAssertEqual(view.textContainerInset.left, 16, "No gutter when numbers are off")
    }

    func testBlameAgeHeatmapIntensityNormalizesDateRangeAndHandlesUncommitted() throws {
        let base = Date(timeIntervalSince1970: 1_700_000_000)
        let mid = base.addingTimeInterval(500)
        let newest = base.addingTimeInterval(1000)
        let dates = [base, mid, newest]

        XCTAssertNil(BlameAgeHeatmap.intensity(for: nil, in: dates))
        XCTAssertEqual(try XCTUnwrap(BlameAgeHeatmap.intensity(for: base, in: dates)), 0.0, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(BlameAgeHeatmap.intensity(for: mid, in: dates)), 0.5, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(BlameAgeHeatmap.intensity(for: newest, in: dates)), 1.0, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(BlameAgeHeatmap.intensity(for: base, in: [base, base])), 1.0, accuracy: 0.0001)
    }
}
