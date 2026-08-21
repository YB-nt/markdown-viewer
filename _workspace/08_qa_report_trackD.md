# 08_qa_report_trackD.md — Track D (App 렌더러) 경계면 QA 리포트

- 검증 대상: `main` HEAD `9de34b1` (merge) / `87977c7` (feature)
- 검증 일자: 2026-08-21
- 검증자: swift-boundary-qa (서브 에이전트)
- 판정: **통과 (blocking 결함 없음)** — 단, 아래 "관찰/권고" 3번은 요약문의 사실관계 오류이므로 Track E 인계 전 정정 필요.

---

## 통과

### 1. 타입/API 정합성 (양쪽 동시 읽기)

`MarkdownViewerCore/Sources/MarkdownViewerCore/RenderTree.swift`(생산자)와
`MarkdownViewer/Views/*.swift`(소비자)를 나란히 열어 케이스명·연관값 순서·타입까지 대조했다. 드리프트 없음.

| Core 선언 | App 소비처 | 결과 |
|---|---|---|
| `MarkdownRenderer.render(_ markdown: String) -> [RenderBlock]` (`MarkdownRenderer.swift:12`) | `ContentView.swift:39, 45` | 일치 |
| `RenderBlock` 9개 케이스 전부 | `RenderBlockView.swift:19-62` `switch` — heading/paragraph/blockQuote/orderedList/unorderedList/codeBlock/table/thematicBreak/htmlBlock | 9/9, 연관값 바인딩 순서 일치 (`table`의 `(id, alignments, head, rows)` 포함) |
| `RenderBlock.id: Int` (`Identifiable`) | `MarkdownDocumentView.swift:25-27` `ForEach(blocks)` + `.id(block.id)` | 일치 |
| `RenderListItem(id, checkbox, blocks)` | `RenderBlockView.swift:115-131` | 필드명 3개 모두 정확 |
| `RenderTable.Alignment` (`left`/`center`/`right`) | `MarkdownTableView.swift:112-121` → `HorizontalAlignment` | 3/3, `nil`(미지정) → `.leading` 폴백 처리됨 |
| `RenderTableCell(inlines, colspan: UInt, rowspan: UInt)` | `MarkdownTableView.swift:78-103` | 필드명·타입 일치, `UInt`→`Int` 변환은 `colspan > 0` 가드 뒤라 안전 |
| `RenderInline` 10개 케이스 전부 | `InlineTextBuilder.swift:37-83` — text/emphasis/strong/strikethrough/code/link/image/lineBreak/softBreak/inlineHTML | 10/10, `link(destination:title:children:)`·`image(source:title:altText:)`의 연관값 이름·순서 일치 |
| `MarkdownOutline.extract(from:)` → `[OutlineItem]` | `ContentView.swift:81` | 일치 (Track D에서 미변경) |

두 `switch`가 모두 `default` 없이 전수 분기이므로, 향후 Core에 케이스가 추가되면 컴파일 에러로 즉시 드러난다 —
경계면 계약이 컴파일러로 강제되는 좋은 상태.

### 2. 요구사항 커버리지 (`06_input_trackD.md`)

- **3.1 블록/인라인 렌더링**: heading(`RenderBlockView.swift:20`), paragraph(`:25`), blockQuote(`:30`, 좌측 2pt rule + dim + italic),
  orderedList(`:33`, `startIndex` 반영), unorderedList(`:40`) 전부 구현. 인라인 10종 전부 구현.
  `ForEach(blocks)` + `.id(block.id)` 패턴 준수(`MarkdownDocumentView.swift:25-27`).
- **3.2 코드 블록**: `RenderBlockView.codeContainer(_:)` (`:143-155`) — `MarkdownTypography.code`
  (`Font.system(size:13, design:.monospaced)`) + `theme.codeBackground` 배경 + `RoundedRectangle` 클립.
  가로 `ScrollView`로 긴 줄이 본문 페인을 밀지 않게 처리. 문법 강조 없음(범위 밖 준수).
- **3.3 테이블**: `MarkdownTableView`가 `head`/`rows`/셀 전부 렌더. 헤더 행은 `cellStyle(isHeader:)`로 bold,
  컬럼 정렬은 `alignments` → `gridColumnAlignment`, `colspan > 1`은 `gridCellColumns(_:)`.
- **3.3 병합 placeholder 스킵 (명시 요구사항 — 실제 조건식 확인함)**:
  `MarkdownTableView.swift:78-83`
  ```swift
  private func visible(_ row: [RenderTableCell]) -> [PositionedCell] {
      row.enumerated().compactMap { index, cell in
          guard cell.colspan > 0, cell.rowspan > 0 else { return nil }
          return PositionedCell(id: index, cell: cell)
      }
  }
  ```
  `colspan == 0` **또는** `rowspan == 0`을 모두 `nil`로 걸러낸다 — 요구사항 그대로.
  존재 확인에 그치지 않고 Core에 실제 프로브 테스트를 넣어 입력 형태를 확인했다(아래 "검증 방법" 참고):
  Core가 내보내는 실제 값이 `(colspan:0, rowspan:1)`과 `(colspan:1, rowspan:0)` 두 형태이므로
  `&&`가 아닌 두 개의 독립 가드가 맞다. **`||`/`&&` 혼동 없음.**
- **각주**: Core가 각주를 별도 노드로 만들지 않아 `[^1]`이 `RenderInline.text`로 통과
  (`RenderTreeTests.swift:254-266` `testFootnoteSyntaxFallsThroughAsPlainText`).
  App 쪽에서 `.text`는 `InlineTextBuilder.plain(_:_:)`로 그대로 그려지므로 크래시·오처리 경로 없음.
  각주 전용 UI 없음 = 요구사항 그대로(별도 설계 불필요).
- **`MarkdownTheme.dark` 실소비**: 8개 토큰 전부 실제 참조됨 (import만 하고 미사용 아님).

  | 토큰 | 참조 위치 |
  |---|---|
  | `background` | `ContentView.swift:36` |
  | `sidebarBackground` | `ContentView.swift:74` |
  | `foreground` | `MarkdownDocumentView.swift:31`, `ContentView.swift:75` |
  | `secondaryForeground` | `RenderBlockView.swift:37, 44, 104, 121` |
  | `divider` | `RenderBlockView.swift:55`, `MarkdownTableView.swift:62, 125` |
  | `blockquoteBorder` | `RenderBlockView.swift:91` |
  | `codeBackground` | `RenderBlockView.swift:153`, `MarkdownTableView.swift:58`, `InlineTextBuilder.swift:100` |
  | `codeForeground` | `RenderBlockView.swift:149`, `InlineTextBuilder.swift:101` |

- **heading anchor**: `MarkdownDocumentView.swift:27`의 `.id(block.id)`가 최상위 블록 전체에 걸린다.
  heading의 `id`는 Core 문서(`RenderTree.swift:13-26`)가 보장하는 `0..<H` 전용 공간이고 다른 블록 id와 서로소이므로,
  Track E는 `ScrollViewReader.scrollTo(outlineItem.id)`만 추가하면 된다. 매핑 테이블 불필요 — 요약문 주장 확인됨.
  (단, 중첩 heading에 대한 단서는 "관찰/권고" 2번 참고.)

### 3. 레이어 분리

- `grep -rn "import SwiftUI\|import UIKit\|import AppKit\|import Combine" MarkdownViewerCore/Sources/` → **결과 0건**. Core는 여전히 UI 독립.
- `grep -rn "^import Markdown$" MarkdownViewer/` → **결과 0건**. App은 swift-markdown 직접 의존 없음.
- App 타겟 전체 import 집합: `SwiftUI` / `Foundation` / `Combine` / `MarkdownViewerCore` / `UniformTypeIdentifiers`.
  `Combine`은 Track D 이전부터 있던 `RecentDocumentsStore.swift`의 것으로, App 레이어에서는 위반이 아니다.
- Core는 이번 커밋에서 **한 줄도 변경되지 않음** (`git show --stat 87977c7` — Core 경로 파일 0개).

### 4. project.yml ↔ 파일 트리 동기화

`project.yml`의 `sources: - path: MarkdownViewer`가 디렉토리 전체를 재귀 수집하므로 신규 5개 파일에 대한
`project.yml` 수정이 불필요했다는 요약문 주장은 사실. `xcodegen generate` 성공 후 `git status`가 clean
(`.xcodeproj`는 gitignored) — 커밋된 상태와 생성 결과가 어긋나지 않는다.

### 5. 빌드 검증 (본 QA가 직접 재실행 — 이전 실행 결과를 신뢰하지 않음)

| 명령 | 결과 |
|---|---|
| `swift build --package-path MarkdownViewerCore` | exit 0 |
| `swift test --package-path MarkdownViewerCore` | `Executed 46 tests, with 0 failures` — 46/46 통과 |
| `xcodegen generate` | 성공 (`Created project at .../MarkdownViewer.xcodeproj`) |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | **BUILD SUCCEEDED**, warning 0건 |

> 참고: `swift test`의 tail만 보면 swift-testing 러너가 `0 tests in 0 suites passed`를 출력해 마치 테스트가
> 안 돈 것처럼 보인다. 실제 XCTest 스위트는 그 위에서 46개가 실행된다 — tail만 보고 오판하지 말 것.

---

## 실패 (수정 필요)

**없음.** Track D 요구사항 중 미충족·오구현 항목은 발견되지 않았다.

---

## 미검증 (환경 제약)

- **iOS Simulator 빌드** (`xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,...'`)
  — iOS 26.5 플랫폼 런타임 미설치(CLAUDE.md "Environment"에 기록된 기존 환경 갭, 수 GB 다운로드 필요).
  코드에 `#if os(...)` 분기가 0개이고 사용된 API가 전부 배포 타겟(iOS 17/macOS 14) 이하이므로 위험은 낮지만,
  **"통과"가 아니라 "미검증"이다.**
- **App 타겟 테스트** (`xcodebuild ... test`) — 앱 타겟에 테스트 타겟 자체가 없다
  (`Scheme MarkdownViewer_macOS is not currently configured for the test action`).
  Track D 이전부터의 상태이며 Track D의 결함이 아니다.
- **육안 UX 대조(`ref/img/ref1.png`, `ref3.png`)** — 본 QA는 앱을 실행해 스크린샷을 비교하지 않았다.
  구현 에이전트가 실행 확인을 했다고 보고했으나, 이 리포트는 그 주장을 독립 검증하지 못했다.
  코드 레벨에서는 팔레트 값·헤딩 램프·2단 `NavigationSplitView` 구조가 ref 기준과 부합한다.

---

## 관찰/권고 (비차단 — Track E 이후 처리)

### 1. 아웃라인 사이드바 플랫 리스트 — **갭 실재 확인, Track D 범위 밖 맞음**

`ContentView.swift:78-86`:
```swift
List(MarkdownOutline.extract(from: document.text)) { item in
    Text(item.title)
        .padding(.leading, CGFloat(item.level - 1) * 12)
}
```
`OutlineItem`은 Track B에서 `public var children: [OutlineItem]`을 갖는 중첩 트리가 되었는데
(`MarkdownOutline.swift:19`), 위 `List`는 최상위 배열만 순회하고 `children`을 전혀 읽지 않는다.
따라서 **`##` 이하 heading은 사이드바에 표시되지 않는다** — 요약문의 서술 그대로다.
`item.level` 기반 들여쓰기 코드가 남아 있지만 최상위 항목은 대부분 level 1이라 사실상 무효.

Track D 입력 문서(`06_input_trackD.md`)의 "범위 밖" 절이 *"아웃라인 트리 UI(`DisclosureGroup` 접이식) — Track E(4.1)"*
로 명시하고 있고, "기존 UX 유지" 항목이 사이드바를 그대로 두라고 지시한다.
→ **Track D가 고쳤어야 할 항목이 아니다. 스코핑 정확.** 다만 사용자 눈에 보이는 기능 결손이므로 Track E 최우선 항목.

### 2. 중첩 heading의 스크롤 앵커는 `.id()`가 아니라 `ForEach` identity에 의존

`RenderBlockView.swift:6-8` 주석은 *"a heading inside a blockquote or a list still renders (and still carries
its scroll anchor)"*라고 단언한다. 그러나 명시적 `.id(...)`는 `MarkdownDocumentView.swift:27`의 최상위
`ForEach`에만 걸려 있고, `blockQuote(_:)` (`:95`)와 `list(_:marker:)` (`:129`)의 중첩 `ForEach`에는 없다.
중첩 블록은 `RenderBlock`의 `Identifiable` 준수를 통한 `ForEach` 자동 identity에만 의존한다.

`ScrollViewReader`는 `ForEach` identity도 스크롤 타깃으로 인식하므로 **동작할 가능성이 높지만**, 이는
런타임 동작이고 본 QA에서 실행 검증하지 않았다. Track E(4.2)에서 스크롤 로직을 붙일 때
`> # quoted heading` 같은 중첩 heading 케이스를 반드시 실기 확인할 것. 필요하면 중첩 `ForEach`에도
`.id(nested.id)`를 명시적으로 추가하면 된다(1줄).

### 3. **rowspan 트레이드오프 — 메커니즘은 정확하나, 정당화 근거가 사실과 다름**

요약문 `07_app_summary_trackD.md:95-97`:
> `rowspan > 1` 테이블 — … 행 병합 셀은 시작 행에만 그려지고 아래 행은 셀이 하나 줄어든 채 렌더된다 …
> **GFM 표준 표에서는 발생하지 않는 케이스라 v1에서는 그대로 둔다.**

- **메커니즘 서술은 정확**: SwiftUI `Grid`에 rowspan 프리미티브가 없는 것은 사실이고,
  `visible()`의 `rowspan > 0` 가드 결과 아래 행에서 셀 하나가 사라지는 것도 코드상 그대로다.
- **그러나 "발생하지 않는다"는 틀렸다.** Core 테스트 `RenderTreeTests.swift:139-154`(`testTableCellSpans`)가
  이미 `^` 문법을 입력으로 쓰고 있고, 본 QA가 Core에 임시 프로브 테스트를 넣어 실제 출력값을 확인했다:

  입력
  ```
  | one | two | three |
  | --- | --- | ----- |
  | wide       || x     |
  | ^          | y | z  |
  ```
  Core 출력
  ```
  row0: [(colspan:2, rowspan:2, "wide"), (colspan:0, rowspan:1, []), (colspan:1, rowspan:1, "x")]
  row1: [(colspan:1, rowspan:0, []),     (colspan:1, rowspan:1, "y"), (colspan:1, rowspan:1, "z")]
  ```
  즉 swift-markdown의 테이블 확장(`^`)이 **rowspan 2를 실제로 만들어내고**, Core는 그것을 그대로 App에 넘긴다.
  GFM *명세*에는 rowspan이 없지만 이 프로젝트가 쓰는 *파서*는 만들어내므로,
  "입력이 존재할 수 없다"가 아니라 **"드문 확장 문법이라 v1에서 감수한다"**가 정확한 서술이다.
  위 예시에서 `y`는 `two` 열이 아니라 `one` 열 아래에 그려진다 — 조용한 시각적 어긋남.

  → **차단 사유는 아니다**(요구사항은 "스킵할 것"이었고 그건 지켜졌다). 다만 Track E 이후 인계 문서에서
  근거 문장을 위와 같이 정정하지 않으면, 후속 트랙이 "발생하지 않는 케이스"로 오판해 영구 미수정으로 남는다.
  근본 해결은 `Grid` 대신 셀 좌표를 직접 배치하는 커스텀 레이아웃이 필요하므로 v1 보류 판단 자체는 타당.

  (검증 방법: `MarkdownViewerCoreTests`에 임시 프로브 테스트를 추가해 실행 후 **삭제**했다.
  현재 워킹 트리는 clean이며 Core 테스트 수는 46개 그대로다.)

### 4. 테이블 컬럼 정렬 인덱스가 병합 셀 존재 시 어긋날 수 있음 (엣지)

`MarkdownTableView.swift:99`의 `horizontalAlignment(forColumn: positioned.id)`는 `PositionedCell.id`
(= 행 내 원래 인덱스)를 컬럼 번호로 쓴다. 위 3번처럼 앞 행이 rowspan으로 셀을 잡아먹은 행에서는
원래 인덱스와 실제 `Grid` 컬럼이 어긋난다. 다만 `definesColumnAlignment`가 참이 되는 건
헤더 행 또는 (헤더가 없을 때) 첫 본문 행뿐이라 실제 영향 범위는 매우 좁다. 3번과 함께 처리하면 된다.

### 5. 아웃라인이 `body` 평가마다 재파싱됨 (성능 나이트)

`ContentView.swift:81`은 `MarkdownOutline.extract(from: document.text)`를 `body` 안에서 직접 호출한다.
같은 파일의 `blocks`는 `@State` + `onAppear`/`onChange`로 캐시하면서(`:23, :38-46`) 아웃라인만 매번
전체 문서를 재파싱하는 비대칭. Track E에서 사이드바를 손댈 때 `blocks`와 동일한 캐싱 패턴으로 맞추는 것을 권한다.

### 6. `codeBlock`의 `language` 연관값 미사용

`RenderBlockView.swift:47`이 `case let .codeBlock(_, _, code)`로 `language`를 버린다. 문법 강조는 범위 밖이 맞지만,
언어 라벨 표시(ref3.png의 코드블록 헤더)조차 없다. 요구사항 위반은 아니며 후속 트랙 판단 사항.

---

## 요약

| 항목 | 판정 |
|---|---|
| 타입/API 정합성 (RenderBlock 9/9, RenderInline 10/10, RenderTableCell 필드) | 통과 |
| 요구사항 커버리지 (3.1/3.2/3.3 + colspan·rowspan 스킵 + 각주 + 테마 8토큰 + heading anchor) | 통과 |
| 레이어 분리 (Core UI 독립 / App swift-markdown 미의존) | 통과 |
| 빌드·테스트 (Core build/test 46개, xcodegen, xcodebuild macOS) | 통과 |
| 기지 이슈 1: 아웃라인 플랫 리스트 | 갭 실재 · Track D 범위 밖 스코핑 정확 |
| 기지 이슈 2: rowspan 트레이드오프 | 메커니즘 정확 · **정당화 근거 오류(정정 필요)** |
| iOS Simulator 빌드 / 육안 UX 대조 | 미검증 (환경·범위 제약) |

**차단 결함 없음. Track E 진행 가능.**
