import SwiftUI

/// Carries the front window's `DocumentSearchState` up to the menu bar.
///
/// The commands are declared on the `Scene`, which is one declaration for the
/// whole app, while the search state is per window (`ContentView` owns it in
/// `@State`, for the same reason it owns `DocumentSession`). `FocusedValues` is
/// the seam SwiftUI provides for exactly that: the focused scene publishes its
/// value, and a menu item reads whichever window is in front. Reaching for a
/// shared singleton instead would put every window's Find on one state object —
/// the same mistake the open-document list already had to be rescued from
/// (`_workspace/53_qa_report.md` F-1).
struct DocumentSearchFocusedValueKey: FocusedValueKey {
    typealias Value = DocumentSearchState
}

extension FocusedValues {
    var documentSearch: DocumentSearchState? {
        get { self[DocumentSearchFocusedValueKey.self] }
        set { self[DocumentSearchFocusedValueKey.self] = newValue }
    }
}

/// The Find menu items, as a `View` so they can read `@FocusedValue`.
///
/// A `CommandGroup`'s content is a view builder, and `@FocusedValue` is a view
/// property wrapper — so the items have to live in a type of their own rather
/// than inline in `MarkdownViewerApp.commands`, or there is nothing for the
/// wrapper to attach to.
///
/// ## Why these exist on iOS too
///
/// `.commands` is not macOS-only: on iPadOS it populates the hardware-keyboard
/// shortcut list, so an iPad with a Magic Keyboard gets ⌘F and ⌘G for free from
/// the same declaration. The genuinely platform-specific half is the *visible*
/// affordance — a menu item on the Mac, a toolbar button on iOS — and that
/// split, not this one, is where the app spends its `#if os(...)`
/// (`ContentView`'s chrome modifiers).
struct DocumentSearchCommands: View {
    @FocusedValue(\.documentSearch) private var search

    var body: some View {
        Button("Find…") {
            search?.activate()
        }
        .keyboardShortcut("f", modifiers: .command)
        .disabled(search == nil)

        Button("Find Next") {
            search?.advance(by: 1)
        }
        .keyboardShortcut("g", modifiers: .command)
        .disabled(search == nil)

        Button("Find Previous") {
            search?.advance(by: -1)
        }
        .keyboardShortcut("g", modifiers: [.command, .shift])
        .disabled(search == nil)
    }
}
