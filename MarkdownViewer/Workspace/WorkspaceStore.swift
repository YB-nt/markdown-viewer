import Foundation
import Observation

extension URL {
    /// The form two file URLs have to be reduced to before "are these the same
    /// file?" can be asked of them.
    ///
    /// A workspace file's URL comes from a `FileManager` walk of the bookmarked
    /// root, while the host document's comes from `DocumentGroup`; the same file
    /// reached both ways can differ by a symlinked path component (`/tmp` →
    /// `/private/tmp` is the everyday one on macOS) or by a `.`/`..` segment, and
    /// a raw `==` then says two names for one file are two files.
    ///
    /// It lives here, on `URL`, because two views have to agree on it: the
    /// sidebar drops the host from its scanned list with it
    /// (`WorkspaceFilesSection.listedFiles`) and the tab strip drops the host's
    /// duplicate tab with it (`OpenDocumentTabBar.tabs`). When those two used
    /// separate copies of the expression, the copies could drift, and the two
    /// renderings of one open-document list would disagree about what is in it.
    ///
    /// Deliberately *not* used inside `WorkspaceStore`'s own
    /// `open`/`close`/`isOpen`: those key on the exact URL a row handed over, and
    /// changing what identifies an open document is a larger change than making
    /// two views compare alike.
    var workspaceIdentity: URL {
        resolvingSymlinksInPath().standardizedFileURL
    }
}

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

/// The app-wide workspace: one registered folder, its markdown files, and the
/// documents opened out of it.
///
/// ## Why the app opens these documents itself (design option B)
///
/// The task offered two ways to make a sidebar row actually open its file — the
/// defect that got the previous Files tab deleted:
///
/// * **A: hand the URL to `openDocument`** and let `DocumentGroup` open it in its
///   own scene. Native, and ⌘W closes it for free.
/// * **B: keep the open documents in app state** and swap the detail pane.
///
/// B is what is implemented, for three reasons. First, the requirement is
/// explicitly "several open at once, switch between them, close them freely" —
/// on an iPhone, A gives you one document per scene and no switcher at all, so
/// the headline requirement would be met only on the Mac. Second, A's failure
/// mode is silence: `openDocument` throwing (a file outside the document
/// browser's granted scope is exactly the case here, since these URLs come from
/// a folder bookmark rather than from the browser) leaves the row looking as
/// dead as the old Files tab's rows did, which is the specific history this
/// feature is supposed to end. Third, B is verifiable end-to-end from a build:
/// reading the file and rendering it happen in this process, so "the row opens
/// the file" is something the implementation can actually demonstrate.
///
/// The cost of B is that the window's title bar keeps naming the document
/// `DocumentGroup` opened, not the workspace file being read — see
/// `ContentView`'s breadcrumb for how the active file is named instead.
///
/// ## Lifetime
///
/// One instance for the whole app, created in `MarkdownViewerApp` and handed to
/// every document scene through the environment, because a workspace is a
/// property of the app rather than of whichever file the user happened to
/// double-click.
@MainActor
@Observable
final class WorkspaceStore {
    /// The registered folder, or nil when none has been picked.
    private(set) var root: URL?
    /// Markdown files found under `root`, sorted for display.
    private(set) var files: [WorkspaceFile] = []
    /// True when `WorkspaceScanner.maxFiles` cut the scan short.
    private(set) var isTruncated = false
    /// Documents currently open, in the order they were opened.
    private(set) var openDocuments: [OpenDocument] = []
    /// The open document being rendered, or nil to render the document
    /// `DocumentGroup` itself opened.
    private(set) var activeDocumentID: URL?
    /// The most recent failure, in a form a sidebar row can show. Cleared by the
    /// next successful operation.
    private(set) var lastError: String?

    /// Held only so it can be relinquished; nothing reads through it. See
    /// `WorkspaceRootAccess` for why the access is an object rather than a pair
    /// of calls.
    @ObservationIgnored private var access: WorkspaceRootAccess?
    @ObservationIgnored private var didRestore = false
    /// Main-actor-only, and reached through a computed property rather than
    /// stored: `UserDefaults` is not `Sendable`, so a stored one cannot be set
    /// from the `nonisolated init` below, and there is nothing to gain from
    /// making the suite injectable — the app target has no test bundle to inject
    /// from.
    private var defaults: UserDefaults { .standard }

    /// `UserDefaults` rather than a file in Application Support: the payload is a
    /// single bookmark blob, and inventing a container format plus its read/write
    /// error handling for one `Data` would be more moving parts than the thing
    /// being stored.
    @ObservationIgnored private static let bookmarkKey = "workspace.rootBookmark"

    /// `nonisolated` so `MarkdownViewerApp` can build one in a `@State`
    /// initializer without the App's own isolation having to be inferred first.
    /// Everything that touches the file system waits for `restoreIfNeeded()`.
    nonisolated init() {}

    // MARK: - Derived state

    var hasWorkspace: Bool { root != nil }

    /// The text the detail pane should render, or nil when the
    /// `DocumentGroup` document's own text should be used.
    var activeText: String? {
        guard let activeDocumentID else { return nil }
        return openDocuments.first { $0.id == activeDocumentID }?.text
    }

    var activeName: String? {
        guard let activeDocumentID else { return nil }
        return openDocuments.first { $0.id == activeDocumentID }?.name
    }

    func isOpen(_ url: URL) -> Bool {
        openDocuments.contains { $0.id == url }
    }

    // MARK: - Root registration

    /// Restores the last workspace, once per app run.
    ///
    /// Called from `ContentView.onAppear` rather than from `init` because
    /// resolving a bookmark touches the file system and can prompt, and because
    /// every document scene calls it — the `didRestore` guard is what makes the
    /// second and third window a no-op instead of a second `startAccessing` on
    /// the same URL.
    func restoreIfNeeded() {
        guard !didRestore else { return }
        didRestore = true

        guard let data = defaults.data(forKey: Self.bookmarkKey) else { return }
        do {
            let resolved = try WorkspaceBookmark.resolve(data)
            adopt(resolved.url, rewriteBookmark: resolved.isStale)
        } catch {
            let nsError = error as NSError
            let isPermanentlyGone = nsError.domain == NSCocoaErrorDomain
                && (nsError.code == NSFileReadNoSuchFileError || nsError.code == NSFileNoSuchFileError)
            if isPermanentlyGone {
                // The folder was actually moved or deleted (or, on iOS, had its
                // grant revoked) — retrying it every launch would fail the same
                // way, so drop the bookmark.
                defaults.removeObject(forKey: Self.bookmarkKey)
            } else {
                // A transient failure — e.g. the folder lives on an external or
                // network volume that isn't mounted yet, and `.withoutUI`
                // suppresses the mount prompt. Keep the bookmark so the next
                // launch can retry, and surface it instead of silently losing
                // the workspace.
                lastError = "Couldn't reopen the last workspace folder. It may be unavailable right now."
            }
        }
    }

    /// Registers `url` as the workspace root: takes access, persists it, scans it.
    ///
    /// Safe to call with a workspace already open — the previous root's access is
    /// relinquished first, so adopting is also how "change folder" works.
    func adopt(_ url: URL, rewriteBookmark: Bool = true) {
        access?.relinquish()
        access = WorkspaceRootAccess.adopt(url)
        root = url
        lastError = nil

        if rewriteBookmark {
            // Written *after* access is taken: on iOS a bookmark made from a
            // picker URL whose scope is not started comes back unusable.
            do {
                defaults.set(try WorkspaceBookmark.data(for: url), forKey: Self.bookmarkKey)
            } catch {
                // The workspace still works for this run; only its persistence is
                // lost, so this is worth saying but not worth refusing the folder
                // over.
                lastError = "This folder can't be remembered for next launch."
            }
        }

        rescan()
    }

    /// Drops the workspace: closes everything opened from it, gives the access
    /// back, and forgets the bookmark.
    func closeWorkspace() {
        closeAllDocuments()
        access?.relinquish()
        access = nil
        root = nil
        files = []
        isTruncated = false
        lastError = nil
        defaults.removeObject(forKey: Self.bookmarkKey)
    }

    /// Re-reads the folder listing. Cheap enough to run on the main actor: it is
    /// one `FileManager` walk over a bounded tree (see `WorkspaceScanner`), and
    /// hopping off the actor would mean the root's scoped access has to be valid
    /// on another thread for the duration.
    func rescan() {
        guard let root else { return }
        let result = WorkspaceScanner.scan(root: root)
        files = result.files
        isTruncated = result.isTruncated

        // A file can vanish between scans; an open document pointing at one that
        // is gone stays open (its text is already in memory) rather than being
        // yanked out from under the reader.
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
