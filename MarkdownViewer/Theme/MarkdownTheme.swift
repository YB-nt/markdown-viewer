import SwiftUI

/// The single, fixed dark palette the markdown renderer draws with.
///
/// SPEC §3.2: there is deliberately **no** theme switching, no light variant,
/// and no `@Environment` injection point. Views reference `MarkdownTheme.dark`
/// directly so no switching seam is created — not even dependency injection.
/// The palette is used regardless of the system `colorScheme`: the app stays
/// dark even when macOS/iOS is in light mode.
///
/// Values were sampled from `ref/img/ref1.png` (rendered body) and
/// `ref/img/ref_color_pallet.png` (editor chrome).
struct MarkdownTheme {
    /// Body background. Sampled from ref1.png.
    let background: Color
    /// Sidebar/tab-bar chrome, a touch lighter than `background`.
    let sidebarBackground: Color
    /// Headings, paragraphs, bold and links alike — ref1.png uses one text color.
    let foreground: Color
    /// Dimmed body text (blockquotes). Same hue family, just darker.
    let secondaryForeground: Color
    /// Hairline separators in chrome areas.
    let divider: Color
    /// Blockquote's left rule. Only ~11 RGB steps above `background`: a barely
    /// visible divider, *not* an accent bar — do not swap in a saturated color.
    let blockquoteBorder: Color
    /// Code block background; intentionally the same token as `sidebarBackground`.
    let codeBackground: Color
    /// Code block text; same as `foreground` — there is no syntax highlighting (§1.4).
    let codeForeground: Color
    /// Background painted behind find-in-document hits.
    ///
    /// The one warm token in an otherwise blue-grey palette, and deliberately so:
    /// every other filled state in the app (`divider` behind the active tab and
    /// the active sidebar row) is a neutral a few RGB steps off the chrome, so a
    /// highlight drawn in that family would read as "selected" rather than as
    /// "found". Amber says found, and cannot be confused with the row a click
    /// just landed on.
    ///
    /// 4.6:1 against `foreground` (`#D0D0D0`), above WCAG AA's 4.5:1 for body
    /// text — the highlight sits behind ordinary 15pt paragraph text, so the
    /// large-text allowance does not apply.
    let searchHighlight: Color

    static let dark = MarkdownTheme(
        background: Color(hex: 0x25282B),
        sidebarBackground: Color(hex: 0x313640),
        foreground: Color(hex: 0xD0D0D0),
        secondaryForeground: Color(hex: 0x7E8488),
        divider: Color(hex: 0x3D424D),
        blockquoteBorder: Color(hex: 0x30353B),
        codeBackground: Color(hex: 0x313640),
        codeForeground: Color(hex: 0xD0D0D0),
        searchHighlight: Color(hex: 0x6E5518)
    )
}
