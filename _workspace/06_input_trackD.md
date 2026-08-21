# 06_input_trackD.md — Track D (App 렌더러) 작업 입력 기록

## 요청

PLAN.md Phase 3 (3.1/3.2/3.3): `ContentView.swift`의 `AttributedString(markdown:)` 임시 렌더러를
`MarkdownRenderer.render`가 만드는 `[RenderBlock]` 트리를 소비하는 SwiftUI 뷰로 교체.

## 착수 조건 확인

- Track A (Core RenderTree, `MarkdownRenderer.render` / `RenderBlock` / `RenderInline`)
  — 완료·병합·QA 통과 (`_workspace/03_qa_report_trackA.md`, 커밋 `0cdd538`/`b172507`/`1f9831f`).
- Track B (nested `MarkdownOutline`) + §2.3 헤딩 인덱스 패리티 게이트
  — 완료·병합·검증 (`_workspace/05_trackB_verification.md`, 커밋 `3d2afd1`/`d3ba3bb`/`b5cec27`).
- Track C (`MarkdownTheme.dark`, Files 탭 스텁) — 완료·병합 (`b29ac5b`), 아직 App 렌더러가 소비하지 않음.

→ Track D 착수 조건 전부 충족. Core 변경 불필요 — App(swiftui-app-engineer)만 호출.

## 판단: Core 불필요, App만 호출

`RenderBlock`/`MarkdownRenderer`의 public API는 이미 완성되어 있고 (`_workspace/03_qa_report_trackA.md` §1
"타입 정합성 통과" 참고), 이번 작업은 그 API의 **첫 소비자**를 만드는 순수 App 작업이다.

## 요구사항 (SPEC.md §3, PLAN.md Phase 3)

- **3.1**: `[RenderBlock]` 트리를 순회하는 SwiftUI 뷰. heading/paragraph/blockquote/ordered list/
  unordered list와 인라인(emphasis/strong/strikethrough/link/image/code/line break/soft break) 렌더링.
  `ForEach(blocks) { }` + `.id(block.id)` 패턴 (SPEC §3.1). `MarkdownTheme.dark` 팔레트 소비(Track C 산출물,
  아직 미소비 상태 — `Theme/MarkdownTheme.swift`, `Theme/Color+Hex.swift` 참고).
- **3.2**: 코드 블록 뷰 — 모노스페이스 폰트 + 배경 스타일. 문법 강조(syntax highlighting)는 범위 밖.
- **3.3**: 테이블 / 각주 렌더링 뷰.
  - **주의**: `RenderTableCell`의 `colspan`/`rowspan`이 `0`인 셀은 (앞 셀에 병합되어 덮인 자리이므로) 건너뛰어야
    함 — Track A QA 리포트 "관찰/권고" 4번 항목(`_workspace/03_qa_report_trackA.md`) 권고사항.
  - 각주: Track A 스코프 조정에 따라 `MarkdownRenderer`는 각주를 별도 노드로 만들지 않고 plain text로
    통과시킨다(`testFootnoteSyntaxFallsThroughAsPlainText` 참고) — 즉 이번 렌더러도 각주 마커/정의를 일반
    텍스트로 표시하면 충분하고, 별도 각주 점프/팝업 UI를 새로 설계할 필요는 없다.
- **heading anchor**: 이후 Track E(4.2, 아웃라인 클릭 시 스크롤 이동)에서 쓸 수 있도록, heading 블록에는
  `ScrollViewReader.scrollTo`가 참조할 수 있는 안정적인 id를 SwiftUI 뷰 계층에 노출해 둘 것
  (`RenderBlock.heading`의 `id: Int`를 그대로 `.id()`로 사용 — Track A QA 리포트가 확인한 대로 heading id는
  `0..<H` 전용 공간이라 `MarkdownOutline`의 heading id와 일치한다, §2.3 패리티 게이트).
- **기존 UX 유지**: `ContentView`의 `NavigationSplitView` 구조(사이드바 Outline/Files 탭, 디테일 페인)는
  그대로 두고 디테일 페인의 렌더링 로직만 교체.
- **육안 대조**: `ref/img/ref1.png`(다크 테마 렌더링 예시), `ref/img/ref3.png`(2단 레이아웃 + 표/코드블록/각주)
  기준과 최대한 가깝게.

## 범위 밖 (Track D가 다루지 않음)

- 아웃라인 트리 UI(`DisclosureGroup` 접이식) — Track E(4.1)
- 실제 스크롤 이동 로직(`ScrollViewReader` + 클릭 핸들러) — Track E(4.2), 이번 트랙은 anchor id만 노출
- 문법 강조(syntax highlighting) — 범위 밖으로 명시됨

## 완료 조건

- `swift build --package-path MarkdownViewerCore` (Core 무변경이면 그대로 통과 확인만)
- `xcodegen generate` 후 `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build`
- 가능하면 `xcodebuild ... test`
- 산출물 요약을 `_workspace/07_app_summary_trackD.md`에 기록
