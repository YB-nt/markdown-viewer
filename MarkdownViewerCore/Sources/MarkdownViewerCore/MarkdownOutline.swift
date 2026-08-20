import Markdown

/// A single heading extracted from a markdown document, used to build the
/// collapsible TOC/outline sidebar (see `ref/img/ref2.png`, `ref3.png`).
public struct OutlineItem: Equatable, Identifiable, Sendable {
    public let id: Int
    public let level: Int
    public let title: String

    public init(id: Int, level: Int, title: String) {
        self.id = id
        self.level = level
        self.title = title
    }
}

public enum MarkdownOutline {
    /// Walks the document's top-level headings in source order and returns
    /// them as a flat list carrying each heading's nesting level.
    public static func extract(from markdown: String) -> [OutlineItem] {
        let document = Document(parsing: markdown)
        var items: [OutlineItem] = []
        for child in document.children {
            guard let heading = child as? Heading else { continue }
            items.append(OutlineItem(id: items.count, level: heading.level, title: heading.plainText))
        }
        return items
    }
}
