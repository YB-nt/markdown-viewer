import SwiftUI

/// The strip of open documents above the rendered pane — the window's own
/// document plus every file opened out of the workspace, as browser-style tabs.
///
/// ## Why there is no new state here
///
/// `DocumentSession` already *is* the list of open documents
/// (`openDocuments`/`activeDocumentID`), because that is what the workspace
/// sidebar has been driving since 2026-08-27. A tab strip that kept its own
/// ordering or its own idea of "current" would be a second source of truth for
/// the same thing, and the two would drift the first time a file was closed from
/// the sidebar. So this view owns nothing: it reads the session, and every tap
/// goes back through `open(_:)` / `close(_:)` / `activateHostDocument()` — the
/// same calls the sidebar rows make. Sidebar and strip therefore cannot
/// disagree; they are two renderings of one array.
///
/// That session is per-window as of 2026-08-29 (it used to be a slice of the
/// app-wide `WorkspaceStore`), which is what makes these tabs behave like a
/// browser's: window B opening a file no longer adds a tab to window A.
///
/// The tabs are session-scoped in the other sense too: `openDocuments` is not a
/// persisted "recent files" history. Closing the window empties it.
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
    /// This window's open documents. Passed in by `ContentView`, which owns it —
    /// see `DocumentSession` for why it is not in the environment.
    let session: DocumentSession
    /// What to call the document `DocumentGroup` opened this window with. Passed
    /// in rather than derived here so it matches the pinned sidebar row's title
    /// exactly, including its fallback.
    let hostDocumentName: String
    /// The file `DocumentGroup` opened this window with, when it has one on disk.
    /// Used to keep the host from appearing twice — once as its own tab and once
    /// as an entry in the open list. See `tabs` for the one path that can still
    /// do that now that the open list is per-window.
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
    /// ## Why the host is still filtered out of the open list
    ///
    /// This filter was added for a path that no longer exists. `openDocuments`
    /// used to be app-wide, so opening `X.md` from window B's sidebar put `X`
    /// into the list window A was reading; if `X` was window A's own document,
    /// window A drew two tabs for one file — the host tab and the shared-list
    /// tab — while its sidebar drew one, because `listedFiles` was already
    /// dropping the host (`_workspace/53_qa_report.md` F-1). Since the open list
    /// became per-window (`DocumentSession`, 2026-08-29), window B cannot put
    /// anything into this window's list at all, and that path is gone.
    ///
    /// It is kept as defence, and not merely out of caution: one path survives.
    /// Everything that calls `session.open(_:)` in this window hands it a URL
    /// that `WorkspaceFilesSection.listedFiles` has already filtered by this very
    /// rule, so the host cannot enter the list *at the moment of opening*. What
    /// that cannot rule out is `hostDocumentURL` changing afterwards:
    /// `DocumentGroup` supplies it, and iOS's own Rename — restored on
    /// 2026-08-26 when the Files tab went — rewrites it under a live window.
    /// Open `X.md` from the sidebar, have `X.md` deleted or moved out from under
    /// the scan, then rename this window's own document to `X.md`, and the host
    /// identity now equals an entry still sitting in `openDocuments` with its
    /// text held in memory (see `WorkspaceStore.rescan`, which deliberately does
    /// not evict vanished files). Contrived, but reachable without leaving the
    /// app, and the filter costs one comparison.
    ///
    /// Keeping it also keeps the strip and the sidebar deriving their contents
    /// from one shared rule (`URL.workspaceIdentity`) rather than two, which is
    /// the property `_workspace/55_qa_report.md` signed off on.
    ///
    /// One consequence, unchanged: if the only entry in the open list is this
    /// window's own host file, the filter empties `others`, so the window falls
    /// back to one tab and draws no strip. That screen is still named correctly
    /// — it renders this window's own document, which is what the system title
    /// bar says.
    private var tabs: [TabItem] {
        let others: [OpenDocument]
        if let hostIdentity {
            others = session.openDocuments.filter { $0.id.workspaceIdentity != hostIdentity }
        } else {
            others = session.openDocuments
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
    ///
    /// Kept for exactly as long as the filter in `tabs` is kept, and reachable
    /// through exactly the same surviving path — the two are one correction. A
    /// filter that drops a tab without this would drop that tab's highlight with
    /// it, which is the "document rendered with nothing lit" half of
    /// `_workspace/53_qa_report.md` F-1.
    private var activeTabID: URL? {
        guard let active = session.activeDocumentID else { return nil }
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
            // `DocumentSession` has nothing to close for it.
            if let url = item.id {
                Button {
                    session.close(url)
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
            session.activateHostDocument()
            return
        }
        // `open(_:)` on an already-open file just re-activates it — no second
        // disk read — so switching tabs goes through the same call the sidebar
        // row makes rather than reaching for a separate "activate" API.
        session.open(url)
    }

    /// A tab's identity: the open document's URL, or nil for the host document —
    /// which is precisely how `DocumentSession.activeDocumentID` spells the same
    /// distinction, so "is this tab active" is one comparison with no mapping.
    private struct TabItem: Identifiable {
        let id: URL?
        let name: String
    }
}
