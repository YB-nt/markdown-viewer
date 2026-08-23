import SwiftUI
import MarkdownViewerCore

/// Which sidebar pane is showing (SPEC §5 / ref3.png's Files-Outline segments).
enum SidebarTab: String, CaseIterable, Identifiable {
    case files = "Files"
    case outline = "Outline"

    var id: Self { self }
}

struct ContentView: View {
    @Binding var document: MarkdownFile

    /// No `columnVisibility` here on purpose: plain `NavigationSplitView` keeps
    /// the automatic adaptation — two columns on macOS and regular-width iPad, a
    /// collapsed navigation stack on compact iPhone. `preferredCompactColumn`
    /// *is* set, because the collapsed stack's default root is the sidebar,
    /// which left an iPhone user looking at an outline with the document
    /// nowhere in reach (`_workspace/19_qa_report_ios.md` FAIL-2). The detail is
    /// the root instead; the outline sits one back-navigation away and pushes
    /// back to the detail when a heading is picked. Regular width ignores this
    /// value entirely, so macOS/iPad keep their two-column behaviour unchanged.
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    @StateObject private var recentDocuments = RecentDocumentsStore.shared
    @State private var sidebarTab: SidebarTab = .outline
    /// Parsed once per document change instead of on every `body` evaluation —
    /// re-parsing the whole file while scrolling would be wasteful.
    @State private var blocks: [RenderBlock] = []
    /// Extracted alongside `blocks`, for the same reason: the sidebar rebuilds on
    /// every selection change and every fold, and re-parsing the document each
    /// time would make those interactions pay for a full parse.
    @State private var outline: [OutlineItem] = []
    /// The heading the user picked in the outline — a heading index, which is
    /// also the `.id()` its rendered block carries (SPEC §2.3 parity gate).
    @State private var selectedHeading: Int?
    /// Folded outline rows; see `OutlineTreeView.collapsed` for why it stores
    /// the closed items rather than the open ones.
    @State private var collapsedHeadings: Set<Int> = []
    @Environment(\.documentConfiguration) private var documentConfiguration
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    private var theme: MarkdownTheme { .dark }

    /// True only where `NavigationSplitView` has collapsed into a stack — iPhone,
    /// and an iPad in Slide Over. The sidebar's list behaves differently enough
    /// there (see `outlineList`) that the two cases cannot share one branch.
    private var isCompactSidebar: Bool {
        #if os(iOS)
        horizontalSizeClass == .compact
        #else
        false
        #endif
    }

    var body: some View {
        NavigationSplitView(preferredCompactColumn: $compactColumn) {
            sidebar
                // The default sidebar column is ~150pt wide, which the outline
                // tree's per-level indentation eats through fast — deep rows
                // truncated to "Chapte…". Still user-resizable, just not
                // unusable on first open.
                .navigationSplitViewColumnWidth(min: 180, ideal: 240)
                // No `.navigationTitle` here: `DocumentGroup` already puts the
                // document's name in the navigation bar, and stacking a second
                // "Outline"/"Files" bar on top of it cost ~26% of an iPhone
                // screen and produced two back buttons to the same place
                // (FAIL-4). The segmented picker below already names the pane.
                .modifier(CompactSidebarChrome(isEnabled: isCompactSidebar))
        } detail: {
            // SPEC §4.2: the outline scrolls the document. `MarkdownDocumentView`
            // already tags every block with `.id(block.id)`, and a heading's id is
            // the same heading index `OutlineItem` uses, so the selection value
            // goes straight into `scrollTo` with no mapping in between.
            ScrollViewReader { proxy in
                ScrollView {
                    MarkdownDocumentView(blocks: blocks)
                }
                .background(theme.background)
                .onChange(of: selectedHeading) { _, heading in
                    guard let heading else { return }
                    withAnimation {
                        proxy.scrollTo(heading, anchor: .top)
                    }
                }
                // On compact width the detail is pushed *after* the selection
                // changes, so it misses the `onChange` above — this catches up
                // once the column is on screen. On macOS/iPad the detail is
                // already visible and `selectedHeading` is nil on appear, so
                // this is a no-op there.
                .onAppear {
                    guard let heading = selectedHeading else { return }
                    proxy.scrollTo(heading, anchor: .top)
                }
            }
            // Nothing hides the detail column's floating back button at regular
            // width, even though it overlaps the document (the iPad half of
            // FAIL-4): `.navigationBarBackButtonHidden` does not reach it — it
            // belongs to the split view, not to a stack this view owns — and
            // hiding the whole bar with `.toolbar(.hidden, for: .navigationBar)`
            // takes the "Show Sidebar" control down with it, stranding anyone
            // who collapses the sidebar (both measured on an iPad Pro 13-inch
            // simulator). Left as-is deliberately: it is cosmetic, and the
            // alternatives are worse.
        }
        .onAppear {
            reload(document.text)
            if let url = documentConfiguration?.fileURL {
                recentDocuments.record(url)
            }
        }
        .onChange(of: document.text) { _, newText in
            reload(newText)
        }
    }

    /// Re-derives everything that depends on the document text. Selection and
    /// fold state are dropped rather than carried over: both are keyed by heading
    /// index, and an edit can renumber the headings under them.
    private func reload(_ text: String) {
        blocks = MarkdownRenderer.render(text)
        outline = MarkdownOutline.extract(from: text)
        selectedHeading = nil
        collapsedHeadings = []
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            Picker("Sidebar", selection: $sidebarTab) {
                ForEach(SidebarTab.allCases) { tab in
                    Text(tab.rawValue).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 8)
            .padding(.vertical, 6)

            Divider()

            switch sidebarTab {
            case .files:
                filesList
            case .outline:
                outlineList
            }
        }
        // SPEC §3.2: the app is dark whatever the system colorScheme is, so the
        // chrome takes its color from the palette too, not from the platform.
        .background(theme.sidebarBackground)
        .foregroundStyle(theme.foreground)
    }

    @ViewBuilder
    private var outlineList: some View {
        if outline.isEmpty {
            VStack {
                Spacer()
                Text("No headings")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else if isCompactSidebar {
            // Compact width gets its own list because both of the regular-width
            // list's mechanisms break when `NavigationSplitView` collapses
            // (measured on an iPhone 17, `_workspace/19_qa_report_ios.md`):
            //
            // * `List(selection:)` falls back to UIKit's edit-mode-only
            //   selection, so taps on a row do nothing at all — hence
            //   `.rowTap` activation, which carries its own highlight.
            // * `.listStyle(.sidebar)` degrades to inset-grouped, whose opaque
            //   white row backgrounds `.scrollContentBackground(.hidden)` does
            //   not reach — 1.6:1 contrast against `theme.foreground` (FAIL-3).
            //   `.plain` plus a cleared row background keeps the palette.
            List {
                OutlineTreeView(
                    items: outline,
                    collapsed: $collapsedHeadings,
                    selection: $selectedHeading,
                    activation: .rowTap,
                    onActivate: { _ in compactColumn = .detail }
                )
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        } else {
            // Selection is the `List`'s, not each row's own tap handler: that is
            // what keeps native row highlighting and arrow-key navigation on
            // macOS and regular-width iPad. Folding is separate — see
            // `OutlineRow`.
            List(selection: $selectedHeading) {
                OutlineTreeView(
                    items: outline,
                    collapsed: $collapsedHeadings,
                    selection: $selectedHeading,
                    activation: .listSelection
                )
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private var filesList: some View {
        if recentDocuments.documents.isEmpty {
            // v1 stub: recents only, no directory browsing (SPEC §5).
            VStack {
                Spacer()
                Text("No recent documents")
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .frame(maxWidth: .infinity)
        } else {
            List(recentDocuments.documents) { recent in
                VStack(alignment: .leading, spacing: 2) {
                    Text(recent.name)
                    Text(recent.location)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
                // Same FAIL-3 white-card problem as the outline list, and the
                // same fix. Safe to apply unconditionally here: this list has no
                // selection binding, so there is no highlight to erase.
                .listRowBackground(Color.clear)
            }
            .scrollContentBackground(.hidden)
        }
    }

}

/// Drops the collapsed split view's own navigation bar while the sidebar column
/// is the one on screen.
///
/// On compact width that bar sits directly under `DocumentGroup`'s, repeating the
/// document's name and its "back to the file browser" button — the leftover half
/// of FAIL-4. The detail column keeps its bar, because on compact that is where
/// the back button leading to the outline lives.
private struct CompactSidebarChrome: ViewModifier {
    let isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if isEnabled {
            content.toolbar(.hidden, for: .navigationBar)
        } else {
            content
        }
        #else
        content
        #endif
    }
}
