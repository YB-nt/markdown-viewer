import SwiftUI
import UniformTypeIdentifiers

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// A button that asks the user for a folder and hands back the URL they picked.
///
/// This is one of the few genuine `#if os(...)` splits in the app: there is no
/// cross-platform folder chooser. macOS has `NSOpenPanel`, which is modal and
/// returns its answer inline; iOS has `UIDocumentPickerViewController`, which is
/// presented and answers through a delegate. The split is confined to this one
/// view so that call sites — currently `WorkspaceSidebarFooter` — write the same
/// thing on every platform.
///
/// The two paths also differ in what they hand back. On iOS the URL is
/// security-scoped and the caller must take access before doing anything with
/// it; on a non-sandboxed Mac it is an ordinary URL. `WorkspaceStore.adopt`
/// treats both the same way, via `WorkspaceRootAccess` — see there for why
/// taking access on a URL that has no scope is a safe no-op rather than a
/// special case.
struct OpenFolderButton<Label: View>: View {
    let onPick: (URL) -> Void
    @ViewBuilder var label: () -> Label

    #if os(iOS)
    @State private var isPresentingPicker = false
    #endif

    var body: some View {
        #if os(macOS)
        Button(action: runOpenPanel) { label() }
        #else
        Button { isPresentingPicker = true } label: { label() }
            .sheet(isPresented: $isPresentingPicker) {
                FolderPickerView(onPick: onPick)
                    // The picker is a system browser, not this app's content, so
                    // it is left in the system's own appearance rather than being
                    // dragged into `MarkdownTheme.dark`.
                    .ignoresSafeArea()
            }
        #endif
    }

    #if os(macOS)
    private func runOpenPanel() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.resolvesAliases = true
        panel.prompt = "Open Workspace"
        panel.message = "Choose a folder. Its markdown files appear in the sidebar."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        onPick(url)
    }
    #endif
}

#if os(iOS)
/// `UIDocumentPickerViewController` in folder-picking mode.
///
/// `forOpeningContentTypes: [.folder]` with `asCopy: false` is what asks for a
/// directory *in place* — the combination that yields a security-scoped URL for
/// the folder itself, which is what a bookmark can then be made from. Copying
/// (`asCopy: true`) would hand back a throwaway snapshot in the app's temp
/// directory, which is the opposite of registering a workspace.
private struct FolderPickerView: UIViewControllerRepresentable {
    let onPick: (URL) -> Void

    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)
        picker.allowsMultipleSelection = false
        picker.shouldShowFileExtensions = true
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIDocumentPickerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onPick: onPick)
    }

    @MainActor
    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        private let onPick: (URL) -> Void

        init(onPick: @escaping (URL) -> Void) {
            self.onPick = onPick
        }

        func documentPicker(
            _ controller: UIDocumentPickerViewController,
            didPickDocumentsAt urls: [URL]
        ) {
            guard let url = urls.first else { return }
            onPick(url)
        }
    }
}
#endif
