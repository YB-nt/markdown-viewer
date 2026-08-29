# markdown-viewer

*한국어 · [English](../en/README.md)*

## 어떤 도구인가

SwiftUI로 만든 iPhone·iPad·Mac용 마크다운 뷰어. `.md` 파일을 렌더링하고 탐색·열람할
수 있으며, 편집 기능은 없다.

## 동작

- **렌더링** — 파일을 AST로 파싱해 네이티브 뷰로 그린다: 제목, 굵게/기울임, 취소선,
  인라인 코드, 링크, 인용문, 순서/비순서/태스크 리스트, 펜스 코드 블록, `colspan`/
  `rowspan`이 있는 GFM 표.
- **아웃라인** — 사이드바에 문서 제목의 접이식 트리. 제목을 선택하면 본문이 해당
  위치로 스크롤된다.
- **워크스페이스** — 폴더를 지정하면 그 안의 `.md` / `.markdown` 파일이 사이드바에
  나타난다(재귀 스캔, `.git`·`node_modules`·빌드 디렉터리 제외). 여러 개를 동시에
  열 수 있고, 문서 위 탭 스트립으로 전환한다. 창마다 열린 목록이 따로 관리되며,
  지정한 폴더는 재실행 후에도 기억된다.
- **레이아웃** — 스플릿 뷰 하나가 iPhone에서는 내비게이션 스택, iPad/Mac에서는
  2패널로 동작한다.
- **테마** — 고정 다크.

미지원: 각주, 코드 신택스 하이라이팅.

## 개발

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

**요구 사항:** Xcode 26 (Swift 6), XcodeGen (`brew install xcodegen`), iOS 빌드용
iOS 26 시뮬레이터 런타임.

**빌드** (저장소 루트에서):

```bash
swift test --package-path MarkdownViewerCore
xcodegen generate
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
```

**macOS 앱으로 파일 열기:**

```bash
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' -derivedDataPath build build
open -a "$(pwd)/build/Build/Products/Debug/MarkdownViewer.app" README.md
```

**상태:** 렌더러·아웃라인·워크스페이스가 `main`에 반영됨. macOS/iPadOS/iPhone
시뮬레이터에서 검증. 설계 문서: [`CLAUDE.md`](../../CLAUDE.md),
[`PLAN.md`](../../PLAN.md), [`SPEC.md`](../../SPEC.md).
