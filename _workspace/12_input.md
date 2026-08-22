# 입력: QA 비차단 이슈 2건 정리 (2026-08-23)

## 원본 요청

트랙 D/E QA가 non-blocking으로 기록한 두 항목을 정리해달라는 요청 (CLAUDE.md "What's not built yet" 참고):
1. `MarkdownTableView`의 rowspan 플레이스홀더 셀 스킵 시 컬럼 정렬 인덱스가 밀리는 문제 (`_workspace/08_qa_report_trackD.md` §3)
2. `OutlineTreeView`(또는 관련 App 뷰)가 뷰 업데이트마다 문서를 재파싱하고 있어 캐시된 `[RenderBlock]`/아웃라인 상태를 공유하지 않는 비효율 (`_workspace/11_qa_report_trackE.md` 언급, CLAUDE.md 요약)

## 판단 근거 및 범위 결정

**항목 2는 스코프에서 제외 — 버그가 아니라 의도된 설계로 재확인함:**

- `ContentView.swift`를 직접 읽어 확인한 결과, `blocks`/`outline`은 이미 `@State`로 캐시되어 있고 `reload(_:)`는 `.onAppear`와 `.onChange(of: document.text)`에서만 호출된다 — 뷰 body 재평가(선택 변경, 폴드 토글 등)마다 재파싱하지 않는다. "뷰 업데이트마다 재파싱"이라는 서술은 현재 코드와 맞지 않는다(트랙 E 커밋 `9cb7503`에서 이미 이 캐싱이 도입된 것으로 보임 — CLAUDE.md 서술이 갱신 시점 이후로 stale해진 듯).
- `MarkdownOutline.extract(from:)`가 `RenderBlock`을 참조하지 않고 markdown 문자열을 독자적으로 재파싱하는 것 자체는 **`SPEC.md` §2.3 "헤딩 인덱스 계약"에서 사용자 요청으로 명시적으로 재설계한 아키텍처**다: 최초 설계(id 소스를 물리적으로 하나로 강제)는 Phase 1(RenderTree)과 Phase 2(Outline)를 순차 진행해야 했는데, 병렬 진행을 위해 "데이터 의존" → "같은 규칙의 독립 구현 + 패리티 테스트(`HeadingIndexParityTests`)로 교차검증"으로 바꿨다. `MarkdownOutline`이 `[RenderBlock]`을 공유하도록 고치면 이 병렬성/교차검증 안전장치를 되돌리는 것이므로, 명시적 재설계 없이 QA 후속 작업으로 손대지 않는다.
- 결론: 코드 변경 없음. CLAUDE.md의 "outline re-parses the document on some view updates" 문구만 갱신 대상으로 남긴다 (Phase 5에서 처리).

**항목 1은 스코프에 포함 — 실제 버그, App 레이어 단독 수정:**

`MarkdownViewer/Views/MarkdownTableView.swift`의 `visible(_:)`:

```swift
private func visible(_ row: [RenderTableCell]) -> [PositionedCell] {
    row.enumerated().compactMap { index, cell in
        guard cell.colspan > 0, cell.rowspan > 0 else { return nil }
        return PositionedCell(id: index, cell: cell)
    }
}
```

`colspan == 0`(가로 병합 연속 placeholder)과 `rowspan == 0`(세로 병합 연속 placeholder)을 동일하게 걸러내는데, 두 경우의 안전성이 다르다:

- `colspan == 0`: 생략해도 안전 — 왼쪽의 병합 시작 셀이 이미 `.gridCellColumns(colspan)`으로 그 칸까지 넓게 차지하고 있어, `Grid`의 다음 컬럼 포지션이 자연스럽게 밀려서 맞아떨어진다.
- `rowspan == 0`: 생략하면 위험 — 세로 병합은 "같은 행 안에서" 폭을 넓혀주는 뷰가 없다. 이 셀을 통째로 스킵하면 그 행의 `GridRow`에 뷰가 하나 통으로 빠지고, `Grid`는 각 행의 뷰를 **선언 순서(포지션) 기준**으로 컬럼에 배정하므로 그 뒤(오른쪽)에 오는 실제 셀들이 전부 한 칸씩 왼쪽으로 밀려서 렌더된다. QA가 실측한 재현 입력(`_workspace/08_qa_report_trackD.md:169-176`, Core `RenderTreeTests.swift:139-154`의 `^` 문법)에서 이미 확인됨.

**수정 방향(제안, 강제 아님 — App 엔지니어 재량)**: `rowspan == 0` placeholder는 완전히 생략하지 말고, 해당 컬럼 위치를 계속 차지하는 **투명/빈 플레이스홀더 뷰**(예: 빈 `Color.clear` 또는 빈 `Text("")`)로 대체해 `Grid`의 컬럼 포지션 카운트를 보존한다. `colspan == 0`은 기존대로 완전히 생략 유지. 구현 시 Core `RenderTreeTests.swift`의 `testTableCellSpans` 입력(위 재현 케이스)을 참고해 실제로 컬럼이 밀리지 않는지 확인할 것.

## 필요 에이전트

- Core: 불필요 (항목 2 제외, 항목 1은 App 전용)
- App: 필요 (`swiftui-app-engineer`) — `MarkdownTableView.swift`의 `visible(_:)` 및 관련 렌더링 로직 수정
- QA: 필요 (`swift-boundary-qa`) — 수정 후 빌드 + rowspan 재현 케이스로 컬럼 정렬 확인
