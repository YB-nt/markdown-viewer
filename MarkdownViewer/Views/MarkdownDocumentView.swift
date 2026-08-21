import SwiftUI
import MarkdownViewerCore

/// The rendered-markdown pane: walks the `[RenderBlock]` tree produced by
/// `MarkdownRenderer.render(_:)` and emits native SwiftUI views.
///
/// This replaces the old `AttributedString(markdown:)` placeholder, which could
/// not represent tables, code blocks, or per-heading scroll anchors.
///
/// ## Scroll anchors
///
/// Every top-level block carries `.id(block.id)`. For headings that id is the
/// document-order heading index, which `MarkdownOutline` reproduces
/// independently (SPEC §2.3 parity gate) — so a later `ScrollViewReader` can
/// jump from an outline row straight to its heading without any extra mapping.
/// Heading ids live in their own `0..<H` space, disjoint from the opaque ids of
/// other blocks, so mixing them in one `ForEach` stays collision-free.
struct MarkdownDocumentView: View {
    let blocks: [RenderBlock]

    private var theme: MarkdownTheme { .dark }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: MarkdownLayout.blockSpacing) {
            ForEach(blocks) { block in
                RenderBlockView(block: block)
                    .id(block.id)
            }
        }
        .font(MarkdownTypography.body)
        .foregroundStyle(theme.foreground)
        .textSelection(.enabled)
        .padding(MarkdownLayout.documentPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
