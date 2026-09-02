import SwiftUI

/// The find-in-document bar: a field, a count, previous/next, and a close.
///
/// ## Where it sits and why
///
/// A sibling in the detail column's `VStack`, directly under
/// `OpenDocumentTabBar` and directly above the scroll view — not an overlay and
/// not a `safeAreaInset`. Both of those layer over scrolling content, and this
/// pane has already paid for that lesson twice: `RegularDetailChrome`'s doc
/// comment records document text reading straight through floating chrome, and
/// the tab strip was made a sibling for the same reason. A stack member gives
/// the scroll view a shorter frame instead, so nothing can pass behind the bar.
///
/// The order of the chrome reads outward-in: which window, which document, what
/// you are looking for, then the document.
///
/// ## One row, and why the snippet is no longer one of them
///
/// The bar was two rows until 2026-09-02: the controls, and under them the
/// *source* line of the current match (`MarkdownSearchMatch.lineText`) in 10pt
/// monospaced. The second row was there for a real reason — the in-document
/// highlight re-searches *rendered* strings and so cannot paint a hit that lives
/// in markup, and search for `##` and the count says 4 while the page shows
/// nothing marked — so the line was shown to keep that state explicable.
///
/// It is now a single row, on the owner's instruction to follow the Mac's find
/// bars (Safari, TextEdit, Xcode): one row, controls only, as little chrome as
/// the job allows. This chrome sits permanently between the tab strip and the
/// document, so every point it occupies is a point of document that is not on
/// screen — which is the argument the second row lost.
///
/// **The explanation was moved, not deleted.** The source line is still read
/// from `DocumentSearchState.currentSnippet` and still reaches anyone who needs
/// it, through the count rather than through a row of its own:
///
/// * `.help(_:)` on the count — hovering it shows `line 42: ### generate()`.
///   That is the Mac's own idiom for detail that does not earn permanent space,
///   and it costs zero layout.
/// * `.accessibilityValue` on the count — VoiceOver reads "Match 3 of 7,
///   line 42: …", so the non-visual path *gains* the line number it never had
///   while the visual path loses the row.
///
/// A reader who sees "4" with nothing painted therefore still has somewhere to
/// go for why; it is one hover away instead of always on screen.
struct DocumentSearchBar: View {
    @Bindable var search: DocumentSearchState

    private var theme: MarkdownTheme { .dark }

    /// Focus for the text field. Driven by `search.focusRequest` rather than by
    /// `onAppear` alone, so that invoking Find while the bar is already open
    /// puts the caret back in the field — which is what ⌘F does everywhere else
    /// — instead of doing nothing visible.
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        HStack(spacing: Self.controlSpacing) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(theme.secondaryForeground)

            TextField("Find in document", text: $search.query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(theme.foreground)
                .focused($isFieldFocused)
                // Return advances, exactly as the ⌘G it shadows does. Shift is
                // not readable from `onSubmit`, so backwards stays on the
                // button and on ⇧⌘G.
                .onSubmit { search.advance(by: 1) }
                .modifier(SearchFieldInputTraits())

            count

            stepButton("chevron.up", label: "Previous Match") { search.advance(by: -1) }
            stepButton("chevron.down", label: "Next Match") { search.advance(by: 1) }

            Button {
                search.dismiss()
            } label: {
                glyph("xmark")
            }
            .buttonStyle(.plain)
            // `.cancelAction` is what binds Escape on macOS and on an iPad with
            // a hardware keyboard, so closing the bar needs no separate key
            // handler — and dismissing clears the highlights, because
            // `ContentView` stops publishing the query once `isActive` is false.
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel("Close Find")
        }
        .padding(.horizontal, Self.barHorizontalPadding)
        .padding(.vertical, Self.barVerticalPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.sidebarBackground)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(theme.divider)
                .frame(height: 1)
        }
        .onAppear {
            isFieldFocused = true
            search.requestScrollToCurrent()
        }
        .onChange(of: search.focusRequest) { _, _ in
            isFieldFocused = true
        }
    }

    /// `"3 / 12"` or `"No results"` — and nothing at all before anything has
    /// been typed.
    ///
    /// Omitted rather than drawn empty, which is what Safari's find bar does:
    /// an empty query has no count, so the field simply runs up to the buttons.
    /// The cost is that the three buttons shift left by the count's width the
    /// moment a first character lands — accepted here, and *not* the same
    /// tradeoff as `stepButton`'s "disabled rather than hidden" note below. That
    /// one is about a control moving out from under a pointer already on its way
    /// to it; this one only moves while the user is typing, which is a moment
    /// nobody is aiming at a button.
    ///
    /// It carries the current match's source line as help text and as its
    /// accessibility value — see the type's doc comment for why the line no
    /// longer has a row of its own.
    @ViewBuilder
    private var count: some View {
        if !search.countLabel.isEmpty {
            Text(search.countLabel)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(theme.secondaryForeground)
                .lineLimit(1)
                .help(matchContext ?? search.countLabel)
                .accessibilityLabel(countAccessibilityLabel)
                .accessibilityValue(matchContext ?? "")
        }
    }

    /// The current match's source line, prefixed with its line number, or nil
    /// when there is no match to describe.
    private var matchContext: String? {
        guard let snippet = search.currentSnippet, let match = search.currentMatch else {
            return nil
        }
        return "line \(match.lineNumber): \(snippet)"
    }

    /// Spoken form of the count. `"3 / 12"` is read as a fraction by VoiceOver,
    /// which is not what it means.
    ///
    /// There is no empty-query case here any more: `count` draws nothing at all
    /// then, so the only two states this label describes are the two that are
    /// ever on screen.
    private var countAccessibilityLabel: String {
        if search.matches.isEmpty {
            return "No results"
        }
        return "Match \(search.currentIndex + 1) of \(search.matches.count)"
    }

    private func stepButton(
        _ symbol: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { glyph(symbol) }
            // `.plain` rather than the `.borderless` a Mac find bar would
            // normally reach for: on macOS `.borderless` tints its label with
            // the accent colour, and every colour in this pane comes from
            // `MarkdownTheme.dark` on purpose. `.plain` is what leaves the
            // glyph's own `foregroundStyle` alone, and with no border either
            // way the two look identical here.
            .buttonStyle(.plain)
            // Disabled rather than hidden: a control that vanishes as you type
            // moves the two beside it, and the ✕ is the one thing that must stay
            // where the pointer left it.
            .disabled(search.matches.isEmpty)
            .accessibilityLabel(label)
    }

    /// The tappable square behind one glyph — 44pt on iOS because that is the
    /// HIG minimum tap target, and on iPhone these three buttons are the *only*
    /// way to step or close the bar (⌘G/⇧⌘G/Escape need a hardware keyboard).
    /// It matches `RegularDetailChrome.bandButton`, which is the 44pt button
    /// that opens this bar; a bar reached by a compliant control should not
    /// itself be harder to hit. macOS stays at 22pt: a pointer needs no such
    /// margin, and the menu keys are always there.
    ///
    /// `controlSpacing` splits for the same reason and only for that reason.
    /// On iOS it stays at the 6pt that was measured as the gap between three
    /// 44pt targets (`_workspace/66_app_summary.md`); tightening it would eat
    /// the separation between tap targets to save four points of a 402pt row.
    /// macOS has no such floor, so it takes the tighter 4pt the Mac's own find
    /// bars use.
    #if os(iOS)
    private static let glyphSide: CGFloat = 44
    private static let controlSpacing: CGFloat = 6
    #else
    private static let glyphSide: CGFloat = 22
    private static let controlSpacing: CGFloat = 4
    #endif

    /// The bar's own inset. Both are deliberately small: this is chrome that is
    /// on screen only while someone is searching and sits directly on top of the
    /// text they are searching, so its height is document height spent.
    ///
    /// 4pt vertical puts the whole bar at 30pt on macOS — the glyph square plus
    /// its padding — which is Safari's find bar territory, down from 49pt
    /// (34pt of controls plus a 15pt snippet row). On iOS the 44pt targets set
    /// the floor instead: 52pt, down from 71pt.
    private static let barHorizontalPadding: CGFloat = 8
    private static let barVerticalPadding: CGFloat = 4

    private func glyph(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(theme.secondaryForeground)
            // The glyph is deliberately left at 10pt — only the hit area grows,
            // so `contentShape` is what makes the whole square tappable.
            .frame(width: Self.glyphSide, height: Self.glyphSide)
            .contentShape(Rectangle())
    }
}

/// The keyboard traits a query field wants on iOS and that macOS has no
/// equivalent for.
///
/// A `ViewModifier` rather than an `#if` spliced into the field's modifier chain:
/// the rest of the app expresses platform splits this way (`CompactDetailChrome`,
/// `RegularDetailChrome`), and a conditional inside a chain is the kind of thing
/// that reads fine until someone reorders the modifiers around it.
///
/// The traits themselves are about *what is being typed*. A query here runs
/// against markdown source — `.md`, `##`, `NavigationSplitView` — so
/// autocapitalisation and autocorrect are wrong far more often than they are
/// right, and the Return key should say Search rather than Return.
private struct SearchFieldInputTraits: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .submitLabel(.search)
        #else
        content
        #endif
    }
}
