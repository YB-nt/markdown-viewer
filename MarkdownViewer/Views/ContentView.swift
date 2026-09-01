import SwiftUI
import MarkdownViewerCore

/// The sidebar is the outline, plus the workspace's files when a folder is open.
///
/// It used to be two panes behind a segmented `Files`/`Outline` picker, per
/// SPEC §5 and `ref3.png`. The Files pane shipped as the v1 stub that spec
/// described — a recents list with rename/remove — and was removed on
/// 2026-08-26 (`_workspace/38_input.md`) once the owner used it: its rows never
/// opened the document they named, which is the one thing a file list is for,
/// so the pane cost a permanent segmented control for a list you could only
/// read. Rename went back to the platform's own affordance rather than
/// disappearing with it — see the note on `body` where the suppression of
/// `DocumentGroup`'s title menu used to be.
///
/// A file list came back on 2026-08-27 (`_workspace/42_input.md`), built to
/// avoid both halves of that verdict. Its rows open the file they name — see
/// `WorkspaceStore` for how, and why the app reads the file itself rather than
/// handing it to `openDocument` — and there is no picker: the files are a
/// foldable section *above* the outline in the same list, present only while a
/// workspace folder is registered. With no folder open, everything below is the
/// sidebar exactly as it was, plus one footer button.
struct ContentView: View {
    @Binding var document: MarkdownFile
    /// The file this window was opened with, when it has one on disk.
    /// `DocumentGroup` supplies it; the workspace list pins it as a row so the
    /// window's own document stays reachable once workspace files are open.
    var documentURL: URL?

    /// App-wide, injected by `MarkdownViewerApp` — a registered folder belongs to
    /// the app, not to whichever file a window happens to have open.
    @Environment(WorkspaceStore.self) private var workspace
    /// This window's open documents and which one is on screen.
    ///
    /// Owned here, in `@State`, and handed to the two views that need it as an
    /// ordinary parameter — *not* injected by `MarkdownViewerApp` beside the
    /// workspace. That is the whole point of the type: `DocumentGroup` builds
    /// this content closure once per open document, so a `@State` here is one
    /// instance per window, while anything the App struct creates is one
    /// instance for the app. The open list used to live in the app-wide
    /// `WorkspaceStore`, and window B opening a file then changed what window A
    /// rendered (`_workspace/53_qa_report.md` F-1). Moving this line up to the
    /// App struct would restore that with nothing to catch it at compile time.
    ///
    /// Passed explicitly rather than through `.environment` at this level:
    /// there are exactly two consumers, both direct children, so a parameter
    /// says who needs it and cannot be shadowed by an ancestor injection.
    @State private var session = DocumentSession()
    /// Whether the workspace file section is unfolded. Per-window, like the
    /// outline's own fold state.
    @State private var filesExpanded = true

    /// `preferredCompactColumn` is set because the collapsed stack's default root
    /// is the sidebar, which left an iPhone user looking at an outline with the
    /// document nowhere in reach (`_workspace/19_qa_report_ios.md` FAIL-2). The
    /// detail is the root instead; the outline sits one back-navigation away and
    /// pushes back to the detail when a heading is picked. Regular width ignores
    /// this value entirely, so macOS/iPad keep their two-column behaviour.
    @State private var compactColumn: NavigationSplitViewColumn = .detail
    /// Starts at `.all`, **not** `.automatic` — passing this binding to
    /// `NavigationSplitView` at all turns off its own two-column auto-resolution,
    /// even when the value is `.automatic`: measured as a regression on iPad
    /// regular width, where a document opened with no sidebar at all instead of
    /// the expected two columns (`_workspace/32_qa_report.md` FAIL-1, root-caused
    /// against a parent-commit control build lacking this binding). `.all` is
    /// what actually restores that default. The binding exists so that
    /// `RegularDetailChrome`'s replacement sidebar button has something to write
    /// to (see `toggleSidebar`); nothing on macOS or at compact width ever writes
    /// to it, but SwiftUI itself writes back when the user works the sidebar
    /// column's own toggle, which is what keeps `toggleSidebar` in sync.
    @State private var columnVisibility: NavigationSplitViewVisibility = .all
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
    /// Find-in-document for this window. `@State` here, like `session`, because
    /// two windows searching the same file are two searches — see
    /// `DocumentSearchState` and, for what sharing per-window state costs,
    /// `DocumentSession`.
    @State private var search = DocumentSearchState()
    /// Bumped by `reload(_:)`. Stands in for the document text as a
    /// `.task(id:)` input: the search has to re-run when the document changes,
    /// and hashing the whole file on every body evaluation to notice that would
    /// cost more than the search it is guarding.
    @State private var documentVersion = 0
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

    /// True where `NavigationSplitView` keeps real columns *and* floats its own
    /// controls over the detail one: an iPad at regular width, and equally a
    /// large iPhone in landscape, which reports the same size class and gets the
    /// same two-column layout. Deliberately false on macOS even though macOS is
    /// also regular width — there the sidebar toggle lives in the window's
    /// toolbar, above the content rather than on top of it, so there is nothing
    /// to replace and nothing to inset around.
    private var isRegularWidthSplit: Bool {
        #if os(iOS)
        horizontalSizeClass == .regular
        #else
        false
        #endif
    }

    var body: some View {
        NavigationSplitView(
            columnVisibility: $columnVisibility,
            preferredCompactColumn: $compactColumn
        ) {
            sidebar
                // The default sidebar column is ~150pt wide, which the outline
                // tree's per-level indentation eats through fast — deep rows
                // truncated to "Chapte…". Still user-resizable, just not
                // unusable on first open.
                .navigationSplitViewColumnWidth(min: 180, ideal: 240)
                // No `.navigationTitle` here: `DocumentGroup` already puts the
                // document's name in the navigation bar, and stacking a second
                // "Outline" bar on top of it cost ~26% of an iPhone screen and
                // produced two back buttons to the same place (FAIL-4). The
                // sidebar has exactly one pane, so nothing on this screen needs
                // naming.
                .modifier(CompactSidebarChrome(isEnabled: isCompactSidebar))
        } detail: {
            // The tab strip is a sibling *above* the scroll view, not an overlay
            // or a `safeAreaInset` on it. Both of those layer over the scrolling
            // content, which is exactly the failure `RegularDetailChrome`'s doc
            // comment records — scrolled document text reading straight through
            // floating chrome. A `VStack` gives the scroll view a smaller frame
            // instead, so the document simply cannot pass behind the tabs. It
            // also puts the strip below the regular-width band and below
            // `DocumentGroup`'s bar on compact width, which is the order the
            // chrome reads in: window, then which document, then the document.
            VStack(spacing: 0) {
                OpenDocumentTabBar(
                    session: session,
                    hostDocumentName: hostDocumentName,
                    // The same `documentURL` the sidebar section gets. It no
                    // longer carries the weight it did when `openDocuments` was
                    // app-wide — see `OpenDocumentTabBar.tabs` for what is left
                    // of that path now that the open list is per-window.
                    hostDocumentURL: documentURL
                )

                // A third sibling in the same stack, for the same reason the tab
                // strip is one: an overlay or a `safeAreaInset` would let
                // scrolled document text draw through it. See
                // `DocumentSearchBar` and `RegularDetailChrome`.
                if search.isActive {
                    DocumentSearchBar(search: search)
                }

                // SPEC §4.2: the outline scrolls the document.
                // `MarkdownDocumentView` already tags every block with
                // `.id(block.id)`, and a heading's id is the same heading index
                // `OutlineItem` uses, so the selection value goes straight into
                // `scrollTo` with no mapping in between.
                ScrollViewReader { proxy in
                    ScrollView {
                        // The document is the scroll view's only content. It used
                        // to share a `VStack` with a breadcrumb naming the active
                        // workspace file; the tab strip above now names it in a
                        // place that does not scroll away, so the breadcrumb was
                        // removed rather than left to state the same thing twice
                        // (see `OpenDocumentTabBar` for the naming rationale it
                        // inherited). The full-width leading frame is kept from
                        // that stack so the scroll content's shape is unchanged.
                        MarkdownDocumentView(blocks: blocks)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            // Painted hits, or nothing at all once the bar is
                            // closed — `highlightQuery` is `""` unless the search
                            // is active, so dismissing clears the page without
                            // this view having to know the bar exists. The
                            // highlight is a re-search of the *rendered* strings;
                            // see `EnvironmentValues.searchHighlightQuery` for
                            // why it cannot use Core's ranges.
                            .environment(\.searchHighlightQuery, search.highlightQuery)
                    }
                    .onChange(of: selectedHeading) { _, heading in
                        guard let heading else { return }
                        withAnimation {
                            proxy.scrollTo(heading, anchor: .top)
                        }
                    }
                    // Search jumps use the same anchors the outline does:
                    // `MarkdownSearchMatch.headingIndex` is the heading index
                    // `MarkdownDocumentView` already tags its blocks with (SPEC
                    // §2.3 parity gate), so there is no mapping in between here
                    // either. Keyed on the request counter rather than on the
                    // anchor — consecutive matches usually share a section, and
                    // watching the anchor would make Next go quiet exactly then
                    // (see `DocumentSearchState.scrollRequest`).
                    .onChange(of: search.scrollRequest) { _, _ in
                        withAnimation {
                            if let anchor = search.currentAnchor {
                                proxy.scrollTo(anchor, anchor: .top)
                            } else if let first = blocks.first {
                                // The match sits before the first heading, or the
                                // document has none. Core reports `nil` for both
                                // and requires the caller to have a top-of-document
                                // fallback (`_workspace/63_core_summary.md`).
                                proxy.scrollTo(first.id, anchor: .top)
                            }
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
            }
            // `ignoresSafeArea` because this fill used to be the `ScrollView`'s
            // own, and a scroll view's frame runs edge to edge while a `VStack`'s
            // stops at the safe area — without it the pane would gain an
            // unpainted band under the home indicator that was never there
            // before. Backgrounds do not participate in layout, so nothing moves.
            .background(theme.background.ignoresSafeArea())
            // Replaces the split view's own floating controls with one
            // sidebar button, on an opaque band that scrolled document text
            // cannot show through — see `RegularDetailChrome`. Applied to the
            // whole detail column rather than to the scroll view alone so the
            // band stays above the tab strip; the modifier never touched the
            // `ScrollViewReader` proxy, so moving it out changes nothing else.
            .modifier(
                RegularDetailChrome(
                    isEnabled: isRegularWidthSplit,
                    isSidebarHidden: columnVisibility == .detailOnly,
                    theme: theme,
                    toggleSidebar: { toggleSidebar() },
                    showSearch: { search.activate() }
                )
            )
            // Compact width is a different situation from the regular-width one
            // `RegularDetailChrome` handles: there the split view really has
            // collapsed into a stack, and its bar is redundant with
            // `DocumentGroup`'s — see `CompactDetailChrome`. The Outline button
            // that used to live in it now hangs off the whole split view, below.
            .modifier(CompactDetailChrome(isEnabled: isCompactSidebar))
        }
        // The compact stack's own bar is hidden on both columns, so the Outline
        // button is attached out here instead, where it lands in
        // `DocumentGroup`'s bar — see `CompactDocumentBarItems`.
        .modifier(
            CompactDocumentBarItems(
                isEnabled: isCompactSidebar,
                isDetailShowing: compactColumn == .detail,
                showSidebar: { compactColumn = .sidebar },
                showSearch: { search.activate() }
            )
        )
        // `DocumentGroup`'s document title menu — the tappable file-name pill in
        // iOS's document bar, which is where the system's own "Rename" lives —
        // is deliberately left alone.
        //
        // It used to be emptied out by a `DocumentTitleMenuSuppression`
        // modifier here: rename had been moved into the Files tab so it would
        // behave identically on all three platforms, and two differently-shaped
        // entry points to one operation was worse than one. Removing the Files
        // tab (2026-08-26, `_workspace/38_input.md`) removed that rename with
        // it, so suppressing the system menu would now leave iOS with no rename
        // at all. Dropping the modifier restores it. macOS never had an
        // equivalent suppression — its rename is the window title bar's proxy
        // icon, which is system behaviour this app never touched.
        //
        // The system path is also not the one that deadlocked in
        // `_workspace/26_qa_report.md` FAIL-1: that was this app's own
        // `NSFileCoordinator` move being driven synchronously from the main
        // actor while `UIDocument`'s file presenter needed the main queue to
        // relinquish. `UIDocumentBrowserViewController`'s rename runs inside the
        // browser, on the document it already owns, and never crosses that call.
        // Publishes this window's search to the menu bar's Find items. Scene-
        // scoped rather than view-scoped so ⌘F works with the focus anywhere in
        // the window, including with nothing focused at all — a document you
        // have only scrolled has no focused control to hang a `focusedValue` on.
        .focusedSceneValue(\.documentSearch, search)
        .onAppear {
            // Idempotent across windows — see
            // `purgeLegacyPersistedStateIfNeeded`. It deletes the workspace
            // bookmark older builds wrote; nothing is restored, because a
            // workspace lasts for the run of the process and no longer.
            workspace.purgeLegacyPersistedStateIfNeeded()
            reload(renderedText)
        }
        // The debounce for find-in-document. `.task(id:)` cancels and restarts
        // on every change to the key, so the sleep below is what turns a burst
        // of keystrokes into one scan — a linear pass over the whole document is
        // cheap once and wasteful per character. Cancellation is checked after
        // the sleep because a cancelled task's `Task.sleep` throws rather than
        // returning, and a `try?` would otherwise fall straight through into the
        // work it was meant to skip.
        .task(id: SearchTrigger(query: search.query, version: documentVersion, isActive: search.isActive)) {
            guard search.isActive else { return }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            search.recompute(in: renderedText)
        }
        // One trigger covers both sources of document text: the window's own
        // document being edited underneath us, and the workspace switching which
        // file is active. `renderedText` is derived from both, so watching it
        // rather than each input keeps a single `reload` path — and, since it
        // compares by value, a switch between two identical files correctly does
        // no work.
        .onChange(of: renderedText) { _, newText in
            reload(newText)
        }
        // Closing the workspace folder closes the documents that came out of it
        // — the behaviour `WorkspaceStore.closeWorkspace()` used to implement
        // directly, back when there was a single app-wide open list to empty.
        // Now that each window owns its own, the store cannot reach them, so
        // every window watches the folder going away and clears its own. The
        // condition is on the *new* value only: `adopt` over an existing root
        // (the "change folder" path) never lets `hasWorkspace` go false, so
        // swapping folders still leaves the already-open documents alone,
        // exactly as before.
        .onChange(of: workspace.hasWorkspace) { _, hasWorkspace in
            if !hasWorkspace { session.closeAllDocuments() }
        }
    }

    /// The text the detail pane renders: the active workspace file if there is
    /// one, otherwise the document `DocumentGroup` opened this window with.
    private var renderedText: String {
        session.activeText ?? document.text
    }

    /// What the window's own document is called, for the two places that name it:
    /// the sidebar's pinned row and the tab strip. One property so the two cannot
    /// drift apart — including on the fallback, which is what an untitled or
    /// URL-less document gets.
    private var hostDocumentName: String {
        documentURL?.lastPathComponent ?? "Current Document"
    }

    /// Shows or hides the sidebar column from the detail pane's own button.
    ///
    /// Only `RegularDetailChrome` calls this, so it only ever runs on iOS at
    /// regular width — the one place where the split view's built-in controls
    /// have been hidden and something has to take their place.
    ///
    /// The starting value is `.all` (see the property above), so the first tap
    /// hides; from there it alternates between the two explicit cases, including
    /// when SwiftUI writes the value back from the sidebar column's own toggle.
    private func toggleSidebar() {
        withAnimation {
            columnVisibility = columnVisibility == .detailOnly ? .all : .detailOnly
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
        // Search results are keyed by the same heading indices and line numbers,
        // so they go stale for exactly the same reason. The bumped version
        // re-triggers the debounced `.task` above rather than searching inline:
        // a document switch and a keystroke should not run the scan twice
        // between them.
        documentVersion += 1
    }

    // MARK: - Sidebar

    /// The list, plus the workspace footer under it.
    ///
    /// The footer is the *only* piece of chrome that is always there, and it sits
    /// below the list on purpose: the outline still begins at the top of the
    /// sidebar, and a button at the bottom edge reads as an action rather than as
    /// the mode switch the removed segmented picker was. Everything else about
    /// the workspace — the file rows, the folder's name — appears only once a
    /// folder has been registered.
    private var sidebar: some View {
        VStack(spacing: 0) {
            sidebarContent
            WorkspaceSidebarFooter(workspace: workspace)
        }
        // SPEC §3.2: the app is dark whatever the system colorScheme is, so
        // the chrome takes its color from the palette too, not from the
        // platform.
        .background(theme.sidebarBackground)
        .foregroundStyle(theme.foreground)
    }

    @ViewBuilder
    private var sidebarContent: some View {
        if outline.isEmpty && !workspace.hasWorkspace {
            // Nothing to list at all. Kept as the centred placeholder it has
            // always been rather than folded into the `List` below, so the
            // no-workspace sidebar is unchanged by this feature.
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
            //
            // The workspace rows are unaffected by either: they carry their own
            // tap gesture and never went through `List(selection:)` in the first
            // place — see `WorkspaceFilesSection`.
            List {
                sidebarRows(activation: .rowTap)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        } else {
            // Selection is the `List`'s, not each row's own tap handler: that is
            // what keeps native row highlighting and arrow-key navigation on
            // macOS and regular-width iPad. Folding is separate — see
            // `OutlineRow`. The binding is the *heading* index, so the workspace
            // rows above simply carry no tag and are never selected by it.
            List(selection: $selectedHeading) {
                sidebarRows(activation: .listSelection)
            }
            .listStyle(.sidebar)
            .scrollContentBackground(.hidden)
        }
    }

    /// The rows both lists share: the workspace files (when there is a
    /// workspace) above the outline.
    ///
    /// Files above outline, not the other way round: the file list navigates
    /// *between* documents and the outline navigates *within* one, so the coarser
    /// control comes first — the same order `ref3.png` shows and the same order
    /// Finder- and Xcode-style sidebars use. The file section folds precisely
    /// because it is on top: a workspace with fifty files must not be able to
    /// push the outline out of reach.
    @ViewBuilder
    private func sidebarRows(activation: OutlineTreeView.Activation) -> some View {
        if workspace.hasWorkspace {
            WorkspaceFilesSection(
                workspace: workspace,
                session: session,
                hostDocumentURL: documentURL,
                hostDocumentName: hostDocumentName,
                isExpanded: $filesExpanded
            ) {
                // Compact width has pushed to the sidebar to reach this row, so
                // opening a file has to navigate back to the document — the same
                // thing picking an outline heading does. Ignored at regular
                // width, where the detail is already on screen.
                compactColumn = .detail
            }
        }

        if outline.isEmpty {
            Text("No headings")
                .font(.caption)
                .foregroundStyle(theme.secondaryForeground)
                .listRowBackground(Color.clear)
        } else {
            if workspace.hasWorkspace {
                // Labelled only when something else is above it. On its own the
                // outline is the whole sidebar and needs no naming — the reason
                // there has been no header here since the Files pane was removed.
                Text("Outline")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(theme.secondaryForeground)
                    .listRowBackground(Color.clear)
            }

            OutlineTreeView(
                items: outline,
                collapsed: $collapsedHeadings,
                selection: $selectedHeading,
                activation: activation,
                onActivate: { _ in compactColumn = .detail }
            )
        }
    }

}

/// The inputs that make a pending find-in-document search stale.
///
/// A value type rather than three separate `onChange`s so `.task(id:)` can
/// coalesce them: typing while the document is reloading should produce one
/// debounced scan, not one per input. `version` stands in for the document text
/// itself — see `ContentView.documentVersion` for why the text is not hashed
/// here — and `isActive` is included so that opening the bar on an unchanged
/// query still runs the first search.
private struct SearchTrigger: Equatable {
    let query: String
    let version: Int
    let isActive: Bool
}

/// Drops the collapsed split view's own navigation bar while the sidebar column
/// is the one on screen.
///
/// On compact width that bar sits directly under `DocumentGroup`'s, repeating the
/// document's name and its "back to the file browser" button — the leftover half
/// of FAIL-4. `CompactDetailChrome` now does the same for the other column, so
/// the compact stack draws no bar of its own at all.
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

/// Drops the collapsed split view's navigation bar on the detail column, the way
/// `CompactSidebarChrome` already does on the sidebar column.
///
/// ## Why the bar had to go rather than be re-decorated
///
/// The compact document screen stacked two navigation bars — `DocumentGroup`'s
/// (`y=62 h=54`, document name + back to the file browser + Actions menu) and the
/// collapsed split view's (`y=116 h=54`, the Outline button), measured on an
/// iPhone 17 in `_workspace/31_qa_report.md` §8 and re-measured unchanged in
/// `_workspace/32_qa_report.md` §3. 108pt of chrome for what is logically one
/// screen, and asymmetric with the outline screen, which had already been cut to
/// one bar.
///
/// The previous pass here could not simply hide this bar: hiding a bar takes
/// every toolbar item down with it, and the Outline button was *in* this bar, so
/// hiding it left the outline reachable only by an edge swipe that nothing on
/// screen advertises. All it could do was swap that bar's back chevron for a
/// `sidebar.left` button, which fixed the twin-chevron confusion but kept the
/// second bar.
///
/// ## What changed
///
/// The button no longer lives in this bar. `CompactDocumentBarItems` attaches it
/// *outside* `NavigationSplitView`, where it merges into `DocumentGroup`'s bar
/// instead — so the item survives hiding this one, and the constraint that forced
/// the second bar to stay is gone. See that type for the measurement confirming
/// the merge actually happens. (It notes an adjacent
/// `DocumentTitleMenuSuppression` that no longer exists — that modifier was
/// removed on 2026-08-26 to give iOS its system Rename back; the resolution rule
/// it illustrated is unchanged.)
///
/// `navigationBarBackButtonHidden` is no longer needed either: there is no bar
/// left to draw a back button in. That is not a new gap — measured against
/// `3aaf14e~1` too — a left-edge swipe on the outline screen has never returned
/// to the document; the only way back is picking a row, which already sets
/// `compactColumn = .detail` (see `onActivate` at the outline `List` call site).
private struct CompactDetailChrome: ViewModifier {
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

/// Puts the compact document screen's Outline button in `DocumentGroup`'s
/// navigation bar, so that the collapsed split view does not need a bar of its
/// own.
///
/// ## Why this works
///
/// A `.toolbar` modifier resolves against the nearest navigation container
/// *above* it. Applied here — outside `NavigationSplitView` — the nearest
/// container is the one `DocumentGroup` wraps the document in on iOS, not the
/// stack the split view collapses into. So the item lands in bar #1 and is
/// unaffected by `CompactDetailChrome` hiding bar #2.
///
/// Measured on an iPhone 17 (402x874pt) against the two-bar baseline in
/// `_workspace/31_qa_report.md` §8:
///
/// ```
/// before   navigation bars: 2
///          navBar[0] y=62  h=54  "Back" x=16 · "QA31, Actions Menu" x=72
///          navBar[1] y=116 h=54  "Outline" x=20 y=120 w=36 h=36
///          H1 "Markdown Viewer QA" y=208
/// after    navigation bars: 1
///          navBar[0] y=62  h=54  "Back" x=16 · "Outline" x=76 y=66 w=36 h=36
///                                · "QA31, Actions Menu" x=128
///          H1 "Markdown Viewer QA" y=154
/// ```
///
/// 54pt of chrome returned to the document, and the document screen now matches
/// the outline screen at one bar. `DocumentGroup`'s own back-to-the-browser
/// button and Actions menu are untouched; they just shift right to make room.
///
/// ## Why it is withdrawn on the outline screen
///
/// `isDetailShowing` is false once the stack has pushed to the sidebar column,
/// and the button is dropped there. On that screen it would be a control that
/// re-selects the column already on screen — and the outline screen's single bar
/// is the state `_workspace/31_qa_report.md` §8 signed off on, so it is left
/// exactly as it was: `Back` and `Actions Menu`, with no third control. (The
/// segmented Files/Outline picker that used to sit under that bar and name the
/// pane is gone with the Files tab; the outline is now the only thing the
/// sidebar can be showing, so there is nothing left to label.)
///
/// The glyph is `sidebar.left`, not a chevron: `DocumentGroup`'s own back button
/// is 60pt to its left in the same bar, and the whole point of the 24/28 track's
/// fix was that two identical chevrons pointing at different destinations read as
/// a rendering bug.
private struct CompactDocumentBarItems: ViewModifier {
    let isEnabled: Bool
    let isDetailShowing: Bool
    let showSidebar: () -> Void
    /// Opens the find bar. iOS has no menu bar, so this button is the visible
    /// half of what ⌘F is on the Mac — the one place in this feature where the
    /// platforms genuinely diverge, and therefore the one place it earns an
    /// `#if os(...)`. The shortcut itself is declared once for both platforms in
    /// `DocumentSearchCommands`, so an iPad with a hardware keyboard gets ⌘F
    /// from the same source as the Mac.
    let showSearch: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if isEnabled {
            // `isDetailShowing` is tested *inside* the `ToolbarItem`, never around
            // the `.toolbar` modifier itself. Branching around the modifier makes
            // the split view's whole subtree change type between
            // `_ConditionalContent` cases every time the compact column changes,
            // which tears down and rebuilds the collapsed navigation stack: the
            // outline screen still drew correctly, but XCTest live queries then
            // enumerated the document's text while the outline was on top —
            // two hosting controllers alive at once. Keeping the modifier
            // unconditional and varying only the item's content diffs the bar
            // in place and leaves one stack.
            content.toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if isDetailShowing {
                        Button(action: showSidebar) {
                            Label("Outline", systemImage: "sidebar.left")
                        }
                    }
                }
                // Same rule as above — the item is unconditional and only its
                // content varies, so the collapsed stack is never torn down and
                // rebuilt by a column change. Withdrawn on the outline screen
                // because the bar it opens lives in the *detail* column: offered
                // there it would put the caret in a field that is not on screen.
                ToolbarItem(placement: .topBarTrailing) {
                    if isDetailShowing {
                        Button(action: showSearch) {
                            Label("Find", systemImage: "magnifyingglass")
                        }
                    }
                }
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

/// Gives the regular-width detail column one sidebar control on an opaque band,
/// in place of the two translucent ones `NavigationSplitView` floats there.
///
/// ## What was wrong
///
/// At regular width the split view draws its own controls over the detail column:
/// a back chevron always, plus a "Show Sidebar" toggle once the sidebar is
/// collapsed — measured on an iPad Pro 13-inch at `(66, 86, 44, 44)` and
/// `(14, 90, 36, 36)` (`_workspace/31_qa_report.md`). Two problems came with them:
///
/// * **They are redundant.** Both put the sidebar back, side by side, 52pt apart.
/// * **They float over a full-bleed scroll view.** Their backdrop is a blur, not
///   an opaque bar, so scrolled document text reads straight through it.
///
/// The second one is why the previous fix here failed. It reserved 48pt of safe
/// area with a `Color.clear` spacer, which moves where the content *rests* but
/// not where it is *drawn*: `safeAreaInset` does not clip the scroll view, so as
/// soon as the document scrolls at all — jumping to a heading from the outline is
/// enough — body text runs back up through the band. QA measured "1.2 Lists" at
/// `(24, 106, 74.5, 24)` with 78% of its width behind the two controls, and text
/// as high as `y=29.5` sharing the status bar row. Enlarging the inset cannot fix
/// that; the resting case it improved was never the broken one.
///
/// ## What this does instead
///
/// `.toolbar(.hidden, for: .navigationBar)` drops the detail column's bar, which
/// takes *both* system controls with it — the behaviour that made hiding the bar
/// unusable before, now the point of doing it. In their place a single
/// `sidebar.left` button rides a `safeAreaInset` band of the same 48pt height, so
/// the resting layout is unchanged.
///
/// The band's background is `theme.background` with `.ignoresSafeArea(edges:
/// .top)`. Backgrounds do not participate in layout, so this extends the opaque
/// fill up through the status bar and `DocumentGroup`'s bar to the top of the
/// window without reserving another point of space, and `safeAreaInset` content
/// is layered *over* the content it insets — so scrolled text passes behind an
/// opaque fill rather than showing through a blur. That is the part the clear
/// spacer could not do.
///
/// The button is a toggle rather than a "show" — the sidebar's own toggle lives
/// in the sidebar column and disappears with it, so the detail needs to be able
/// to send it away as well as call it back.
///
/// ## Where this does not apply
///
/// Compact width is excluded: the split view has genuinely collapsed into a stack
/// there, its back button is an ordinary one, and `CompactDetailChrome` replaces
/// it item-for-item inside a real navigation bar that already insets and paints
/// over the content. macOS is excluded for the reason in `isRegularWidthSplit`.
private struct RegularDetailChrome: ViewModifier {
    let isEnabled: Bool
    /// Whether the sidebar column is currently collapsed. When it isn't, the
    /// sidebar column already carries its own system toggle in its own toolbar
    /// (`"Hide Sidebar"`) — drawing this band's button too puts two identical
    /// `sidebar.left` glyphs 8pt apart doing the same thing
    /// (`_workspace/32_qa_report.md` FAIL-2). The band itself still needs to
    /// render either way: it is the opaque backdrop that stops scrolled document
    /// text from showing through, which has nothing to do with which button is
    /// on it.
    let isSidebarHidden: Bool
    let theme: MarkdownTheme
    let toggleSidebar: () -> Void
    /// Opens the find bar, at the band's trailing edge. Unconditional, unlike
    /// the sidebar button beside it: there is no system control anywhere on this
    /// screen that already does this, so there is nothing it can duplicate.
    let showSearch: () -> Void

    /// A 44pt tap target plus 2pt of margin above and below. Kept at the value
    /// the previous inset used so the resting document layout does not move.
    private static let bandHeight: CGFloat = 48

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if isEnabled {
            content
                .toolbar(.hidden, for: .navigationBar)
                .safeAreaInset(edge: .top, spacing: 0) { band }
        } else {
            content
        }
        #else
        content
        #endif
    }

    #if os(iOS)
    private var band: some View {
        HStack(spacing: 0) {
            if isSidebarHidden {
                bandButton("sidebar.left", label: "Toggle Sidebar", action: toggleSidebar)
            }

            Spacer(minLength: 0)

            bandButton("magnifyingglass", label: "Find", action: showSearch)
        }
        .padding(.horizontal, 4)
        .frame(height: Self.bandHeight)
        .frame(maxWidth: .infinity, alignment: .leading)
        // `.ignoresSafeArea` on the *background* rather than on the band itself:
        // the fill reaches the top of the window while the band keeps its 48pt
        // layout height. Putting it on the band would inflate the inset by the
        // safe area and push the document down with it.
        .background(theme.background.ignoresSafeArea(edges: .top))
    }

    /// One control on the band. 44pt square, which is the minimum tap target and
    /// also what set `bandHeight` — the glyph alone is a much smaller shape than
    /// the area that has to be tappable.
    private func bandButton(
        _ symbol: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(theme.foreground)
        .accessibilityLabel(label)
    }
    #endif
}
