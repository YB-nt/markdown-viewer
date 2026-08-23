# QA 리포트 14 — `MarkdownTableView` rowspan placeholder 수정 (커밋 `dd1bc39`)

검증 대상: `MarkdownViewer/Views/MarkdownTableView.swift` (커밋 `dd1bc39`)
검증 방식: 메인 워킹트리, 격리 없음. 에이전트 자체 스크린샷은 신뢰하지 않고 **독립 재현**했다.
검증일: 2026-08-23 / Xcode 26.6 (17F113)

---

## 통과

### 1. 코드 ↔ `13_app_summary.md` 서술 일치 — PASS

`13_app_summary.md`가 주장한 4가지 변경이 실제 코드와 모두 일치한다.

| 요약의 주장 | 실제 코드 | 판정 |
|---|---|---|
| `visible(_:)` → `slots(_:)` 개명 + 가드 분리 | `MarkdownTableView.swift:94-103`, 가드는 `guard cell.colspan > 0` 단독 | 일치 |
| `PositionedCell.isCoveredFromAbove` 추가 | `:86`, `:100`에서 `cell.rowspan == 0`으로 채움 | 일치 |
| `Color.clear` + `gridCellUnsizedAxes([.horizontal,.vertical])` + `gridCellColumns(colspan)` 분기 | `:111-118` | 일치 |
| 타입 doc comment 정정 | `:4-23` | 일치 (아래 §5) |

`git show --stat dd1bc39` = `MarkdownTableView.swift` + `_workspace/13_app_summary.md` 2개 파일. Core 무변경 주장도 사실.

### 2. 경계면: `RenderTableCell` 계약 소비 정확성 — PASS

**양쪽 동시 읽기** 결과:

- 생산자 `MarkdownViewerCore/Sources/MarkdownViewerCore/RenderTree.swift:96-109` — `colspan: UInt`, `rowspan: UInt`.
- 생산자 `MarkdownRenderer.swift:132-138` — swift-markdown의 `Table.Cell.colspan/rowspan`을 **무변환 그대로** 전달.
- 원 계약 (swift-markdown `TableCell.swift:33-54`): `0` = "covered up by a previous cell **in the same row**" (colspan) / "covered up by another cell **in a row above it**" (rowspan). → 두 값의 의미가 실제로 비대칭이므로 이번 수정의 전제가 옳다.
- 소비자 `MarkdownTableView.swift:96, 100, 118, 126, 131` — `colspan > 0` 가드 → `Int(colspan)` 변환. `colspan == 0`은 항상 먼저 걸러지므로 `gridCellColumns(0)`(무효값) 호출은 **도달 불가**. `UInt → Int` 변환 오버플로 위험 없음(파서가 행 폭 이내 값만 생성).
- 호출부 `RenderBlockView.swift:50-51` — `.table(_, alignments, head, rows)` 연관값을 이름·순서 그대로 전달. 인자 순서 뒤바뀜 없음.

`Grid`/`gridCellColumns`/`gridCellUnsizedAxes` API 오용 없음. `gridCellUnsizedAxes`는 같은 파일 `rule():157`이 이미 쓰는 관용구와 동일.

### 3. `PositionedCell.id`(= 행 내 인덱스) == 실제 시작 컬럼 — PASS (파서 출력으로 실증)

`PositionedCell` doc comment(`:79-81`)가 "인덱스 == 시작 컬럼"이라고 주장한다. 이게 깨지면 `horizontalAlignment(forColumn:)`이 엉뚱한 컬럼 정렬을 읽는다. **직접 만든 프로브**(`MarkdownViewerCore`를 로컬 의존으로 붙인 별도 SwiftPM 실행 파일)로 파서 실출력을 덤프해 7개 케이스 전부 확인:

| 케이스 | 파서 출력 (`c`=colspan, `r`=rowspan) | `slots()` 후 컬럼 배정 | 판정 |
|---|---|---|---|
| QA repro (`testTableCellSpans`) | row0: `wide`c2r2, `''`c0r1, `x`c1r1 / row1: `''`c1r0, `y`, `z` | row0: wide→col0-1, x→col2 / row1: 빈슬롯→col0, y→col1, z→col2 | OK |
| colspan 전용 | row0: `wide`c2r1, `''`c0, `x` | wide→col0-1, x→col2 | OK |
| rowspan 전용 | row1: `''`c1r0, `y`, `z` | 빈슬롯→col0, y→col1, z→col2 | OK |
| colspan+rowspan 동시 | row1: `''`**c2**r0, `''`c0r1, `y`, `z` | 빈슬롯→**col0-1**, y→col2, z→col3 | OK |
| 헤더 행에 colspan | head: `one`c2, `''`c0, `three` | one→col0-1, three→col2 (정렬은 `three`만 col2에 선언) | OK |
| 헤더에서 시작하는 rowspan (`^`가 첫 본문 행) | head: `one`c1**r2** / row0: `''`c1r0 | 빈슬롯→col0, y→col1, z→col2 | OK |
| 병합 없는 control | — | 인덱스=컬럼 | OK |

**중요**: 네 번째 케이스에서 covered-from-above placeholder의 `colspan`이 `2`로 나온다. 즉 빈 슬롯에 `gridCellColumns(Int(colspan))`을 붙이는 것은 장식이 아니라 **필수**다 — 상수 `1`로 하드코딩했다면 이 케이스에서 다시 밀렸을 것이다. 현재 구현은 맞다.

`horizontalAlignment(forColumn:)`(`:142-151`)은 정렬 결정 행(헤더, 없으면 첫 본문 행)에서만 호출되고, 그 행에는 `rowspan == 0`이 원리적으로 나타날 수 없다(헤더 위에는 아무것도 없음). 코드 주석 `:113-115`의 근거가 성립한다. → 트랙 D가 지적한 "정렬 인덱스 한 칸 스큐"는 이번 수정으로 **해소**됐다(인덱스 == 컬럼이 모든 케이스에서 성립).

### 4. `colspan == 0` 경로 회귀 없음 — PASS (코드 + 실행 육안)

- 코드: `colspan == 0`은 이전과 동일하게 `compactMap`에서 `nil` 반환으로 완전 스킵(`:96`). 이 경로에 다른 변경 없음.
- 실행: 아래 §6 픽스처 표 2번(`| wide ||x |` + `| a | b | c |`) — `wide`가 one 컬럼에서 시작해 two까지 덮고, `x`는 three, `a/b/c`가 각각 one/two/three에 정렬. 트랙 D가 확인했던 가로 병합 동작 그대로. **회귀 없음.**

### 5. 타입 doc comment ↔ 실제 동작 일치 — PASS

`MarkdownTableView.swift:8-23`의 현재 주석은 두 placeholder를 **반대로** 처리해야 하는 이유를 정확히 서술하고, "row spans have no `Grid` equivalent, so a row-spanning cell's content is drawn once in its starting row"라는 남은 한계도 정확히 명시한다. 관측된 실제 동작(§6: 병합 아래 행의 첫 칸이 빈칸)과 일치한다. 예전의 "둘 다 반드시 스킵" 주장은 제거됐다. `slots(_:)`의 함수 주석(`:89-93`)과 `PositionedCell` 필드 주석(`:79-86`)도 실제와 일치.

### 6. 실행 육안 재현 (macOS) — PASS, 그리고 **수정이 실제로 유효함을 before/after로 독립 확인**

에이전트의 스크린샷을 쓰지 않고 직접 재현했다.

- 픽스처: `RenderTreeTests.swift:139-154`의 `^` 입력을 그대로 쓰되, **컬럼 위치를 눈으로 대조할 수 있도록 병합 없는 기준 행 `| AAA | BBB | CCC |`을 추가**했다 (에이전트 픽스처에는 이 기준 행이 없어 판정 근거가 약했다). 표 5종(QA repro / colspan 전용 / rowspan 전용 / colspan+rowspan 동시 / 정렬 control).
- 방법: `xcodebuild` 산출물 `.app`을 `open -n -a`로 실행 → `CGWindowListCopyWindowInfo`로 윈도우 ID 조회 → `screencapture -l<id>`로 **윈도우 단위** 캡처(다른 창의 가림 영향 배제) → `CGImage.cropping`으로 표 영역 확대.

| 빌드 | `y` 컬럼 | `z` 컬럼 | 스크린샷 |
|---|---|---|---|
| **수정 전** (`slots()`의 가드를 `colspan > 0, rowspan > 0`으로 일시 되돌려 재빌드) | **one** | **two** | `.../scratchpad/t1_prefix.png` |
| **수정 후** (HEAD `dd1bc39` 그대로 재빌드) | **two** | **three** | `.../scratchpad/t1_final.png` |

수정 전 빌드에서 버그가 **실제로 재현**됐고(한 칸 왼쪽 밀림), 수정 후 빌드에서 `AAA/BBB/CCC` 기준 행과 `y`/`z`의 x좌표가 정확히 일치했다. 즉 `13_app_summary.md`의 before/after 주장은 **독립적으로 사실 확인됨**.

나머지 표도 모두 정상:
- 표 3 (rowspan 전용): `tall|b|c` → 빈칸`|y|z` → `AAA|BBB|CCC` 3열 정렬 일치.
- 표 4 (colspan+rowspan 동시, 4열): `big`이 one-two를 덮고 `c|d`가 three/four, 다음 행 빈 슬롯이 one-two를 차지한 뒤 `y|z`가 three/four. **2칸짜리 빈 슬롯 경로도 정상.**
- 표 5 (정렬 control): left/center/right/none 정렬 모두 정상 — 이번 변경이 정렬 로직을 건드리지 않았음을 확인.

스크린샷 원본(저장소 밖, 세션 scratchpad):
`/private/tmp/claude-501/-Users-yyb-project-claude-project-markdown-viewer/271042ef-88f2-4003-aab8-94c6f96b3c81/scratchpad/`
→ `qa14_final.png`(전체 창), `t1_final.png`(QA repro 확대), `t1_prefix.png`(수정 전 확대), `t2.png`, `t3.png`, `t45.png`, 픽스처 `qa14_table.md`/`qa14_table2.md`

### 7. 빌드 / 레이어 / 프로젝트 동기화 — PASS

```
swift build --package-path MarkdownViewerCore        → Build complete! (Core 무변경 확인)
swift test  --package-path MarkdownViewerCore        → 46 tests, 0 failures
xcodegen generate                                    → Created project (project.yml 오류 없음)
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
                                                     → ** BUILD SUCCEEDED **
```

- 레이어 규칙: `grep -rn "import SwiftUI\|import UIKit\|import AppKit" MarkdownViewerCore/Sources/` → 없음. `grep -rn "^import Markdown$" MarkdownViewer/` → 없음. 둘 다 준수.
- `project.yml`: `sources: - path: MarkdownViewer` 디렉터리 단위 지정이고 이번에 파일 추가/삭제가 없으므로 수정 불필요 — 요약의 주장대로다. `xcodegen generate` 후 `git status`에 `.xcodeproj` 변화 없음(gitignore됨), 추적 파일 변경 없음.

---

## 실패 (수정 필요)

**빌드/동작을 막는 결함 없음.** 아래 2건은 non-blocking이지만, 이번 버그를 낳은 것과 **같은 종류의 문서/테스트 공백**이라 방치하면 재발 위험이 있다.

### F-1 (낮음) — Core 쪽 doc comment가 아직 옛 (틀린) 주장을 유지

`MarkdownViewerCore/Sources/MarkdownViewerCore/RenderTree.swift:102-103`

```swift
/// Rows this cell spans. `1` is a normal cell; `0` means the cell is
/// covered by a cell in a row above and should not be rendered.
public let rowspan: UInt
```

App 쪽 주석은 "rowspan == 0을 그냥 버리면 컬럼이 밀린다"로 정정됐는데, **경계면 반대편인 Core의 공개 API 주석은 여전히 "should not be rendered"** 라고 안내한다. 이 문장이 바로 원래 버그의 원인이 된 오해다(App 에이전트도 커밋 메시지에서 "that claim was the bug"라고 인정). Core 주석만 읽는 다음 소비자가 같은 실수를 반복할 수 있다.

**수정 방법**: `rowspan`의 주석을 아래처럼 바꿀 것 (`colspan` 주석 `:99-100`은 현행 유지가 맞다 — colspan 0은 실제로 스킵이 정답).

```swift
/// Rows this cell spans. `1` is a normal cell; `0` means the cell is covered
/// by a cell in a row above. Its content is not drawn (the covering cell owns
/// it), but its column position must still be reserved — renderers that assign
/// columns by position will shift every following cell if they drop it.
```

### F-2 (낮음) — Core 테스트 `testTableCellSpans`가 rowspan 회귀를 못 잡는다

`MarkdownViewerCore/Tests/MarkdownViewerCoreTests/RenderTreeTests.swift:139-154`

```swift
XCTAssertTrue(
    spans.flatMap { $0 }.contains { $0.0 > 1 || $0.1 > 1 },
    "expected at least one spanning cell, got \(spans)"
)
```

`||` 조건이라 **colspan만 살아 있어도 통과**한다. 즉 swift-markdown 업데이트로 `^`(rowspan) 지원이 사라져도 이 테스트는 초록색이고, 이번 App 수정 코드는 조용히 사문화된다. 이번 수정이 의존하는 계약(`row1[0].rowspan == 0`)이 어떤 테스트로도 고정돼 있지 않다.

**수정 방법**: 실측한 값으로 정확히 고정할 것 (위 §3 표의 프로브 출력과 일치).

```swift
XCTAssertEqual(rows.map { row in row.map(\.colspan) }, [[2, 0, 1], [1, 1, 1]])
XCTAssertEqual(rows.map { row in row.map(\.rowspan) }, [[2, 1, 1], [0, 1, 1]])
```

---

## 미검증 (환경 제약)

- **iOS / iPadOS 렌더링** — iOS 26.5 시뮬레이터 런타임 미설치(수 GB 다운로드, 사전 동의 필요)로 `xcodebuild -scheme MarkdownViewer_iOS` 실행 불가. 다만 이번 변경에 `#if os(...)` 분기가 없고 `Grid`/`GridRow`/`gridCellColumns`/`gridCellUnsizedAxes`는 iOS 16+/macOS 13+ 공통 API라 배포 타깃(iOS 17/macOS 14) 기준으로 정적 위험은 없다. **"낮은 위험"이지 "검증됨"이 아니다.**
- **App 계층 자동 회귀 테스트 부재** — 앱 타겟에 UI/스냅샷 테스트 타겟이 없어 이번 컬럼 배정 동작은 육안 검증(§6)으로만 고정돼 있다. 다음에 누가 `slots(_:)`를 건드리면 자동으로 잡히지 않는다. F-2를 적용하면 최소한 Core 계약 쪽은 고정된다.

---

## 검증 중 관찰한 특이사항 (결함 아님, 기록용)

1. **파서 자체의 비대칭** — QA repro에서 `wide`는 `colspan=2, rowspan=2`인데, 아래 행의 continuation placeholder는 `colspan=1`로 나온다(원본 행 `| ^ | y | z |`이 파이프 3칸이므로). 그래서 화면상 `wide`는 2칸을 덮는데 아래 빈칸은 1칸만 차지한다. 이는 **cmark-gfm의 출력 그대로**이지 뷰의 버그가 아니며, 뷰는 파서가 보고한 위치를 충실히 반영하고 있다. (`| ^ || y | z |`처럼 소스에 `||`를 쓰면 placeholder도 `colspan=2`로 나오고, 표 4에서 그 경로가 정상 동작함을 확인했다.)
2. **rowspan 시각적 병합은 여전히 미구현** — 병합 아래 행 첫 칸은 빈칸으로 남는다. `Grid`에 rowspan 프리미티브가 없어 커스텀 `Layout`이 필요하며, v1 보류 판단 그대로다. 이번 수정 범위는 "컬럼 밀림"이지 "세로 병합 렌더"가 아니다 — 주석에도 그렇게 적혀 있다.
3. **검증 중 워킹 트리 자동 복구** — before/after 대조를 위해 `slots(_:)`의 가드를 일시적으로 pre-fix 상태로 되돌렸는데, 재빌드·캡처 직후 해당 편집이 디스크에서 자동으로 되돌아갔다(내가 되돌린 것이 아님). 결과적으로 pre-fix 빌드/캡처는 정상 확보됐고, 최종 상태는 `git status --porcelain` 무출력 + `git diff HEAD` 무출력으로 **HEAD와 완전 동일**함을 확인한 뒤 HEAD 소스로 재빌드해 최종 스크린샷을 찍었다. 저장소에 잔여 변경 없음.

---

## 결론

**커밋 `dd1bc39`은 통과.** 주장된 수정이 실제로 존재하고, 실제로 동작하며(수정 전 빌드에서 버그 재현 → 수정 후 빌드에서 해소), `colspan` 경로에 회귀가 없고, 2칸짜리 covered-from-above 슬롯이라는 더 어려운 케이스까지 올바르게 처리한다. 빌드 3종 모두 성공. 후속으로 F-1(Core 주석 정정)·F-2(Core 테스트 강화)를 Core 에이전트에 넘길 것을 권고한다 — 둘 다 `MarkdownViewerCore` 쪽 변경이라 App 에이전트 대상이 아니다.
