import XCTest
@testable import MarkdownViewerCore

/// Covers every row of `SPEC.md` §1.3 (AST node → render tree mapping), the
/// §1.4 exclusions, and the heading-index id contract (§1.1 / §2.3).
final class RenderTreeTests: XCTestCase {

    // MARK: - Helpers

    /// All blocks in document order, descending into blockquotes and list items.
    private func flatten(_ blocks: [RenderBlock]) -> [RenderBlock] {
        blocks.flatMap { block -> [RenderBlock] in
            switch block {
            case let .blockQuote(_, nested):
                return [block] + flatten(nested)
            case let .orderedList(_, _, items), let .unorderedList(_, items):
                return [block] + items.flatMap { flatten($0.blocks) }
            default:
                return [block]
            }
        }
    }

    private func headingIDs(_ blocks: [RenderBlock]) -> [Int] {
        flatten(blocks).compactMap { block in
            if case let .heading(id, _, _) = block { return id }
            return nil
        }
    }

    // MARK: - SPEC §1.3: block nodes

    func testHeadingMapsLevelAndInlines() {
        let blocks = MarkdownRenderer.render("## Title")
        XCTAssertEqual(blocks, [.heading(id: 0, level: 2, inlines: [.text("Title")])])
    }

    func testHeadingLevelsOneThroughSix() {
        let markdown = (1...6).map { String(repeating: "#", count: $0) + " H\($0)" }.joined(separator: "\n\n")
        let levels = MarkdownRenderer.render(markdown).map { block -> Int? in
            if case let .heading(_, level, _) = block { return level }
            return nil
        }
        XCTAssertEqual(levels, [1, 2, 3, 4, 5, 6])
    }

    func testParagraph() {
        let blocks = MarkdownRenderer.render("Just some text.")
        XCTAssertEqual(blocks, [.paragraph(id: 0, inlines: [.text("Just some text.")])])
    }

    func testBlockQuoteHoldsNestedBlocks() {
        let blocks = MarkdownRenderer.render("> quoted")
        XCTAssertEqual(blocks, [
            .blockQuote(id: 0, blocks: [.paragraph(id: 1, inlines: [.text("quoted")])])
        ])
    }

    func testOrderedListCarriesStartIndex() {
        let blocks = MarkdownRenderer.render("3. three\n4. four")
        guard case let .orderedList(_, startIndex, items) = blocks.first else {
            return XCTFail("expected an ordered list, got \(String(describing: blocks.first))")
        }
        XCTAssertEqual(startIndex, 3)
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.map(\.checkbox), [nil, nil])
        XCTAssertEqual(items.first?.blocks.count, 1)
    }

    func testOrderedListDefaultStartIndexIsOne() {
        guard case let .orderedList(_, startIndex, _) = MarkdownRenderer.render("1. one").first else {
            return XCTFail("expected an ordered list")
        }
        XCTAssertEqual(startIndex, 1)
    }

    func testUnorderedList() {
        let blocks = MarkdownRenderer.render("- alpha\n- beta")
        guard case let .unorderedList(_, items) = blocks.first else {
            return XCTFail("expected an unordered list, got \(String(describing: blocks.first))")
        }
        XCTAssertEqual(items.count, 2)
        XCTAssertEqual(items.map(\.checkbox), [nil, nil])
    }

    func testListItemCheckboxMapsTaskList() {
        let blocks = MarkdownRenderer.render("- [x] done\n- [ ] todo\n- plain")
        guard case let .unorderedList(_, items) = blocks.first else {
            return XCTFail("expected an unordered list")
        }
        XCTAssertEqual(items.map(\.checkbox), [true, false, nil])
    }

    func testNestedListInsideListItem() {
        let blocks = MarkdownRenderer.render("- outer\n  - inner")
        guard case let .unorderedList(_, items) = blocks.first,
              let outer = items.first else {
            return XCTFail("expected an unordered list")
        }
        XCTAssertEqual(outer.blocks.count, 2)
        guard case let .unorderedList(_, innerItems) = outer.blocks.last else {
            return XCTFail("expected a nested unordered list, got \(String(describing: outer.blocks.last))")
        }
        XCTAssertEqual(innerItems.count, 1)
    }

    func testFencedCodeBlockKeepsLanguageAndCode() {
        let blocks = MarkdownRenderer.render("```swift\nlet x = 1\n```")
        XCTAssertEqual(blocks, [.codeBlock(id: 0, language: "swift", code: "let x = 1\n")])
    }

    func testCodeBlockWithoutLanguage() {
        let blocks = MarkdownRenderer.render("```\nplain\n```")
        XCTAssertEqual(blocks, [.codeBlock(id: 0, language: nil, code: "plain\n")])
    }

    func testTableHeadRowsAndAlignments() {
        let markdown = """
        | Left | Center | Right | None |
        | :--- | :----: | ----: | ---- |
        | a    | b      | c     | d    |
        | e    | f      | g     | h    |
        """
        guard case let .table(_, alignments, head, rows) = MarkdownRenderer.render(markdown).first else {
            return XCTFail("expected a table")
        }
        XCTAssertEqual(alignments, [.left, .center, .right, nil])
        XCTAssertEqual(head.map(\.inlines), [
            [.text("Left")], [.text("Center")], [.text("Right")], [.text("None")],
        ])
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows.first?.map(\.inlines), [
            [.text("a")], [.text("b")], [.text("c")], [.text("d")],
        ])
        XCTAssertEqual(head.map(\.colspan), [1, 1, 1, 1])
        XCTAssertEqual(head.map(\.rowspan), [1, 1, 1, 1])
    }

    func testTableCellSpans() {
        let markdown = """
        | one | two | three |
        | --- | --- | ----- |
        | wide       || x     |
        | ^          | y | z  |
        """
        guard case let .table(_, _, _, rows) = MarkdownRenderer.render(markdown).first else {
            return XCTFail("expected a table")
        }
        // A spanning cell reports colspan/rowspan > 1; the cells it covers report 0.
        // Pinned exactly (not an `||` "at least one spanner" check) so a regression in
        // either axis fails on its own — `^` rowspan support breaking must not be masked
        // by colspan still working. Row 0 col 0 is the `wide` cell spanning 2 columns and
        // 2 rows; row 0 col 1 is colspan-covered; row 1 col 0 is rowspan-covered.
        XCTAssertEqual(rows.map { row in row.map(\.colspan) }, [[2, 0, 1], [1, 1, 1]])
        XCTAssertEqual(rows.map { row in row.map(\.rowspan) }, [[2, 1, 1], [0, 1, 1]])
    }

    func testThematicBreak() {
        let blocks = MarkdownRenderer.render("a\n\n---\n\nb")
        XCTAssertEqual(blocks, [
            .paragraph(id: 0, inlines: [.text("a")]),
            .thematicBreak(id: 1),
            .paragraph(id: 2, inlines: [.text("b")]),
        ])
    }

    // MARK: - SPEC §1.3: inline nodes

    func testEmphasis() {
        XCTAssertEqual(
            MarkdownRenderer.render("*em*"),
            [.paragraph(id: 0, inlines: [.emphasis([.text("em")])])]
        )
    }

    func testStrong() {
        XCTAssertEqual(
            MarkdownRenderer.render("**bold**"),
            [.paragraph(id: 0, inlines: [.strong([.text("bold")])])]
        )
    }

    func testStrikethrough() {
        XCTAssertEqual(
            MarkdownRenderer.render("~~gone~~"),
            [.paragraph(id: 0, inlines: [.strikethrough([.text("gone")])])]
        )
    }

    func testInlineCode() {
        XCTAssertEqual(
            MarkdownRenderer.render("`let x`"),
            [.paragraph(id: 0, inlines: [.code("let x")])]
        )
    }

    func testLinkWithTitle() {
        XCTAssertEqual(
            MarkdownRenderer.render("[Swift](https://swift.org \"Home\")"),
            [.paragraph(id: 0, inlines: [
                .link(destination: "https://swift.org", title: "Home", children: [.text("Swift")]),
            ])]
        )
    }

    func testImage() {
        XCTAssertEqual(
            MarkdownRenderer.render("![alt text](pic.png \"Caption\")"),
            [.paragraph(id: 0, inlines: [
                .image(source: "pic.png", title: "Caption", altText: "alt text"),
            ])]
        )
    }

    func testHardLineBreak() {
        let blocks = MarkdownRenderer.render("one  \ntwo")
        XCTAssertEqual(blocks, [
            .paragraph(id: 0, inlines: [.text("one"), .lineBreak, .text("two")]),
        ])
    }

    func testSoftBreak() {
        let blocks = MarkdownRenderer.render("one\ntwo")
        XCTAssertEqual(blocks, [
            .paragraph(id: 0, inlines: [.text("one"), .softBreak, .text("two")]),
        ])
    }

    func testNestedInlineContainers() {
        XCTAssertEqual(
            MarkdownRenderer.render("**bold with *em* inside**"),
            [.paragraph(id: 0, inlines: [
                .strong([.text("bold with "), .emphasis([.text("em")]), .text(" inside")]),
            ])]
        )
    }

    // MARK: - SPEC §1.4: exclusions and simplifications

    func testHTMLBlockPreservesRawStringWithoutParsing() {
        guard case let .htmlBlock(_, rawHTML) = MarkdownRenderer.render("<div>\n  <b>hi</b>\n</div>").first else {
            return XCTFail("expected an HTML block")
        }
        XCTAssertTrue(rawHTML.contains("<div>"))
        XCTAssertTrue(rawHTML.contains("<b>hi</b>"))
    }

    func testInlineHTMLPreservesRawString() {
        guard case let .paragraph(_, inlines) = MarkdownRenderer.render("text <br/> more").first else {
            return XCTFail("expected a paragraph")
        }
        XCTAssertTrue(inlines.contains(.inlineHTML("<br/>")), "got \(inlines)")
    }

    func testFootnoteSyntaxFallsThroughAsPlainText() {
        // swift-markdown exposes no footnote nodes (SPEC scope adjustment 1),
        // so the syntax must survive as ordinary text rather than being dropped.
        let blocks = MarkdownRenderer.render("A claim.[^1]\n\n[^1]: The note.")
        let allText = flatten(blocks).flatMap { block -> [RenderInline] in
            if case let .paragraph(_, inlines) = block { return inlines }
            return []
        }
        let joined = allText.map { inline -> String in
            if case let .text(string) = inline { return string }
            return ""
        }.joined()
        XCTAssertTrue(joined.contains("[^1]"), "footnote marker was dropped: \(joined)")
        XCTAssertTrue(joined.contains("The note."))
    }

    // MARK: - Heading index contract (SPEC §1.1, §2.3)

    func testHeadingIDCountsHeadingsOnlyNotAllBlocks() {
        let markdown = """
        Intro paragraph.

        # First

        Another paragraph.

        ## Second

        - a list
        - in between

        ### Third
        """
        // If the heading id were the overall block ordinal, these would be 1, 3, 5.
        XCTAssertEqual(headingIDs(MarkdownRenderer.render(markdown)), [0, 1, 2])
    }

    func testHeadingIDCountsNestedHeadingsRecursively() {
        let markdown = """
        # Top

        > ## Inside a quote

        - ### Inside a list item

        #### Back at top level
        """
        XCTAssertEqual(headingIDs(MarkdownRenderer.render(markdown)), [0, 1, 2, 3])
    }

    func testHeadingIDIsUnaffectedByLeadingNonHeadingBlocks() {
        // Regression guard: a document that starts with a paragraph must still
        // number its first heading 0, so the outline's anchor contract holds.
        let blocks = MarkdownRenderer.render("lead in\n\n# Only heading")
        XCTAssertEqual(headingIDs(blocks), [0])
    }

    func testAllBlockIDsAreUniqueAcrossHeadingAndOpaqueSpaces() {
        let markdown = """
        lead in

        # One

        para

        > ## Two
        >
        > quoted para

        - [x] item
        - ### Three

        ```
        code
        ```

        ---

        | a | b |
        | - | - |
        | 1 | 2 |
        """
        let ids = flatten(MarkdownRenderer.render(markdown)).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "duplicate block ids: \(ids)")
    }

    func testRenderIsDeterministic() {
        let markdown = "# A\n\npara\n\n## B"
        XCTAssertEqual(MarkdownRenderer.render(markdown), MarkdownRenderer.render(markdown))
    }

    // MARK: - Edge cases

    func testEmptyDocumentProducesNoBlocks() {
        XCTAssertEqual(MarkdownRenderer.render(""), [])
        XCTAssertEqual(MarkdownRenderer.render("   \n\n  \n"), [])
    }

    func testDocumentWithoutHeadings() {
        XCTAssertEqual(headingIDs(MarkdownRenderer.render("just\n\ntext")), [])
    }
}
