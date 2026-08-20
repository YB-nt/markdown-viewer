import SwiftUI

@main
struct MarkdownViewerApp: App {
    var body: some Scene {
        DocumentGroup(viewing: MarkdownFile.self) { file in
            ContentView(document: file.$document)
        }
    }
}
