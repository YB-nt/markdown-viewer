# markdown-viewer 작업 계획

작성일: 2026-08-20. 현재 코드 상태(`MarkdownOutline.swift`, `ContentView.swift`, `MarkdownFile.swift`, `project.yml`)와 `CLAUDE.md`의 "What's not built yet", `ref/img/ref1~3.png` UX 기준을 대조해 도출한 작업 목록.

## 현재 상태 요약

- **Core**: `MarkdownOutline.extract`가 swift-markdown AST에서 **최상위 heading만** 평평한 리스트로 뽑아냄 (중첩 트리 아님).
- **App**: `ContentView`가 `NavigationSplitView`로 아웃라인 사이드바 + 디테일 페인을 구성하지만, 본문은 Foundation `AttributedString(markdown:)` 임시 렌더러 사용 — 표/각주/코드블록 미지원, 테마 없음.
- **App**: `MarkdownFile`는 단일 문서 `FileDocument`만 지원 (Files 탭에 해당하는 다중 문서/파일 목록 개념 없음).
- 아웃라인 항목 클릭 시 본문으로 스크롤 이동하는 기능 없음.

## Phase 1 — Core: 렌더 트리 데이터 모델 (`MarkdownViewerCore`)

- [ ] 1.1 swift-markdown AST를 감싸는 렌더 트리 타입 설계 (`Block`/`Inline` enum 등), SwiftUI 비의존 유지
- [ ] 1.2 기본 마크다운 매핑 구현: heading, paragraph, emphasis/strong, link, blockquote, ordered/unordered list, fenced code block, inline code
- [ ] 1.3 GFM 확장 매핑: table, footnote, strikethrough, task list (`ref3.png` 요구사항)
- [ ] 1.4 XCTest 작성 (`MarkdownViewerCoreTests`) — **주의**: 이 머신은 CLT만 설치되어 `swift test`가 Xcode.app 없이는 실패함(CLAUDE.md 환경 caveat). 테스트는 작성하되, 실행 검증은 Xcode.app 설치 후로 보류 가능성 있음을 명시.

## Phase 2 — Core→App: 아웃라인 트리 구조화

- [ ] 2.1 `OutlineItem`을 평평한 리스트 → 중첩 트리(`children: [OutlineItem]`)로 변경, heading level 기준 nesting (`ref2.png`)
- [ ] 2.2 Core 유닛 테스트로 nesting 로직 검증 (예: H1 > H2 > H3 혼합 문서)

## Phase 3 — App: SwiftUI 렌더러로 교체

- [ ] 3.1 Phase 1의 렌더 트리를 소비하는 SwiftUI 뷰 작성, `ContentView`의 `AttributedString` fallback 대체
- [ ] 3.2 코드 블록 뷰 (모노스페이스, 배경 스타일 — 문법 강조는 범위 밖)
- [ ] 3.3 테이블 / 각주 렌더링 뷰
- [ ] 3.4 다크 테마 스타일링: `ref1.png` + `ref_color_pallet.png` 기준 슬레이트 계열 단색 팔레트 1세트만 하드코딩 (라이트 테마/테마 전환 UI 없음 — 링크는 별도 강조색 없이 본문색+밑줄, blockquote는 옅은 회색 좌측 보더). 팔레트 값은 `SPEC.md` §3.2 참고.

## Phase 4 — App: 아웃라인 UX 개선

- [ ] 4.1 사이드바 아웃라인을 `DisclosureGroup` 기반 접이식 트리로 변경 (`ref2.png`)
- [ ] 4.2 항목 클릭/cmd+클릭 시 본문 해당 섹션으로 스크롤 이동 (`ScrollViewReader` + heading별 anchor id)

## Phase 5 — App: 사이드바 Files/Outline 탭

- [ ] 5.1 `ref3.png` 기준 Files/Outline 탭 스위처 추가 (Files 탭은 최소 스텁 — 최근 연 문서 목록 등으로 시작 가능)
- [ ] 5.2 iPhone 컴팩트 폭에서 `NavigationSplitView` 스택 collapse 동작 수동 확인 (자동 지원되지만 실기기/시뮬레이터 확인 필요)

## Phase 6 — 검증

- [ ] 6.1 각 Phase 종료 시 `swift build --package-path MarkdownViewerCore`
- [ ] 6.2 `xcodegen generate` 후 `xcodebuild` 빌드 (풀 Xcode.app 설치된 환경에서만 가능 — 현재 머신은 CLT-only)
- [ ] 6.3 `swift-boundary-qa` 서브에이전트로 Core↔App 경계면 정합성 점검
- [ ] 6.4 `ref1.png`/`ref2.png`/`ref3.png`와 실제 렌더링 결과 육안 비교

## 진행 방식

- 각 Phase는 `.swift`/`project.yml` 변경을 포함하므로 `CLAUDE.md`의 trunk-based 정책에 따라 단명 브랜치(worktree) 단위로 진행.
- 구현 자체는 `markdown-viewer-harness` 스킬(Core/App 서브에이전트 + QA)을 통해 조율하는 것을 권장 — 이 문서는 그 입력이 되는 작업 목록.
- Phase 1→2→3→4→5 순서 권장 (렌더러 데이터 모델이 App 렌더링/아웃라인 UX의 선행 조건).
