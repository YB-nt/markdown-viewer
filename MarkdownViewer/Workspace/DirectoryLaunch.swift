import Foundation

#if os(macOS)
import AppKit
#endif

extension URL {
    /// Whether this URL names a directory that exists right now.
    ///
    /// `hasDirectoryPath` alone is not enough: it answers from the *string* —
    /// true only when the path ends in a slash — and a URL built from a shell
    /// argument (`open -a MarkdownViewer.app ~/notes`) usually does not. The
    /// file system is asked first and the string is only the fallback, for the
    /// case where the item is gone by the time the event arrives.
    var isExistingDirectory: Bool {
        if let isDirectory = (try? resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory {
            return isDirectory
        }
        return hasDirectoryPath
    }
}

/// Turns a URL the system asks the app to open into either a workspace or a
/// document.
///
/// ## Why a directory is not a document
///
/// The app opens files through `DocumentGroup(viewing: MarkdownFile.self)`, and
/// a folder is not a `MarkdownFile` — handed to the document machinery it
/// produces an error alert, which is what `open -a MarkdownViewer.app <dir>` did
/// before 2026-09-01. A folder is exactly what `WorkspaceStore` already models,
/// so the launch path routes it there instead: the folder becomes the workspace,
/// its markdown files appear in the sidebar, and opening one is the same click
/// it has been since the workspace feature shipped.
///
/// ## What is deliberately left alone
///
/// File URLs. `route(_:)` claims directories and nothing else, and every caller
/// forwards what it did not claim to the path that was already handling it. The
/// pre-existing behaviour of `open -a MarkdownViewer.app file.md` is therefore
/// unchanged by construction rather than by re-implementation.
enum DirectoryLaunch {
    /// Adopts `url` as the workspace if it is a directory.
    ///
    /// - Returns: `true` when the URL was claimed, `false` when the caller still
    ///   has to open it as a document.
    @MainActor
    @discardableResult
    static func route(_ url: URL) -> Bool {
        guard url.isExistingDirectory else { return false }
        WorkspaceStore.shared.adopt(url)
        return true
    }

    /// The file a freshly-adopted folder should show first, when nothing else
    /// gives the window something to render.
    ///
    /// `README.md` at the top level wins if there is one — a folder handed to a
    /// markdown viewer almost always has one, and it is what a person means by
    /// "show me this folder". Otherwise it is the first file in the scan's own
    /// order, which `WorkspaceScanner` already sorts root-level-first and then
    /// alphabetically, so the choice is at least stable rather than arbitrary.
    @MainActor
    static func preferredEntryFile(in store: WorkspaceStore) -> URL? {
        let files = store.files
        let readme = files.first {
            $0.relativeDirectory.isEmpty && $0.name.lowercased() == "readme.md"
        }
        return (readme ?? files.first)?.url
    }
}

#if os(macOS)
/// Intercepts the URLs macOS asks the app to open, so that a folder registers a
/// workspace instead of failing as a document.
///
/// ## Why an `NSApplicationDelegate` at all
///
/// There is no SwiftUI hook for this. `.onOpenURL` only fires for URLs delivered
/// to a scene that already exists, and the case this feature is for — `open -a
/// MarkdownViewer.app ~/notes` with the app not running — delivers its URL
/// before any `DocumentGroup` scene has been built. AppKit's
/// `application(_:open:)` is the one callback that sees it, and
/// `NSApplicationDelegateAdaptor` is how a SwiftUI app gets one.
///
/// ## Why implementing it means also forwarding files
///
/// Implementing `application(_:open:)` takes the whole open-documents event away
/// from `NSDocumentController`; AppKit calls the delegate *instead of* the
/// document controller, not in addition to it. So the non-directory half of the
/// batch is handed straight back to `NSDocumentController.shared` here. That
/// forwarding is the one piece of previously-system behaviour this file
/// re-implements, which is why it is a single call with no filtering of its own:
/// whatever the controller did with a URL before, it still does.
///
/// ## Why it may open a document after adopting a folder
///
/// `DocumentGroup(viewing:)` has no untitled state — there is no "new markdown
/// file" — so a launch that opens no document leaves the app running with a menu
/// bar and no window, and a workspace nobody can see. Rather than conjure an
/// empty window, the delegate opens the folder's own entry file (see
/// `DirectoryLaunch.preferredEntryFile`), which produces an ordinary document
/// window whose sidebar lists the whole folder. A folder with no markdown files
/// in it still ends up windowless; that is a genuine dead end, but an empty
/// folder is also not a workspace anyone is waiting to browse.
///
/// This only happens when the batch brought no files of its own and no document
/// window already exists — `mdview ~/notes` on a cold start. Adopting a folder
/// while a window is already open just repopulates that window's sidebar.
@MainActor
final class MarkdownViewerAppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        var adoptedDirectory = false
        var documentURLs: [URL] = []

        for url in urls {
            if DirectoryLaunch.route(url) {
                adoptedDirectory = true
            } else {
                documentURLs.append(url)
            }
        }

        for url in documentURLs {
            NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, _ in }
        }

        guard adoptedDirectory, documentURLs.isEmpty else { return }
        openEntryDocumentIfWindowless()
    }

    /// Gives a folder-only launch something to draw.
    ///
    /// Deferred to the next main-queue turn rather than run inline: on a cold
    /// start this callback can arrive before the document controller has
    /// finished coming up, and asking it to open a document mid-launch is how a
    /// window ends up half-configured. One hop is enough — the workspace scan
    /// has already run synchronously inside `route(_:)`, so the file list is
    /// there to choose from either way.
    private func openEntryDocumentIfWindowless() {
        Task { @MainActor in
            guard NSDocumentController.shared.documents.isEmpty else { return }
            guard let entry = DirectoryLaunch.preferredEntryFile(in: .shared) else { return }
            NSDocumentController.shared.openDocument(withContentsOf: entry, display: true) { _, _, _ in }
        }
    }
}
#endif
