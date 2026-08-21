import SwiftUI
import MarkdownViewerCore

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
        decorate(Text(verbatim: value).font(style.font), style)
    }

    private static func monospaced(_ value: String, _ style: InlineStyle) -> Text {
        decorate(Text(verbatim: value).font(style.font.monospaced()), style)
    }

    /// `` `inline code` `` — monospaced *and* tinted with the code background, so
    /// it reads as a chip inside running text. Needs `AttributedString` because a
    /// per-run background cannot be expressed with `Text` view modifiers.
    private static func inlineCode(_ value: String, _ style: InlineStyle) -> Text {
        var attributed = AttributedString(value)
        attributed.font = style.font.monospaced()
        attributed.backgroundColor = MarkdownTheme.dark.codeBackground
        attributed.foregroundColor = MarkdownTheme.dark.codeForeground
        return decorate(Text(attributed), style)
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
