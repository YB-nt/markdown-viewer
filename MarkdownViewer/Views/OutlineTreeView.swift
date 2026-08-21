import SwiftUI
import MarkdownViewerCore

/// The sidebar's collapsible heading tree (SPEC §4.1, `ref/img/ref2.png`).
///
/// Emits `List` rows and owns no `List`/`ScrollView` of its own: the enclosing
/// `List` in `ContentView` supplies the scrolling, the chrome, and the selection
/// binding this view's rows are tagged for (see `OutlineRow`).
///
/// ## Why not `DisclosureGroup`
///
/// SPEC §4.1's sketch folds with `DisclosureGroup`, but its label swallows the
/// row's tap to toggle itself: on macOS, clicking a parent heading to navigate
/// to it instead hid that heading's children, whether the label held a `.plain`
/// button, a `.borderless` button, or a `.tag`-ed row for list selection (all
/// three verified in the running app). Folding is therefore driven by an
/// explicit chevron button and the row stays an ordinary selectable list row —
/// the same division of labour Finder and Xcode sidebars use, and what
/// `ref2.png` implies by having the titles act as jump links.
struct OutlineTreeView: View {
    let items: [OutlineItem]
    /// Ids of the headings whose children are hidden. Stored *inverted* (which
    /// items are closed, not which are open) so a freshly opened document shows
    /// its whole tree the way `ref2.png` does, without having to seed the set
    /// from the outline first.
    @Binding var collapsed: Set<Int>

    var body: some View {
        // One `ForEach` element per row, rather than a view that recurses into
        // itself: `List` selection only picks up a `.tag` from a row it can see
        // directly in the `ForEach` content, so the recursion happens while
        // flattening the tree instead of while building the view.
        ForEach(visibleRows) { row in
            OutlineRow(item: row.item, depth: row.depth, collapsed: $collapsed)
                .tag(row.item.id)
        }
    }

    /// A heading paired with its nesting depth. Depth is distinct from
    /// `item.level`: a document may skip levels (an `###` directly under a `#`),
    /// and it is the tree shape, not the heading level, that indentation
    /// describes.
    private struct Row: Identifiable {
        let item: OutlineItem
        let depth: Int
        var id: Int { item.id }
    }

    /// The tree in document order with the subtrees of collapsed headings left
    /// out — i.e. exactly the rows currently on screen.
    private var visibleRows: [Row] {
        var rows: [Row] = []

        func appendSubtree(_ items: [OutlineItem], depth: Int) {
            for item in items {
                rows.append(Row(item: item, depth: depth))
                if !collapsed.contains(item.id) {
                    appendSubtree(item.children, depth: depth + 1)
                }
            }
        }

        appendSubtree(items, depth: 0)
        return rows
    }
}

/// One heading row: a fold chevron (only for items that have children) plus the
/// title.
///
/// The row is tagged by its caller with the heading index, so the enclosing
/// `List`'s selection binding picks it up on click — no `Button`, no tap
/// gesture, which keeps the native sidebar behaviours (highlight, arrow-key
/// navigation, and the compact-width `NavigationSplitView` push) for free.
///
/// That tag is the heading index, which SPEC §2.3's parity gate guarantees is
/// the same value `MarkdownDocumentView` tags the rendered heading block with —
/// so the selection feeds `ScrollViewReader.scrollTo` untranslated.
private struct OutlineRow: View {
    let item: OutlineItem
    let depth: Int
    @Binding var collapsed: Set<Int>

    private var theme: MarkdownTheme { .dark }
    private var hasChildren: Bool { !item.children.isEmpty }
    private var isExpanded: Bool { !collapsed.contains(item.id) }

    var body: some View {
        HStack(spacing: 4) {
            chevron
            Text(item.title)
                .font(OutlineTypography.row(level: item.level))
                .foregroundStyle(theme.foreground)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.leading, CGFloat(depth) * OutlineTypography.indent)
        .frame(maxWidth: .infinity, alignment: .leading)
        // Without this only the glyphs are clickable, not the whole row.
        .contentShape(Rectangle())
        .accessibilityHint("Scroll the document to this heading")
    }

    /// Kept in the layout even for leaf rows (just hidden) so titles at the same
    /// depth line up whether or not their neighbours have children.
    private var chevron: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.15)) {
                if isExpanded {
                    collapsed.insert(item.id)
                } else {
                    collapsed.remove(item.id)
                }
            }
        } label: {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(theme.secondaryForeground)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .frame(width: OutlineTypography.chevronWidth, height: 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(hasChildren ? 1 : 0)
        .disabled(!hasChildren)
        .accessibilityLabel(isExpanded ? "Collapse section" : "Expand section")
    }
}

/// Sidebar-only metrics. Kept out of `MarkdownTypography`/`MarkdownLayout`,
/// which are scoped to the rendered document pane: the outline needs a much
/// flatter font ramp, since a 32pt `h1` row would dwarf the sidebar.
private enum OutlineTypography {
    /// Leading inset per nesting level — the same 12pt step the flat outline
    /// used for `level - 1`, now applied to tree depth.
    static let indent: CGFloat = 12
    static let chevronWidth: CGFloat = 12

    /// Carries the heading *level*, which is what distinguishes an `##` from an
    /// `###` when a document skips a level and both land at the same depth.
    static func row(level: Int) -> Font {
        switch level {
        case 1: return .system(size: 13, weight: .semibold)
        case 2: return .system(size: 12, weight: .medium)
        default: return .system(size: 12, weight: .regular)
        }
    }
}
