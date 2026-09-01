import SwiftUI
import MarkdownViewerCore

/// Renders one `RenderBlock` — the recursive workhorse of the detail pane.
///
/// Blocks that carry nested blocks (blockquote, list items) recurse back into
/// this view, so a heading inside a blockquote or a list still renders (and
/// still carries its scroll anchor, see `MarkdownDocumentView`).
struct RenderBlockView: View {
    let block: RenderBlock
    /// Inline styling inherited from enclosing blocks — a blockquote sets
    /// `italic` here rather than relying on a `.italic()` container modifier,
    /// which a `Text`'s own explicit `.font(_:)` would discard.
    var baseStyle: InlineStyle = .body

    /// The find-in-document query, or `""`. Read here rather than passed in
    /// because this view recurses into itself for blockquotes and list items —
    /// every nested instance picks the value up from the environment on its own,
    /// so `baseStyle` keeps carrying only what an *enclosing block* imposes.
    @Environment(\.searchHighlightQuery) private var highlightQuery

    private var theme: MarkdownTheme { .dark }

    /// `baseStyle` with the current search query folded in — the style every
    /// call into `InlineTextBuilder` from this view should start from.
    private var style: InlineStyle {
        var style = baseStyle
        style.highlight = highlightQuery
        return style
    }

    var body: some View {
        switch block {
        case let .heading(_, level, inlines):
            InlineTextBuilder.text(inlines, style: headingStyle(level: level))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, MarkdownLayout.headingTopSpacing)

        case let .paragraph(_, inlines):
            InlineTextBuilder.text(inlines, style: style)
                .lineSpacing(MarkdownLayout.lineSpacing)
                .frame(maxWidth: .infinity, alignment: .leading)

        case let .blockQuote(_, blocks):
            blockQuote(blocks)

        case let .orderedList(_, startIndex, items):
            list(items) { offset in
                Text(verbatim: "\(startIndex + UInt(offset)).")
                    .font(MarkdownTypography.body)
                    .foregroundStyle(theme.secondaryForeground)
            }

        case let .unorderedList(_, items):
            list(items) { _ in
                Text(verbatim: "•")
                    .font(MarkdownTypography.body)
                    .foregroundStyle(theme.secondaryForeground)
            }

        case let .codeBlock(_, _, code):
            codeContainer(code)

        case let .table(_, alignments, head, rows):
            MarkdownTableView(alignments: alignments, head: head, rows: rows, baseStyle: baseStyle)

        case .thematicBreak:
            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)
                .padding(.vertical, 8)

        case let .htmlBlock(_, rawHTML):
            // Never parsed — shown verbatim as monospaced text (SPEC §1.4).
            codeContainer(rawHTML)
        }
    }

    // MARK: - Styling

    /// A heading keeps whatever the enclosing block imposed (e.g. a blockquote's
    /// italic) and only swaps in the level's font.
    private func headingStyle(level: Int) -> InlineStyle {
        var style = self.style
        style.font = MarkdownTypography.heading(level: level)
        return style
    }

    /// Blockquote content — italic, per `ref/img/ref1.png`.
    ///
    /// Derived from `baseStyle`, not from `style`: this is what gets handed to
    /// the *nested* `RenderBlockView`s, and each of those folds the query in for
    /// itself. Passing an already-highlighted style down would be harmless today
    /// and wrong the moment the environment value differs by subtree.
    private var quotedStyle: InlineStyle {
        var style = baseStyle
        style.italic = true
        return style
    }

    // MARK: - Composite blocks

    /// A `>` quote: a barely-there left rule plus dimmed, italic content.
    ///
    /// `ref/img/ref1.png` shows the rule only ~11 RGB steps above the background —
    /// `blockquoteBorder` is deliberately *not* an accent bar (SPEC §3.2).
    private func blockQuote(_ blocks: [RenderBlock]) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Rectangle()
                .fill(theme.blockquoteBorder)
                .frame(width: 2)

            VStack(alignment: .leading, spacing: MarkdownLayout.blockSpacing) {
                ForEach(blocks) { nested in
                    RenderBlockView(block: nested, baseStyle: quotedStyle)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        // Color cascades into nested `Text` even when they set their own font,
        // so only the italic trait has to travel through `baseStyle`.
        .foregroundStyle(theme.secondaryForeground)
        .padding(.leading, 8)
    }

    /// Shared ordered/unordered list layout: a marker column plus the item's
    /// own block content, which may itself contain nested lists.
    private func list<Marker: View>(
        _ items: [RenderListItem],
        @ViewBuilder marker: @escaping (Int) -> Marker
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(items.enumerated()), id: \.element.id) { offset, item in
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Group {
                        if let checkbox = item.checkbox {
                            Image(systemName: checkbox ? "checkmark.square" : "square")
                                .font(MarkdownTypography.body)
                                .foregroundStyle(theme.secondaryForeground)
                        } else {
                            marker(offset)
                        }
                    }
                    .frame(width: MarkdownLayout.listMarkerWidth, alignment: .trailing)

                    VStack(alignment: .leading, spacing: MarkdownLayout.blockSpacing) {
                        ForEach(item.blocks) { nested in
                            RenderBlockView(block: nested, baseStyle: baseStyle)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    /// Fenced/indented code blocks and raw HTML blocks share this container:
    /// monospaced text on `codeBackground`, horizontally scrollable so long
    /// lines never force the whole document pane to scroll sideways.
    /// No syntax highlighting — out of scope (SPEC §1.4).
    private func codeContainer(_ code: String) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            // `CodeBlock.code` keeps the fence's trailing newline; drawing it
            // would add a phantom blank line inside the container.
            codeText(code.hasSuffix("\n") ? String(code.dropLast()) : code)
                .font(MarkdownTypography.code)
                .foregroundStyle(theme.codeForeground)
                .textSelection(.enabled)
                .padding(12)
        }
        .background(theme.codeBackground)
        .clipShape(RoundedRectangle(cornerRadius: MarkdownLayout.cornerRadius, style: .continuous))
    }

    /// A code block's text, with search hits painted when there is a query.
    ///
    /// Kept as a `Text(verbatim:)` when there is not: a fenced block can be
    /// hundreds of lines, and building an `AttributedString` for every one of
    /// them on every render pass is a cost the un-searched case should not pay.
    /// Code is highlighted at all because it is the half of a document a reader
    /// most often comes to a viewer to look something up in.
    private func codeText(_ code: String) -> Text {
        guard !highlightQuery.isEmpty else { return Text(verbatim: code) }
        var attributed = AttributedString(code)
        InlineTextBuilder.paintHighlights(&attributed, query: highlightQuery)
        return Text(attributed)
    }
}
