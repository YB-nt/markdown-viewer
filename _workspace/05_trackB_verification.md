# Track B 검증 결과

요청: "작업이 완료된 트랙 B를 검증/테스트를 진행해줘"

## 확인한 것

1. **`MarkdownOutline.swift` 코드 리뷰** — SPEC.md §2.1/§2.2 요건 충족 확인:
   - 재귀 워크: `document.children`이 아니라 `collectHeadings`가 전체 서브트리를 재귀 순회 (blockquote/list item 내부 heading 포함) — 스코프 조정 2 반영됨.
   - "열린 헤딩 스택" nesting 알고리즘이 SPEC 설명 그대로 구현됨 (`nest(_:)`).
   - `OutlineItem.id`가 markdown 문자열을 직접 재파싱해서 독립적으로 채번 — `RenderBlock`을 참조하지 않음 (§2.3 계약대로).
2. **독립 빌드/테스트**: `swift build` + `swift test --filter MarkdownOutlineTests` — 기존 2개 + 신규 5개, 7/7 통과 (해당 세션의 QA 노트와 별개로 직접 재실행해 확인).
3. **cross-track 패리티 테스트 신규 작성 및 실행** (`HeadingIndexParityTests.swift`) — SPEC.md §2.3이 요구하는, Track A·B가 둘 다 머지된 뒤에만 실행 가능한 게이트였고 아직 아무도 작성하지 않았던 것. `MarkdownOutline.extract`와 `MarkdownRenderer.render`가 같은 문서에서 같은 heading id 시퀀스를 내는지 6개 케이스(평탄한 헤딩, 문단 섞임, blockquote 중첩, list 중첩, table/codeBlock/thematicBreak 섞임, 헤딩 없는 문서)로 검증 — **전부 통과**. 두 독립 구현이 실제로 계약을 지킨다는 것을 이제 코드로 확인.
4. 전체 Core 스위트: **46/46 통과** (RenderTree 33 + Outline 7 + Parity 6).

## 알려진 후속 이슈 (버그 아님, 이미 문서화됨)

`ContentView.swift`가 아직 `OutlineItem.children`을 소비하지 않아 중첩된 하위 헤딩이 사이드바에 안 보임 — SPEC.md §2.1/PLAN.md 트랙 E(4.1)에서 처리 예정. Track B/이번 검증 범위 밖.

## 결론

Track B 정상 동작 확인. 추가로 SPEC §2.3의 마지막 남은 검증 항목(패리티 게이트)까지 닫혔으므로, 이제 트랙 D(App 렌더러)·E(아웃라인 UX/스크롤 이동) 착수의 전제조건이 모두 충족됨.
