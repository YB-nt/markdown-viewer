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
/// ## Why the snippet is here
///
/// `MarkdownSearchMatch.lineText` is the *source* line the match is on, and the
/// bar is the only place it can be shown honestly. The in-document highlight
/// works on rendered strings and so cannot mark a hit that lives in markup —
/// search for `##` and the count says 4 while the page shows nothing painted.
/// The snippet is what keeps that state explicable: the bar shows the line the
/// current match is on, whether or not the rendered page can point at it.
struct DocumentSearchBar: View {
    @Bindable var search: DocumentSearchState

    private var theme: MarkdownTheme { .dark }

    /// Focus for the text field. Driven by `search.focusRequest` rather than by
    /// `onAppear` alone, so that invoking Find while the bar is already open
    /// puts the caret back in the field — which is what ⌘F does everywhere else
    /// — instead of doing nothing visible.
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            controls

            if let snippet = search.currentSnippet {
                Text(snippet)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(theme.secondaryForeground)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Match context: \(snippet)")
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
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

    private var controls: some View {
        HStack(spacing: 6) {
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

            Text(search.countLabel)
                .font(.system(size: 11).monospacedDigit())
                .foregroundStyle(theme.secondaryForeground)
                .lineLimit(1)
                .accessibilityLabel(countAccessibilityLabel)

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
    }

    /// Spoken form of the count. `"3 / 12"` is read as a fraction by VoiceOver,
    /// which is not what it means.
    private var countAccessibilityLabel: String {
        if search.matches.isEmpty {
            return search.query.isEmpty ? "No search term" : "No results"
        }
        return "Match \(search.currentIndex + 1) of \(search.matches.count)"
    }

    private func stepButton(
        _ symbol: String,
        label: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) { glyph(symbol) }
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
    #if os(iOS)
    private static let glyphSide: CGFloat = 44
    #else
    private static let glyphSide: CGFloat = 22
    #endif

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
