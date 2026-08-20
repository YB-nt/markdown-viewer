import XCTest
@testable import MarkdownViewerCore

/// Verifies the SPEC.md §2.3 "heading index" contract: `MarkdownOutline`
/// (Track B) and `MarkdownRenderer` (Track A) parse markdown independently —
/// neither references the other's types — but must assign identical ids to
/// the same headings in the same document. This is the parity gate SPEC.md
/// §2.3 calls out as required before Track E (scroll-to-heading) starts.
final class HeadingIndexParityTests: XCTestCase {
    private func flattenOutline(_ items: [OutlineItem]) -> [OutlineItem] {
        items.flatMap { [$0] + flattenOutline($0.children) }
    }

    /// Depth-first heading ids from the render tree, in document order —
    /// mirrors `MarkdownOutline`'s own recursive descent, including headings
    /// nested inside block quotes and list items.
    private func headingIDs(in blocks: [RenderBlock]) -> [Int] {
        blocks.flatMap { block -> [Int] in
            switch block {
            case let .heading(id, _, _):
                return [id]
            case let .blockQuote(_, children):
                return headingIDs(in: children)
            case let .orderedList(_, _, items):
                return items.flatMap { headingIDs(in: $0.blocks) }
            case let .unorderedList(_, items):
                return items.flatMap { headingIDs(in: $0.blocks) }
            case .paragraph, .codeBlock, .table, .thematicBreak, .htmlBlock:
                return []
            }
        }
    }

    private func assertHeadingIDParity(
        _ markdown: String,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let outlineIDs = flattenOutline(MarkdownOutline.extract(from: markdown)).map(\.id)
        let renderIDs = headingIDs(in: MarkdownRenderer.render(markdown))
        XCTAssertEqual(outlineIDs, renderIDs, "heading index mismatch between MarkdownOutline and MarkdownRenderer", file: file, line: line)
    }

    func testParityOnFlatHeadings() {
        assertHeadingIDParity("# A\n## B\n# C")
    }

    func testParityWithParagraphsInterleaved() {
        // Paragraphs consume opaque RenderBlock ids between headings — this is
        // exactly the case that would break parity if the two counters weren't
        // kept separate (see RenderTree.swift's id contract).
        assertHeadingIDParity("intro paragraph\n\n# A\n\nbody text\n\n## B\n\nmore text\n\n# C")
    }

    func testParityWithHeadingsInsideBlockQuote() {
        assertHeadingIDParity("# Top\n\n> ## Quoted Heading\n>\n> Quoted body text.\n\n## After Quote")
    }

    func testParityWithHeadingsInsideListItem() {
        assertHeadingIDParity("# Top\n\n- item one\n\n    ## Nested In List\n\n## Sibling")
    }

    func testParityWithNonHeadingBlockTypesInterleaved() {
        assertHeadingIDParity("""
        # A

        | h1 | h2 |
        |----|----|
        | c1 | c2 |

        ```
        code block
        ```

        ---

        ## B
        """)
    }

    func testParityOnHeadinglessDocument() {
        assertHeadingIDParity("just a paragraph, no headings.")
    }
}
