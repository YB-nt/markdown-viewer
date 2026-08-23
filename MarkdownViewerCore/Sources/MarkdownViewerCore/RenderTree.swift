/// UI-independent render tree for a parsed markdown document.
///
/// These types are the contract between `MarkdownViewerCore` (which owns the
/// `swift-markdown` AST) and the SwiftUI app target: the app never imports
/// `Markdown`, it only switches over `RenderBlock`/`RenderInline`.
///
/// See `SPEC.md` §1 "Core — MarkdownRenderTree".

// MARK: - Blocks

/// A block-level element of a rendered markdown document.
///
/// ## The two meanings of `id`
///
/// - `.heading(id:)` carries the **heading index**: the document is walked
///   recursively (whole subtree — headings nested inside blockquotes and list
///   items included) in document order, and every `Heading` node encountered is
///   numbered from 0. This is the only id with meaning outside this module:
///   `OutlineItem.id` implements the same contract independently, so the app can
///   use it as a scroll anchor (`SPEC.md` §2.3, §4.2).
/// - Every other case carries an **opaque id** — a document-order counter whose
///   only purpose is `ForEach`/`.id()` uniqueness in SwiftUI. Do not attach any
///   meaning to it outside `MarkdownViewerCore`; the numbering scheme may change.
///
/// Both id spaces are disjoint, so mixing headings and other blocks in a single
/// `ForEach` never produces a duplicate id (see `MarkdownRenderer` for how).
public enum RenderBlock: Identifiable, Equatable, Hashable, Sendable {
    /// `#`–`######`. `level` is 1...6.
    case heading(id: Int, level: Int, inlines: [RenderInline])
    /// A plain paragraph of inline content.
    case paragraph(id: Int, inlines: [RenderInline])
    /// A `>` quote, which can contain any block content.
    case blockQuote(id: Int, blocks: [RenderBlock])
    /// An ordered list. `startIndex` is the number the first item renders with.
    case orderedList(id: Int, startIndex: UInt, items: [RenderListItem])
    /// A bulleted list.
    case unorderedList(id: Int, items: [RenderListItem])
    /// A fenced or indented code block. `language` is the fence's info string.
    case codeBlock(id: Int, language: String?, code: String)
    /// A GFM table. `alignments` has one entry per column (`nil` = unspecified).
    case table(
        id: Int,
        alignments: [RenderTable.Alignment?],
        head: [RenderTableCell],
        rows: [[RenderTableCell]]
    )
    /// A `---` horizontal rule.
    case thematicBreak(id: Int)
    /// A raw HTML block. The HTML is **not** parsed — the app is expected to
    /// show it as escaped monospace text (`SPEC.md` §1.4).
    case htmlBlock(id: Int, rawHTML: String)

    public var id: Int {
        switch self {
        case let .heading(id, _, _): return id
        case let .paragraph(id, _): return id
        case let .blockQuote(id, _): return id
        case let .orderedList(id, _, _): return id
        case let .unorderedList(id, _): return id
        case let .codeBlock(id, _, _): return id
        case let .table(id, _, _, _): return id
        case let .thematicBreak(id): return id
        case let .htmlBlock(id, _): return id
        }
    }
}

/// One item of an ordered or unordered list.
public struct RenderListItem: Identifiable, Equatable, Hashable, Sendable {
    /// An opaque document-order id, for `ForEach` uniqueness only.
    public let id: Int
    /// `nil` for a regular list item; `true`/`false` for a GFM task-list item
    /// (mapped from `ListItem.checkbox`).
    public let checkbox: Bool?
    /// The item's block content (a list item can hold paragraphs, nested lists, …).
    public let blocks: [RenderBlock]

    public init(id: Int, checkbox: Bool?, blocks: [RenderBlock]) {
        self.id = id
        self.checkbox = checkbox
        self.blocks = blocks
    }
}

/// Namespace for table-related render types.
public enum RenderTable {
    /// Column alignment, mapped from `Table.ColumnAlignment`.
    public enum Alignment: Equatable, Hashable, Sendable {
        case left
        case center
        case right
    }
}

/// One cell of a GFM table.
public struct RenderTableCell: Equatable, Hashable, Sendable {
    public let inlines: [RenderInline]
    /// Columns this cell spans. `1` is a normal cell; `0` means the cell is
    /// covered by a preceding cell in the same row and should not be rendered.
    public let colspan: UInt
    /// Rows this cell spans. `1` is a normal cell; `0` means the cell is covered
    /// by a cell in a row above. Its content is not drawn (the covering cell owns
    /// it), but its column position must still be reserved — renderers that assign
    /// columns by position will shift every following cell if they drop it.
    public let rowspan: UInt

    public init(inlines: [RenderInline], colspan: UInt = 1, rowspan: UInt = 1) {
        self.inlines = inlines
        self.colspan = colspan
        self.rowspan = rowspan
    }
}

// MARK: - Inlines

/// An inline-level element inside a heading, paragraph, or table cell.
public enum RenderInline: Equatable, Hashable, Sendable {
    case text(String)
    case emphasis([RenderInline])
    case strong([RenderInline])
    /// GFM `~~strikethrough~~`.
    case strikethrough([RenderInline])
    /// `` `inline code` `` — the literal code, without backticks.
    case code(String)
    case link(destination: String?, title: String?, children: [RenderInline])
    case image(source: String?, title: String?, altText: String)
    /// A hard line break (two trailing spaces or a backslash).
    case lineBreak
    /// A newline inside a paragraph, which renderers usually collapse to a space.
    case softBreak
    /// Raw inline HTML, preserved verbatim and never parsed (`SPEC.md` §1.4).
    case inlineHTML(String)
}
