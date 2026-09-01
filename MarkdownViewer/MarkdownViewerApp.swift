import SwiftUI

@main
struct MarkdownViewerApp: App {
    #if os(macOS)
    /// Only exists to intercept the URLs macOS asks the app to open, so that a
    /// folder becomes a workspace instead of a failed document — see
    /// `MarkdownViewerAppDelegate`, which is also where the reasoning for why
    /// this cannot be done from SwiftUI lives. It holds no state of its own; the
    /// workspace it writes to is `WorkspaceStore.shared`.
    @NSApplicationDelegateAdaptor(MarkdownViewerAppDelegate.self) private var appDelegate
    #endif

    /// One workspace for the whole app, shared by every document window.
    ///
    /// A registered folder is a property of the app, not of whichever file the
    /// user happened to open — so it is a single app-wide instance rather than
    /// one per `ContentView`, which would give each scene its own
    /// security-scoped access on the same URL. Which documents a window has open
    /// is the opposite — a property of the window — and lives in `ContentView`'s
    /// per-scene `DocumentSession`.
    ///
    /// It is `WorkspaceStore.shared` rather than a `@State` here because the
    /// macOS app delegate has to reach the same instance and
    /// `NSApplicationDelegateAdaptor` gives nothing to inject through; see that
    /// property's doc comment. Nothing is persisted — the workspace lasts for
    /// the run of the process and no longer (`_workspace/62_input.md`).
    private var workspace: WorkspaceStore { .shared }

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
        .commands {
            // Find/Find Next/Find Previous, driven by whichever window is
            // focused — see `DocumentSearchCommands` for how a scene-level
            // declaration reaches per-window state, and for why this is not
            // wrapped in `#if os(macOS)` even though the menu bar is.
            CommandGroup(after: .textEditing) {
                DocumentSearchCommands()
            }
        }
    }
}
