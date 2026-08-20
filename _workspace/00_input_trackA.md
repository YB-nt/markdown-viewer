# 00_input.md — 오케스트레이터 입력 기록

## 원본 요청

> PLAN.md/SPEC.md 에 반영된 A 작업을 진행해줘

Track A = PLAN.md Phase 1 (1.1~1.4), SPEC.md §1 "Core — `MarkdownRenderTree`".

## 판단 근거 (Phase 1)

- **범위**: Core만. `MarkdownViewerCore/Sources/MarkdownViewerCore/`에 `RenderTree.swift`(타입) + `MarkdownRenderer.swift`(변환 로직) 신규 추가.
- **App(`MarkdownViewer/`)은 이번 실행에서 건드리지 않는다** — Track D(App 렌더러, PLAN Phase 3)는 Track A 완료 후 별도 요청으로 진행.
- **`MarkdownOutline.swift`(Track B, PLAN Phase 2)도 건드리지 않는다** — SPEC.md §2.3 설계에 따라 Track A/B는 서로 독립이며 이번 실행은 Track A만.
- 필요한 에이전트: swift-core-engineer만 (App/QA는 소스 변경 범위에 App이 없으므로 QA만 최소 검증으로 수행, App 에이전트는 호출 안 함).

## 구현 스펙 요약 (SPEC.md §1 발췌)

- `RenderBlock`/`RenderListItem`/`RenderTableCell`/`RenderInline` 타입 (SPEC §1.1)
- id 규칙: `heading(id:)`는 재귀 walk에서 Heading 노드만 세는 "헤딩 인덱스" 전용 카운터, 나머지 case는 전체 block을 도는 별도 opaque 카운터 (SPEC §1.1, §2.3 헤딩 인덱스 계약과 연동 — 단 이번 실행에서 계약 상대편인 Outline은 안 건드림)
- `MarkdownRenderer.render(_ markdown: String) -> [RenderBlock]` API (SPEC §1.2)
- 매핑 대상 AST 노드 표 (SPEC §1.3)
- 명시적 제외: 각주(swift-markdown 미지원, 스코프 조정 1), HTMLBlock/InlineHTML(raw 보존만), BlockDirective/CustomBlock/Doxygen/SymbolLink(무시)
- XCTest 작성 + `swift test`로 실행 검증 (SPEC §1.5, Xcode.app 설치·라이선스 동의 완료 상태)
