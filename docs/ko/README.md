# markdown-viewer

*한국어 · [English](../en/README.md)*

iPhone·iPad·Mac을 하나의 SwiftUI 코드베이스로 지원하는 가벼운 Swift 네이티브
마크다운 뷰어. Electron·`WKWebView` 미사용.

## 기능

- 네이티브 마크다운 렌더링: 제목, 굵게/기울임, 취소선, 인라인 코드, 링크, 인용문,
  순서/비순서/태스크 리스트, 펜스 코드 블록, GFM 표(`colspan`/`rowspan`).
- 접이식 중첩 아웃라인. 항목 클릭 시 해당 섹션으로 스크롤.
- 워크스페이스: 폴더를 열어 사이드바에서 `.md` 파일 탐색, 여러 개를 동시에 열고
  탭 스트립으로 전환. 탭은 창별로 관리.
- 적응형 레이아웃 — iPhone은 내비게이션 스택, iPad/Mac은 2패널.
- 고정 다크 테마.

미지원: 각주, 코드 신택스 하이라이팅.

## 아키텍처

| 모듈 | 역할 |
| --- | --- |
| `MarkdownViewerCore/` | SwiftPM 라이브러리 — 파싱, 렌더 트리, 아웃라인. UI 프레임워크 미사용. |
| `MarkdownViewer/` | 라이브러리를 소비하는 SwiftUI 앱 (iOS/iPadOS/macOS). |

```
MarkdownViewerCore/Sources/MarkdownViewerCore/
  RenderTree.swift        RenderBlock / RenderInline
  MarkdownRenderer.swift  AST → [RenderBlock]
  MarkdownOutline.swift   AST → 중첩 [OutlineItem]
MarkdownViewer/
  MarkdownViewerApp.swift  @main, DocumentGroup
  MarkdownFile.swift       .md용 FileDocument
  Views/                   ContentView, MarkdownDocumentView, OutlineTreeView,
                           WorkspaceSidebar, OpenDocumentTabBar, …
  Workspace/               WorkspaceStore, DocumentSession, WorkspaceScanner
```

`MarkdownViewer.xcodeproj`는 `project.yml`에서
[XcodeGen](https://github.com/yonaskolb/XcodeGen)이 생성하며 gitignore 대상.

## 요구 사항

- Xcode 26 (Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) — `brew install xcodegen`
- iOS 26 시뮬레이터 런타임 (iOS 빌드용)

## 빌드 & 실행

저장소 루트에서:

```bash
swift test --package-path MarkdownViewerCore
xcodegen generate
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
```

macOS 앱으로 파일 열기:

```bash
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' -derivedDataPath build build
open -a "$(pwd)/build/Build/Products/Debug/MarkdownViewer.app" README.md
```

## 상태

렌더러, 아웃라인, 워크스페이스가 구현되어 `main`에 병합됨. macOS/iPadOS/iPhone
시뮬레이터에서 검증. [`CLAUDE.md`](../../CLAUDE.md), [`PLAN.md`](../../PLAN.md),
[`SPEC.md`](../../SPEC.md) 참고.
