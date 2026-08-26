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
    /// The Files-tab row a rename was started on, and the name being typed for
    /// it. Non-nil is what presents the rename alert.
    @State private var renameTarget: RecentDocument?
    @State private var renameText: String = ""
    /// The name the alert's message quotes, held separately so it survives the
    /// dismissal that clears `renameTarget`.
    @State private var renameSubject: String = ""
    /// Set when a rename is refused, to be shown in its own alert — the rename
    /// alert has already been dismissed by then, so the message needs somewhere
    /// else to go.
    @State private var renameFailure: String?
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
                // Replaces the split view's own floating controls with one
                // sidebar button, on an opaque band that scrolled document text
                // cannot show through — see `RegularDetailChrome`.
                .modifier(
                    RegularDetailChrome(
                        isEnabled: isRegularWidthSplit,
                        isSidebarHidden: columnVisibility == .detailOnly,
                        theme: theme
                    ) {
                        toggleSidebar()
                    }
                )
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
                isDetailShowing: compactColumn == .detail
            ) {
                compactColumn = .sidebar
            }
        )
        // Removes `DocumentGroup`'s document title menu — the "Rename" pill that
        // iOS puts in the document's navigation bar. Rename lives in the Files
        // tab now (see `filesList`) so that it works the same way on every
        // platform, and leaving the system one in place would give iOS a second,
        // differently-shaped entry point to the same operation.
        .modifier(DocumentTitleMenuSuppression())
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
        // Both alerts hang off the sidebar rather than off `filesList`, which is
        // torn down whenever the segmented picker switches to Outline — an alert
        // attached there would go with it.
        .alert("Rename File", isPresented: isRenamePresented) {
            // `.alert(_:isPresented:presenting:)` would rebuild these actions
            // from `renameTarget`, which the Cancel/Rename buttons clear — the
            // plain overload keeps the text field stable while it is on screen.
            TextField("Name", text: $renameText)
                #if os(iOS)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                #endif
            Button("Cancel", role: .cancel) { renameTarget = nil }
            Button("Rename") { commitRename() }
        } message: {
            // Not `renameTarget?.name`: dismissing clears the target, and the
            // message would blank out mid-animation.
            Text("Enter a new name for “\(renameSubject)”.")
        }
        .alert(
            "Couldn't Rename",
            isPresented: Binding(
                get: { renameFailure != nil },
                set: { if !$0 { renameFailure = nil } }
            )
        ) {
            Button("OK", role: .cancel) { renameFailure = nil }
        } message: {
            Text(renameFailure ?? "")
        }
    }

    private var isRenamePresented: Binding<Bool> {
        Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )
    }

    /// Seeds the field with the full current name, extension included: the user
    /// can change or keep it, and dropping it re-attaches the original one (see
    /// `RecentDocumentsStore.sanitize`).
    private func beginRename(_ document: RecentDocument) {
        renameText = document.name
        renameSubject = document.name
        renameTarget = document
    }

    private func commitRename() {
        guard let target = renameTarget else { return }
        // Read out of the state before the alert's dismissal can touch it.
        let newName = renameText
        renameTarget = nil
        // `rename` is async because the coordinated move it performs has to run
        // off the main actor — doing it inline froze the app whenever the file
        // being renamed was the one `DocumentGroup` had open (26_qa_report.md
        // FAIL-1). The `Task` also keeps the failure alert one turn away from the
        // update that dismisses the rename alert: raising the second alert inside
        // that same update makes SwiftUI drop it, and the rename would then fail
        // silently.
        Task { @MainActor in
            do {
                try await recentDocuments.rename(target, to: newName)
            } catch {
                renameFailure = error.localizedDescription
            }
        }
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
                // The row fills its width so the whole strip is right-clickable
                // on macOS, not just the text.
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                // Same FAIL-3 white-card problem as the outline list, and the
                // same fix. Safe to apply unconditionally here: this list has no
                // selection binding, so there is no highlight to erase.
                .listRowBackground(Color.clear)
                // Two affordances for one action, because the platforms disagree
                // about which one people reach for: a context menu (right-click
                // on macOS, long-press on iOS) plus the iOS swipe. `swipeActions`
                // exists on macOS too and simply never triggers there.
                .contextMenu {
                    Button("Rename…") { beginRename(recent) }
                    Button("Remove from Recents", role: .destructive) {
                        recentDocuments.remove(recent)
                    }
                }
                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button {
                        beginRename(recent)
                    } label: {
                        Label("Rename", systemImage: "pencil")
                    }
                    .tint(.accentColor)
                }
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
/// the merge actually happens.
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
/// *above* it. Applied here — outside `NavigationSplitView`, alongside
/// `DocumentTitleMenuSuppression`, which already reaches `DocumentGroup`'s bar
/// the same way — the nearest container is the one `DocumentGroup` wraps the
/// document in on iOS, not the stack the split view collapses into. So the item
/// lands in bar #1 and is unaffected by `CompactDetailChrome` hiding bar #2.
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
/// re-selects the column already on screen, sitting next to the segmented
/// Files/Outline picker that names it — and the outline screen's single bar is
/// the state `_workspace/31_qa_report.md` §8 signed off on, so it is left exactly
/// as it was — measured after the change as `Back`, `Actions Menu`, and the
/// segmented picker, with no fourth control.
///
/// The glyph is `sidebar.left`, not a chevron: `DocumentGroup`'s own back button
/// is 60pt to its left in the same bar, and the whole point of the 24/28 track's
/// fix was that two identical chevrons pointing at different destinations read as
/// a rendering bug.
private struct CompactDocumentBarItems: ViewModifier {
    let isEnabled: Bool
    let isDetailShowing: Bool
    let showSidebar: () -> Void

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
                Button(action: toggleSidebar) {
                    Image(systemName: "sidebar.left")
                        .font(.title3)
                        .frame(width: 44, height: 44)
                        // The glyph alone is a small target; this makes the whole
                        // 44pt square tappable.
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(theme.foreground)
                .accessibilityLabel("Toggle Sidebar")
            }

            Spacer(minLength: 0)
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
    #endif
}

/// Empties `DocumentGroup`'s document title menu on iOS — the menu behind the
/// tappable file-name pill, which is where the system's own "Rename" lives.
///
/// `.toolbar(removing: .title)` alone does nothing here, on any iOS version: the
/// title bar belongs to `DocumentGroup`'s browser, not to a toolbar this view
/// owns, so the modifier never reaches it (measured on iOS 26.5 — the earlier
/// claim that this was an iOS 17 deployment-target limitation was wrong,
/// `_workspace/26_qa_report.md` FAIL-2). What *does* reach it is
/// `.toolbarTitleMenu`, which replaces the menu's contents: giving it an
/// `EmptyView` removes the system "Rename" item. That modifier is iOS 16+, so it
/// applies across the whole iOS 17 deployment range and needs no availability
/// guard; only the `toolbar(removing:)` half does, and it is kept because
/// removing the title outright is still the better outcome where it is available.
///
/// Known limit: the file-name pill and its chevron stay on screen, now opening an
/// empty menu. Removing the control itself needs UIKit-level access to
/// `UINavigationItem` (`renameDelegate` / `documentProperties`), which this app
/// has no hook into — out of scope.
///
/// macOS is deliberately untouched: there the equivalent is the window title, and
/// removing it would strip the document's name from the title bar rather than
/// just an extra rename affordance.
private struct DocumentTitleMenuSuppression: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if #available(iOS 18.0, *) {
            content
                .toolbar(removing: .title)
                .toolbarTitleMenu { EmptyView() }
        } else {
            content.toolbarTitleMenu { EmptyView() }
        }
        #else
        content
        #endif
    }
}
