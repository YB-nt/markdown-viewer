import Combine
import Foundation

/// One entry in the Files tab's "recently opened" list.
struct RecentDocument: Identifiable, Hashable {
    /// Resolved location of the file at the time the list was loaded.
    let url: URL
    /// The bookmark the URL was resolved from — re-persisted so the entry keeps
    /// working after the file is moved or renamed.
    let bookmark: Data

    var id: URL { url }
    var name: String { url.lastPathComponent }
    /// Containing directory, for the row's subtitle.
    var location: String { url.deletingLastPathComponent().path }
}

/// Why a rename was refused, phrased for the alert the Files tab puts it in.
enum RenameError: LocalizedError {
    case emptyName
    case invalidName
    case destinationExists(String)
    case moveFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return "The name can't be empty."
        case .invalidName:
            return "A file name can't start with a period or contain “/” or “:”."
        case .destinationExists(let name):
            return "“\(name)” already exists in this folder."
        case .moveFailed(let reason):
            return reason
        }
    }
}

/// Carries an error out of `NSFileCoordinator`'s accessor block — see `move`.
private final class MoveOutcome {
    var error: Error?
}

/// Persists the "recently opened documents" list as an array of URL bookmarks
/// in `UserDefaults`.
///
/// SPEC §5 scope: this is the v1 stub behind the Files tab — a recents list
/// only. Directory browsing / a file tree is explicitly out of scope.
@MainActor
final class RecentDocumentsStore: ObservableObject {
    /// Shared across every document window so all of them see the same recents.
    static let shared = RecentDocumentsStore()

    static let defaultsKey = "RecentDocumentBookmarks"
    static let maximumCount = 20

    @Published private(set) var documents: [RecentDocument] = []

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        reload()
    }

    // MARK: - Mutation

    /// Moves `url` to the front of the recents list, creating a fresh bookmark.
    func record(_ url: URL) {
        guard let bookmark = Self.makeBookmark(for: url) else { return }
        var updated = documents.filter { $0.url != url }
        updated.insert(RecentDocument(url: url, bookmark: bookmark), at: 0)
        if updated.count > Self.maximumCount {
            updated.removeLast(updated.count - Self.maximumCount)
        }
        documents = updated
        persist()
    }

    func remove(_ document: RecentDocument) {
        documents.removeAll { $0.id == document.id }
        persist()
    }

    /// Renames the file behind `document` on disk and re-points its recents entry
    /// at the new location, keeping its position in the list.
    ///
    /// This is the app's own rename, deliberately not the platform's: iOS gets a
    /// rename affordance for free from `DocumentGroup`'s document title menu and
    /// macOS gets one from the window title bar's proxy icon, but they look and
    /// behave differently and neither is reachable from the file list. One
    /// implementation here is what makes the Files tab behave the same on all
    /// three platforms.
    ///
    /// - Returns: the file's new URL.
    @discardableResult
    func rename(_ document: RecentDocument, to proposedName: String) throws -> URL {
        let source = document.url
        let finalName = try Self.sanitize(proposedName, keepingExtensionOf: source)
        guard finalName != source.lastPathComponent else { return source }

        let destination = source.deletingLastPathComponent().appendingPathComponent(finalName)

        // Only meaningful for a sandboxed macOS build; a no-op (returning false)
        // for the plain bookmarks iOS and an unsandboxed Mac build resolve.
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }

        // A case-only rename ("notes.md" -> "Notes.md") hits an existing file on a
        // case-insensitive volume: that file *is* the source, so let the move
        // itself decide instead of refusing.
        let caseOnlyChange = destination.path.compare(source.path, options: .caseInsensitive) == .orderedSame
        if !caseOnlyChange, FileManager.default.fileExists(atPath: destination.path) {
            throw RenameError.destinationExists(finalName)
        }

        try Self.move(source, to: destination)

        // Any stale entry that already pointed at the destination path would now
        // be a duplicate of the row being renamed.
        documents.removeAll { $0.url != source && $0.url == destination }

        if let index = documents.firstIndex(where: { $0.url == source }) {
            if let bookmark = Self.makeBookmark(for: destination) {
                documents[index] = RecentDocument(url: destination, bookmark: bookmark)
            } else {
                // The move succeeded but the new location won't bookmark: drop the
                // entry rather than leave one pointing at a path that is gone.
                documents.remove(at: index)
            }
            persist()
        } else {
            record(destination)
        }

        return destination
    }

    /// Rejects names that would silently move the file somewhere else, and
    /// re-attaches the original extension when the user drops it — typing
    /// "Chapter 2" over "chapter-1.md" should not produce an extensionless file
    /// the app can no longer open.
    private static func sanitize(_ proposed: String, keepingExtensionOf url: URL) throws -> String {
        let trimmed = proposed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw RenameError.emptyName }
        guard !trimmed.hasPrefix("."),
              trimmed.rangeOfCharacter(from: CharacterSet(charactersIn: "/:")) == nil else {
            throw RenameError.invalidName
        }

        guard (trimmed as NSString).pathExtension.isEmpty else { return trimmed }
        let original = url.pathExtension
        return original.isEmpty ? trimmed : trimmed + "." + original
    }

    /// Moves through `NSFileCoordinator` rather than calling `FileManager`
    /// directly: renaming the document that is currently open would otherwise
    /// happen behind the back of the `UIDocument`/`NSDocument` `DocumentGroup`
    /// holds. The coordinated move notifies that presenter so it follows the file
    /// to its new name instead of pointing at a path that no longer exists.
    private static func move(_ source: URL, to destination: URL) throws {
        let coordinator = NSFileCoordinator()
        var coordinationError: NSError?
        // A box, not a captured `var`: the accessor block is not annotated
        // non-escaping, so Swift 6 concurrency checking rejects writing to a
        // local from inside it.
        let outcome = MoveOutcome()

        coordinator.coordinate(
            writingItemAt: source,
            options: .forMoving,
            writingItemAt: destination,
            options: .forReplacing,
            error: &coordinationError
        ) { sourceURL, destinationURL in
            coordinator.item(at: sourceURL, willMoveTo: destinationURL)
            do {
                try FileManager.default.moveItem(at: sourceURL, to: destinationURL)
                coordinator.item(at: sourceURL, didMoveTo: destinationURL)
            } catch {
                outcome.error = error
            }
        }

        if let error = outcome.error ?? coordinationError {
            throw RenameError.moveFailed(error.localizedDescription)
        }
    }

    func clear() {
        documents = []
        persist()
    }

    /// Re-reads the bookmarks from `UserDefaults`, dropping entries whose file
    /// no longer resolves and renewing stale ones.
    func reload() {
        let stored = defaults.array(forKey: Self.defaultsKey) as? [Data] ?? []
        var resolved: [RecentDocument] = []
        var seen: Set<URL> = []
        var needsRewrite = false

        for bookmark in stored {
            var isStale = false
            guard let url = Self.resolve(bookmark, isStale: &isStale) else {
                // The file is gone (or unreadable): drop the entry.
                needsRewrite = true
                continue
            }

            guard seen.insert(url).inserted else {
                needsRewrite = true
                continue
            }

            var effective = bookmark
            if isStale, let renewed = Self.makeBookmark(for: url) {
                effective = renewed
                needsRewrite = true
            }
            resolved.append(RecentDocument(url: url, bookmark: effective))
        }

        documents = resolved
        if needsRewrite {
            persist()
        }
    }

    private func persist() {
        defaults.set(documents.map(\.bookmark), forKey: Self.defaultsKey)
    }

    // MARK: - Bookmarks
    //
    // Security-scoped bookmarks are a macOS-only concept; on iOS the plain
    // bookmark is what persists access. This is one of the rare places where a
    // real platform API divergence justifies `#if os(...)`. Both create and
    // resolve fall back to plain bookmarks so a sandboxed and an unsandboxed
    // build can read each other's stored data instead of silently dropping it.

    private static func resolve(_ bookmark: Data, isStale: inout Bool) -> URL? {
        #if os(macOS)
        if let url = try? URL(
            resolvingBookmarkData: bookmark,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) {
            return url
        }
        #endif
        return try? URL(
            resolvingBookmarkData: bookmark,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
    }

    private static func makeBookmark(for url: URL) -> Data? {
        #if os(macOS)
        if let scoped = try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            return scoped
        }
        // Unsandboxed builds, or a URL we don't hold scope on: a plain bookmark
        // still round-trips fine, so fall back rather than losing the entry.
        #endif
        return try? url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }
}
