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
    @Environment(\.documentConfiguration) private var documentConfiguration

    private var theme: MarkdownTheme { .dark }

    var body: some View {
        NavigationSplitView {
            sidebar
                .navigationTitle(sidebarTab.rawValue)
        } detail: {
            ScrollView {
                MarkdownDocumentView(blocks: blocks)
            }
            .background(theme.background)
        }
        .onAppear {
            blocks = MarkdownRenderer.render(document.text)
            if let url = documentConfiguration?.fileURL {
                recentDocuments.record(url)
            }
        }
        .onChange(of: document.text) { _, newText in
            blocks = MarkdownRenderer.render(newText)
        }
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

    private var outlineList: some View {
        // Flat list of the top-level headings for now — the collapsible nested
        // tree is Track E (SPEC §4.1).
        List(MarkdownOutline.extract(from: document.text)) { item in
            Text(item.title)
                .padding(.leading, CGFloat(item.level - 1) * 12)
        }
        .scrollContentBackground(.hidden)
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
