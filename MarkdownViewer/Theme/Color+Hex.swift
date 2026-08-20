import SwiftUI

extension Color {
    /// Creates an opaque sRGB color from a 24-bit `0xRRGGBB` literal.
    ///
    /// Exists so the palette in `MarkdownTheme` can be written with the same
    /// hex values that were sampled from `ref/img/ref1.png` and
    /// `ref/img/ref_color_pallet.png`, without a lossy round-trip through
    /// asset catalogs.
    init(hex: UInt32) {
        let red = Double((hex >> 16) & 0xFF) / 255.0
        let green = Double((hex >> 8) & 0xFF) / 255.0
        let blue = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: 1.0)
    }
}
