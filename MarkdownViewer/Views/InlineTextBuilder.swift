import SwiftUI
import MarkdownViewerCore

/// The query whose occurrences the rendered document should paint.
///
/// ## Why an environment value and not a parameter
///
/// The render views nest arbitrarily deep — a table inside a list item inside a
/// blockquote — so threading a query through `MarkdownDocumentView` →
/// `RenderBlockView` → `MarkdownTableView` → each recursion would touch every
/// signature on the way down to reach the two leaves that actually paint. The
/// environment carries it to those leaves and leaves the rest untouched. It also
/// means a view that does not highlight needs no opt-out: the default is `""`,
/// which is "no highlighting" everywhere.
///
/// `InlineTextBuilder` is a plain enum and cannot read the environment itself,
/// so the two views that call it (`RenderBlockView`, `MarkdownTableView`) read
/// the value and pass it in.
///
/// ## Why the *query* travels and not the matches
///
/// `MarkdownSearchMatch.matchRange` is a source coordinate. The render tree has
/// had its markup removed, so those offsets do not address the strings drawn on
/// screen — `_workspace/63_core_summary.md` is explicit that applying them here
/// would land in the wrong place on any line containing markup. Re-searching
/// each rendered run for the query string is the only thing that can be correct
/// against what is actually displayed. The consequence is that Core's match
/// count and the painted highlights are two different searches; the bar's count
/// and navigation always follow Core's (see `DocumentSearchState`).
private struct SearchHighlightQueryKey: EnvironmentKey {
    static let defaultValue = ""
}

extension EnvironmentValues {
    var searchHighlightQuery: String {
        get { self[SearchHighlightQueryKey.self] }
        set { self[SearchHighlightQueryKey.self] = newValue }
    }
}

/// The styling context an inline run inherits from its ancestors.
///
/// `RenderInline` nests (`strong([emphasis([...])])`), and SwiftUI's `Text`
/// modifiers do not compose across `+`, so the style is threaded down the
/// recursion and applied once at the leaf.
struct InlineStyle {
    var font: Font = MarkdownTypography.body
    var bold = false
    var italic = false
    var strikethrough = false
    var underline = false
    /// The find-in-document query to paint inside this run, or `""` for none.
    ///
    /// It rides along with the style rather than being a separate parameter
    /// because the style is *already* what gets threaded down the inline
    /// recursion — adding a second thing to thread would mean two parallel
    /// chains that could get out of step at a `strong(emphasis(...))` boundary.
    /// The value is filled in by the views that own an environment
    /// (`RenderBlockView`, `MarkdownTableView`); it is empty in `.body`, so a
    /// caller that never sets it never highlights.
    var highlight = ""

    static let body = InlineStyle()

    static func heading(level: Int) -> InlineStyle {
        // Weight comes from the heading font itself, so `bold` stays false here.
        InlineStyle(font: MarkdownTypography.heading(level: level))
    }
}

/// Flattens `[RenderInline]` into a single composed SwiftUI `Text`.
///
/// Unrepresentable inlines degrade gracefully rather than disappearing:
/// an image becomes its alt text, raw inline HTML becomes monospaced literal
/// text (SPEC §1.4).
enum InlineTextBuilder {
    static func text(_ inlines: [RenderInline], style: InlineStyle = .body) -> Text {
        inlines.reduce(Text(verbatim: "")) { partial, inline in
            partial + text(for: inline, style: style)
        }
    }

    private static func text(for inline: RenderInline, style: InlineStyle) -> Text {
        switch inline {
        case let .text(value):
            return plain(value, style)

        case let .emphasis(children):
            var nested = style
            nested.italic = true
            return text(children, style: nested)

        case let .strong(children):
            var nested = style
            nested.bold = true
            return text(children, style: nested)

        case let .strikethrough(children):
            var nested = style
            nested.strikethrough = true
            return text(children, style: nested)

        case let .code(value):
            return inlineCode(value, style)

        case let .link(_, _, children):
            // SPEC §3.2: links are body color + underline, deliberately with no
            // separate accent color. The destination is intentionally unused —
            // opening links is not part of the viewer's v1 scope.
            var nested = style
            nested.underline = true
            return text(children, style: nested)

        case let .image(source, title, altText):
            let label = altText.isEmpty ? (title ?? source ?? "image") : altText
            var nested = style
            nested.italic = true
            return plain(label, nested)

        case .lineBreak:
            return Text(verbatim: "\n")

        case .softBreak:
            // A newline inside a paragraph collapses to a space.
            return Text(verbatim: " ")

        case let .inlineHTML(raw):
            // Never parsed — shown verbatim as monospaced text (SPEC §1.4).
            return monospaced(raw, style)
        }
    }

    private static func plain(_ value: String, _ style: InlineStyle) -> Text {
        guard !style.highlight.isEmpty else {
            return decorate(Text(verbatim: value).font(style.font), style)
        }
        var attributed = AttributedString(value)
        attributed.font = style.font
        paintHighlights(&attributed, query: style.highlight)
        return decorate(Text(attributed), style)
    }

    private static func monospaced(_ value: String, _ style: InlineStyle) -> Text {
        guard !style.highlight.isEmpty else {
            return decorate(Text(verbatim: value).font(style.font.monospaced()), style)
        }
        var attributed = AttributedString(value)
        attributed.font = style.font.monospaced()
        paintHighlights(&attributed, query: style.highlight)
        return decorate(Text(attributed), style)
    }

    /// `` `inline code` `` — monospaced *and* tinted with the code background, so
    /// it reads as a chip inside running text. Needs `AttributedString` because a
    /// per-run background cannot be expressed with `Text` view modifiers.
    ///
    /// A search hit inside a code span overrides the chip's own background: the
    /// highlight is applied after, so the found run wins the pixels. That is the
    /// right way round — the chip says "this is code", which the monospaced face
    /// already says, while the highlight says "this is the thing you asked for".
    private static func inlineCode(_ value: String, _ style: InlineStyle) -> Text {
        var attributed = AttributedString(value)
        attributed.font = style.font.monospaced()
        attributed.backgroundColor = MarkdownTheme.dark.codeBackground
        attributed.foregroundColor = MarkdownTheme.dark.codeForeground
        paintHighlights(&attributed, query: style.highlight)
        return decorate(Text(attributed), style)
    }

    /// Paints `query`'s occurrences in `attributed`, case-insensitively.
    ///
    /// Shared by every leaf that can hold searchable text, including the code
    /// containers in `RenderBlockView`, so a hit looks the same wherever it lands.
    ///
    /// The walk advances by `upperBound` so overlapping starts are not counted
    /// twice, and bails on an empty match — `range(of:)` can hand one back for a
    /// query that normalises away, and stepping past a zero-width range is the
    /// difference between a highlight and a hang.
    static func paintHighlights(_ attributed: inout AttributedString, query: String) {
        guard !query.isEmpty else { return }
        let color = MarkdownTheme.dark.searchHighlight
        var cursor = attributed.startIndex
        while cursor < attributed.endIndex,
              let found = attributed[cursor...].range(of: query, options: [.caseInsensitive]) {
            guard found.lowerBound < found.upperBound else { return }
            attributed[found].backgroundColor = color
            cursor = found.upperBound
        }
    }

    private static func decorate(_ text: Text, _ style: InlineStyle) -> Text {
        var result = text
        if style.bold { result = result.bold() }
        if style.italic { result = result.italic() }
        if style.strikethrough { result = result.strikethrough() }
        if style.underline { result = result.underline() }
        return result
    }
}
