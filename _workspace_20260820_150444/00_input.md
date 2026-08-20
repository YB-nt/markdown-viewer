# 00_input.md

## 원본 요청

PLAN.md/SPEC.md에 반영된 "B 작업"(트랙 B — Core Outline)을 진행.

- PLAN.md 진행 방식 표: 트랙 B = 2.1 → 2.2, "지금 바로, 트랙 A와 병렬"
- SPEC.md §2 "Core — 중첩 아웃라인 (PLAN Phase 2)" 전체가 대상

## 범위 판단

- **Core만 해당** (App 변경 없음). 대상 파일:
  - `MarkdownViewerCore/Sources/MarkdownViewerCore/MarkdownOutline.swift`
  - `MarkdownViewerCore/Tests/MarkdownViewerCoreTests/MarkdownOutlineTests.swift`
- App(`ContentView.swift`)은 `OutlineItem.children` breaking change를 아직 소비하지 않음 — SPEC.md §2.1 명시: "호출부(ContentView.swift의 List(...))도 Phase 4에서 같이 갱신" → 이번 트랙 B 범위 밖.
- 트랙 A(RenderTree)와 완전히 다른 파일이므로 병렬/독립 진행 가능. 트랙 A 코드가 존재하든 안 하든 참조하지 않음(§2.3 헤딩 인덱스 계약 — 독립 구현).

## 필요 에이전트

Core만 → swift-core-engineer 단독 (App, QA 생략 — App 미변경이므로 경계면 QA도 이번엔 불필요. 단, 트랙 A와의 패리티 게이트는 트랙 A·B 둘 다 머지된 후 별도 진행 예정이며 이번 작업 범위 아님).

## 요구사항 요약 (SPEC.md §2.1, §2.2, §2.3)

1. `OutlineItem`에 `children: [OutlineItem]` 필드 추가 (nested tree). id/level/title 유지. API 시그니처 `extract(from:) -> [OutlineItem]` 유지.
2. `extract`를 재귀 워크로 교체 — document 전체 서브트리(blockquote/list 내부 포함)에서 Heading 노드를 document order로 전부 수집.
3. "열린 헤딩 스택" 알고리즘으로 nesting.
4. heading id = 재귀 워크 순서대로 0부터 매기는 정수, RenderTree/다른 Core 타입 비참조 (독립 구현, §2.3 계약).
5. 기존 2개 테스트 유지(트리 평탄화 비교로 조정 가능) + 신규 테스트: (a) H1>H2>H3 혼합 nesting, (b) blockquote 내부 중첩 heading 재귀 캡처.
6. `swift build` + `swift test` 통과 확인 후 trunk-based 정책으로 main에 ff-only 병합, 브랜치/워크트리 즉시 삭제.
