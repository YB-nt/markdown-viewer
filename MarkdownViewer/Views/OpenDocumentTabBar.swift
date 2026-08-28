import SwiftUI

/// The strip of open documents above the rendered pane — the window's own
/// document plus every file opened out of the workspace, as browser-style tabs.
///
/// ## Why there is no new state here
///
/// `WorkspaceStore` already *is* the list of open documents
/// (`openDocuments`/`activeDocumentID`), because that is what the workspace
/// sidebar has been driving since 2026-08-27. A tab strip that kept its own
/// ordering or its own idea of "current" would be a second source of truth for
/// the same thing, and the two would drift the first time a file was closed from
/// the sidebar. So this view owns nothing: it reads the store, and every tap
/// goes back through `open(_:)` / `close(_:)` / `activateHostDocument()` — the
/// same calls the sidebar rows make. Sidebar and strip therefore cannot
/// disagree; they are two renderings of one array.
///
/// The tabs are session-scoped for the same reason: `openDocuments` is, and this
/// is not a persisted "recent files" history. Closing the app empties it.
///
/// ## Why the host document is always a tab
///
/// `DocumentGroup` opened this window with a document, and that document is what
/// `ContentView` renders whenever `activeDocumentID` is nil — so it is one of the
/// things you can be looking at, and it needs a tab like the rest. The sidebar
/// pins it as a row too, but only when it has a URL on disk (a row in that list
/// is identified by URL). A tab only needs a name, so the host tab is here
/// unconditionally: without it, a window whose document has no URL would show
/// tabs you can switch *away* to and no way back short of closing every one of
/// them.
///
/// ## Why it hides itself at one document
///
/// With nothing open from the workspace there is exactly one tab, and a tab strip
/// showing a single tab is a permanent band of chrome that can never be used for
/// anything — the same objection that got the old segmented Files/Outline picker
/// deleted (`_workspace/38_input.md`). `body` emits nothing at all in that state,
/// so the detail pane is byte-for-byte the layout it was before this feature for
/// every user who has not opened a second file.
struct OpenDocumentTabBar: View {
    let workspace: WorkspaceStore
    /// What to call the document `DocumentGroup` opened this window with. Passed
    /// in rather than derived here so it matches the pinned sidebar row's title
    /// exactly, including its fallback.
    let hostDocumentName: String

    private var theme: MarkdownTheme { .dark }

    /// Height of one tab's tap target, and of the strip around it. Fixed sizes
    /// rather than Dynamic Type, matching the sidebar rows this strip sits
    /// alongside (`WorkspaceRow` uses 11/12/10pt fixed).
    private static let tabHeight: CGFloat = 28
    private static let stripHeight: CGFloat = 36
    /// Long file names truncate rather than pushing the other tabs out of reach.
    /// A ceiling, not a fixed width — short names still get short tabs.
    private static let maxTitleWidth: CGFloat = 160

    /// One entry per thing that can be looked at: the host document first, then
    /// the workspace files in the order they were opened.
    ///
    /// No de-duplication against the host's own URL. The sidebar already keeps
    /// the host file out of its scanned list (`WorkspaceFilesSection.listedFiles`),
    /// so the only way the same file could appear twice is a code path that does
    /// not exist — and if one ever did, two honest tabs that each work is a better
    /// failure than a document that is open and has no tab.
    private var tabs: [TabItem] {
        [TabItem(id: nil, name: hostDocumentName)]
            + workspace.openDocuments.map { TabItem(id: $0.id, name: $0.name) }
    }

    var body: some View {
        let items = tabs
        if items.count > 1 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(items) { item in
                        tab(item)
                    }
                }
                .padding(.horizontal, 6)
                .frame(height: Self.stripHeight)
            }
            // A `ScrollView` is greedy on both axes, so without this it would
            // split the detail column with the document instead of sitting on top
            // of it. Only the *height* is pinned — the tabs themselves stay
            // content-sized and scroll horizontally once they overflow.
            .frame(height: Self.stripHeight)
            .background(theme.sidebarBackground)
            .overlay(alignment: .bottom) {
                Rectangle()
                    .fill(theme.divider)
                    .frame(height: 1)
            }
        }
    }

    private func tab(_ item: TabItem) -> some View {
        let isActive = workspace.activeDocumentID == item.id

        return HStack(spacing: 4) {
            // A real `Button`, and a *sibling* of the close button rather than
            // its parent: nesting one button inside another's label is what stops
            // the inner control receiving clicks on macOS (the same rule
            // `WorkspaceRow` follows). Being two buttons is also what gives
            // assistive technology two separate stops — the tab, and its ✕ —
            // which is what this strip wants and what a `List` row could not have
            // (see `WorkspaceRow`'s doc comment for that story).
            Button {
                activate(item)
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isActive ? "doc.text.fill" : "doc.text")
                        .font(.system(size: 10))
                    Text(item.name)
                        .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: Self.maxTitleWidth, alignment: .leading)
                }
                .foregroundStyle(isActive ? theme.foreground : theme.secondaryForeground)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.name)
            .accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)

            // The host tab has no ✕, exactly as its sidebar row has none: it is
            // the window's document, not something the workspace opened, and
            // `WorkspaceStore` has nothing to close for it.
            if let url = item.id {
                Button {
                    workspace.close(url)
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(theme.secondaryForeground)
                        .frame(width: 18, height: 18)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                // Named for its file: a strip of tabs all offering "Close" tells
                // VoiceOver nothing about which one is about to go
                // (`_workspace/46_qa_report.md` F-2, the same finding on the
                // sidebar's ✕).
                .accessibilityLabel("Close \(item.name)")
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, item.id == nil ? 8 : 4)
        .frame(height: Self.tabHeight)
        // `theme.divider` for the active tab, the same fill `WorkspaceRow` uses
        // for the active sidebar row, so one document reads as "current" in the
        // same tone in both places. The text weight and the filled glyph carry
        // the state as well, for anyone who cannot separate two greys 8 RGB steps
        // apart.
        .background(
            RoundedRectangle(cornerRadius: 5)
                .fill(isActive ? theme.divider : Color.clear)
        )
    }

    private func activate(_ item: TabItem) {
        guard let url = item.id else {
            workspace.activateHostDocument()
            return
        }
        // `open(_:)` on an already-open file just re-activates it — no second
        // disk read — so switching tabs goes through the same call the sidebar
        // row makes rather than reaching for a separate "activate" API.
        workspace.open(url)
    }

    /// A tab's identity: the open document's URL, or nil for the host document —
    /// which is precisely how `WorkspaceStore.activeDocumentID` spells the same
    /// distinction, so "is this tab active" is one comparison with no mapping.
    private struct TabItem: Identifiable {
        let id: URL?
        let name: String
    }
}
