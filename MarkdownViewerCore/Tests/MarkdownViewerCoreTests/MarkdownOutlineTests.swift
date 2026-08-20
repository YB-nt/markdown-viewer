import XCTest
@testable import MarkdownViewerCore

final class MarkdownOutlineTests: XCTestCase {
    func testExtractsHeadingsInOrderWithLevels() {
        let markdown = """
        # Big Title
        Some text.
        ## Chapter 1
        ### Chapter 1.1
        ## Chapter 2
        """

        let outline = MarkdownOutline.extract(from: markdown)

        XCTAssertEqual(outline.map(\.title), ["Big Title", "Chapter 1", "Chapter 1.1", "Chapter 2"])
        XCTAssertEqual(outline.map(\.level), [1, 2, 3, 2])
    }

    func testReturnsEmptyOutlineForHeadinglessDocument() {
        let outline = MarkdownOutline.extract(from: "just a paragraph, no headings.")
        XCTAssertTrue(outline.isEmpty)
    }
}
