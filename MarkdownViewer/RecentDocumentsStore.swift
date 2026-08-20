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
