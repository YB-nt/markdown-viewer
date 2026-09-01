import Foundation

/// Access to one user-chosen folder, for as long as the app is running.
///
/// This file used to also hold `WorkspaceBookmark`, which encoded that folder
/// into a security-scoped bookmark so it could be reopened on the next launch.
/// Workspaces stopped being persisted on 2026-09-01
/// (`_workspace/62_input.md` — see `WorkspaceStore`'s Lifetime note), which left
/// that type with no caller, so it was deleted rather than kept as dead code
/// with a plausible-looking API. Reviving persistence means writing it again,
/// deliberately, not switching a flag back on.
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
