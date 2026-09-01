import SwiftUI
import MarkdownViewerCore

/// Renders a GFM table (`RenderBlock.table`) with `Grid`.
///
/// ## Spanned cells
///
/// `swift-markdown` keeps a placeholder cell in the row for every position that
/// a preceding merged cell already covers, and marks it with `colspan == 0` or
/// `rowspan == 0`. `Grid` assigns columns by *declaration order*, so the two
/// placeholders need opposite treatment:
///
/// - `colspan == 0` — covered from the **left, within this same row**. The
///   merging cell already claims the column via `.gridCellColumns(_:)`, so the
///   slot is genuinely gone from the row and the placeholder is dropped.
/// - `rowspan == 0` — covered from **above**. Nothing in *this* row widens to
///   claim the column, so dropping the placeholder would shift every cell to its
///   right one column left. It is kept as an empty, unsized slot instead.
///
/// Column spans are honoured via `.gridCellColumns(_:)`. Row spans have no
/// `Grid` equivalent, so a row-spanning cell's content is drawn once in its
/// starting row; the rows below get the blank slot described above rather than
/// a continuation of that content.
struct MarkdownTableView: View {
    let alignments: [RenderTable.Alignment?]
    let head: [RenderTableCell]
    let rows: [[RenderTableCell]]
    /// Inline styling inherited from enclosing blocks (a table can sit inside a
    /// blockquote or a list item).
    var baseStyle: InlineStyle = .body

    /// The find-in-document query, or `""`. Read from the environment for the
    /// same reason `RenderBlockView` does: `baseStyle` carries what an enclosing
    /// *block* imposes, and the search query is not that.
    @Environment(\.searchHighlightQuery) private var highlightQuery

    private var theme: MarkdownTheme { .dark }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
                if !head.isEmpty {
                    GridRow {
                        ForEach(slots(head)) { positioned in
                            cell(positioned, isHeader: true, definesColumnAlignment: true)
                        }
                    }
                    rule()
                }

                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 {
                        rule()
                    }
                    GridRow {
                        ForEach(slots(row)) { positioned in
                            cell(
                                positioned,
                                isHeader: false,
                                // `Grid` wants a column's alignment declared by a
                                // single cell; the header row does it when there
                                // is one, otherwise the first body row.
                                definesColumnAlignment: head.isEmpty && index == 0
                            )
                        }
                    }
                }
            }
            .padding(12)
        }
        .background(theme.codeBackground.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: MarkdownLayout.cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: MarkdownLayout.cornerRadius, style: .continuous)
                .strokeBorder(theme.divider, lineWidth: 1)
        )
    }

    // MARK: - Cells

    /// A slot that occupies a column position in the rendered `GridRow`, paired
    /// with the column it starts in.
    private struct PositionedCell: Identifiable {
        /// The cell's index within its row — also its starting column, because
        /// covered positions keep their placeholder slot.
        let id: Int
        let cell: RenderTableCell
        /// `true` when a row-spanning cell above already covers this position
        /// (`rowspan == 0`). Nothing is drawn, but the slot is still emitted so
        /// the cells to its right keep their columns.
        let isCoveredFromAbove: Bool
    }

    /// Turns a row's cells into the slots to emit into a `GridRow`.
    ///
    /// `colspan == 0` placeholders are dropped (the merging cell to their left
    /// already claims the column); `rowspan == 0` placeholders are kept as empty
    /// slots. See the type's doc comment for why the two differ.
    private func slots(_ row: [RenderTableCell]) -> [PositionedCell] {
        row.enumerated().compactMap { index, cell in
            guard cell.colspan > 0 else { return nil }
            return PositionedCell(
                id: index,
                cell: cell,
                isCoveredFromAbove: cell.rowspan == 0
            )
        }
    }

    @ViewBuilder
    private func cell(
        _ positioned: PositionedCell,
        isHeader: Bool,
        definesColumnAlignment: Bool
    ) -> some View {
        if positioned.isCoveredFromAbove {
            // Holds the column position without drawing anything or influencing
            // the column's width / the row's height. A covered slot can never be
            // in the alignment-defining row (nothing sits above the first row),
            // so it never declares a column alignment.
            Color.clear
                .gridCellUnsizedAxes([.horizontal, .vertical])
                .gridCellColumns(Int(positioned.cell.colspan))
        } else {
            let style = cellStyle(isHeader: isHeader)
            let content = InlineTextBuilder.text(positioned.cell.inlines, style: style)
                .fixedSize(horizontal: false, vertical: true)

            // A spanning cell straddles columns, so it must not declare a single
            // column's alignment.
            if definesColumnAlignment, positioned.cell.colspan == 1 {
                content
                    .gridColumnAlignment(horizontalAlignment(forColumn: positioned.id))
            } else {
                content
                    .gridCellColumns(Int(positioned.cell.colspan))
            }
        }
    }

    private func cellStyle(isHeader: Bool) -> InlineStyle {
        var style = baseStyle
        style.bold = style.bold || isHeader
        style.highlight = highlightQuery
        return style
    }

    private func horizontalAlignment(forColumn column: Int) -> HorizontalAlignment {
        guard column < alignments.count, let alignment = alignments[column] else {
            return .leading
        }
        switch alignment {
        case .left: return .leading
        case .center: return .center
        case .right: return .trailing
        }
    }

    private func rule() -> some View {
        Rectangle()
            .fill(theme.divider)
            .frame(height: 1)
            .gridCellUnsizedAxes(.horizontal)
    }
}
