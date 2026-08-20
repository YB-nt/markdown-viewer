import SwiftUI
import MarkdownViewerCore

struct ContentView: View {
    @Binding var document: MarkdownFile

    var body: some View {
        NavigationSplitView {
            List(MarkdownOutline.extract(from: document.text)) { item in
                Text(item.title)
                    .padding(.leading, CGFloat(item.level - 1) * 12)
            }
            .navigationTitle("Outline")
        } detail: {
            ScrollView {
                Text(renderedMarkdown)
                    .textSelection(.enabled)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var renderedMarkdown: AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .full)
        return (try? AttributedString(markdown: document.text, options: options)) ?? AttributedString(document.text)
    }
}
