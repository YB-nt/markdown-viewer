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
///
/// ## Why a row can pick itself (`Activation`)
///
/// The rows were originally selected purely through the enclosing
/// `List(selection:)` — no tap handler anywhere, which is what keeps native
/// highlighting and arrow-key navigation on macOS. Simulator testing then showed
/// that mechanism is regular-width-only: once `NavigationSplitView` collapses
/// (iPhone, iPad in Slide Over), `List(selection:)` reverts to UIKit's
/// edit-mode-only selection and a tap on a row does nothing whatsoever
/// (`_workspace/19_qa_report_ios.md` FAIL-2). `Activation` therefore picks the
/// mechanism per platform: the list's selection where it works, an explicit tap
/// handler where it does not.
struct OutlineTreeView: View {
    /// How a row becomes the selected heading.
    enum Activation {
        /// Rows carry a `.tag` and the enclosing `List(selection:)` drives the
        /// binding — macOS and regular-width iPadOS.
        case listSelection
        /// Rows write the binding from their own tap gesture and draw their own
        /// highlight — compact width, where `.listSelection` is inert.
        case rowTap
    }

    let items: [OutlineItem]
    /// Ids of the headings whose children are hidden. Stored *inverted* (which
    /// items are closed, not which are open) so a freshly opened document shows
    /// its whole tree the way `ref2.png` does, without having to seed the set
    /// from the outline first.
    @Binding var collapsed: Set<Int>
    /// The picked heading. Written by the enclosing `List` under
    /// `.listSelection` and by the rows themselves under `.rowTap`; read in both
    /// modes, so `.rowTap` can highlight without a `List` selection.
    @Binding var selection: Int?
    var activation: Activation = .listSelection
    /// Fires on every activation, including re-picking the heading that is
    /// already selected — which `selection`'s `onChange` would not report, and
    /// which compact width needs in order to navigate back to the document.
    var onActivate: (Int) -> Void = { _ in }

    var body: some View {
        // One `ForEach` element per row, rather than a view that recurses into
        // itself: `List` selection only picks up a `.tag` from a row it can see
        // directly in the `ForEach` content, so the recursion happens while
        // flattening the tree instead of while building the view.
        ForEach(visibleRows) { row in
            OutlineRow(
                item: row.item,
                depth: row.depth,
                collapsed: $collapsed,
                activation: activation,
                isSelected: selection == row.item.id,
                activate: {
                    selection = row.item.id
                    onActivate(row.item.id)
                }
            )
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
/// Under `.listSelection` the row is tagged by its caller with the heading index
/// and the enclosing `List`'s selection binding picks it up on click — no
/// `Button`, no tap gesture, which keeps the native sidebar behaviours
/// (highlight, arrow-key navigation) for free. Under `.rowTap` the row owns the
/// tap and paints its own selected background, because the list's mechanism does
/// not run at compact width.
///
/// That tag is the heading index, which SPEC §2.3's parity gate guarantees is
/// the same value `MarkdownDocumentView` tags the rendered heading block with —
/// so the selection feeds `ScrollViewReader.scrollTo` untranslated.
private struct OutlineRow: View {
    let item: OutlineItem
    let depth: Int
    @Binding var collapsed: Set<Int>
    let activation: OutlineTreeView.Activation
    let isSelected: Bool
    let activate: () -> Void

    private var theme: MarkdownTheme { .dark }
    private var hasChildren: Bool { !item.children.isEmpty }
    private var isExpanded: Bool { !collapsed.contains(item.id) }
    private var handlesOwnTap: Bool { activation == .rowTap }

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
        // Both modifiers are no-ops outside `.rowTap`: at regular width the list
        // itself handles the tap, the highlight, and the row background, and
        // overriding any of those would regress macOS/iPad.
        .modifier(RowTapActivation(isEnabled: handlesOwnTap, activate: activate))
        .modifier(
            RowTapBackground(
                isEnabled: handlesOwnTap,
                isSelected: isSelected,
                selectedColor: theme.divider
            )
        )
        .accessibilityHint("Scroll the document to this heading")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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

/// Adds the row's own tap handler, and only in `.rowTap` mode — an
/// unconditional `.onTapGesture` would take over the click macOS's
/// `List(selection:)` is already handling.
///
/// The fold chevron stays reachable underneath it: it is a real `Button`, and
/// SwiftUI delivers the touch to the innermost handler, so tapping the chevron
/// folds without also selecting the row (verified on an iPhone 17 simulator).
private struct RowTapActivation: ViewModifier {
    let isEnabled: Bool
    let activate: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.onTapGesture(perform: activate)
        } else {
            content
        }
    }
}

/// Replaces the list-drawn row background in `.rowTap` mode: clear so the dark
/// sidebar shows through (iOS's collapsed column otherwise draws opaque white
/// inset-grouped rows), and the palette's divider tone to mark the selected row
/// now that the list's own highlight no longer runs.
private struct RowTapBackground: ViewModifier {
    let isEnabled: Bool
    let isSelected: Bool
    let selectedColor: Color

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content
                .listRowBackground(isSelected ? selectedColor : Color.clear)
                .listRowSeparatorTint(MarkdownTheme.dark.divider)
        } else {
            content
        }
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
