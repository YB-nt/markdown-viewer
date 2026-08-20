import Markdown

/// Converts a markdown string into the UI-independent `RenderBlock` tree.
///
/// See `SPEC.md` §1.2. Parsing uses the default `ParseOptions` (empty set), so
/// DocC-only constructs (`BlockDirective`, `SymbolLink`, Doxygen commands) are
/// never produced by the parser and need no handling here.
public enum MarkdownRenderer {
    /// Parses `markdown` and returns its block-level render tree in document order.
    ///
    /// Deterministic and pure: the same input always yields the same ids.
    public static func render(_ markdown: String) -> [RenderBlock] {
        let document = Document(parsing: markdown)
        // Opaque ids start above the last heading index so the "heading index"
        // space and the opaque space never overlap — see RenderTree.swift.
        var builder = RenderTreeBuilder(opaqueIDStart: Self.headingCount(in: document))
        return builder.blocks(in: document.children)
    }

    /// Number of `Heading` nodes in the whole subtree (blockquotes/lists included).
    private static func headingCount(in markup: any Markup) -> Int {
        var count = markup is Heading ? 1 : 0
        for child in markup.children {
            count += headingCount(in: child)
        }
        return count
    }
}

// MARK: - Builder

/// Depth-first, document-order converter holding the two id counters
/// described in `RenderBlock`'s documentation.
private struct RenderTreeBuilder {
    /// Counts `Heading` nodes only, from 0 — the "heading index" contract (SPEC §2.3).
    private var nextHeadingID = 0
    /// Counts every other block (and every list item), for `ForEach` uniqueness only.
    private var nextOpaqueID: Int

    init(opaqueIDStart: Int) {
        self.nextOpaqueID = opaqueIDStart
    }

    private mutating func takeHeadingID() -> Int {
        defer { nextHeadingID += 1 }
        return nextHeadingID
    }

    private mutating func takeOpaqueID() -> Int {
        defer { nextOpaqueID += 1 }
        return nextOpaqueID
    }

    // MARK: Blocks

    mutating func blocks(in children: MarkupChildren) -> [RenderBlock] {
        var result: [RenderBlock] = []
        for child in children {
            if let block = block(from: child) {
                result.append(block)
            }
        }
        return result
    }

    /// Returns `nil` for markup that is deliberately not rendered (SPEC §1.4).
    private mutating func block(from markup: any Markup) -> RenderBlock? {
        // Ids are taken *before* descending so they follow document order.
        switch markup {
        case let heading as Heading:
            let id = takeHeadingID()
            return .heading(id: id, level: heading.level, inlines: inlines(in: heading.children))

        case let paragraph as Paragraph:
            let id = takeOpaqueID()
            return .paragraph(id: id, inlines: inlines(in: paragraph.children))

        case let blockQuote as BlockQuote:
            let id = takeOpaqueID()
            return .blockQuote(id: id, blocks: blocks(in: blockQuote.children))

        case let list as OrderedList:
            let id = takeOpaqueID()
            return .orderedList(id: id, startIndex: list.startIndex, items: listItems(in: list.listItems))

        case let list as UnorderedList:
            let id = takeOpaqueID()
            return .unorderedList(id: id, items: listItems(in: list.listItems))

        case let codeBlock as CodeBlock:
            return .codeBlock(id: takeOpaqueID(), language: codeBlock.language, code: codeBlock.code)

        case let table as Table:
            let id = takeOpaqueID()
            return .table(
                id: id,
                alignments: table.columnAlignments.map { $0.map(RenderTable.Alignment.init) },
                head: table.head.cells.map(cell(from:)),
                rows: table.body.rows.map { row in row.cells.map(cell(from:)) }
            )

        case is ThematicBreak:
            return .thematicBreak(id: takeOpaqueID())

        case let html as HTMLBlock:
            return .htmlBlock(id: takeOpaqueID(), rawHTML: html.rawHTML)

        default:
            // BlockDirective / CustomBlock / Doxygen* — not produced with the
            // default ParseOptions, and explicitly out of scope (SPEC §1.4).
            return nil
        }
    }

    private mutating func listItems(
        in items: LazyMapSequence<MarkupChildren, ListItem>
    ) -> [RenderListItem] {
        var result: [RenderListItem] = []
        for item in items {
            let id = takeOpaqueID()
            let checkbox: Bool?
            switch item.checkbox {
            case .checked: checkbox = true
            case .unchecked: checkbox = false
            case nil: checkbox = nil
            }
            result.append(RenderListItem(id: id, checkbox: checkbox, blocks: blocks(in: item.children)))
        }
        return result
    }

    private func cell(from cell: Table.Cell) -> RenderTableCell {
        RenderTableCell(
            inlines: inlines(in: cell.children),
            colspan: cell.colspan,
            rowspan: cell.rowspan
        )
    }

    // MARK: Inlines

    /// Inline conversion never touches the id counters — no `Heading` can occur
    /// inside inline content — so it stays non-mutating.
    private func inlines(in children: MarkupChildren) -> [RenderInline] {
        children.flatMap { inline(from: $0) }
    }

    /// Returns a list so unrecognized containers can be spliced into their parent.
    private func inline(from markup: any Markup) -> [RenderInline] {
        switch markup {
        case let text as Markdown.Text:
            return [.text(text.string)]
        case let emphasis as Emphasis:
            return [.emphasis(inlines(in: emphasis.children))]
        case let strong as Strong:
            return [.strong(inlines(in: strong.children))]
        case let strikethrough as Strikethrough:
            return [.strikethrough(inlines(in: strikethrough.children))]
        case let code as InlineCode:
            return [.code(code.code)]
        case let link as Link:
            return [.link(
                destination: link.destination,
                title: link.title,
                children: inlines(in: link.children)
            )]
        case let image as Image:
            return [.image(source: image.source, title: image.title, altText: image.plainText)]
        case is LineBreak:
            return [.lineBreak]
        case is SoftBreak:
            return [.softBreak]
        case let html as InlineHTML:
            return [.inlineHTML(html.rawHTML)]
        default:
            // e.g. InlineAttributes — keep the text, drop the unsupported wrapper.
            return inlines(in: markup.children)
        }
    }
}

// MARK: - Alignment mapping

private extension RenderTable.Alignment {
    init(_ alignment: Table.ColumnAlignment) {
        switch alignment {
        case .left: self = .left
        case .center: self = .center
        case .right: self = .right
        }
    }
}
