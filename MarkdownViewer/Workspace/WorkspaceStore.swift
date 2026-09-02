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
    /// Both still use it after the open list became per-window
    /// (`DocumentSession`), though the tab strip's use is now defensive rather
    /// than load-bearing — see `OpenDocumentTabBar.tabs` for which path is left.
    ///
    /// Deliberately *not* used inside `DocumentSession`'s own
    /// `open`/`close`/`isOpen`: those key on the exact URL a row handed over, and
    /// changing what identifies an open document is a larger change than making
    /// two views compare alike.
    var workspaceIdentity: URL {
        resolvingSymlinksInPath().standardizedFileURL
    }
}

/// The app-wide workspace: one registered folder and the markdown files under
/// it.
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
/// `OpenDocumentTabBar` for how the active file is named instead.
///
/// ## What is deliberately *not* here
///
/// The open documents and the active one used to be properties of this class
/// too, which made them app-wide and therefore shared between windows: a file
/// opened in window B changed what window A rendered. They moved to
/// `DocumentSession`, one per scene, on 2026-08-29 — see that type for the
/// reasoning and for why `ContentView` rather than `MarkdownViewerApp` owns it.
/// What stayed is what a *folder* is: one registration, one security-scoped
/// access, one bookmark.
///
/// ## Lifetime: the session, and only the session
///
/// One instance for the whole app (`WorkspaceStore.shared`), handed to every
/// document scene through the environment, because a workspace is a property of
/// the app rather than of whichever file the user happened to double-click.
///
/// It is **not persisted**. Registering a folder lasts exactly as long as the
/// process: quit the app and it starts with no workspace, an outline-only
/// sidebar, and no tabs. That is a deliberate reversal of the original design
/// (2026-09-01, `_workspace/62_input.md`), which wrote a security-scoped
/// bookmark to `UserDefaults` on every `adopt` and resolved it on the first
/// window's `onAppear`. The owner's verdict on using it: a viewer launched from
/// a shell should show what it was pointed at, and silently reviving last
/// week's folder — with its whole file list — is state the user never asked to
/// keep. The only thing left of that machinery is
/// `purgeLegacyPersistedStateIfNeeded()`, which deletes the key a previous
/// build may have left behind — in either of the two defaults domains such a
/// build could have written it to.
///
/// `DocumentSession` was already session-scoped for its own reasons, so the two
/// halves of "what is open" now agree: nothing survives a relaunch.
@MainActor
@Observable
final class WorkspaceStore {
    /// The app's one workspace.
    ///
    /// A static rather than a `@State` in `MarkdownViewerApp` because the macOS
    /// app delegate needs to reach it too: `application(_:open:)` can arrive
    /// before any `DocumentGroup` scene has built its body — a cold start from
    /// `open -a MarkdownViewer.app <dir>` does exactly that — so a folder
    /// handed to the delegate has nowhere to go if the store only exists once a
    /// window has appeared. `NSApplicationDelegateAdaptor` instantiates the
    /// delegate itself and gives no seam to inject through, so the alternative
    /// was a queue in the delegate flushed by the first window's `onAppear`,
    /// which is more moving parts than one shared reference for state that was
    /// already app-wide and single-instance by design.
    ///
    /// Per-window state stays per-window: `DocumentSession` is still a `@State`
    /// in `ContentView` and must never follow this into a static — see that
    /// type for what sharing it cost.
    static let shared = WorkspaceStore()
    /// The registered folder, or nil when none has been picked.
    private(set) var root: URL?
    /// Markdown files found under `root`, sorted for display.
    private(set) var files: [WorkspaceFile] = []
    /// True when `WorkspaceScanner.maxFiles` cut the scan short.
    private(set) var isTruncated = false
    /// The most recent *folder-level* failure, in a form a sidebar row can show:
    /// a bookmark that would not resolve, or a folder that could not be
    /// remembered for next launch. Cleared by the next successful registration.
    ///
    /// Failures to open or reload a file are `DocumentSession.lastError`
    /// instead, because they belong to the window that asked. The sidebar
    /// surfaces both, as two separate rows — see `WorkspaceFilesSection`.
    private(set) var lastError: String?

    /// Held only so it can be relinquished; nothing reads through it. See
    /// `WorkspaceRootAccess` for why the access is an object rather than a pair
    /// of calls.
    @ObservationIgnored private var access: WorkspaceRootAccess?
    /// Guards the one-shot legacy cleanup below. Every document scene calls it,
    /// and only the first call has anything to do.
    @ObservationIgnored private var didPurgeLegacyState = false
    /// Main-actor-only, and reached through a computed property rather than
    /// stored: `UserDefaults` is not `Sendable`, so a stored one cannot be set
    /// from the `nonisolated init` below, and there is nothing to gain from
    /// making the suite injectable — the app target has no test bundle to inject
    /// from.
    private var defaults: UserDefaults { .standard }

    /// The key builds up to 2026-09-01 wrote the root's security-scoped bookmark
    /// to. Nothing writes it any more; it survives only so the value an older
    /// build left in a user's defaults can be deleted rather than sitting there
    /// forever. Do not reintroduce a read of it — see the type's Lifetime note.
    @ObservationIgnored private static let legacyBookmarkKey = "workspace.rootBookmark"

    /// The *other* defaults domain the key can be sitting in.
    ///
    /// `UserDefaults.standard` is the domain named by the running bundle id,
    /// which for this app is `com.markdownviewer.app.MarkdownViewer-macOS` —
    /// xcodegen appends the platform suffix because `project.yml` declares one
    /// multiplatform target (`platform: [iOS, macOS]`). Builds from before that
    /// suffix existed ran as plain `com.markdownviewer.app.MarkdownViewer` and
    /// wrote their bookmark to *that* plist, which is still on disk (measured
    /// 2026-09-02: an 848-byte `workspace.rootBookmark` in
    /// `~/Library/Preferences/com.markdownviewer.app.MarkdownViewer.plist`).
    ///
    /// Nothing reads it, so it is inert rather than a bug — but "relaunching
    /// starts clean" is the promise this file makes, and a stale security-scoped
    /// bookmark to somebody's folder is not what clean looks like. The purge
    /// therefore covers both domains.
    ///
    /// **Only this one extra domain**, and deliberately not the symmetric
    /// `…-iOS` suffix: defaults domains are per-app-container on iOS, so a Mac
    /// process opening that suite would create an empty plist named after an app
    /// that has never run on this machine — inventing the litter it is supposed
    /// to be sweeping up. The iOS build purges its own `.standard` domain when
    /// it runs, which is the only place an iOS bookmark can be.
    @ObservationIgnored
    private static let legacyBundleDomain = "com.markdownviewer.app.MarkdownViewer"

    /// `nonisolated` so it can be evaluated where the app's own isolation has
    /// not been established. Nothing here touches the file system.
    nonisolated init() {}

    // MARK: - Derived state

    /// Whether a folder is registered. Also the signal each window watches to
    /// know it must drop the documents it opened out of that folder — see
    /// `closeWorkspace()`.
    var hasWorkspace: Bool { root != nil }

    // MARK: - Root registration

    /// Deletes the workspace bookmark an older build may have written, once per
    /// app run, from every defaults domain one could be sitting in.
    ///
    /// This is the whole of what used to be `restoreIfNeeded()`. That method
    /// resolved the saved bookmark and adopted the folder, which is the exact
    /// behaviour removed on 2026-09-01: the workspace is session-scoped now, so
    /// there is nothing to restore. What is left is housekeeping — a build from
    /// before that change leaves a resolvable bookmark in `UserDefaults`, and
    /// leaving it there would mean carrying a stale security-scoped reference to
    /// a folder the app will never open again.
    ///
    /// **Two domains, not one** (widened 2026-09-02). `.standard` is the running
    /// bundle id's domain; `legacyBundleDomain` is the un-suffixed bundle id
    /// builds used before xcodegen started appending `-macOS`/`-iOS`, and a
    /// bookmark from one of those was still on disk. See that constant for the
    /// measurement and for why the `-iOS` domain is deliberately left alone.
    /// When the two resolve to the same domain — a build that somehow ran
    /// un-suffixed — the second removal is a no-op rather than a problem.
    ///
    /// This is **deletion only**. Nothing here reads a value, and nothing here
    /// may ever adopt: reintroducing a read is reintroducing the bug the owner
    /// reported. See the type's Lifetime note.
    ///
    /// Still called from `ContentView.onAppear` rather than from `init`, and
    /// still guarded, for the same reason as before: every document scene calls
    /// it and only the first one should do the work. It no longer touches the
    /// file system at all, so the "can prompt" caveat is gone with it.
    func purgeLegacyPersistedStateIfNeeded() {
        guard !didPurgeLegacyState else { return }
        didPurgeLegacyState = true
        defaults.removeObject(forKey: Self.legacyBookmarkKey)
        // `init(suiteName:)` is failable — it returns nil for a name that is the
        // running app's own domain on some OS versions, and for one that cannot
        // be opened at all — so an unreachable legacy domain simply means there
        // is nothing there to clean, not a failure worth surfacing to the user.
        UserDefaults(suiteName: Self.legacyBundleDomain)?
            .removeObject(forKey: Self.legacyBookmarkKey)
    }

    /// Registers `url` as the workspace root: takes access and scans it.
    ///
    /// Safe to call with a workspace already open — the previous root's access is
    /// relinquished first, so adopting is also how "change folder" works.
    ///
    /// Nothing is written anywhere. This used to also save a bookmark (and took
    /// a `rewriteBookmark:` flag so the restore path could skip re-saving what
    /// it had just read); both are gone with persistence itself.
    func adopt(_ url: URL) {
        access?.relinquish()
        access = WorkspaceRootAccess.adopt(url)
        root = url
        lastError = nil
        rescan()
    }

    /// Drops the workspace: gives the access back and empties the file list.
    ///
    /// It no longer closes the documents that were opened out of the folder,
    /// because it can no longer reach them: each window keeps its own open list
    /// in a `DocumentSession` and this store does not hold those. The behaviour
    /// is unchanged for the person using the app — every `ContentView` watches
    /// `hasWorkspace` and clears its own session when it goes false — but the
    /// clearing happens per window instead of once from here.
    func closeWorkspace() {
        access?.relinquish()
        access = nil
        root = nil
        files = []
        isTruncated = false
        lastError = nil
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
}
