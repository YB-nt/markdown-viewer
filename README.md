# markdown-viewer

A lightweight, Swift-native Markdown viewer for iPhone, iPad, and Mac from a
single SwiftUI codebase — no Electron, no `WKWebView`.

애플 생태계 전체(iPhone·iPad·Mac)를 하나의 SwiftUI 코드베이스로 지원하는
가벼운 Swift 네이티브 마크다운 뷰어입니다.

## Documentation / 문서

| Language | |
| --- | --- |
| **English** | [`docs/en/README.md`](docs/en/README.md) |
| **한국어** | [`docs/ko/README.md`](docs/ko/README.md) |

Each covers features, architecture, the project layout, and build/run
instructions. Design detail lives in [`PLAN.md`](PLAN.md) / [`SPEC.md`](SPEC.md);
the built / not-built breakdown is in [`CLAUDE.md`](CLAUDE.md).

## Quick start

```bash
swift test --package-path MarkdownViewerCore   # Core library
xcodegen generate                              # generate MarkdownViewer.xcodeproj
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
```
