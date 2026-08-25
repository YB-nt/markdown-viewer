import SwiftUI

@main
struct MarkdownViewerApp: App {
    var body: some Scene {
        DocumentGroup(viewing: MarkdownFile.self) { file in
            ContentView(document: file.$document)
                // SPEC §3.2: the viewer is dark regardless of the system
                // colorScheme. Without this the *content* followed
                // `MarkdownTheme.dark` but the system chrome did not — an iOS
                // status bar clock and navigation-bar title still drawn in
                // light appearance (black glyphs) over the dark palette, 2.22:1
                // against the sidebar's `#404651`, under WCAG's 3:1 large-text
                // floor (`_workspace/22_qa_report_ios.md` F-2).
                //
                // It goes on the `DocumentGroup`'s content rather than inside
                // `ContentView` so the preference reaches the navigation
                // container `DocumentGroup` wraps around this view, not just
                // `ContentView`'s own body. Left unconditional — macOS has only
                // ever used the dark palette, so pinning its window appearance to
                // dark matches what is already drawn instead of changing it.
                .preferredColorScheme(.dark)
                // ...and this covers the one piece the modifier above cannot
                // reach on iOS — the status bar, whose style comes from the
                // document browser sitting above this view. See `DarkWindowChrome`.
                .modifier(DarkWindowChrome())
        }
    }
}
