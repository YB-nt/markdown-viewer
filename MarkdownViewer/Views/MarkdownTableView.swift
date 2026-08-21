import SwiftUI
import MarkdownViewerCore

/// Renders a GFM table (`RenderBlock.table`) with `Grid`.
///
/// ## Spanned cells
///
/// `swift-markdown` keeps a placeholder cell in the row for every position that
/// a preceding merged cell already covers, and marks it with `colspan == 0` or
/// `rowspan == 0`. Those placeholders must be **skipped**, not drawn as empty
/// cells — drawing them would push the real cells out of their columns.
///
/// Column spans are honoured via `.gridCellColumns(_:)`. Row spans have no
/// `Grid` equivalent, so a row-spanning cell is drawn once in its starting row
/// and the rows below simply have one fewer cell.
struct MarkdownTableView: View {
    let alignments: [RenderTable.Alignment?]
    let head: [RenderTableCell]
    let rows: [[RenderTableCell]]
    /// Inline styling inherited from enclosing blocks (a table can sit inside a
    /// blockquote or a list item).
    var baseStyle: InlineStyle = .body

    private var theme: MarkdownTheme { .dark }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            Grid(alignment: .topLeading, horizontalSpacing: 16, verticalSpacing: 8) {
                if !head.isEmpty {
                    GridRow {
                        ForEach(visible(head)) { positioned in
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
                        ForEach(visible(row)) { positioned in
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

    /// A cell that should actually be drawn, paired with the column it starts in.
    private struct PositionedCell: Identifiable {
        /// The cell's index within its row — also its starting column, because
        /// covered positions keep their placeholder slot.
        let id: Int
        let cell: RenderTableCell
    }

    /// Drops the `colspan == 0` / `rowspan == 0` placeholders left behind by
    /// merged cells.
    private func visible(_ row: [RenderTableCell]) -> [PositionedCell] {
        row.enumerated().compactMap { index, cell in
            guard cell.colspan > 0, cell.rowspan > 0 else { return nil }
            return PositionedCell(id: index, cell: cell)
        }
    }

    @ViewBuilder
    private func cell(
        _ positioned: PositionedCell,
        isHeader: Bool,
        definesColumnAlignment: Bool
    ) -> some View {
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

    private func cellStyle(isHeader: Bool) -> InlineStyle {
        var style = baseStyle
        style.bold = style.bold || isHeader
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
