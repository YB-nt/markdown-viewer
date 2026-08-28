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
/// The close button is a *sibling* of the row button, not nested inside its
/// label. Nesting one button in another's label is what makes an inner control
/// stop receiving clicks on macOS, and "the ✕ doesn't work" would be a smaller
/// version of the same bug this whole feature exists to fix.
///
/// ## Why the row is one accessibility element
///
/// That sibling pair is right for the pointer and wrong for the accessibility
/// tree, and `_workspace/44_qa_report.md` F-4 measured both halves of the
/// problem:
///
/// * A closed row had exactly one focusable child, so the list cell merged it up
///   and exposed the whole 402x52 band. Opening the file enabled the close
///   button, gave the cell two focusable children, killed that merge, and left
///   the row button exposed at its label's own size — 346x14.3, under the 44pt
///   minimum. Touch hit-testing never changed; only what VoiceOver and Switch
///   Control could see did. An element whose size depends on whether a *sibling*
///   is enabled cannot be fixed by resizing anything, so the row now declares
///   itself a single element (`children: .ignore`) and both states have one
///   focusable child again.
/// * The pinned host row, which has no close action at all, still published a
///   disabled `'Close <name>'` element. The `.accessibilityHidden` meant to drop
///   it was followed in the chain by an `.accessibilityLabel`, and labelling an
///   element is a request for it to exist — the hide was undone one line later.
///   Ignoring the children removes the question, and the close button's own
///   `.accessibilityHidden(true)` now comes last in its chain.
///
/// Closing stays reachable as a named accessibility action rather than a
/// separate element — the same shape a list row's swipe actions take — so the
/// action exists exactly when `close` does, instead of existing always and being
/// disabled. None of this touches layout, hit-testing or the visual row: the ✕
/// is still a real button under the pointer and the finger.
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

    /// Whether this row's ✕ can do anything: the file is open *and* the row is
    /// one the workspace owns. Drives the glyph's visibility, its `disabled`
    /// state, and whether the row publishes a Close accessibility action.
    private var canClose: Bool { isOpen && close != nil }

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
            Button(action: activate) {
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
                // Without this only the glyph and the text are clickable, not the
                // gap between them and the close button.
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            // Always laid out, even for rows that cannot be closed and rows that
            // are not open yet, so that every title in the section ends at the
            // same x — a close button that appears and disappears would
            // otherwise re-flow the name beside it on every open and close.
            Button(action: close ?? {}) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(theme.secondaryForeground)
                    .frame(width: 18, height: 18)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .opacity(canClose ? 1 : 0)
            .disabled(!canClose)
            // Last in this chain on purpose — see the type's doc comment. The
            // row ignores its children anyway, so this is only insurance
            // against a platform that publishes them regardless.
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The row draws its own selection, for the same reason it owns its own
        // tap: the enclosing `List`'s selection is bound to the outline's heading
        // index and never sees these rows at all.
        .listRowBackground(isActive ? theme.divider : Color.clear)
        // One element for the whole row, sized by the row and not by whichever
        // child happens to be enabled. `activate` is its default action, so a
        // VoiceOver double-tap opens the file exactly as a tap does.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spokenLabel)
        .accessibilityValue(spokenValue)
        .accessibilityAddTraits(rowTraits)
        .accessibilityAction(.default, activate)
        .accessibilityActions {
            if canClose, let close {
                Button("Close", action: close)
            }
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
