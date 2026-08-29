import Foundation
import Observation

/// A markdown file the user has opened from the workspace, with its text already
/// read.
///
/// The text is held rather than re-read on every switch: switching between two
/// open documents is the interaction this feature exists for, and paying a disk
/// read for each one would make it feel worse than it is. Re-reading is an
/// explicit act (`reload`), which is also what keeps this honest about being a
/// viewer — nothing here writes.
struct OpenDocument: Identifiable, Hashable {
    let id: URL
    let name: String
    var text: String
}

/// What one window is looking at: the documents opened in it, and which of them
/// is on screen.
///
/// ## Why this is separate from `WorkspaceStore`
///
/// These two lists used to be properties of `WorkspaceStore`, which
/// `MarkdownViewerApp` creates once and injects into every `DocumentGroup`
/// scene. That made "which files are open" and "which one is active" app-wide
/// state, and a second window then shared them: opening a file in window B
/// changed what window A rendered and what its tab strip listed, without window
/// A being touched. QA saw the visible half of that as
/// `_workspace/53_qa_report.md` F-1 (window A drawing a duplicate tab for its
/// own host file, because window B had put that file into the shared list) and
/// recorded the sharing itself as the underlying design, out of that round's
/// scope.
///
/// The split is along what the state is a property *of*. A registered folder is
/// a property of the application — one folder, one security-scoped access, one
/// bookmark — so it stays in `WorkspaceStore`. Which documents are open and
/// which is in front is a property of a *window*, in the same way a browser's
/// tabs belong to the window rather than to the browser, so it lives here, one
/// instance per scene.
///
/// ## Why `ContentView` owns it and not `MarkdownViewerApp`
///
/// `ContentView` holds this in `@State` and hands it down explicitly, rather
/// than `MarkdownViewerApp` putting it in the environment beside the workspace.
/// That placement *is* the per-scene guarantee: `DocumentGroup` builds its
/// content closure once per open document, so a `@State` there gets fresh
/// storage per window, whereas anything the App struct creates is one value
/// shared by every scene — which is precisely the arrangement being undone
/// here. Moving this back up to the App would silently restore the shared
/// behaviour with no compile error to show for it.
///
/// ## Lifetime
///
/// Session-scoped, not persisted. The open list is not a recents history, and
/// scene state restoration is deliberately out of scope
/// (`_workspace/51_input.md`) — closing a window forgets its tabs, and so does
/// quitting.
@MainActor
@Observable
final class DocumentSession {
    /// Documents currently open in this window, in the order they were opened.
    private(set) var openDocuments: [OpenDocument] = []
    /// The open document being rendered, or nil to render the document
    /// `DocumentGroup` itself opened this window with.
    private(set) var activeDocumentID: URL?
    /// The most recent failure to open or reload a *file*, in a form a sidebar
    /// row can show. Cleared by the next successful operation.
    ///
    /// Deliberately not the same property as `WorkspaceStore.lastError`, which
    /// now carries only folder-level failures (a bookmark that will not resolve,
    /// a folder that cannot be remembered). Those are app-wide and outlive any
    /// one window; this one is about the file a person in *this* window just
    /// tried to open, and a second window failing to read something is not this
    /// window's problem to report. The sidebar shows both — see
    /// `WorkspaceFilesSection`.
    private(set) var lastError: String?

    /// `nonisolated` for the same reason `WorkspaceStore.init` is: it is
    /// evaluated in `ContentView`'s `@State` initializer, outside any actor.
    /// Nothing here touches the file system until `open(_:)` is called.
    nonisolated init() {}

    // MARK: - Derived state

    /// The text the detail pane should render, or nil when the `DocumentGroup`
    /// document's own text should be used.
    var activeText: String? {
        guard let activeDocumentID else { return nil }
        return openDocuments.first { $0.id == activeDocumentID }?.text
    }

    /// The active file's name, or nil when the host document is the one being
    /// rendered.
    ///
    /// No view reads this today — the tab strip names the active file from its
    /// own `TabItem`, and the breadcrumb that used to read this was removed on
    /// 2026-08-29 (`_workspace/56_input.md`). It is kept as the name half of
    /// `activeText`: the two answer "what is on screen" together, and the
    /// out-of-tree probe that exercises this type
    /// (`_workspace/43_harness/main.swift`, see its README) asserts on it as the
    /// readable form of "which document won" after an open or a close.
    var activeName: String? {
        guard let activeDocumentID else { return nil }
        return openDocuments.first { $0.id == activeDocumentID }?.name
    }

    func isOpen(_ url: URL) -> Bool {
        openDocuments.contains { $0.id == url }
    }

    // MARK: - Opening and closing

    /// Opens `url` and makes it the document being rendered.
    ///
    /// Re-picking an already-open file just re-activates it — no second read, no
    /// duplicate row.
    @discardableResult
    func open(_ url: URL) -> Bool {
        if isOpen(url) {
            activeDocumentID = url
            lastError = nil
            return true
        }

        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            openDocuments.append(OpenDocument(id: url, name: url.lastPathComponent, text: text))
            activeDocumentID = url
            lastError = nil
            return true
        } catch {
            lastError = "Couldn't open \(url.lastPathComponent)."
            return false
        }
    }

    /// Re-reads an already-open document from disk.
    func reload(_ url: URL) {
        guard let index = openDocuments.firstIndex(where: { $0.id == url }) else { return }
        do {
            openDocuments[index].text = try String(contentsOf: url, encoding: .utf8)
            lastError = nil
        } catch {
            lastError = "Couldn't reload \(url.lastPathComponent)."
        }
    }

    /// Closes one open document.
    ///
    /// Closing the active one falls back to its neighbour in the open list, and
    /// closing the last one falls back to nil — which is the `DocumentGroup`
    /// document the window was opened with, so there is always something to
    /// render and never an empty detail pane.
    func close(_ url: URL) {
        guard let index = openDocuments.firstIndex(where: { $0.id == url }) else { return }
        openDocuments.remove(at: index)

        guard activeDocumentID == url else { return }
        if openDocuments.isEmpty {
            activeDocumentID = nil
        } else {
            activeDocumentID = openDocuments[min(index, openDocuments.count - 1)].id
        }
    }

    /// Empties this window's open list.
    ///
    /// Called when the workspace folder is closed: the files in this list came
    /// out of that folder, so they go with it. `WorkspaceStore.closeWorkspace()`
    /// used to call this directly, back when there was one list to clear; now
    /// that each window has its own, the store cannot reach them and each
    /// `ContentView` clears its own on seeing `hasWorkspace` go false. Same
    /// end state, arrived at per window.
    func closeAllDocuments() {
        openDocuments = []
        activeDocumentID = nil
    }

    /// Switches the detail pane back to the document `DocumentGroup` opened,
    /// without closing anything.
    func activateHostDocument() {
        activeDocumentID = nil
    }
}
