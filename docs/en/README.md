# markdown-viewer

*[한국어](../ko/README.md) · English*

## What it is

A Markdown viewer for iPhone, iPad, and Mac, built in SwiftUI. It renders `.md`
files and lets you navigate and browse them; it does not edit.

## How it works

- **Rendering** — parses the file to an AST and draws it with native views:
  headings, bold/italic, strikethrough, inline code, links, blockquotes,
  ordered/unordered/task lists, fenced code blocks, and GFM tables with
  `colspan`/`rowspan`.
- **Outline** — a collapsible tree of the document's headings in the sidebar.
  Selecting a heading scrolls the document to it.
- **Workspace** — pick a folder and its `.md` / `.markdown` files appear in the
  sidebar (recursive; `.git`, `node_modules`, build dirs skipped). Open several at
  once; a tab strip above the document switches between them. Each window keeps
  its own open set. Nothing is remembered between runs: quitting forgets the
  folder, and the app starts clean.
- **Find in document** — ⌘F (or the toolbar's magnifying glass on iPhone/iPad)
  opens a search bar: a match count, next/previous, and a jump to the section
  each match is in. Matches are highlighted in the rendered text, including
  inside code blocks and tables.
- **Layout** — one split view that becomes a navigation stack on iPhone and two
  panes on iPad and Mac.
- **Theme** — fixed dark.

Not supported: footnotes, code syntax highlighting.

## Development

| Module | Role |
| --- | --- |
| `MarkdownViewerCore/` | SwiftPM library — parsing, render tree, outline. No UI frameworks. |
| `MarkdownViewer/` | SwiftUI app (iOS/iPadOS/macOS) consuming the library. |

```
MarkdownViewerCore/Sources/MarkdownViewerCore/
  RenderTree.swift        RenderBlock / RenderInline
  MarkdownRenderer.swift  AST → [RenderBlock]
  MarkdownOutline.swift   AST → nested [OutlineItem]
MarkdownViewer/
  MarkdownViewerApp.swift  @main, DocumentGroup
  MarkdownFile.swift       FileDocument for .md
  Views/                   ContentView, MarkdownDocumentView, OutlineTreeView,
                           WorkspaceSidebar, OpenDocumentTabBar,
                           DocumentSearchBar, …
  Search/                  DocumentSearchState, DocumentSearchCommands
  Workspace/               WorkspaceStore, DocumentSession, WorkspaceScanner,
                           DirectoryLaunch
```

`MarkdownViewer.xcodeproj` is generated from `project.yml` by
[XcodeGen](https://github.com/yonaskolb/XcodeGen) and gitignored.

**Requirements:** Xcode 26 (Swift 6), XcodeGen (`brew install xcodegen`), iOS 26
Simulator runtime for the iOS builds.

**Build** (from the repository root):

```bash
swift test --package-path MarkdownViewerCore
xcodegen generate
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
```

**Run the macOS app on a file — or on a folder:**

```bash
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' -derivedDataPath build build
APP="$(pwd)/build/Build/Products/Debug/MarkdownViewer.app"
open -a "$APP" README.md   # opens the file as a document
open -a "$APP" docs        # registers the folder as the workspace
```

A shell wrapper for everyday use is documented in
[`docs/mdview-cli.md`](../mdview-cli.md).

**Status:** renderer, outline, and Workspace are on `main`, verified on
macOS/iPadOS/iPhone simulators. Design notes: [`CLAUDE.md`](../../CLAUDE.md),
[`PLAN.md`](../../PLAN.md), [`SPEC.md`](../../SPEC.md).
