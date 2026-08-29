# markdown-viewer

*한국어 · [English](../en/README.md)*

애플 생태계 전체(iPhone, iPad, Mac)를 하나의 SwiftUI 코드베이스로 지원하는
가벼운 Swift 네이티브 마크다운 뷰어입니다. Electron도 `WKWebView`도 쓰지 않고,
문서를 실제 AST로 파싱해 네이티브 SwiftUI 뷰로 렌더링합니다.

"가벼움"이 모든 설계 결정을 이끕니다 — 외부 의존성 1개, 네이티브 렌더링만 사용,
그리고 테마 엔진 대신 레퍼런스 디자인에서 추출한 고정 다크 팔레트 하나.

## 기능

- **네이티브 마크다운 렌더링** — 제목, 굵게/기울임, 취소선, 인라인 코드, 링크,
  인용문, 순서/비순서/태스크 리스트, 펜스 코드 블록, GFM 표(`colspan`/`rowspan`
  포함). Foundation의 `AttributedString(markdown:)`이 아니라
  [`apple/swift-markdown`](https://github.com/apple/swift-markdown) AST 기반.
- **중첩 아웃라인** — 문서의 제목에서 생성되는 접이식 목차, 제목 레벨로 중첩됨.
  항목을 클릭하면 본문의 해당 섹션으로 스크롤 이동.
- **워크스페이스** — 폴더를 열어 그 안의 `.md` / `.markdown` 파일을 사이드바의
  접이식 섹션에서 탐색(재귀 스캔, `.git` / `node_modules` / 빌드 디렉터리 제외).
  여러 파일을 동시에 열어 문서 위쪽의 브라우저식 탭 스트립에서 전환하며, 각 창은
  자기만의 열린-문서 목록을 유지합니다.
- **하나의 적응형 레이아웃** — `NavigationSplitView`가 컴팩트 iPhone에서는
  내비게이션 스택으로 접히고 iPad/Mac에서는 2패널로 펼쳐집니다.
- **고정 다크 테마** — 슬레이트 계열 팔레트 한 세트. 링크는 색상 대신 밑줄로 구분.
  의도적으로 라이트 모드 없음.

현재 범위 밖: 각주(swift-markdown의 Swift AST가 노출하지 않음), 코드 블록 신택스
하이라이팅(언어는 파싱되지만 사용하지 않음).

## 아키텍처

앱 타겟 1개, 두 조각으로 구성:

| 모듈 | 설명 |
| --- | --- |
| **`MarkdownViewerCore/`** | 독립 SwiftPM 라이브러리. 마크다운 파싱, SwiftUI에 의존하지 않는 렌더 트리(`RenderBlock` / `RenderInline`), 중첩 아웃라인 추출(`OutlineItem`). UIKit/AppKit/SwiftUI 미사용. `swift test`로 단독 테스트 가능. |
| **`MarkdownViewer/`** | `MarkdownViewerCore`를 소비하는 얇은 멀티플랫폼 SwiftUI 앱(iOS + iPadOS + macOS). `.md` 파일용 `DocumentGroup` + `FileDocument`, `ContentView`가 스플릿 뷰, `MarkdownViewer/Workspace/`가 폴더 + 창별 열린-문서 상태를 담당. |

렌더러와 아웃라인은 한 문서에 대해 동일한 제목 인덱스 시퀀스를 각자 독립적으로
도출하며(패리티 테스트로 보장), 덕분에 아웃라인이 별도 매핑 계층 없이 렌더 패인을
바로 스크롤할 수 있습니다.

`MarkdownViewer.xcodeproj`는 `project.yml`로부터
**[XcodeGen](https://github.com/yonaskolb/XcodeGen)이 생성**하며 gitignore
대상입니다. 프로젝트 파일이 아니라 `project.yml`을 편집하세요.

```
markdown-viewer/
├── MarkdownViewerCore/          # SwiftPM 패키지: 파싱 + 렌더 트리 + 아웃라인
│   ├── Package.swift            # apple/swift-markdown 의존; iOS 17 / macOS 14
│   ├── Sources/MarkdownViewerCore/
│   │   ├── RenderTree.swift         # RenderBlock / RenderInline
│   │   ├── MarkdownRenderer.swift   # AST → [RenderBlock]
│   │   └── MarkdownOutline.swift    # AST → 중첩 [OutlineItem]
│   └── Tests/MarkdownViewerCoreTests/
├── MarkdownViewer/              # SwiftUI 앱 타겟
│   ├── MarkdownViewerApp.swift  # @main, DocumentGroup(viewing: MarkdownFile.self)
│   ├── MarkdownFile.swift       # .md용 FileDocument
│   ├── Views/                   # ContentView, MarkdownDocumentView, OutlineTreeView,
│   │                            #   WorkspaceSidebar, OpenDocumentTabBar, …
│   └── Workspace/               # WorkspaceStore(폴더), DocumentSession(창별),
│                                #   WorkspaceScanner, WorkspaceRootAccess
├── project.yml                  # XcodeGen 원본
└── ref/img/                     # UX 레퍼런스 스크린샷
```

## 요구 사항

- macOS + Xcode 26 (Swift 6)
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)
- iOS/iPadOS 빌드를 위한 iOS 26 시뮬레이터 런타임

## 빌드 & 실행

저장소 루트에서 실행하세요.

```bash
# 1. Core 패키지 (순수 SwiftPM — 시뮬레이터 불필요)
swift build --package-path MarkdownViewerCore
swift test  --package-path MarkdownViewerCore

# 2. Xcode 프로젝트 생성 (클론 직후, 또는 project.yml 변경 후)
xcodegen generate

# 3. 앱 — 플랫폼별 스킴 접미사에 주의
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
xcodebuild -scheme MarkdownViewer_iOS \
  -destination 'platform=iOS Simulator,name=iPhone 17' build
xcodebuild -scheme MarkdownViewer_iOS \
  -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
```

macOS 앱으로 특정 문서를 열려면:

```bash
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' \
  -derivedDataPath build build
open -a "$(pwd)/build/Build/Products/Debug/MarkdownViewer.app" README.md
```

## 상태

렌더러, 중첩 아웃라인, 아웃라인 내비게이션 UX, 그리고 워크스페이스 기능(폴더 탐색,
다중 문서 탭 스트립, 창별 열린-문서 상태)이 구현되어 `main`에 병합됐고, macOS /
iPadOS / iPhone 시뮬레이터에서 QA 검증됐습니다. 상세한 구현/미구현 구분은
[`CLAUDE.md`](../../CLAUDE.md), Phase별 설계는 [`PLAN.md`](../../PLAN.md) /
[`SPEC.md`](../../SPEC.md)를 참고하세요.
