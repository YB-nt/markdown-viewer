import SwiftUI

@main
struct MarkdownViewerApp: App {
    /// One workspace for the whole app, shared by every document window.
    ///
    /// A registered folder is a property of the app, not of whichever file the
    /// user happened to open — so it lives here rather than in `ContentView`,
    /// where each `DocumentGroup` scene would otherwise get its own copy and its
    /// own security-scoped access on the same URL. Which documents a window has
    /// open is the opposite — a property of the window — and lives in
    /// `ContentView`'s per-scene `DocumentSession`. The store's `init` is
    /// `nonisolated` and does nothing but stash the defaults; the file system is
    /// not touched until `restoreIfNeeded()` runs from `ContentView.onAppear`.
    @State private var workspace = WorkspaceStore()

    var body: some Scene {
        DocumentGroup(viewing: MarkdownFile.self) { file in
            ContentView(document: file.$document, documentURL: file.fileURL)
                .environment(workspace)
                // SPEC §3.2: the viewer is dark regardless of the system
                // colorScheme. Without this the *content* followed
                // `MarkdownTheme.dark` but the system chrome did not — an iOS
                // navigation-bar title still drawn in light appearance (black
                // glyphs) over the dark palette, 2.22:1 against the sidebar's
                // `#404651`, under WCAG's 3:1 large-text floor
                // (`_workspace/22_qa_report_ios.md` F-2).
                //
                // It goes on the `DocumentGroup`'s content rather than inside
                // `ContentView` so the preference reaches the navigation
                // container `DocumentGroup` wraps around this view, not just
                // `ContentView`'s own body. Left unconditional — macOS has only
                // ever used the dark palette, so pinning its window appearance to
                // dark matches what is already drawn instead of changing it, and
                // macOS is the platform where this modifier is the *only* lever:
                // the `UIUserInterfaceStyle` key below is iOS-only.
                //
                // The one piece this cannot reach on iOS is the status bar, whose
                // style comes from the document browser sitting above this view.
                // That is handled outside SwiftUI, by
                // `INFOPLIST_KEY_UIUserInterfaceStyle: Dark` in `project.yml`,
                // which pins the style for every window in the application.
                .preferredColorScheme(.dark)
        }
    }
}
