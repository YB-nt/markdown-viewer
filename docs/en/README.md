# markdown-viewer

*[한국어](../ko/README.md) · English*

A lightweight, Swift-native Markdown viewer for iPhone, iPad, and Mac from one
SwiftUI codebase. No Electron, no `WKWebView`.

## Features

- Native Markdown rendering: headings, bold/italic, strikethrough, inline code,
  links, blockquotes, ordered/unordered/task lists, fenced code blocks, GFM
  tables (`colspan`/`rowspan`).
- Collapsible nested outline; click an item to scroll to that section.
- Workspace: open a folder, browse its `.md` files in the sidebar, open several
  at once and switch between them from a tab strip. Tabs are per window.
- Adaptive layout — navigation stack on iPhone, two panes on iPad/Mac.
- Fixed dark theme.

Not supported: footnotes, code syntax highlighting.

## Architecture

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
                           WorkspaceSidebar, OpenDocumentTabBar, …
  Workspace/               WorkspaceStore, DocumentSession, WorkspaceScanner
```

`MarkdownViewer.xcodeproj` is generated from `project.yml` by
[XcodeGen](https://github.com/yonaskolb/XcodeGen) and gitignored.

## Requirements

- Xcode 26 (Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`
- iOS 26 Simulator runtime (for the iOS builds)

## Build & run

From the repository root:

```bash
swift test --package-path MarkdownViewerCore
xcodegen generate
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
```

Run the macOS app on a file:

```bash
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' -derivedDataPath build build
open -a "$(pwd)/build/Build/Products/Debug/MarkdownViewer.app" README.md
```

## Status

Renderer, outline, and Workspace are implemented and merged to `main`, verified on
macOS/iPadOS/iPhone simulators. See [`CLAUDE.md`](../../CLAUDE.md),
[`PLAN.md`](../../PLAN.md), [`SPEC.md`](../../SPEC.md).
