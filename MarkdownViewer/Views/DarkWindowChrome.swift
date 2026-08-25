import SwiftUI

/// Forces the whole hosting window dark on iOS, not just the SwiftUI content.
///
/// `.preferredColorScheme(.dark)` on `DocumentGroup`'s content gets the app's own
/// views and the navigation bar (measured: the document title went from black
/// glyphs to `#F7F8F8` on `#313336`, 11.87:1). It does **not** reach the status
/// bar. `preferredColorScheme` becomes an `overrideUserInterfaceStyle` on the
/// *hosting* controller, while the status bar's style is resolved from the
/// window's root view controller — under `DocumentGroup` that is
/// `UIDocumentBrowserViewController`, which sits above the hosting controller and
/// stays light. So the clock and the Wi-Fi/battery glyphs kept drawing black over
/// the dark palette: `#000000` on `#313538`, 1.70:1, far under WCAG's 3:1
/// large-text floor (`_workspace/22_qa_report_ios.md` F-2).
///
/// Setting `overrideUserInterfaceStyle` on the window itself covers that root
/// controller too, so the default status bar style resolves to light content.
/// It also darkens the document browser, which is the intent rather than a side
/// effect — SPEC §3.2 asks for a dark app regardless of the system colorScheme,
/// and the browser was the one screen still opting out.
///
/// macOS gets nothing here: `preferredColorScheme` already reaches the whole
/// window there, and there is no equivalent chrome problem.
struct DarkWindowChrome: ViewModifier {
    @ViewBuilder
    func body(content: Content) -> some View {
        #if os(iOS)
        content.background(WindowStyleSetter().frame(width: 0, height: 0))
        #else
        content
        #endif
    }
}

#if os(iOS)
/// A zero-sized, non-interactive view whose only job is to reach `view.window`.
/// SwiftUI has no API for the window's interface style, and the window is not
/// available until the view is in the hierarchy — hence the representable.
private struct WindowStyleSetter: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        // Deferred: on the first update the view has not been added to a window
        // yet, so `uiView.window` is nil until the current layout pass finishes.
        DispatchQueue.main.async {
            uiView.window?.overrideUserInterfaceStyle = .dark
        }
    }
}
#endif
