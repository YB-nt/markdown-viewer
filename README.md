# markdown-viewer

A Markdown viewer for iPhone, iPad, and Mac, built in SwiftUI.

SwiftUI로 만든 iPhone·iPad·Mac용 마크다운 뷰어.

## README

- English — [`docs/en/README.md`](docs/en/README.md)
- 한국어 — [`docs/ko/README.md`](docs/ko/README.md)

Design docs: [`PLAN.md`](PLAN.md), [`SPEC.md`](SPEC.md), [`CLAUDE.md`](CLAUDE.md).

## Quick start

```bash
swift test --package-path MarkdownViewerCore
xcodegen generate
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
```
