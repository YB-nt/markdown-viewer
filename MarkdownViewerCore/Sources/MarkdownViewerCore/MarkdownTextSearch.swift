import Foundation
import Markdown

/// One occurrence of a search query inside a markdown document's *source* text.
///
/// Matching runs against the raw markdown a line at a time, not against the
/// rendered `[RenderBlock]` tree, so a match's position is always expressible as
/// a (line, character offset) pair the App can highlight directly.
///
/// `Hashable` so the App can drive a `ForEach` with `id: \.self` without Core
/// inventing an identifier: two matches at the same line and offset in the same
/// document are the same match.
public struct MarkdownSearchMatch: Equatable, Hashable, Sendable {
    /// The "heading index" (SPEC §2.3) of the innermost section this match falls
    /// in — the last heading, in document order, that starts on or before
    /// `lineNumber` — or `nil` when the match precedes the document's first
    /// heading (or the document has no headings at all).
    ///
    /// Numbered exactly like `OutlineItem.id` and `RenderBlock.heading(id:)`:
    /// 0-based, assigned by a recursive document-order walk over *every*
    /// `Heading` node, block quotes and list items included. That is what makes
    /// this value usable directly as a `ScrollViewReader` anchor.
    public let headingIndex: Int?
    /// 1-based line number within the document's source text.
    public let lineNumber: Int
    /// The match's half-open offset range inside `lineText`, measured in
    /// `Character`s (extended grapheme clusters), so
    /// `Array(lineText)[matchRange]` is exactly the matched text.
    public let matchRange: Range<Int>
    /// The full source line containing the match, newline stripped — the
    /// snippet the App shows next to the search field.
    public let lineText: String

    public init(headingIndex: Int?, lineNumber: Int, matchRange: Range<Int>, lineText: String) {
        self.headingIndex = headingIndex
        self.lineNumber = lineNumber
        self.matchRange = matchRange
        self.lineText = lineText
    }
}

/// Plain-substring search over a markdown document, with each hit tagged with
/// the heading index of the section it lives in.
///
/// Pure and deterministic: same input, same output. No UI framework imports —
/// the App owns highlighting and scrolling, this owns *where* the hits are.
public enum MarkdownTextSearch {
    /// Finds every occurrence of `query` in `text`, in document order.
    ///
    /// - Parameters:
    ///   - text: The document's raw markdown source.
    ///   - query: The literal substring to look for. Not a regular expression,
    ///     and not trimmed — a query of `" the "` searches for the spaces too.
    ///     A query that is empty or entirely whitespace yields `[]`.
    ///   - caseSensitive: When `false` (the default), characters are compared
    ///     after `lowercased()`; no locale-sensitive folding is applied.
    /// - Returns: Matches sorted by ascending `lineNumber`, then by ascending
    ///   `matchRange.lowerBound`. Repeated occurrences on one line each get
    ///   their own match and never overlap: the scan resumes at the end of the
    ///   previous hit, so `"aaaa"` searched for `"aa"` yields `0..<2` and
    ///   `2..<4`, not three overlapping hits.
    public static func matches(
        in text: String,
        query: String,
        caseSensitive: Bool = false
    ) -> [MarkdownSearchMatch] {
        guard !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        let needle = Array(query)
        guard !needle.isEmpty else { return [] }

        let lines = sourceLines(of: text)
        guard !lines.isEmpty else { return [] }

        // Section starts, in document order and non-decreasing by line.
        let boundaries = headingBoundaries(in: text)

        var result: [MarkdownSearchMatch] = []
        var nextBoundary = 0
        var currentHeadingIndex: Int?

        for (offset, line) in lines.enumerated() {
            let lineNumber = offset + 1
            // A heading's own line belongs to that heading's section, so this
            // advances on `<=`, not `<`.
            while nextBoundary < boundaries.count, boundaries[nextBoundary].startLine <= lineNumber {
                currentHeadingIndex = boundaries[nextBoundary].headingIndex
                nextBoundary += 1
            }

            for range in ranges(of: needle, in: line, caseSensitive: caseSensitive) {
                result.append(
                    MarkdownSearchMatch(
                        headingIndex: currentHeadingIndex,
                        lineNumber: lineNumber,
                        matchRange: range,
                        lineText: line
                    )
                )
            }
        }

        return result
    }

    // MARK: - Heading index mapping

    /// The source line a heading starts on, paired with its heading index.
    private struct HeadingBoundary {
        let headingIndex: Int
        let startLine: Int
    }

    /// Parses `text` and returns one boundary per `Heading`, in document order.
    ///
    /// Deliberately re-parses rather than consuming `MarkdownOutline` or
    /// `MarkdownRenderer` output: the SPEC §2.3 parity gate wants each heading
    /// index derivation to stand on its own and be cross-checked by tests
    /// (`MarkdownTextSearchTests.testHeadingIndexParityWithOutline`), not to
    /// share one implementation that could drift silently.
    ///
    /// Using the AST — rather than scanning for `#` with a regex — is what keeps
    /// `# not a heading` inside a fenced code block from shifting the indices:
    /// cmark never produces a `Heading` node for it.
    private static func headingBoundaries(in text: String) -> [HeadingBoundary] {
        // Default `ParseOptions` (empty set) leave source positions enabled —
        // `.disableSourcePosOpts` is opt-in — and match how `MarkdownRenderer`
        // and `MarkdownOutline` parse.
        let document = Document(parsing: text)
        var boundaries: [HeadingBoundary] = []
        var headingCount = 0
        collectHeadings(in: document, count: &headingCount, into: &boundaries)
        return boundaries
    }

    /// Depth-first, document-order walk mirroring `MarkdownOutline.extract` —
    /// every `Heading` is numbered, including ones nested in block quotes and
    /// list items.
    private static func collectHeadings(
        in markup: any Markup,
        count: inout Int,
        into boundaries: inout [HeadingBoundary]
    ) {
        for child in markup.children {
            if let heading = child as? Heading {
                let index = count
                count += 1
                // A heading built outside of parsing has no range; it cannot
                // occur here, but skipping the boundary (while still consuming
                // the index) keeps the numbering aligned with `OutlineItem.id`
                // rather than silently shifting it.
                if let line = heading.range?.lowerBound.line {
                    // Clamp to non-decreasing so the single forward cursor in
                    // `matches(in:query:caseSensitive:)` is always valid.
                    let startLine = max(line, boundaries.last?.startLine ?? line)
                    boundaries.append(HeadingBoundary(headingIndex: index, startLine: startLine))
                }
                // A heading's children are inline nodes — no nested headings.
            } else {
                collectHeadings(in: child, count: &count, into: &boundaries)
            }
        }
    }

    // MARK: - Line splitting

    /// Splits `text` the way cmark counts lines: on `\n`, `\r\n`, and a lone
    /// `\r`, and on nothing else. Notably *not* `components(separatedBy: .newlines)`,
    /// which also breaks on U+000B/U+000C/U+0085/U+2028/U+2029 and would put
    /// every later line number out of step with the AST's `SourceRange`s.
    ///
    /// Swift already merges a CRLF pair into one `Character`, so no lookahead
    /// is needed. A trailing newline does not produce an extra empty line.
    private static func sourceLines(of text: String) -> [String] {
        var lines: [String] = []
        var current = ""
        for character in text {
            if character == "\n" || character == "\r\n" || character == "\r" {
                lines.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty {
            lines.append(current)
        }
        return lines
    }

    // MARK: - Substring scan

    /// Non-overlapping occurrences of `needle` in `line`, as `Character` offsets.
    ///
    /// Compares `Character` to `Character` rather than searching a `lowercased()`
    /// copy of the line: lowercasing can change a string's grapheme-cluster
    /// count, which would make the resulting offsets point at the wrong place in
    /// the original `lineText`.
    private static func ranges(
        of needle: [Character],
        in line: String,
        caseSensitive: Bool
    ) -> [Range<Int>] {
        let haystack = Array(line)
        guard needle.count <= haystack.count else { return [] }

        var result: [Range<Int>] = []
        var start = 0
        let lastStart = haystack.count - needle.count

        while start <= lastStart {
            var matched = 0
            while matched < needle.count,
                  equals(haystack[start + matched], needle[matched], caseSensitive: caseSensitive) {
                matched += 1
            }
            if matched == needle.count {
                result.append(start ..< (start + needle.count))
                start += needle.count
            } else {
                start += 1
            }
        }

        return result
    }

    private static func equals(_ lhs: Character, _ rhs: Character, caseSensitive: Bool) -> Bool {
        caseSensitive ? lhs == rhs : lhs.lowercased() == rhs.lowercased()
    }
}
