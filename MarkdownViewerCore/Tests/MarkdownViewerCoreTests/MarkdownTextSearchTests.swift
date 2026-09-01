import XCTest
@testable import MarkdownViewerCore

final class MarkdownTextSearchTests: XCTestCase {

    // MARK: - Basic matching

    func testFindsSingleSubstringMatch() {
        let matches = MarkdownTextSearch.matches(in: "hello world", query: "world")

        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.lineNumber, 1)
        XCTAssertEqual(matches.first?.matchRange, 6 ..< 11)
        XCTAssertEqual(matches.first?.lineText, "hello world")
        XCTAssertNil(matches.first?.headingIndex)
    }

    func testMatchRangeIndexesTheReportedLineText() {
        let matches = MarkdownTextSearch.matches(in: "alpha beta gamma", query: "beta")
        guard let match = matches.first else { return XCTFail("expected a match") }

        let characters = Array(match.lineText)
        XCTAssertEqual(String(characters[match.matchRange]), "beta")
    }

    func testNoMatchReturnsEmpty() {
        XCTAssertEqual(MarkdownTextSearch.matches(in: "# Title\n\nbody text", query: "absent"), [])
    }

    func testMatchInsideAnEmptyDocumentReturnsEmpty() {
        XCTAssertEqual(MarkdownTextSearch.matches(in: "", query: "anything"), [])
    }

    // MARK: - Case sensitivity

    func testCaseInsensitiveByDefault() {
        let matches = MarkdownTextSearch.matches(in: "Swift and SWIFT and swift", query: "swift")

        XCTAssertEqual(matches.map(\.matchRange), [0 ..< 5, 10 ..< 15, 20 ..< 25])
    }

    func testCaseSensitiveMatchesOnlyExactCase() {
        let matches = MarkdownTextSearch.matches(
            in: "Swift and SWIFT and swift",
            query: "swift",
            caseSensitive: true
        )

        XCTAssertEqual(matches.map(\.matchRange), [20 ..< 25])
    }

    func testCaseSensitiveMatchesTheCapitalisedForm() {
        let matches = MarkdownTextSearch.matches(
            in: "Swift and SWIFT and swift",
            query: "Swift",
            caseSensitive: true
        )

        XCTAssertEqual(matches.map(\.matchRange), [0 ..< 5])
    }

    // MARK: - Ordering and repeats

    func testMatchesAreOrderedByLineThenOffset() {
        let markdown = """
        needle at line one, needle again
        nothing here
        needle at line three
        """

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(
            matches.map { ($0.lineNumber, $0.matchRange.lowerBound) }.map { "\($0.0):\($0.1)" },
            ["1:0", "1:20", "3:0"]
        )
    }

    func testRepeatedTokenOnOneLineYieldsSeparateNonOverlappingMatches() {
        let matches = MarkdownTextSearch.matches(in: "todo and todo", query: "todo")

        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(matches.map(\.matchRange), [0 ..< 4, 9 ..< 13])
        // Non-overlapping: each match starts at or after the previous one's end.
        XCTAssertGreaterThanOrEqual(matches[1].matchRange.lowerBound, matches[0].matchRange.upperBound)
        XCTAssertTrue(matches.allSatisfy { $0.lineNumber == 1 })
    }

    func testSelfOverlappingQueryAdvancesPastEachMatch() {
        // "aaaa" contains three overlapping "aa"s; only the two disjoint ones
        // are reported, so highlight ranges can never collide.
        let matches = MarkdownTextSearch.matches(in: "aaaa", query: "aa")

        XCTAssertEqual(matches.map(\.matchRange), [0 ..< 2, 2 ..< 4])
    }

    // MARK: - Empty / whitespace queries

    func testEmptyQueryReturnsEmpty() {
        XCTAssertEqual(MarkdownTextSearch.matches(in: "# Title\n\nsome body", query: ""), [])
    }

    func testWhitespaceOnlyQueryReturnsEmpty() {
        let markdown = "# Title\n\nsome body"

        XCTAssertEqual(MarkdownTextSearch.matches(in: markdown, query: "   "), [])
        XCTAssertEqual(MarkdownTextSearch.matches(in: markdown, query: "\t"), [])
        XCTAssertEqual(MarkdownTextSearch.matches(in: markdown, query: "\n"), [])
    }

    // MARK: - Heading index mapping

    func testMatchBeforeFirstHeadingHasNilHeadingIndex() {
        let markdown = """
        preamble needle before any heading

        # First

        needle in first
        """

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(matches.count, 2)
        XCTAssertNil(matches[0].headingIndex)
        XCTAssertEqual(matches[1].headingIndex, 0)
    }

    func testMatchesCarryTheirSectionHeadingIndex() {
        let markdown = """
        # Alpha

        needle in alpha

        ## Beta

        needle in beta

        # Gamma

        needle in gamma
        """

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(matches.map(\.headingIndex), [0, 1, 2])
    }

    func testMatchOnAHeadingLineBelongsToThatHeading() {
        let markdown = """
        # Alpha needle

        body

        ## Beta needle
        """

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(matches.map(\.headingIndex), [0, 1])
        XCTAssertEqual(matches.map(\.lineNumber), [1, 5])
    }

    func testHeadingsNestedInBlockQuoteAndListAreCounted() {
        let markdown = """
        # Top

        needle at top

        > ## Quoted
        >
        > needle in quote

        - item

            ### In List

            needle in list

        ## After
        """

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        // Top=0, Quoted=1, In List=2, After=3 — the same numbering
        // MarkdownOutline and MarkdownRenderer assign.
        XCTAssertEqual(matches.map(\.headingIndex), [0, 1, 2])

        let outlineIDs = Self.flatten(MarkdownOutline.extract(from: markdown)).map(\.id)
        XCTAssertEqual(outlineIDs, [0, 1, 2, 3])
    }

    func testDocumentWithoutHeadingsHasNilHeadingIndexThroughout() {
        let markdown = "needle one\n\nneedle two"

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(matches.count, 2)
        XCTAssertTrue(matches.allSatisfy { $0.headingIndex == nil })
    }

    // MARK: - Fenced code blocks

    func testHashInsideFencedCodeBlockIsNotCountedAsHeading() {
        let markdown = """
        # Real Heading

        ```text
        # not a heading
        needle inside the fence
        ```

        ## Second Heading

        needle after the fence
        """

        // Sanity: the parser itself sees exactly two headings.
        XCTAssertEqual(Self.flatten(MarkdownOutline.extract(from: markdown)).count, 2)

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(matches.count, 2)
        // If the fenced `#` had been miscounted, these would be 1 and 2.
        XCTAssertEqual(matches.map(\.headingIndex), [0, 1])
    }

    func testFencedCodeContentIsStillSearchable() {
        let markdown = """
        # Heading

        ```swift
        let needle = 1
        ```
        """

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(matches.count, 1)
        XCTAssertEqual(matches.first?.headingIndex, 0)
        XCTAssertEqual(matches.first?.lineNumber, 4)
        XCTAssertEqual(matches.first?.lineText, "let needle = 1")
    }

    func testIndentedCodeBlockHashIsNotCountedAsHeading() {
        let markdown = """
        # Real Heading

            # not a heading either
            needle indented

        ## Second Heading

        needle after
        """

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(matches.map(\.headingIndex), [0, 1])
    }

    // MARK: - Line endings

    func testCRLFLineEndingsKeepLineNumbersAlignedWithHeadings() {
        let markdown = "# Alpha\r\n\r\nneedle one\r\n\r\n## Beta\r\n\r\nneedle two\r\n"

        let matches = MarkdownTextSearch.matches(in: markdown, query: "needle")

        XCTAssertEqual(matches.map(\.lineNumber), [3, 7])
        XCTAssertEqual(matches.map(\.headingIndex), [0, 1])
        XCTAssertEqual(matches.map(\.lineText), ["needle one", "needle two"])
    }

    // MARK: - Parity gate (SPEC §2.3)

    /// The search's heading indices are derived by their own AST walk, exactly
    /// like `MarkdownOutline`'s and `MarkdownRenderer`'s. This is the gate that
    /// catches the three drifting apart: with a token on every heading line,
    /// the indices the search reports must be the outline's ids, in order.
    func testHeadingIndexParityWithOutline() {
        let markdown = """
        preamble zz before headings

        # One zz

        > ## Quoted Two zz
        >
        > quoted body

        - list item

            ### Nested Three zz

        ```
        # fenced zz is not a heading
        ```

        | h zz | h2 |
        |------|----|
        | c    | d  |

        ---

        ## Four zz
        """

        let outlineIDs = Self.flatten(MarkdownOutline.extract(from: markdown)).map(\.id)
        let matches = MarkdownTextSearch.matches(in: markdown, query: "zz")

        // Every heading is found once, and the ids line up one-for-one.
        let headingLineIndices = matches.compactMap(\.headingIndex)
        XCTAssertEqual(outlineIDs, [0, 1, 2, 3])
        XCTAssertEqual(Array(Set(headingLineIndices)).sorted(), outlineIDs)
        XCTAssertEqual(headingLineIndices.max().map { $0 + 1 }, outlineIDs.count)

        // The one match before the first heading is the only nil.
        XCTAssertEqual(matches.filter { $0.headingIndex == nil }.count, 1)
        XCTAssertEqual(matches.first?.lineNumber, 1)
    }

    // MARK: - Helpers

    private static func flatten(_ items: [OutlineItem]) -> [OutlineItem] {
        items.flatMap { [$0] + flatten($0.children) }
    }
}
