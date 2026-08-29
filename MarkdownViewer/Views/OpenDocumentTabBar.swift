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
/// ## Why naming the open documents falls to the app at all
///
/// Option B (see `WorkspaceStore`) renders a file the window's title bar does not
/// know about: on iOS that title comes from `UIDocumentBrowserViewController`, and
/// on macOS it is the document's proxy icon — neither is this app's to retitle,
/// and overriding them would put the wrong name on the system's own rename
/// affordance. So the app has to state the active file's name in its own content,
/// and this strip is where it does. A scrolling breadcrumb above the document did
/// that job until 2026-08-29 (`_workspace/56_input.md`); the strip names the same
/// file in a place that stays put and lets you switch away from it, so the
/// breadcrumb was removed rather than kept as a second statement of one name.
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
    /// The file `DocumentGroup` opened this window with, when it has one on disk.
    /// Needed — not merely nice — because `openDocuments` is app-wide while this
    /// is per-window: without it the strip cannot tell that one of the open
    /// documents *is* this window's document. See `tabs`.
    let hostDocumentURL: URL?

    private var theme: MarkdownTheme { .dark }

    /// Height of one tab's tap target, and of the strip around it. Fixed sizes
    /// rather than Dynamic Type, matching the sidebar rows this strip sits
    /// alongside (`WorkspaceRow` uses 11/12/10pt fixed).
    private static let tabHeight: CGFloat = 28
    private static let stripHeight: CGFloat = 36
    /// Long file names truncate rather than pushing the other tabs out of reach.
    /// A ceiling, not a fixed width — short names still get short tabs.
    private static let maxTitleWidth: CGFloat = 160

    /// The window's own document, normalized for comparison against the open
    /// list — the same `workspaceIdentity` rule `WorkspaceFilesSection.listedFiles`
    /// filters its rows by, so the strip and the sidebar hold the same files.
    private var hostIdentity: URL? { hostDocumentURL?.workspaceIdentity }

    /// One entry per thing that can be looked at: the host document first, then
    /// the workspace files in the order they were opened.
    ///
    /// ## Why the host is filtered out of the open list
    ///
    /// `WorkspaceStore` is one instance for the whole app
    /// (`MarkdownViewerApp.swift`), so `openDocuments` is shared by every window,
    /// while `hostDocumentURL` differs per window. Opening `X.md` from window
    /// B's sidebar therefore puts `X` into the list window A is reading — and if
    /// `X` is window A's own document, window A drew two tabs for one file: the
    /// host tab and the shared-list tab. Its sidebar drew one, because
    /// `listedFiles` was already dropping the host. An earlier revision of this
    /// comment called that "a code path that does not exist"; it exists
    /// (`_workspace/53_qa_report.md` F-1).
    ///
    /// So the host is dropped from the open list here by the identical rule, and
    /// the strip holds exactly what the sidebar holds. The deeper oddity — that
    /// window B's tap changes what window A renders at all, because
    /// `activeDocumentID` is shared too — is the workspace feature's existing
    /// design, not this strip's to change.
    ///
    /// One consequence, since the removed breadcrumb used to cover it: if the
    /// *only* thing in the shared open list is window A's own host file, this
    /// filter empties `others`, so window A falls back to one tab and draws no
    /// strip. That screen is still named correctly — what it renders is window A's
    /// own document, which is exactly what the system title bar says. Nothing has
    /// to name it here.
    private var tabs: [TabItem] {
        let others: [OpenDocument]
        if let hostIdentity {
            others = workspace.openDocuments.filter { $0.id.workspaceIdentity != hostIdentity }
        } else {
            others = workspace.openDocuments
        }
        return [TabItem(id: nil, name: hostDocumentName)]
            + others.map { TabItem(id: $0.id, name: $0.name) }
    }

    /// Which tab `activeDocumentID` should light up.
    ///
    /// Identity, except when the active document is the file this window already
    /// has as its host: that tab was just filtered out of `tabs`, so pointing at
    /// its URL would light up nothing and the strip would show a document being
    /// rendered with no tab claiming it. The host tab is the one showing that
    /// file, so it is the one that reads as current.
    private var activeTabID: URL? {
        guard let active = workspace.activeDocumentID else { return nil }
        guard let hostIdentity, active.workspaceIdentity == hostIdentity else { return active }
        return nil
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
        let isActive = activeTabID == item.id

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
                    // The glyph carries the dimming, not the name — exactly how
                    // `WorkspaceRow` splits these two.
                    Image(systemName: isActive ? "doc.text.fill" : "doc.text")
                        .font(.system(size: 10))
                        .foregroundStyle(isActive ? theme.foreground : theme.secondaryForeground)
                    // `theme.foreground` whether or not this tab is active. The
                    // file name is the primary text of the control — the thing
                    // you read to pick a document — not a caption, and dimming it
                    // to `secondaryForeground` put 12pt text at 3.20:1 on the
                    // strip's background, under WCAG AA's 4.5:1
                    // (`_workspace/53_qa_report.md` F-2). The sidebar row this
                    // strip is supposed to match already does it this way:
                    // constant colour, weight alone for state
                    // (`WorkspaceSidebar.swift`, `WorkspaceRow.label`).
                    Text(item.name)
                        .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                        .foregroundStyle(theme.foreground)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: Self.maxTitleWidth, alignment: .leading)
                }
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
