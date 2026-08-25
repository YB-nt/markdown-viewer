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

    /// True where `NavigationSplitView` keeps real columns *and* floats a back
    /// button over the detail one: an iPad at regular width, and equally a large
    /// iPhone in landscape, which reports the same size class and gets the same
    /// two-column layout. Deliberately false on macOS even though macOS is also
    /// regular width — there the sidebar toggle lives in the window's toolbar,
    /// above the content rather than on top of it, so there is nothing to inset
    /// around.
    private var isRegularWidthSplit: Bool {
        #if os(iOS)
        horizontalSizeClass == .regular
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
                // Keeps the document out from under the floating back button —
                // see `RegularDetailTopInset` and the note below.
                .modifier(RegularDetailTopInset(isEnabled: isRegularWidthSplit))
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
            // width (the iPad half of FAIL-4): `.navigationBarBackButtonHidden`
            // does not reach it — it belongs to the split view, not to a stack
            // this view owns — and hiding the whole bar with
            // `.toolbar(.hidden, for: .navigationBar)` takes the "Show Sidebar"
            // control down with it, stranding anyone who collapses the sidebar
            // (both measured on an iPad Pro 13-inch simulator). The button stays,
            // and `RegularDetailTopInset` above moves the *document* out from
            // under it instead — the harm was the overlap, not the control.
            //
            // Compact width is a different situation and *is* handled: there the
            // split view really has collapsed into a stack, so the back button is
            // an ordinary one this view can replace.
            .modifier(
                CompactDetailChrome(isEnabled: isCompactSidebar) {
                    compactColumn = .sidebar
                }
            )
        }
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

/// Replaces the detail column's back chevron with a labelled sidebar button
/// while the split view is collapsed into a stack.
///
/// The compact document screen shows two navigation bars — `DocumentGroup`'s and
/// the collapsed split view's — and both were drawing a "<": one back to the
/// file browser, one back to the outline. Two identical glyphs pointing at
/// different places read as a rendering bug rather than as two controls. The
/// second bar's own button is hidden and a `sidebar.left` button put in its
/// place: same destination, same tap target, no repeated chevron.
///
/// Hiding the bar outright was the other option and is the wrong one here — it
/// takes every toolbar item down with it (measured when `CompactSidebarChrome`
/// was added), leaving the outline reachable only by an edge swipe, which
/// nothing on screen advertises.
private struct CompactDetailChrome: ViewModifier {
    let isEnabled: Bool
    let showSidebar: () -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        if isEnabled {
            content
                .navigationBarBackButtonHidden(true)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(action: showSidebar) {
                            Label("Outline", systemImage: "sidebar.left")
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

/// Reserves the strip of the detail column that the split view's floating back
/// button occupies, so document text never starts underneath it.
///
/// At regular width `NavigationSplitView` draws a back chevron over the detail
/// column whenever the sidebar is collapsed, and it is **fixed** — measured on an
/// iPad Pro 13-inch, `frame=(270, 86, 44, 44)` at the top of the document and the
/// same after scrolling (`_workspace/22_qa_report_ios.md` F-3). That is what put
/// it on top of the "1.2 Lists" heading: the scroll view aligns its content, and
/// `ScrollViewReader`'s `scrollTo(anchor: .top)` its target heading, with a safe
/// area top that runs straight under the button.
///
/// Insetting the safe area by 44pt + a little breathing room moves that alignment
/// line below the button's 130pt bottom edge, so both the first block and every
/// heading jumped to from the outline land clear of it. Nothing is hidden or
/// removed — the two modifiers that *would* remove the button were tried and
/// rejected, see the note at the call site. The cost is 48pt of vertical space,
/// on a form factor that has it.
///
/// The spacer is `Color.clear` rather than an opaque band on purpose: the detail
/// column is full-bleed to the top of the window, so an opaque strip would cut a
/// visible line across text that is still drawn above it in the status bar area.
///
/// Compact width is excluded because the split view has collapsed into a stack
/// there, where the back button sits in a real navigation bar that already insets
/// the content — adding 48pt more would just waste a scarce screen. macOS is
/// excluded for the reason in `isRegularWidthSplit`.
private struct RegularDetailTopInset: ViewModifier {
    let isEnabled: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isEnabled {
            content.safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 48)
            }
        } else {
            content
        }
    }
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
