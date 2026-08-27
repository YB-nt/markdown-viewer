import Foundation

/// Access to one user-chosen folder, and the paperwork that keeps that access
/// alive across launches.
///
/// ## Why this is its own type
///
/// Security-scoped access is a *balanced* resource: every
/// `startAccessingSecurityScopedResource()` that returned `true` owes exactly
/// one `stopAccessingSecurityScopedResource()`, and calling `stop` on a URL that
/// never started (or starting the same URL twice) corrupts the kernel's
/// per-process count rather than failing loudly. Spreading that pairing across
/// `WorkspaceStore`'s adopt/restore/close paths is how a leak gets written, so
/// the pairing lives in one object whose lifetime *is* the access: you get one
/// by adopting a URL, and you give the access back by calling `relinquish()`.
///
/// There is deliberately no `deinit` doing the `stop`. Under Swift 6's
/// concurrency rules a `@MainActor` class cannot read its own isolated stored
/// properties from a `nonisolated deinit` without opting into isolated deinit,
/// and a silent best-effort cleanup would in any case hide the bug it is
/// covering for. `WorkspaceStore` is the only owner and relinquishes explicitly
/// on every path that drops a root; anything it still holds at process exit is
/// released by the process exiting.
@MainActor
final class WorkspaceRootAccess {
    let url: URL

    /// Whether this instance actually took a scoped-access reference — i.e.
    /// whether `relinquish()` owes a `stop`.
    ///
    /// False is normal, not an error: `startAccessingSecurityScopedResource()`
    /// returns false for a URL that carries no security scope at all, which is
    /// every URL in a non-sandboxed process. The macOS target here is not
    /// sandboxed today (there is no entitlements file in `project.yml`), so this
    /// is routinely false on Mac and routinely true on iOS, where a document
    /// picker's URL is always scoped.
    private var isAccessing: Bool

    private init(url: URL, isAccessing: Bool) {
        self.url = url
        self.isAccessing = isAccessing
    }

    /// Takes access to `url`, if it is the kind of URL that needs taking.
    static func adopt(_ url: URL) -> WorkspaceRootAccess {
        WorkspaceRootAccess(url: url, isAccessing: url.startAccessingSecurityScopedResource())
    }

    /// Gives the access back. Idempotent — a second call is a no-op rather than
    /// an unbalanced `stop`.
    func relinquish() {
        guard isAccessing else { return }
        url.stopAccessingSecurityScopedResource()
        isAccessing = false
    }
}

/// Encodes and resolves the bookmark that lets a chosen folder survive a
/// relaunch.
///
/// The option sets genuinely differ by platform, which is one of the few places
/// this app earns an `#if os(...)`:
///
/// * **macOS** names the scope explicitly, both when writing
///   (`.withSecurityScope`) and when resolving. In a *non-sandboxed* process
///   that write can fail outright, so there is a fallback to an ordinary
///   bookmark — which is all a non-sandboxed process needs, since it already has
///   the file access the scope would have granted. Keeping the scoped attempt
///   first means the same code starts producing real scoped bookmarks the day an
///   App Sandbox entitlement is added, with no edit here.
/// * **iOS** has no `.withSecurityScope` for *creating* a bookmark; a bookmark
///   made from a `UIDocumentPickerViewController` URL is scoped implicitly and
///   resolves with no options. The one requirement is that the URL's access is
///   already started when the bookmark is written, which is why
///   `WorkspaceStore.adopt` takes access before it saves.
enum WorkspaceBookmark {
    static func data(for url: URL) throws -> Data {
        #if os(macOS)
        do {
            return try url.bookmarkData(
                options: [.withSecurityScope],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        } catch {
            return try url.bookmarkData(
                options: [],
                includingResourceValuesForKeys: nil,
                relativeTo: nil
            )
        }
        #else
        return try url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        #endif
    }

    /// Resolves a saved bookmark back to a URL.
    ///
    /// `isStale` is reported rather than handled here: the caller is the one that
    /// can re-take access and rewrite the bookmark, and doing that requires
    /// having adopted the URL first.
    static func resolve(_ data: Data) throws -> (url: URL, isStale: Bool) {
        var isStale = false
        #if os(macOS)
        do {
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withSecurityScope, .withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            return (url, isStale)
        } catch {
            // `data(for:)`'s non-sandboxed fallback writes a bookmark with no
            // scope at all — resolving that with `.withSecurityScope` throws, so
            // retry without it rather than treating the bookmark as dead.
            let url = try URL(
                resolvingBookmarkData: data,
                options: [.withoutUI],
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
            return (url, isStale)
        }
        #else
        let url = try URL(
            resolvingBookmarkData: data,
            options: [],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
        return (url, isStale)
        #endif
    }
}
