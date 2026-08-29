import Foundation

@MainActor var failures = 0

@MainActor
func check(_ label: String, _ condition: Bool, _ detail: String = "") {
    if condition {
        print("PASS  \(label) \(detail)")
    } else {
        failures += 1
        print("FAIL  \(label) \(detail)")
    }
}

@main
struct Harness {
    @MainActor
    static func main() {
        let root = URL(
            fileURLWithPath: CommandLine.arguments[1],
            isDirectory: true
        )

        // --- 1. recursive scan ---------------------------------------------
        let scan = WorkspaceScanner.scan(root: root)
        let names = scan.files.map { $0.relativeDirectory.isEmpty ? $0.name : "\($0.relativeDirectory)/\($0.name)" }
        print("scan -> \(names)")
        check("scan finds root files", names.contains("Alpha.md") && names.contains("Beta.md"))
        check("scan recurses one level", names.contains("docs/Index.md"))
        check("scan recurses two levels", names.contains("docs/api/Guide.md"))
        check("scan skips node_modules", !names.contains { $0.hasPrefix("node_modules") })
        check("scan ignores non-markdown", !names.contains { $0.hasSuffix(".txt") })
        check("root files sort first", names.first == "Alpha.md", "(first = \(names.first ?? "nil"))")
        check("no truncation", !scan.isTruncated)

        // --- 2. adopt + open + close ---------------------------------------
        // The folder is `WorkspaceStore`'s (app-wide); which documents are open
        // and which is active is `DocumentSession`'s (one per window) since the
        // 2026-08-29 split (`_workspace/59_input.md`). The probe mirrors that:
        // `store` for the folder, `session` for the open list.
        let store = WorkspaceStore()
        store.adopt(root)
        check("adopt registers root", store.root == root)
        check("adopt scans", store.files.count == scan.files.count, "(\(store.files.count) files)")

        let session = DocumentSession()
        check("nothing open yet", session.openDocuments.isEmpty && session.activeText == nil)

        // A second window. Created now, before anything is opened in `session`,
        // so the independence check below actually watches it stay empty across
        // `session`'s mutations rather than just seeing a freshly-made instance.
        let other = DocumentSession()

        guard let alpha = store.files.first(where: { $0.name == "Alpha.md" }),
              let guide = store.files.first(where: { $0.name == "Guide.md" }) else {
            print("FAIL  fixtures missing")
            exit(1)
        }

        // The whole point of the feature: picking a row must actually produce
        // the file's text for the renderer.
        check("open(Alpha) succeeds", session.open(alpha.url))
        check("Alpha is active", session.activeName == "Alpha.md")
        check("Alpha's text is loaded", session.activeText?.contains("First file in the workspace root") == true)
        check("Alpha marked open", session.isOpen(alpha.url))

        check("open(Guide) succeeds", session.open(guide.url))
        check("both stay open", session.openDocuments.count == 2, "(\(session.openDocuments.count))")
        check("Guide is active", session.activeText?.contains("Nested two levels deep") == true)

        // Re-picking an open file switches rather than duplicating.
        session.open(alpha.url)
        check("re-open switches, no duplicate", session.openDocuments.count == 2 && session.activeName == "Alpha.md")

        // Closing the active one falls back to a neighbour, not to nothing.
        session.close(alpha.url)
        check("close removes the row", session.openDocuments.count == 1)
        check("close falls back to neighbour", session.activeName == "Guide.md", "(\(session.activeName ?? "nil"))")

        session.close(guide.url)
        check("closing the last one falls back to the host document", session.activeDocumentID == nil && session.activeText == nil)

        // Switching back to the window's own document without closing anything.
        session.open(guide.url)
        session.activateHostDocument()
        check("host document reachable while a file stays open",
              session.activeText == nil && session.openDocuments.count == 1)

        // A second window's session is independent — the whole reason for the
        // split. `session` has opened, switched and closed files above; `other`
        // was created before any of that and must be untouched by all of it.
        // Before the split this state was one app-wide array and this check
        // would fail.
        check("a second window is unaffected by the first window's opens",
              other.openDocuments.isEmpty && other.activeDocumentID == nil && other.activeText == nil)

        // --- 3. failure surfacing ------------------------------------------
        let missing = root.appendingPathComponent("does-not-exist.md")
        check("opening a missing file fails loudly", session.open(missing) == false)
        check("failure is reported", session.lastError?.contains("does-not-exist.md") == true, "(\(session.lastError ?? "nil"))")

        // --- 4. bookmark persistence ---------------------------------------
        // `adopt` wrote a bookmark; a fresh store must come back to the same root.
        let reopened = WorkspaceStore()
        check("fresh store starts empty", reopened.root == nil)
        reopened.restoreIfNeeded()
        check("restore recovers the root",
              reopened.root?.resolvingSymlinksInPath().standardizedFileURL
                  == root.resolvingSymlinksInPath().standardizedFileURL,
              "(\(reopened.root?.path ?? "nil"))")
        check("restore rescans", reopened.files.count == scan.files.count)
        // restoreIfNeeded is idempotent — every window calls it.
        reopened.restoreIfNeeded()
        check("restore is idempotent", reopened.files.count == scan.files.count)

        // --- 5. closing the workspace ---------------------------------------
        // `closeWorkspace()` clears the folder; it no longer reaches into any
        // window's open list (it cannot — those are per-scene now). Each
        // `ContentView` watches `hasWorkspace` and clears its own session, which
        // the probe stands in for with an explicit `closeAllDocuments()`.
        let window = DocumentSession()
        window.open(alpha.url)
        reopened.closeWorkspace()
        check("closing the workspace clears the folder",
              reopened.root == nil && reopened.files.isEmpty)
        window.closeAllDocuments()
        check("each window then drops what it opened out of that folder",
              window.openDocuments.isEmpty && window.activeDocumentID == nil)
        let afterClose = WorkspaceStore()
        afterClose.restoreIfNeeded()
        check("closing the workspace forgets the bookmark", afterClose.root == nil)

        print(failures == 0 ? "\nALL PASS" : "\n\(failures) FAILURE(S)")
        exit(failures == 0 ? 0 : 1)
    }
}
