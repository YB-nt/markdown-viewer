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
/// The rows are `Button`s rather than `.tag`-ed list selections. The outline
/// learned the hard way (`_workspace/19_qa_report_ios.md` FAIL-2) that
/// `List(selection:)` goes inert the moment `NavigationSplitView` collapses, and
/// it now carries two activation modes to cope. A file row that does nothing on
/// tap is precisely the defect that got the last file list deleted, so these do
/// not take that risk on any platform: one mechanism, identical on macOS, iPad
/// and iPhone.
struct WorkspaceFilesSection: View {
    let workspace: WorkspaceStore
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
    private var listedFiles: [WorkspaceFile] {
        guard let hostDocumentURL else { return workspace.files }
        let host = hostDocumentURL.resolvingSymlinksInPath().standardizedFileURL
        return workspace.files.filter {
            $0.url.resolvingSymlinksInPath().standardizedFileURL != host
        }
    }

    var body: some View {
        header

        if isExpanded {
            if hostDocumentURL != nil {
                WorkspaceRow(
                    title: hostDocumentName,
                    caption: nil,
                    icon: "doc.text.fill",
                    isActive: workspace.activeDocumentID == nil,
                    isOpen: false,
                    activate: {
                        workspace.activateHostDocument()
                        onOpen()
                    },
                    close: nil
                )
            }

            ForEach(listedFiles) { file in
                WorkspaceRow(
                    title: file.name,
                    caption: file.relativeDirectory.isEmpty ? nil : file.relativeDirectory,
                    icon: workspace.isOpen(file.url) ? "doc.text.fill" : "doc.text",
                    isActive: workspace.activeDocumentID == file.url,
                    isOpen: workspace.isOpen(file.url),
                    activate: {
                        if workspace.open(file.url) { onOpen() }
                    },
                    close: { workspace.close(file.url) }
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
            if let error = workspace.lastError {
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
/// ## Why the close control is branched, not disabled
///
/// Three rounds of QA measured this row's accessibility tree on a real iPhone 17
/// (`_workspace/44_qa_report.md` F-4, `_workspace/46_qa_report.md` F-1/F-2/F-3),
/// and the finding that governs the whole shape is blunt: **inside a `List` row,
/// a `Button` is published to the accessibility tree no matter what you ask of
/// it.** `.opacity(0)`, `.disabled(true)` and `.accessibilityHidden(true)` all
/// leave it there, and wrapping the row in `.accessibilityElement(children:
/// .ignore)` does not remove it either — `.ignore` *adds* an element above the
/// children rather than suppressing them. So the pinned host row, which has no
/// close action at all, kept publishing a `'Close'` element for as long as the
/// ✕ was built unconditionally and then switched off.
///
/// The only thing that actually removes it is not building it: `closeControl`
/// branches, and the branch with nothing to close returns a `Color.clear` of the
/// same size, which holds the layout slot without being anything the
/// accessibility tree can see. Measured on iPhone 17 and iPad Pro 13-inch: rows
/// with `close == nil` publish zero Close elements, and an open row publishes
/// exactly one, labelled `'Close <file>'` so VoiceOver can tell five of them
/// apart.
///
/// ## Why the row's content is a tap gesture and not a `Button`
///
/// Same measurement, other half. The row needs to be *one* accessibility element
/// spanning the full 402x52 band: before `.ignore` it collapsed to its label's
/// own 346x14.3 whenever a second focusable child appeared beside it, which is
/// under the 44pt minimum. `.ignore` fixes the frame but, per the above, cannot
/// hide an inner `Button` — leaving two elements with the same label, one of
/// them the undersized one. Removing the inner `Button` is what collapses the
/// row back to a single stop, and `.accessibilityAction(.default, activate)`
/// keeps a VoiceOver double-tap opening the file exactly as a tap does.
///
/// Dropping the `Button` costs nothing here, because the reason `OutlineRow`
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
            // and contributes nothing to the accessibility tree, which a
            // hidden-and-disabled `Button` demonstrably could not manage.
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
