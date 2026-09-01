import Foundation
import MarkdownViewerCore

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

/// The document every section below searches. Written here rather than read from
/// disk so the line numbers, heading indices and match counts asserted below are
/// visible next to the assertions.
///
/// Heading indices, per `MarkdownOutline`/`MarkdownRenderer`'s shared numbering:
/// 0 = "Alpha Guide", 1 = "Installation", 2 = "Usage", 3 = "Notes".
let document = """
Preface mentions swift before any heading at all.

# Alpha Guide

The Alpha guide explains swift and Swift and SWIFT.

# Installation

Run the installer.

```
# not a heading — a comment inside a fence
swift build
```

# Usage

Call **swift** from the shell.

| Command | Effect |
| --- | --- |
| swift | builds |

# Notes

Nothing to see.
"""

@main
struct SearchHarness {
    @MainActor
    static func main() {
        // --- 1. the bar is inert until it is opened -------------------------
        // `recompute` is a no-op while closed, so a document edit in a window
        // whose search bar was never opened pays for no scan at all.
        let search = DocumentSearchState()
        check("starts closed", search.isActive == false)
        search.query = "swift"
        search.recompute(in: document)
        check("a closed search finds nothing", search.matches.isEmpty)
        check("a closed search publishes no highlight", search.highlightQuery.isEmpty)

        // --- 2. opening and searching ---------------------------------------
        search.activate()
        check("activate opens the bar", search.isActive)
        check("activate asks for focus", search.focusRequest == 1)
        check("activate keeps the query", search.query == "swift")

        search.recompute(in: document)
        // Preface, the Alpha paragraph (x3: swift/Swift/SWIFT), the fenced
        // `swift build`, the Usage paragraph, and the table row = 7. "Notes"
        // holds none, which is what makes the wrap-around assertions below land
        // on heading 2 rather than on the last heading in the document.
        check("case-insensitive by default", search.matches.count == 7,
              "(\(search.matches.count))")
        check("the count reads as n / m", search.countLabel == "1 / 7",
              "(\(search.countLabel))")
        check("the first match is the pre-heading one",
              search.currentMatch?.headingIndex == nil)
        check("a nil anchor is reported as nil", search.currentAnchor == nil)
        check("the snippet is the source line",
              search.currentSnippet == "Preface mentions swift before any heading at all.",
              "(\(search.currentSnippet ?? "nil"))")
        check("finding matches asks for a scroll", search.scrollRequest == 1)

        // --- 3. next / previous walk the document ---------------------------
        // The anchors below are the heading indices the outline already uses, so
        // "scroll to this match" and "scroll to this outline row" are the same
        // call with the same value (SPEC §2.3 parity gate).
        let anchors = search.matches.map { $0.headingIndex }
        check("matches carry the section they are in",
              anchors == [nil, 0, 0, 0, 1, 2, 2],
              "(\(anchors.map { $0.map(String.init) ?? "nil" }))")

        search.advance(by: 1)
        check("next moves one match on", search.countLabel == "2 / 7")
        check("next scrolls", search.scrollRequest == 2)
        check("the second match anchors on heading 0", search.currentAnchor == 0)

        search.advance(by: -1)
        check("previous moves back", search.countLabel == "1 / 7")

        search.advance(by: -1)
        check("previous wraps at the start", search.countLabel == "7 / 7")
        check("the last match anchors on its own section", search.currentAnchor == 2)

        search.advance(by: 1)
        check("next wraps at the end", search.countLabel == "1 / 7")

        // --- 4. a fenced `#` is not a heading --------------------------------
        // The `# not a heading` line inside the code fence must not shift the
        // anchors of everything after it. If it were counted, the Usage matches
        // below would anchor on 3 and the Notes match on 4.
        search.query = "Call"
        search.recompute(in: document)
        check("a match after a fenced # keeps its real anchor",
              search.matches.count == 1 && search.matches[0].headingIndex == 2,
              "(\(search.matches.count) match, anchor \(search.matches.first?.headingIndex.map(String.init) ?? "nil"))")
        check("a new query resets to the first match", search.currentIndex == 0)

        // --- 5. table cells and code fences are searchable -------------------
        search.query = "builds"
        search.recompute(in: document)
        check("a table cell is searchable",
              search.matches.count == 1 && search.matches[0].headingIndex == 2)

        search.query = "swift build"
        search.recompute(in: document)
        check("a fenced code line is searchable",
              search.matches.count == 1 && search.matches[0].headingIndex == 1)

        // --- 6. empty and missing ---------------------------------------------
        search.query = "zzz-not-present"
        search.recompute(in: document)
        check("a missing term finds nothing", search.matches.isEmpty)
        check("a missing term says so", search.countLabel == "No results")
        check("nothing to scroll to", search.currentMatch == nil && search.currentAnchor == nil)
        let quiet = search.scrollRequest
        search.advance(by: 1)
        check("next does nothing with no matches", search.scrollRequest == quiet)

        search.query = ""
        search.recompute(in: document)
        check("an empty query finds nothing", search.matches.isEmpty)
        check("an empty query shows no count", search.countLabel.isEmpty)

        // --- 7. case sensitivity is the one Core default we rely on ----------
        // The app never passes `caseSensitive:`, so a lower-case query has to
        // reach the capitalised forms. Asserted against Core directly as well,
        // so a change to that default fails here rather than silently halving
        // every count in the bar.
        check("Core's default is case-insensitive",
              MarkdownTextSearch.matches(in: document, query: "swift").count
                  > MarkdownTextSearch.matches(in: document, query: "swift", caseSensitive: true).count)

        // --- 8. closing clears the page ---------------------------------------
        search.query = "swift"
        search.recompute(in: document)
        check("re-searching works after an empty query", search.matches.count == 7)
        check("an open search publishes its query for highlighting",
              search.highlightQuery == "swift")
        search.dismiss()
        check("dismiss closes the bar", search.isActive == false)
        check("dismiss drops the matches", search.matches.isEmpty)
        check("dismiss stops highlighting", search.highlightQuery.isEmpty)
        check("dismiss keeps the query for the next ⌘F", search.query == "swift")

        // --- 9. two windows search independently ------------------------------
        // The same property `DocumentSession` exists for. `ContentView` owns
        // this in `@State`, so window B typing a query must not move window A's
        // current match.
        let windowA = DocumentSearchState()
        let windowB = DocumentSearchState()
        windowA.activate()
        windowA.query = "swift"
        windowA.recompute(in: document)
        windowA.advance(by: 1)
        windowB.activate()
        windowB.query = "Notes"
        windowB.recompute(in: document)
        check("window A keeps its own query and position",
              windowA.query == "swift" && windowA.countLabel == "2 / 7",
              "(\(windowA.query), \(windowA.countLabel))")
        check("window B has its own", windowB.countLabel == "1 / 1")

        print(failures == 0 ? "\nALL PASS" : "\n\(failures) FAILURE(S)")
        exit(failures == 0 ? 0 : 1)
    }
}
