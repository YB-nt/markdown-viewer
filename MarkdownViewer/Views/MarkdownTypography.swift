import SwiftUI

/// Font ramp and spacing constants for the rendered markdown pane.
///
/// Kept next to the render views (not in `MarkdownTheme`) because the theme is
/// deliberately a *color* palette only — see SPEC §3.2.
enum MarkdownTypography {
    /// Body text size, matching the paragraph size sampled from `ref/img/ref1.png`.
    static let body = Font.system(size: 15)

    /// Heading ramp. `ref1.png` renders h1 large and light, lower levels smaller
    /// and semibold — the sizes below reproduce that relationship.
    static func heading(level: Int) -> Font {
        switch level {
        case 1: return .system(size: 32, weight: .regular)
        case 2: return .system(size: 24, weight: .semibold)
        case 3: return .system(size: 20, weight: .semibold)
        case 4: return .system(size: 17, weight: .semibold)
        case 5: return .system(size: 15, weight: .semibold)
        default: return .system(size: 13, weight: .semibold)
        }
    }

    /// Monospaced size used by code blocks and raw HTML blocks.
    static let code = Font.system(size: 13, design: .monospaced)
}

/// Layout metrics shared by the render views.
enum MarkdownLayout {
    /// Vertical gap between top-level blocks.
    static let blockSpacing: CGFloat = 12
    /// Extra breathing room above a heading, so sections read as separated.
    static let headingTopSpacing: CGFloat = 14
    /// Indentation of a list item's content from its marker.
    static let listMarkerWidth: CGFloat = 22
    /// Line spacing inside paragraphs.
    static let lineSpacing: CGFloat = 5
    /// Padding around the whole document.
    static let documentPadding: CGFloat = 24
    /// Corner radius of code block / table containers.
    static let cornerRadius: CGFloat = 6
}
