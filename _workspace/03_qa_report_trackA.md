# 03_qa_report_trackA.md — Track A (Core RenderTree / PLAN Phase 1 / SPEC §1) 검증

검증 대상 커밋: `0cdd538` (Track A) 병합 후 현재 `main` 워킹트리 (HEAD `b5cec27`)
검증자: `swift-boundary-qa` (서브에이전트 모드, 격리 없음 — 병합된 최종 상태 검증)

## 요약

| 검증 항목 | 결과 |
|---|---|
| 1. 타입 정합성 (SPEC §1.1) | 통과 |
| 2. id 편차 검토 | **문제없음** — 오히려 SPEC 원문의 결함을 교정 (아래 상세) |
| 3. §1.3 매핑 테이블 완전성 (18행) | 통과 (18/18 구현 + 테스트) |
| 4. §1.4 제외 대상 | 통과 |
| 5. Sendable/Equatable/Hashable | 통과 |
| 6. 테스트 커버리지 주장 검증 | 통과 (RenderTreeTests 33개 실재) |
| 7. Core 레이어 독립성 | 통과 |
| (추가) 경계면 — App 빌드 / 패리티 게이트 | 통과 |

실패 0건. 아래 "관찰/권고"의 4건은 전부 **비차단(non-blocking)** 항목이다.

---

## 통과

### 1. 타입 정합성 (SPEC §1.1 ↔ `RenderTree.swift`)

SPEC §1.1 코드블록과 `MarkdownViewerCore/Sources/MarkdownViewerCore/RenderTree.swift`를 나란히 대조 — case 이름, associated value 레이블, 인자 순서, 타입이 **전부 일치**한다.

- `RenderBlock` (RenderTree.swift:27) — 9개 case (`heading`/`paragraph`/`blockQuote`/`orderedList`/`unorderedList`/`codeBlock`/`table`/`thematicBreak`/`htmlBlock`) 전부 SPEC과 동일. `orderedList`의 `startIndex: UInt`, `table`의 `alignments: [RenderTable.Alignment?]` 같은 세부 타입까지 일치. `public var id: Int` (RenderTree.swift:53) 가 9개 case를 전부 커버 — 누락 case 없음.
- `RenderListItem` (RenderTree.swift:69) — `id: Int` / `checkbox: Bool?` / `blocks: [RenderBlock]`, SPEC의 필드명·순서 그대로.
- `RenderTableCell` (RenderTree.swift:96) — `inlines` / `colspan: UInt` / `rowspan: UInt`, SPEC 그대로.
- `RenderTable.Alignment` (RenderTree.swift:86-93) — SPEC §1.1 본문에 타입 선언이 아니라 서술("`Table.ColumnAlignment`(left/center/right, nullable)를 `RenderTable.Alignment`로 그대로 매핑")로만 있는 타입인데, `RenderTable`을 네임스페이스 enum으로 두고 그 안에 `left/center/right`를 정의해 서술과 정확히 일치시켰다. 매핑 자체는 `MarkdownRenderer.swift:184-192`의 private `init(_:)`이 담당.
- `RenderInline` (RenderTree.swift:115) — 10개 case 전부 SPEC과 동일 (`text`/`emphasis`/`strong`/`strikethrough`/`code`/`link`/`image`/`lineBreak`/`softBreak`/`inlineHTML`).
- API (SPEC §1.2) — `public enum MarkdownRenderer { public static func render(_ markdown: String) -> [RenderBlock] }` 시그니처 완전 일치 (`MarkdownRenderer.swift:8,12`). `Document(parsing: markdown)`만 사용해 기본 `ParseOptions`(빈 세트) 요구도 충족 — `parseBlockDirectives`/`parseSymbolLinks` 등을 켜는 코드 없음.

**SPEC 대비 추가된 것** (전부 additive, 기존 계약 파괴 없음):
- `Equatable`/`Hashable` 채택 → 테스트의 `XCTAssertEqual(blocks, [...])` 전체 트리 비교를 가능하게 하고 SwiftUI 디핑에도 유리. SPEC이 금지한 바 없음.
- `RenderListItem.init` / `RenderTableCell.init(inlines:colspan:rowspan:)` public 노출 (후자는 `colspan`/`rowspan` 기본값 1). App(트랙 D)이나 테스트가 픽스처를 만들 수 있게 하는 용도로 타당.

### 3. §1.3 매핑 테이블 완전성 — 18행 전부 구현 + 테스트

`MarkdownRenderer.swift`의 `block(from:)`(67-113) / `inline(from:)`(149-179)과 `RenderTreeTests.swift`를 대조한 결과, SPEC §1.3 표의 **모든 행이 구현되고 최소 1개 테스트를 갖는다**.

| SPEC §1.3 행 | 구현 위치 | 테스트 |
|---|---|---|
| `Heading` (`.level`) | Renderer:70-72 | `testHeadingMapsLevelAndInlines`, `testHeadingLevelsOneThroughSix` |
| `Paragraph` | Renderer:74-76 | `testParagraph` |
| `BlockQuote` | Renderer:78-80 | `testBlockQuoteHoldsNestedBlocks` |
| `OrderedList` (`.startIndex`) | Renderer:82-84 | `testOrderedListCarriesStartIndex`, `testOrderedListDefaultStartIndexIsOne` |
| `UnorderedList` | Renderer:86-88 | `testUnorderedList`, `testNestedListInsideListItem` |
| `ListItem` (`.checkbox`) | Renderer:115-130 | `testListItemCheckboxMapsTaskList` (`[x]`/`[ ]`/일반 → `true`/`false`/`nil` 3종 전부) |
| `CodeBlock` (`.language`,`.code`) | Renderer:90-91 | `testFencedCodeBlockKeepsLanguageAndCode`, `testCodeBlockWithoutLanguage` |
| `Table`/`Head`/`Body`/`Row`/`Cell` (`.colspan`,`.rowspan`) | Renderer:93-100,132-138 | `testTableHeadRowsAndAlignments`, `testTableCellSpans` |
| `ThematicBreak` | Renderer:102-103 | `testThematicBreak` |
| `Text` | Renderer:151-152 | `testParagraph` 외 다수 |
| `Emphasis` | Renderer:153-154 | `testEmphasis` |
| `Strong` | Renderer:155-156 | `testStrong`, `testNestedInlineContainers` |
| `Strikethrough` (GFM) | Renderer:157-158 | `testStrikethrough` |
| `InlineCode` | Renderer:159-160 | `testInlineCode` |
| `Link` | Renderer:161-166 | `testLinkWithTitle` (destination+title+children 3필드 동시 검증) |
| `Image` | Renderer:167-168 | `testImage` |
| `LineBreak` | Renderer:169-170 | `testHardLineBreak` |
| `SoftBreak` | Renderer:171-172 | `testSoftBreak` |

`table.columnAlignments`의 `nil` 열(정렬 미지정)도 `testTableHeadRowsAndAlignments`가 `[.left, .center, .right, nil]`로 검증한다 — SPEC의 "nullable" 요구 충족.

### 4. §1.4 제외 대상

- **`HTMLBlock`** — `MarkdownRenderer.swift:105-106`이 `html.rawHTML`을 그대로 `.htmlBlock`에 담을 뿐 파싱하지 않는다. `testHTMLBlockPreservesRawStringWithoutParsing`이 `<div>`/`<b>hi</b>`가 원문 그대로 남는지 확인.
- **`InlineHTML`** — `Renderer:173-174`, `testInlineHTMLPreservesRawString`이 `.inlineHTML("<br/>")`를 확인.
- **`BlockDirective`/`CustomBlock`/`Doxygen*`/`SymbolLink`** — 별도 코드 없음이 맞다. `render(_:)`가 `Document(parsing:)`(기본 옵션)만 쓰므로 파서가 이 노드들을 애초에 생성하지 않고, 만에 하나 들어와도 `block(from:)`의 `default: return nil`(Renderer:108-112)이 무시한다. SPEC §1.4와 정확히 일치.
- **각주** — `testFootnoteSyntaxFallsThroughAsPlainText`가 `A claim.[^1]` + `[^1]: The note.` 입력에서 마커 `[^1]`과 정의 본문 `The note.`가 **둘 다 plain text로 살아남는지** 확인한다(드롭되지 않음). SPEC 스코프 조정 1의 "일반 텍스트로 통과시키는 명시적 fallback"과 일치.

### 5. Sendable / Equatable / Hashable

`RenderBlock`, `RenderListItem`, `RenderTable.Alignment`, `RenderTableCell`, `RenderInline` **5개 public 타입 전부** `Sendable` 채택 (SPEC 요구) + `Equatable`/`Hashable` (추가). `Identifiable`은 SPEC대로 `RenderBlock`/`RenderListItem`에만, `RenderTableCell`/`RenderInline`에는 없다 — SPEC과 일치.

`Package.swift`가 `swiftLanguageModes: [.v6]`이므로 이 `Sendable` 채택은 선언만이 아니라 **컴파일러가 실제로 검사한 결과**다 (모든 저장 프로퍼티가 값 타입/String/Int라 자동 충족).

### 6. 테스트 커버리지 주장 검증

`_workspace/01_core_summary_trackA.md`의 "XCTest 33 케이스" 주장 — 실제 `grep -c "func test" RenderTreeTests.swift` = **33**, 실행 결과도 `Executed 33 tests, with 0 failures`. 주장 일치.

단, 요약서의 "전체 35 tests (RenderTree 33 + 기존 MarkdownOutlineTests 2)"는 **작성 시점 기준**이며 현재는 Track B와 패리티 게이트가 병합돼 **46개**(RenderTree 33 + MarkdownOutline 7 + HeadingIndexParity 6)다. 요약서 오류가 아니라 시점 차이.

heading id 계약 테스트도 요약서 주장대로 실재한다: `testHeadingIDCountsHeadingsOnlyNotAllBlocks`(문단/리스트와 섞여도 0,1,2), `testHeadingIDCountsNestedHeadingsRecursively`(blockquote/리스트 항목 내부 포함 0,1,2,3), `testHeadingIDIsUnaffectedByLeadingNonHeadingBlocks`, `testAllBlockIDsAreUniqueAcrossHeadingAndOpaqueSpaces`, `testRenderIsDeterministic`, 빈 문서/헤딩 없는 문서 엣지 케이스 2건.

### 7. 레이어 분리

- `grep -rn "^import" MarkdownViewerCore/Sources/` → `import Markdown` 2건뿐. **SwiftUI/UIKit/AppKit 0건** — CLAUDE.md의 Core UI-독립 원칙 준수.
- `grep -rn "^import" MarkdownViewer/` → `SwiftUI`/`Combine`/`Foundation`/`UniformTypeIdentifiers`/`MarkdownViewerCore`. **App에 `import Markdown` 없음** — swift-markdown 직접 의존 금지 규칙 준수.
- 새 외부 의존성 추가 없음 (`Package.swift`는 `swift-markdown` 단독 유지).

### (추가) 경계면 / 빌드 — 직접 실행 확인

```
swift build --package-path MarkdownViewerCore   → Build complete!  (경고 0)
swift test  --package-path MarkdownViewerCore   → Executed 46 tests, with 0 failures
xcodegen generate                                → Created project (project.yml 오류 없음)
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build → ** BUILD SUCCEEDED **
```

- `project.yml`의 `sources: [MarkdownViewer]`는 디렉터리 통째 참조라 Track A가 App 파일을 건드리지 않은 것과 무관하게 동기화 상태다. Track C가 추가한 `MarkdownViewer/Theme/*`도 자동 포함됨을 `xcodegen generate` + macOS 빌드 성공으로 확인.
- Track A가 만든 public API를 현재 App이 소비하는 지점은 **없다** (`ContentView.swift:68`이 `MarkdownOutline.extract`만 사용). `RenderBlock`/`MarkdownRenderer`의 첫 소비자는 트랙 D — 즉 Track A는 지금 시점에 App 경계면을 깨뜨릴 수 없는 순수 추가다.

---

## 2. 알려진 편차(opaque id 시작점) 검토 — 판단: **문제없음**

### 무엇이 달라졌나

SPEC.md:60 원문: "그 외 case(`paragraph`, `blockQuote`, …)의 `id`는 **document order 전체를 도는 단일 증가 카운터**로, `RenderTree.swift` 내부에서만 의미 있는 opaque 값이다 (SwiftUI `ForEach`/`.id()` 유일성 확보 용도). 외부 모듈이 이 값에 의존하면 안 된다."

구현 (`MarkdownRenderer.swift:12-27, 34-52`): 카운터 자체는 SPEC대로 "document order를 도는 단일 증가 카운터"이지만, **시작값이 0이 아니라 문서 전체의 `Heading` 개수 `H`**다. `render(_:)`가 `headingCount(in:)` 사전 순회로 `H`를 구해 `RenderTreeBuilder(opaqueIDStart: H)`로 넘긴다. 결과적으로 heading id는 `0..<H`, opaque id는 `H...`로 두 공간이 분리된다.

### 판단 근거 1 — §2.3 헤딩 인덱스 계약을 깨지 않는다

깰 수가 없는 구조다. 헤딩 id는 **전용 카운터** `nextHeadingID`(Renderer:36, 44-47)가 0부터 발급하고 `Heading`을 만날 때만 증가하며, `opaqueIDStart`는 `nextOpaqueID`(Renderer:38, 49-52)에만 주입된다. 두 카운터 사이에 데이터 흐름이 없으므로 offset이 heading id 값에 영향을 줄 수 있는 경로 자체가 없다.

경험적으로도 확인했다. 이미 병합된 `HeadingIndexParityTests.swift`(6케이스, `b5cec27`)가 전부 green이고, 추가로 **적대적 fixture로 임시 패리티 프로브를 직접 작성·실행**했다(검증 후 삭제, 저장소 무변경 — `git status` clean 확인):

- blockquote 내부 heading, 리스트 항목 내부 heading, 2단계 중첩 리스트 안의 heading, 코드펜스 안의 `# not a heading`, HTML 블록 안의 `# not a heading either`, 표, 선행 문단을 한 문서에 섞음
- 결과: `MarkdownOutline.extract`의 id 시퀀스와 `MarkdownRenderer.render`의 `.heading` id 시퀀스가 `[0,1,2,3,4,5,6]`으로 **완전 일치**, 제목도 문서 순서대로 정확 (`Alpha`, `Quoted heading`, `Heading in list item`, `Deeply nested heading`, `Back at top`, `Five`, `Six`). 전체 블록 id 유일성도 동시 통과.

### 판단 근거 2 — "외부 모듈이 이 값에 의존하면 안 된다"와 상충하지 않는다

오히려 정확히 그 문구가 이 편차를 **허용**한다. 변경된 것은 opaque id의 **절대값뿐**이고, SPEC이 외부 의존을 금지한 대상이 바로 그 절대값이다. SPEC이 실제로 요구하는 opaque id의 계약 두 가지 — (a) document order 단조 증가, (b) `ForEach`/`.id()` 유일성 — 은 둘 다 그대로 유지된다.

그리고 **SPEC 원문을 문자 그대로(0부터) 구현하면 (b)가 깨진다.** 반례: `"lead in\n\n# Only heading"` → 문단 opaque id 0, heading 인덱스 0 → 같은 `RenderBlock.id` 공간에서 중복. SPEC §3.1의 `ForEach(blocks)` + `.id(block.id)`가 중복 id를 갖게 되고, §4.2의 `proxy.scrollTo(headingID)`가 heading 대신 그 문단으로 튄다. 즉 이 편차는 SPEC 위반이 아니라 **SPEC 원문 자체의 결함을 최소 변경으로 교정한 것**이며, 회귀 방지 테스트(`testHeadingIDIsUnaffectedByLeadingNonHeadingBlocks`, `testAllBlockIDsAreUniqueAcrossHeadingAndOpaqueSpaces`)까지 붙어 있다.

### 판단 근거 3 — App이 이 값의 절대값에 의존할 가능성

현재 0이다. App은 `RenderBlock`을 아직 소비하지 않는다(`ContentView.swift:68`이 `MarkdownOutline.extract`만 사용). 트랙 D 이후에도 SPEC §3.1이 요구하는 사용법은 `ForEach(blocks)` + `.id(block.id)`(값의 의미가 아니라 유일성만 사용)와 §4.2의 `scrollTo(heading id)`뿐이며, 후자는 heading id — 이 편차의 영향권 밖이다. 코드 주석(`RenderTree.swift:13-26`)도 "opaque id에 의미를 부여하지 말 것, 채번 방식은 바뀔 수 있음"을 명시한다.

**결론: 문제없음.** 수정 불필요.

**단, 문서 드리프트 1건은 남는다(비차단):** SPEC.md:60의 문구가 여전히 "0부터 도는 단일 카운터"로 읽히므로, 훗날 누군가 "SPEC대로 고친다"며 시작점을 0으로 되돌리면 위의 중복 id 버그가 재발한다. SPEC.md:60에 "opaque id는 heading 인덱스 공간과 겹치지 않는 별도 구간에서 발급한다"는 한 문장을 추가해 구현과 문서를 일치시킬 것을 권고한다. (코드 결함이 아니므로 Track A 재작업 사유는 아님.)

---

## 실패 (수정 필요)

**없음.**

---

## 관찰 / 권고 (비차단 — 지금 고칠 필요 없음)

1. **두 순회 규칙의 잠재적 비대칭** — `MarkdownRenderer.swift:108-112`의 `default: return nil`은 인식 못 한 블록을 **조용히 버린다**. 반면 `MarkdownOutline.collectHeadings`(MarkdownOutline.swift:45-57)와 `headingCount(in:)`(MarkdownRenderer.swift:21-27)은 모든 컨테이너로 내려간다. 기본 `ParseOptions`에서는 Heading이 document 최상위·BlockQuote·ListItem 안에만 나타날 수 있어 세 순회가 동일한 결과를 내므로 **현재는 무해**하다. 다만 훗날 `parseBlockDirectives`를 켜거나 swift-markdown이 새 컨테이너를 추가하면, 렌더러만 그 안의 heading을 누락해 **컴파일 에러 없이 패리티가 깨진다**. 값싼 방어책: `default:` 분기에 `assertionFailure`(디버그 전용)를 넣거나, 사전 순회와 빌더가 같은 하강 규칙을 공유하게 하는 것.
2. **`inline(from:)`의 `default:` 분기(Renderer:175-178)** 는 인식 못 한 인라인 래퍼를 벗기고 자식을 부모에 splice한다 — `InlineAttributes` 같은 경우 텍스트를 보존하는 좋은 선택이지만, `SymbolLink`(자식 없음)처럼 자식이 없는 노드는 **흔적 없이 사라진다**. `parseSymbolLinks`를 켜지 않는 한 발생하지 않으므로 현재 무해.
3. **`render(_:)`가 문서를 두 번 순회한다** (heading 개수 사전 계산 + 본 변환). 문서 크기 기준 O(2N)로 이 앱 규모에서 무의미한 비용이지만, 기록해 둔다. 대안은 opaque id를 나중에 shift하는 것인데 코드가 더 복잡해지므로 현 구현이 낫다고 판단.
4. **`testTableCellSpans`가 약하다** (RenderTreeTests.swift:139-155). "span > 1인 셀이 최소 하나 존재"만 확인하고 어느 셀이 `colspan: 0`(앞 셀에 덮인 자리)인지는 검증하지 않는다. 요약서가 트랙 D에 "`colspan`/`rowspan`이 0인 셀은 건너뛰어야 한다"고 안내한 만큼, 트랙 D 구현 시 정확한 span 배치를 고정하는 테스트를 보강하면 좋다.

---

## 미검증 (환경 제약)

- **iOS 시뮬레이터 빌드** (`-scheme MarkdownViewer_iOS`) — iOS 26.5 플랫폼 런타임이 미설치라 실행 불가 (CLAUDE.md Environment 참고, 수 GB 다운로드는 사용자 확인 없이 트리거하지 않음). Track A는 순수 SwiftPM Core 코드로 플랫폼 분기(`#if os(...)`)가 전혀 없고 iOS 17/macOS 14 공통 API만 쓰므로 실패 위험은 낮다고 판단하나, **검증되지 않았음**을 명시한다.
- **육안 UX 대조(ref/img)** — Track A는 데이터 모델 전용이라 렌더링 산출물이 없어 해당 사항 없음 (트랙 D 검증 항목).

---

## 결론 — 병합 게이트(§2.3 헤딩 인덱스 패리티) 진행 안전성

**안전하다 — 실은 이미 통과했다**: Track A는 SPEC §1 전 항목을 충족하고 실패 0건이며, §2.3 패리티 게이트는 커밋 `b5cec27`의 `HeadingIndexParityTests`(6케이스)로 이미 닫혀 있고 본 검증에서 적대적 fixture 프로브까지 추가로 green을 확인했으므로, 트랙 D 착수를 막을 Track A 측 잔여 리스크는 없다.
