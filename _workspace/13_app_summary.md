# App 요약: rowspan placeholder 컬럼 밀림 수정 (2026-08-23)

입력: `_workspace/12_input.md` 항목 1 (`_workspace/08_qa_report_trackD.md` §3의 후속 조치)

## 소비한 Core API

변경 없음 — 기존 API만 소비했고 Core는 전혀 건드리지 않았다.

- `RenderTableCell.inlines: [RenderInline]`
- `RenderTableCell.colspan: UInt` / `RenderTableCell.rowspan: UInt` (`0` = 병합에 덮인 placeholder)
- `RenderTable.Alignment`

## 변경된 파일

`MarkdownViewer/Views/MarkdownTableView.swift` (1개 파일, +53/-23)

### 무엇을 바꿨나

1. **`visible(_:)` → `slots(_:)`로 이름 변경 + 가드 분리.** 기존
   `guard cell.colspan > 0, cell.rowspan > 0`은 두 종류의 placeholder를 동일하게
   버렸다. 이제 `colspan == 0`만 완전히 버리고, `rowspan == 0`은 버리지 않고
   `isCoveredFromAbove == true`인 슬롯으로 남긴다.
2. **`PositionedCell`에 `isCoveredFromAbove: Bool` 추가.** "그릴 셀"과 "자리만
   지키는 빈 슬롯"을 구분한다.
3. **`cell(_:isHeader:definesColumnAlignment:)`에 빈 슬롯 분기 추가.**
   `Color.clear.gridCellUnsizedAxes([.horizontal, .vertical]).gridCellColumns(colspan)`
   — 컬럼 포지션은 차지하되 아무것도 그리지 않고 컬럼 폭/행 높이에도 영향을 주지 않는다.
4. **타입 doc comment 정정.** 기존 주석은 두 placeholder 모두 "must be skipped"라고
   단언했는데, 그게 바로 이 버그의 원인이었다. 이제 왜 둘이 반대로 처리돼야 하는지를 설명한다.

### 왜 이 방식인가

- **`colspan == 0`을 계속 버리는 이유**: 같은 행 왼쪽의 병합 셀이 이미
  `.gridCellColumns(colspan)`으로 그 컬럼을 차지한다. 여기에 빈 슬롯까지 넣으면
  오히려 실제 셀들이 **오른쪽으로** 밀린다. 즉 기존 동작이 맞다.
- **`rowspan == 0`을 살려두는 이유**: 세로 병합은 "그 행 안에서" 폭을 넓혀주는 뷰가
  없다. SwiftUI `Grid`는 각 `GridRow`의 뷰를 선언 순서로 컬럼에 배정하므로, 슬롯을
  통째로 빼면 뒤의 실제 셀이 전부 한 칸 왼쪽으로 밀린다.
- **`Color.clear` + `gridCellUnsizedAxes([.horizontal, .vertical])`을 쓴 이유**:
  `Text("")`나 프레임 없는 `Color.clear`는 컬럼 폭/행 높이 계산에 참여해서 레이아웃을
  흔들 수 있다. `gridCellUnsizedAxes`는 "이 셀은 해당 축의 크기 계산에 기여하지 않는다"는
  정확한 의미이고, 같은 파일의 `rule()`이 이미 쓰고 있는 관용구다.
- **빈 슬롯은 컬럼 정렬을 선언하지 않는다**: `rowspan == 0`은 "위 행에 덮였다"는 뜻이라
  정렬 기준 행(헤더 행, 헤더가 없으면 첫 본문 행)에는 원리적으로 나타날 수 없다.
  코드에 주석으로 근거를 남겼다.

### 남은 한계 (이번 스코프 밖, 의도적)

세로 병합 셀의 **내용**은 여전히 시작 행에만 그려진다 — 아래 행은 (내용 없는) 빈 칸이다.
`Grid`에 rowspan 프리미티브가 없어서 진짜 해결에는 커스텀 `Layout`이 필요하고,
그건 v1 보류 판단 그대로다. 이번 수정이 고친 것은 **컬럼 밀림**이라는 조용한 오정렬이지,
rowspan 시각적 병합 자체가 아니다.

## xcodegen 재생성 여부

`xcodegen generate` 실행함 (성공). 다만 **파일 추가/삭제가 없어 `project.yml` 수정은
불필요했고 실제로 하지 않았다** — 기존 파일 1개만 수정.

## 빌드 결과

```
xcodebuild -version        → Xcode 26.6 (17F113)
xcodegen generate          → Created project ...
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
                           → ** BUILD SUCCEEDED **
```

iOS는 시뮬레이터 런타임 미설치로 여전히 미검증. 이번 변경에 `#if os(...)` 분기는 없고
`Grid`/`gridCellUnsizedAxes`/`gridCellColumns`는 모두 iOS 16+/macOS 13+ 공통 API라
플랫폼 위험은 낮다고 판단하지만, 실측한 것은 아니다.

## 실행 육안 검증 (macOS, before/after 비교)

QA 재현 입력(Core `RenderTreeTests.swift:139-154`의 `^` 문법)을 그대로 담은 픽스처를
앱으로 열어 확인했다:

```
| one | two | three |
| --- | --- | ----- |
| wide       || x     |
| ^          | y | z  |
```

| 빌드 | `y`가 그려진 컬럼 | `z`가 그려진 컬럼 | 판정 |
|------|------------------|------------------|------|
| 수정 전 (가드를 일부러 되돌려 재빌드) | **one** | **two** | 한 칸씩 왼쪽으로 밀림 — QA 지적 재현 |
| 수정 후 | **two** | **three** | 정상 |

두 경우 모두 `wide`는 one+two를 가로로 덮고 `x`는 three에 있었다 — `colspan == 0`
처리는 원래 맞았고 이번 수정으로 회귀하지 않았음을 확인. 같은 문서에 넣은 병합 없는
control 표(3×2)도 두 빌드에서 동일하게 정상 렌더됐다.

검증 방법 메모: "수정 후"만 보면 이게 원래부터 맞았던 건지 구분이 안 되므로,
`slots(_:)`의 가드를 일시적으로 옛 코드로 되돌려 재빌드 → 스크린샷 → 다시 복구 →
재빌드(BUILD SUCCEEDED)하는 순서로 before/after를 실제로 대조했다. 현재 워킹 트리에
그 임시 변경은 남아 있지 않다 (`git diff --stat` → `MarkdownTableView.swift` 1개 파일만).

스크린샷 원본(세션 scratchpad, 저장소 밖):
`.../scratchpad/before.png`, `.../scratchpad/after.png`
