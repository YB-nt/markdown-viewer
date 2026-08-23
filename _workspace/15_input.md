# 입력: F-1/F-2 Core 후속 정리 (2026-08-23)

`_workspace/14_qa_report.md`가 `dd1bc39`(rowspan 컬럼 정렬 수정) 검증 중 발견한 non-blocking 후속 항목 2건. 사용자 승인으로 이어서 처리.

## F-1 — `RenderTree.swift`의 rowspan 주석이 옛 (틀린) 주장 유지

`MarkdownViewerCore/Sources/MarkdownViewerCore/RenderTree.swift:102-103`, 현재:

```swift
/// Rows this cell spans. `1` is a normal cell; `0` means the cell is
/// covered by a cell in a row above and should not be rendered.
public let rowspan: UInt
```

"should not be rendered"가 바로 이번 App 버그(`dd1bc39` 이전 `visible(_:)`가 rowspan==0을 완전히 드롭해서 컬럼이 밀린 것)의 원인이 된 오해다. App 쪽 주석은 이미 정정됐으니 Core 쪽도 맞춰야 한다.

**수정할 문구** (QA 제안, 그대로 반영 권장):

```swift
/// Rows this cell spans. `1` is a normal cell; `0` means the cell is covered
/// by a cell in a row above. Its content is not drawn (the covering cell owns
/// it), but its column position must still be reserved — renderers that assign
/// columns by position will shift every following cell if they drop it.
```

`colspan` 주석(`:99-100`)은 현행 유지 — colspan 0은 실제로 완전히 스킵하는 게 정답이라 손댈 필요 없음.

## F-2 — `testTableCellSpans`가 rowspan 회귀를 못 잡음

`MarkdownViewerCore/Tests/MarkdownViewerCoreTests/RenderTreeTests.swift:139-154`, 현재 검증식:

```swift
XCTAssertTrue(
    spans.flatMap { $0 }.contains { $0.0 > 1 || $0.1 > 1 },
    "expected at least one spanning cell, got \(spans)"
)
```

`||`라 colspan만 살아 있어도 통과 — rowspan(`^` 문법) 지원이 깨져도 테스트는 그린. QA가 실제 프로브로 확인한 값으로 정확히 고정할 것:

```swift
XCTAssertEqual(rows.map { row in row.map(\.colspan) }, [[2, 0, 1], [1, 1, 1]])
XCTAssertEqual(rows.map { row in row.map(\.rowspan) }, [[2, 1, 1], [0, 1, 1]])
```

`_workspace/14_qa_report.md` §3 근방(검증 중 관찰한 특이사항 1번)에 이 값이 어떤 입력에서 나왔는지 원본 fixture와 함께 있으니, 실제로 `swift test`를 돌려 이 테스트 파일의 정확한 fixture 변수명(`spans`/`rows`가 실제 코드에서 어떻게 선언돼 있는지)을 확인한 뒤 그 이름에 맞춰 넣을 것 — 위 스니펫은 QA가 제안한 형태이지 파일 그대로의 변수명이 아닐 수 있음.

## 범위

- Core만 (`MarkdownViewerCore/`) — App/ContentView 등은 건드리지 않음.
- 둘 다 문서 주석/테스트 강화이므로 동작 변경 없음 — `swift build`/`swift test` 통과 확인이면 충분, 앱 재빌드는 필수 아니지만 boundary 영향 없는지 QA가 한 번 더 확인.
