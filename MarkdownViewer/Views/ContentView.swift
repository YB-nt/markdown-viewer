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

    /// No forced `columnVisibility` / `preferredCompactColumn` here on purpose:
    /// plain `NavigationSplitView` keeps the automatic adaptation — two columns
    /// on macOS and regular-width iPad, a collapsed navigation stack on compact
    /// iPhone.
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

    private var theme: MarkdownTheme { .dark }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationTitle(sidebarTab.rawValue)
                // The default sidebar column is ~150pt wide, which the outline
                // tree's per-level indentation eats through fast — deep rows
                // truncated to "Chapte…". Still user-resizable, just not
                // unusable on first open.
                .navigationSplitViewColumnWidth(min: 180, ideal: 240)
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
            }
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
        } else {
            // Selection is the `List`'s, not each row's own tap handler: that is
            // what keeps native row highlighting and arrow-key navigation, and
            // on compact iPhone width it is also what lets `NavigationSplitView`
            // push the detail column. Folding is separate — see `OutlineRow`.
            List(selection: $selectedHeading) {
                OutlineTreeView(items: outline, collapsed: $collapsedHeadings)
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
            }
            .scrollContentBackground(.hidden)
        }
    }

}
