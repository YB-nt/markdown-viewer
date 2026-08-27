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
        let store = WorkspaceStore()
        store.adopt(root)
        check("adopt registers root", store.root == root)
        check("adopt scans", store.files.count == scan.files.count, "(\(store.files.count) files)")
        check("nothing open yet", store.openDocuments.isEmpty && store.activeText == nil)

        guard let alpha = store.files.first(where: { $0.name == "Alpha.md" }),
              let guide = store.files.first(where: { $0.name == "Guide.md" }) else {
            print("FAIL  fixtures missing")
            exit(1)
        }

        // The whole point of the feature: picking a row must actually produce
        // the file's text for the renderer.
        check("open(Alpha) succeeds", store.open(alpha.url))
        check("Alpha is active", store.activeName == "Alpha.md")
        check("Alpha's text is loaded", store.activeText?.contains("First file in the workspace root") == true)
        check("Alpha marked open", store.isOpen(alpha.url))

        check("open(Guide) succeeds", store.open(guide.url))
        check("both stay open", store.openDocuments.count == 2, "(\(store.openDocuments.count))")
        check("Guide is active", store.activeText?.contains("Nested two levels deep") == true)

        // Re-picking an open file switches rather than duplicating.
        store.open(alpha.url)
        check("re-open switches, no duplicate", store.openDocuments.count == 2 && store.activeName == "Alpha.md")

        // Closing the active one falls back to a neighbour, not to nothing.
        store.close(alpha.url)
        check("close removes the row", store.openDocuments.count == 1)
        check("close falls back to neighbour", store.activeName == "Guide.md", "(\(store.activeName ?? "nil"))")

        store.close(guide.url)
        check("closing the last one falls back to the host document", store.activeDocumentID == nil && store.activeText == nil)

        // Switching back to the window's own document without closing anything.
        store.open(guide.url)
        store.activateHostDocument()
        check("host document reachable while a file stays open",
              store.activeText == nil && store.openDocuments.count == 1)

        // --- 3. failure surfacing ------------------------------------------
        let missing = root.appendingPathComponent("does-not-exist.md")
        check("opening a missing file fails loudly", store.open(missing) == false)
        check("failure is reported", store.lastError?.contains("does-not-exist.md") == true, "(\(store.lastError ?? "nil"))")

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
        reopened.open(alpha.url)
        reopened.closeWorkspace()
        check("closing the workspace clears everything",
              reopened.root == nil && reopened.files.isEmpty && reopened.openDocuments.isEmpty)
        let afterClose = WorkspaceStore()
        afterClose.restoreIfNeeded()
        check("closing the workspace forgets the bookmark", afterClose.root == nil)

        print(failures == 0 ? "\nALL PASS" : "\n\(failures) FAILURE(S)")
        exit(failures == 0 ? 0 : 1)
    }
}
