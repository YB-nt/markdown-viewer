import SwiftUI

/// The workspace's markdown files, as rows for the sidebar's `List`.
///
/// ## Why rows, not a pane
///
/// The Files pane removed on 2026-08-26 lived behind a segmented
/// `Files`/`Outline` picker, and the owner's objection was to the picker as much
/// as to the dead rows: a permanent two-segment control sat above the outline
/// forever so that a second pane could be reached occasionally. So this is not a
/// pane and there is no mode switch. `WorkspaceFilesSection` emits rows into the
/// same `List` the outline already uses — files above, outline below, both
/// visible at once — and it emits *nothing at all* when no workspace is
/// registered, which is the state the app starts in. A user who never opens a
/// folder sees the sidebar exactly as it is today, down to the outline having no
/// header above it.
///
/// The section folds, through the same explicit-chevron mechanism
/// `OutlineTreeView` uses and for the same reason given there — a large
/// workspace should not be able to push the outline off the bottom of the
/// sidebar, and `DisclosureGroup`/`Section(isExpanded:)` both want to own the
/// row's tap.
///
/// ## Why every row owns its tap
///
/// Each row carries its own tap gesture rather than being a `.tag`-ed list
/// selection. The outline learned the hard way
/// (`_workspace/19_qa_report_ios.md` FAIL-2) that
/// `List(selection:)` goes inert the moment `NavigationSplitView` collapses, and
/// it now carries two activation modes to cope. A file row that does nothing on
/// tap is precisely the defect that got the last file list deleted, so these do
/// not take that risk on any platform: one mechanism, identical on macOS, iPad
/// and iPhone.
struct WorkspaceFilesSection: View {
    /// The folder half: which files exist, whether the scan was cut short, and
    /// whether registering the folder went wrong. App-wide.
    let workspace: WorkspaceStore
    /// The window half: which of those files this window has open, which one is
    /// active, and whether opening one went wrong. One per scene — see
    /// `DocumentSession`. Splitting the two along that line is why a file opened
    /// in another window no longer lights up a row here.
    let session: DocumentSession
    /// The file `DocumentGroup` opened this window with, if it is on disk. Shown
    /// as a pinned first row so there is always a way back to it once workspace
    /// files are being read — closing every open document does the same thing,
    /// but only this row says so out loud.
    let hostDocumentURL: URL?
    let hostDocumentName: String
    @Binding var isExpanded: Bool
    /// Called after a row opens a file, so compact width can navigate from the
    /// sidebar back to the document it just opened.
    let onOpen: () -> Void

    private var theme: MarkdownTheme { .dark }

    /// The scanned files minus the window's own document, which already has the
    /// pinned row above them.
    ///
    /// `workspaceIdentity` rather than an inline `resolvingSymlinksInPath()`
    /// chain: `OpenDocumentTabBar` has to drop the host from its list by exactly
    /// this rule, and one definition is what stops the two lists from disagreeing
    /// about which files they hold (`_workspace/53_qa_report.md` F-1).
    private var listedFiles: [WorkspaceFile] {
        guard let host = hostDocumentURL?.workspaceIdentity else { return workspace.files }
        return workspace.files.filter { $0.url.workspaceIdentity != host }
    }

    var body: some View {
        header

        if isExpanded {
            if hostDocumentURL != nil {
                WorkspaceRow(
                    title: hostDocumentName,
                    caption: nil,
                    icon: "doc.text.fill",
                    isActive: session.activeDocumentID == nil,
                    isOpen: false,
                    activate: {
                        session.activateHostDocument()
                        onOpen()
                    },
                    close: nil
                )
            }

            ForEach(listedFiles) { file in
                WorkspaceRow(
                    title: file.name,
                    caption: file.relativeDirectory.isEmpty ? nil : file.relativeDirectory,
                    icon: session.isOpen(file.url) ? "doc.text.fill" : "doc.text",
                    isActive: session.activeDocumentID == file.url,
                    isOpen: session.isOpen(file.url),
                    activate: {
                        if session.open(file.url) { onOpen() }
                    },
                    close: { session.close(file.url) }
                )
            }

            // Keyed on the scan result, not on `listedFiles`: a folder that
            // contains only the document this window already has open has an
            // empty `listedFiles` but is not an empty folder, and saying "no
            // markdown files" directly above a markdown file would be a lie.
            if workspace.files.isEmpty {
                note("No markdown files in this folder")
            }
            if workspace.isTruncated {
                note("Showing the first \(WorkspaceScanner.maxFiles) files")
            }
            // Two error sources, two rows, in the order a reader would need
            // them: a folder that would not register or would not be remembered
            // explains why the list below it may be wrong, so it comes first,
            // and a file that would not open is about the one row you just
            // tapped. Never merged into a single line and never one-or-the-other
            // — that would let a folder problem hide the file problem raised a
            // moment later, or the reverse, which is exactly the silent loss
            // splitting `lastError` in two was supposed to prevent.
            if let error = workspace.lastError {
                note(error, isProblem: true)
            }
            if let error = session.lastError {
                note(error, isProblem: true)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 4) {
            Button {
                withAnimation(.easeInOut(duration: 0.15)) { isExpanded.toggle() }
            } label: {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.secondaryForeground)
                    .rotationEffect(.degrees(isExpanded ? 90 : 0))
                    .frame(width: 12, height: 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isExpanded ? "Collapse files" : "Expand files")

            Text(workspace.root?.lastPathComponent ?? "Files")
                .font(.caption.weight(.semibold))
                .foregroundStyle(theme.secondaryForeground)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .listRowBackground(Color.clear)
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String, isProblem: Bool = false) -> some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(isProblem ? Color.orange : theme.secondaryForeground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .listRowBackground(Color.clear)
    }
}

/// One file row: an icon, the file name, the folder it came from, and — once the
/// file is open — the control that closes it.
///
/// ## Read this before changing anything accessibility-shaped here
///
/// Four rounds of QA measured this row, and the first three disagreed with each
/// other because they were reading the wrong tree. **XCUITest's element snapshot
/// is not the `UIAccessibility` tree VoiceOver walks**, and on this row the two
/// differ: the ✕ shows up in the snapshot and does *not* exist as a node
/// VoiceOver can reach. `_workspace/48_qa_report.md` settled it by compiling
/// this file into a probe app and walking the real in-process tree, and two
/// claims earlier revisions of this comment asserted as fact are false:
/// `.accessibilityElement(children: .ignore)` **does** suppress its children
/// (the row is exactly one node, and always was), and a `Button` inside a `List`
/// row is therefore **not** published regardless. Measure with an in-process
/// `UIAccessibility` walk plus `accessibilityCustomActions`, never with a
/// snapshot query, or this row will get "fixed" against an artifact again.
///
/// ## Why the close control is branched, not disabled
///
/// Because `.ignore` swallows the ✕, the row has to carry closing itself: the
/// `.accessibilityActions` block on `body` publishes a `Close <file>` rotor
/// action, which is the only route VoiceOver, Switch Control, or Full Keyboard
/// Access has to it — the ✕'s frame (18x18) sits wholly inside the row's own
/// 402x52 band, so touch exploration stops on the row. Deleting that block once,
/// on the mistaken belief it was duplicating a node, left no way at all to close
/// a file without sighted pointing (`_workspace/48_qa_report.md` F-1).
///
/// `closeControl` still branches rather than building a disabled ✕, and the
/// empty branch returns a `Color.clear` of the same size to hold the layout
/// slot. That branch is what keeps a `Close` element off the pinned host row in
/// tooling that *does* see through `.ignore` — XCUITest, and the automation
/// built on it — and it costs nothing, since the row with no close action has no
/// rotor action to publish either.
///
/// ## Why the row's content is a tap gesture and not a `Button`
///
/// The row needs to be *one* accessibility element spanning the full 402x52
/// band: before `.ignore` it collapsed to its label's own 346x14.3 whenever a
/// second focusable child appeared beside it, which is under the 44pt minimum.
/// `.ignore` fixes the frame. The inner `Button` then went away for a reason
/// later measurement dissolved, and it stays away only because putting it back
/// would grow the diff for nothing: `.accessibilityAction(.default, activate)`
/// keeps a VoiceOver double-tap opening the file exactly as a tap does,
/// confirmed by calling `accessibilityActivate()` in-process on both devices.
///
/// Its absence costs nothing here either, because the reason `OutlineRow`
/// avoids `.onTapGesture` at regular width does not apply: that row *is* the
/// `List`'s selection, and a tap gesture would take the click the list wants,
/// whereas this list's selection is bound to the outline's heading index and
/// never sees these rows at all. Verified by actual taps on both list
/// configurations — compact `List` `.plain` (iPhone) and regular
/// `List(selection:)` `.sidebar` (iPad) — that the row still activates and the ✕
/// still closes. The ✕ itself stays a real `Button`, and a sibling rather than a
/// nested one: nesting a button in another button's label is what stops the
/// inner control receiving clicks on macOS.
private struct WorkspaceRow: View {
    let title: String
    let caption: String?
    let icon: String
    let isActive: Bool
    let isOpen: Bool
    let activate: () -> Void
    /// Nil for rows that cannot be closed — the pinned host-document row, which
    /// belongs to the window rather than to the workspace.
    let close: (() -> Void)?

    private var theme: MarkdownTheme { .dark }

    /// What VoiceOver reads for the row. The folder is folded in here rather
    /// than left as a second element so the row stays one stop, and the title
    /// leads so a name lookup still matches on its prefix.
    private var spokenLabel: String {
        guard let caption, !caption.isEmpty else { return title }
        return "\(title), in \(caption)"
    }

    /// The open/closed state the filled-in icon carries visually. Empty rather
    /// than "Closed" so unopened rows — most of the list — read as just a name.
    private var spokenValue: String { isOpen ? "Open" : "" }

    private var rowTraits: AccessibilityTraits {
        isActive ? [.isButton, .isSelected] : [.isButton]
    }

    var body: some View {
        HStack(spacing: 6) {
            label
                // Without this only the glyph and the text are clickable, not
                // the gap between them and the close button.
                .contentShape(Rectangle())
                .onTapGesture(perform: activate)

            closeControl
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The row draws its own selection, for the same reason it owns its own
        // tap: the enclosing `List`'s selection is bound to the outline's heading
        // index and never sees these rows at all.
        .listRowBackground(isActive ? theme.divider : Color.clear)
        // One element for the whole row, sized by the row band and not by the
        // label's own intrinsic height. `activate` is its default action, so a
        // VoiceOver double-tap opens the file exactly as a tap does.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityValue(spokenValue)
        .accessibilityAddTraits(rowTraits)
        .accessibilityAction(.default, activate)
        // `.ignore` really does suppress the ✕ below, so the row itself has to
        // carry closing as a rotor action or assistive technology has no route
        // to it at all — the ✕'s own frame sits wholly inside the row's, so
        // touch exploration lands on the row, not on it
        // (`_workspace/48_qa_report.md` F-1). Scoped to the branch that has
        // something to close, so the pinned host row publishes no action.
        .accessibilityActions {
            if isOpen, let close {
                Button("Close \(title)", action: close)
            }
        }
    }

    private var label: some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(isOpen || isActive ? theme.foreground : theme.secondaryForeground)
                .frame(width: 14)

            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                    .foregroundStyle(theme.foreground)
                    .lineLimit(1)
                    .truncationMode(.middle)

                if let caption {
                    Text(caption)
                        .font(.system(size: 10))
                        .foregroundStyle(theme.secondaryForeground)
                        .lineLimit(1)
                        .truncationMode(.head)
                }
            }

            Spacer(minLength: 0)
        }
    }

    /// The ✕, but only for a row that has something to close — see the type's
    /// doc comment for why this is a branch and not a disabled button.
    @ViewBuilder
    private var closeControl: some View {
        if isOpen, let close {
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.secondaryForeground)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Five rows all reading "Close" is no use to VoiceOver — the file
            // name is the only thing that tells them apart
            // (`_workspace/46_qa_report.md` F-2).
            .accessibilityLabel("Close \(title)")
        } else {
            // Holds the slot so every title in the section ends at the same x: a
            // ✕ that appeared and disappeared would otherwise re-flow the name
            // beside it on every open and close. `Color.clear` occupies layout
            // and contributes nothing to any accessibility tree — not even to
            // the snapshot queries that still see a hidden-and-disabled
            // `Button` through the row's `.ignore`.
            Color.clear.frame(width: 18, height: 18)
        }
    }
}

/// The sidebar's bottom bar: the one permanent piece of workspace chrome.
///
/// It sits under the list rather than over it so the outline still starts at the
/// top of the sidebar, unchanged, and so the entry point does not read as a mode
/// switch the way a control above the list would. With no workspace it is a
/// single "Open Folder…" button; with one, it names the folder and offers
/// refresh, change, and close.
struct WorkspaceSidebarFooter: View {
    let workspace: WorkspaceStore

    private var theme: MarkdownTheme { .dark }

    var body: some View {
        VStack(spacing: 0) {
            Divider().overlay(theme.divider)

            HStack(spacing: 2) {
                if let root = workspace.root {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(theme.secondaryForeground)

                    Text(root.lastPathComponent)
                        .font(.caption)
                        .foregroundStyle(theme.foreground)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    Spacer(minLength: 4)

                    iconButton("arrow.clockwise", label: "Refresh Files") {
                        workspace.rescan()
                    }
                    OpenFolderButton(onPick: { workspace.adopt($0) }) {
                        footerGlyph("folder.badge.plus")
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Change Workspace Folder")

                    iconButton("xmark.circle", label: "Close Workspace") {
                        workspace.closeWorkspace()
                    }
                } else {
                    OpenFolderButton(onPick: { workspace.adopt($0) }) {
                        HStack(spacing: 5) {
                            Image(systemName: "folder.badge.plus")
                                .font(.system(size: 11))
                            Text("Open Folder…")
                                .font(.caption)
                        }
                        .foregroundStyle(theme.secondaryForeground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
        }
        .background(theme.sidebarBackground)
    }

    private func iconButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { footerGlyph(symbol) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    private func footerGlyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 11))
            .foregroundStyle(theme.secondaryForeground)
            .frame(width: 22, height: 22)
            .contentShape(Rectangle())
    }
}
