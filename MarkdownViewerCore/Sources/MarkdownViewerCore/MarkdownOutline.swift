import Markdown

/// A single heading extracted from a markdown document, used to build the
/// collapsible TOC/outline sidebar (see `ref/img/ref2.png`, `ref3.png`).
///
/// Items form a tree: a heading of level `L` owns every following heading of a
/// deeper level, up to the next heading of level `<= L`.
public struct OutlineItem: Equatable, Identifiable, Sendable {
    /// The document's "heading index" (SPEC §2.3): headings are numbered from 0
    /// in the order a full recursive, document-order walk encounters them.
    /// Deliberately independent of any other Core type — `MarkdownOutline`
    /// re-parses the markdown string on its own.
    public let id: Int
    /// The markdown heading level, 1...6.
    public let level: Int
    /// The heading's text with inline markup stripped.
    public let title: String
    /// Headings nested under this one, in document order.
    public var children: [OutlineItem]

    public init(id: Int, level: Int, title: String, children: [OutlineItem] = []) {
        self.id = id
        self.level = level
        self.title = title
        self.children = children
    }
}

public enum MarkdownOutline {
    /// Parses `markdown` and returns its headings as a nested outline tree.
    ///
    /// Every `Heading` node in the document is collected, including headings
    /// nested inside block quotes, list items, and other containers. Ids follow
    /// the heading-index contract (SPEC §2.3): 0-based, assigned in the order of
    /// a recursive document-order walk.
    public static func extract(from markdown: String) -> [OutlineItem] {
        let document = Document(parsing: markdown)
        var flat: [OutlineItem] = []
        collectHeadings(in: document, into: &flat)
        return nest(flat)
    }

    /// Depth-first, document-order walk of the whole subtree rooted at `markup`,
    /// appending one flat `OutlineItem` per `Heading` encountered.
    private static func collectHeadings(in markup: Markup, into items: inout [OutlineItem]) {
        for child in markup.children {
            if let heading = child as? Heading {
                items.append(
                    OutlineItem(id: items.count, level: heading.level, title: heading.plainText)
                )
                // A heading's own children are inline nodes only — no nested
                // headings possible — so there is nothing further to descend into.
            } else {
                collectHeadings(in: child, into: &items)
            }
        }
    }

    /// "Open heading stack" nesting: scanning the flat sequence in document
    /// order, a heading of level `L` becomes a child of the most recent open
    /// heading with level `< L`, or a root item when no such heading is open.
    private static func nest(_ flat: [OutlineItem]) -> [OutlineItem] {
        /// Headings opened but not yet closed, in strictly increasing level order.
        var stack: [OutlineItem] = []
        var roots: [OutlineItem] = []

        /// Closes every open heading whose level is `>= level`, attaching each to
        /// its parent (or to the roots when the stack empties).
        func closeHeadings(downTo level: Int) {
            while let finished = stack.last, finished.level >= level {
                stack.removeLast()
                if stack.isEmpty {
                    roots.append(finished)
                } else {
                    stack[stack.count - 1].children.append(finished)
                }
            }
        }

        for heading in flat {
            closeHeadings(downTo: heading.level)
            stack.append(heading)
        }
        // Heading levels are always >= 1, so 0 closes whatever is still open.
        closeHeadings(downTo: 0)

        return roots
    }
}
