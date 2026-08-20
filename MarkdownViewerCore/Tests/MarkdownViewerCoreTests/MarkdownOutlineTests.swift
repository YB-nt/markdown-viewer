import XCTest
@testable import MarkdownViewerCore

final class MarkdownOutlineTests: XCTestCase {
    /// Depth-first flatten of the outline tree, which restores document order.
    private func flatten(_ items: [OutlineItem]) -> [OutlineItem] {
        items.flatMap { [$0] + flatten($0.children) }
    }

    func testExtractsHeadingsInOrderWithLevels() {
        let markdown = """
        # Big Title
        Some text.
        ## Chapter 1
        ### Chapter 1.1
        ## Chapter 2
        """

        let outline = flatten(MarkdownOutline.extract(from: markdown))

        XCTAssertEqual(outline.map(\.title), ["Big Title", "Chapter 1", "Chapter 1.1", "Chapter 2"])
        XCTAssertEqual(outline.map(\.level), [1, 2, 3, 2])
    }

    func testReturnsEmptyOutlineForHeadinglessDocument() {
        let outline = MarkdownOutline.extract(from: "just a paragraph, no headings.")
        XCTAssertTrue(outline.isEmpty)
    }

    func testNestsHeadingsUnderTheNearestShallowerHeading() throws {
        let markdown = """
        # A
        ## B
        ### C
        ## D
        """

        let outline = MarkdownOutline.extract(from: markdown)

        XCTAssertEqual(outline.count, 1)
        let a = try XCTUnwrap(outline.first)
        XCTAssertEqual(a.title, "A")
        XCTAssertEqual(a.children.map(\.title), ["B", "D"])
        XCTAssertEqual(a.children.first?.children.map(\.title), ["C"])
        XCTAssertEqual(a.children.last?.children, [])
    }

    func testAssignsHeadingIndicesInDocumentOrderStartingAtZero() {
        let markdown = """
        # A
        ### B
        ## C
        # D
        """

        let outline = flatten(MarkdownOutline.extract(from: markdown))

        XCTAssertEqual(outline.map(\.title), ["A", "B", "C", "D"])
        XCTAssertEqual(outline.map(\.id), [0, 1, 2, 3])
    }

    func testCapturesHeadingsNestedInsideBlockQuote() {
        let markdown = """
        # Top

        > ## Quoted Heading
        >
        > Quoted body text.

        ## After Quote
        """

        let outline = MarkdownOutline.extract(from: markdown)

        XCTAssertEqual(outline.map(\.title), ["Top"])
        XCTAssertEqual(outline.first?.children.map(\.title), ["Quoted Heading", "After Quote"])
        XCTAssertEqual(flatten(outline).map(\.id), [0, 1, 2])
    }

    func testCapturesHeadingsNestedInsideListItem() {
        let markdown = """
        # Top

        - item one

            ## Nested In List

        ## Sibling
        """

        let outline = flatten(MarkdownOutline.extract(from: markdown))

        XCTAssertEqual(outline.map(\.title), ["Top", "Nested In List", "Sibling"])
        XCTAssertEqual(outline.map(\.level), [1, 2, 2])
    }

    func testPromotesHeadingsWithNoShallowerAncestorToRoots() {
        let markdown = """
        ### Deep First
        ## Shallower
        # Shallowest
        """

        let outline = MarkdownOutline.extract(from: markdown)

        XCTAssertEqual(outline.map(\.title), ["Deep First", "Shallower", "Shallowest"])
        XCTAssertTrue(outline.allSatisfy { $0.children.isEmpty })
    }
}
