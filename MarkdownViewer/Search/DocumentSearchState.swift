import Foundation
import Observation
import MarkdownViewerCore

/// Find-in-document for one window: the query, the matches Core found for it,
/// and which one the reader is on.
///
/// ## Why the matches are not recomputed in `body`
///
/// `MarkdownTextSearch.matches` is a linear scan of the whole document. Running
/// it from a computed property would run it on every scroll, every fold, and
/// every keystroke — so the result is stored here and refreshed only when the
/// query or the document actually changes, which `ContentView` drives through a
/// debounced `.task(id:)`. That is also where the 250ms debounce lives: this
/// type has no timers of its own, so a caller that wants a synchronous answer
/// (a test, a probe) gets one.
///
/// ## Why Core's array is the only source of truth for counting
///
/// The rendered document highlights matches by re-searching the *rendered*
/// strings (see `InlineTextBuilder`), because Core's `matchRange` is a source
/// coordinate and the render tree has had its markup removed —
/// `_workspace/63_core_summary.md` is explicit that the two do not correspond.
/// Those two searches can therefore disagree about how many hits a document
/// has: `**bold**` is one source match and, once rendered, `bold` is one render
/// match, but a query of `*` matches the source and nothing on screen. The
/// "3 / 12" count and the next/previous walk read `matches` and never the
/// highlights, so what the bar says is always what Core found.
///
/// ## Lifetime
///
/// Per window, like `DocumentSession`, and session-scoped: `ContentView` owns it
/// in `@State`. Nothing here is persisted and there is no search history.
@MainActor
@Observable
final class DocumentSearchState {
    /// Whether the search bar is on screen. Also gates highlighting: dismissing
    /// clears the highlights because `ContentView` stops publishing the query.
    private(set) var isActive = false
    /// What the user typed. Mutable because the text field binds to it; every
    /// other piece of state here is derived and private to this type.
    var query = ""
    /// Core's matches for `query`, in document order.
    private(set) var matches: [MarkdownSearchMatch] = []
    /// Index into `matches`. Meaningless when `matches` is empty; kept at 0
    /// there rather than made optional, so the wrap-around arithmetic in
    /// `advance(by:)` has one shape.
    private(set) var currentIndex = 0

    /// Bumped every time the detail pane should scroll to the current match.
    ///
    /// A counter, not the anchor itself: two consecutive matches often share a
    /// heading (they are in the same section), and an `onChange` on the *anchor*
    /// would go quiet exactly then — pressing Next would look broken for runs of
    /// matches within one section, which is the common case. A monotonic token
    /// fires on every request regardless of where it lands.
    private(set) var scrollRequest = 0
    /// Bumped when the text field should take focus — opening the bar, and
    /// re-invoking Find while it is already open (which is what ⌘F does in every
    /// other app: it puts the caret back in the field rather than doing nothing).
    private(set) var focusRequest = 0

    nonisolated init() {}

    // MARK: - Derived state

    /// The match the reader is on, or nil when there is nothing to be on.
    var currentMatch: MarkdownSearchMatch? {
        guard matches.indices.contains(currentIndex) else { return nil }
        return matches[currentIndex]
    }

    /// The heading index to scroll to for the current match, or nil when the
    /// match sits before the document's first heading (or the document has no
    /// headings at all). Callers must have a top-of-document fallback for nil —
    /// `_workspace/63_core_summary.md` calls this out explicitly.
    var currentAnchor: Int? { currentMatch?.headingIndex }

    /// `"3 / 12"`, `"No results"`, or empty while nothing has been typed.
    ///
    /// The empty case is a real state and not a placeholder: `DocumentSearchBar`
    /// draws no count view at all for it, the way Safari's find bar shows no
    /// count until there is a query to count. The string shape is otherwise
    /// fixed — `_workspace/64_harness` asserts on `"1 / 7"`.
    var countLabel: String {
        if matches.isEmpty {
            return query.isEmpty ? "" : "No results"
        }
        return "\(currentIndex + 1) / \(matches.count)"
    }

    /// The source line the current match sits on.
    ///
    /// Deliberately the *source* line rather than anything from the render tree:
    /// it is what Core hands over, and it is what makes a match with no visible
    /// on-screen highlight (a hit inside markup, say) still explainable.
    ///
    /// It had a row of its own in the bar until 2026-09-02. It no longer does —
    /// the bar was compacted to a single row — but it is still shown, as the
    /// count's help text and accessibility value; see `DocumentSearchBar`'s doc
    /// comment for where it went and why. This property is unchanged by that
    /// move, and nothing here assumes a particular presentation.
    var currentSnippet: String? {
        guard let match = currentMatch else { return nil }
        let trimmed = match.lineText.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// The query to highlight with, or `""` when nothing should be highlighted.
    /// One property so the "bar is closed means no highlights" rule is stated
    /// once instead of at each call site.
    var highlightQuery: String { isActive ? query : "" }

    // MARK: - Opening and closing

    /// Shows the bar and puts the caret in the field.
    ///
    /// The query is kept across a close/open cycle on purpose: ⌘F, Escape,
    /// ⌘F is a normal way to glance away and come back, and clearing the field
    /// there would make the second ⌘F cost a retype. The field is focused *and*
    /// the text selected by the bar, so typing still replaces it in one go.
    func activate() {
        isActive = true
        focusRequest += 1
    }

    /// Hides the bar and drops the matches.
    ///
    /// The matches go rather than being kept for a re-open, because they are
    /// derived from a document that may have changed by then, and a stale
    /// "3 / 12" is worse than a recount that costs one scan.
    func dismiss() {
        isActive = false
        matches = []
        currentIndex = 0
    }

    // MARK: - Searching

    /// Re-runs the search against `text`.
    ///
    /// Called for both reasons the result can go stale — the query changed and
    /// the document changed — because the answer to either is the same scan. The
    /// current index resets to the first match: after a query change the old
    /// index means nothing, and after a document change it means something
    /// arbitrary.
    ///
    /// A no-op while the bar is closed, so a document edit does not pay for a
    /// scan nobody asked for.
    func recompute(in text: String) {
        guard isActive else { return }
        matches = MarkdownTextSearch.matches(in: text, query: query)
        currentIndex = 0
        if !matches.isEmpty {
            scrollRequest += 1
        }
    }

    /// Moves to the next (`+1`) or previous (`-1`) match, wrapping at both ends.
    ///
    /// Wrapping rather than stopping: with a count in the bar the reader can see
    /// where they are, and a Next button that goes dead at the last match is the
    /// version people press twice wondering if it broke.
    func advance(by delta: Int) {
        guard !matches.isEmpty else { return }
        let count = matches.count
        currentIndex = ((currentIndex + delta) % count + count) % count
        scrollRequest += 1
    }

    /// Re-issues the scroll for wherever the reader already is.
    ///
    /// Used by the field's Return key when the query has not changed, and by the
    /// bar reappearing: both mean "take me to the match" rather than "take me to
    /// the next one".
    func requestScrollToCurrent() {
        guard !matches.isEmpty else { return }
        scrollRequest += 1
    }
}

/// Identity equality, purely so this can be published as a `FocusedValue`.
///
/// `focusedSceneValue(_:_:)` has two overloads — an older one taking an optional
/// and an iOS 17 one constrained to `Equatable` — and passing an unconstrained
/// class makes the call site pick between them. Conforming settles it on the
/// newer overload, and identity is the right comparison for what is being
/// published: the token means "this window's search", and a window's search
/// object never becomes a different one. Comparing the *contents* would be
/// wrong here, since two windows searching for the same string are still two
/// separate searches.
extension DocumentSearchState: Equatable {
    nonisolated static func == (lhs: DocumentSearchState, rhs: DocumentSearchState) -> Bool {
        lhs === rhs
    }
}
