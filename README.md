# markdown-viewer

A lightweight, Swift-native Markdown viewer for iPhone, iPad, and Mac from one
SwiftUI codebase.

iPhone·iPad·Mac을 하나의 SwiftUI 코드베이스로 지원하는 가벼운 Swift 네이티브
마크다운 뷰어.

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
