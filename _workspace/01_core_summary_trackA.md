# 01_core_summary_trackA.md — Track A (PLAN Phase 1 / SPEC §1 MarkdownRenderTree)

작업 브랜치: `worktree-agent-a3f25d0b2aefdf12c`
워크트리: `/Users/yyb/project/claude-project/markdown-viewer/.claude/worktrees/agent-a3f25d0b2aefdf12c`

## 만든 파일

| 파일 | 내용 |
|---|---|
| `MarkdownViewerCore/Sources/MarkdownViewerCore/RenderTree.swift` | `RenderBlock` / `RenderListItem` / `RenderTable.Alignment` / `RenderTableCell` / `RenderInline` 타입 정의 (SPEC §1.1) |
| `MarkdownViewerCore/Sources/MarkdownViewerCore/MarkdownRenderer.swift` | `MarkdownRenderer.render(_:)` + private `RenderTreeBuilder` 변환 로직 (SPEC §1.2~1.4) |
| `MarkdownViewerCore/Tests/MarkdownViewerCoreTests/RenderTreeTests.swift` | XCTest 33 케이스 (SPEC §1.5) |

`MarkdownOutline.swift` / `MarkdownOutlineTests.swift` / App 타겟(`MarkdownViewer/`) / `project.yml` / `Package.swift` — **전부 무변경**. 새 의존성 추가 없음(`swift-markdown` 단독 유지).

## Public API 변경 (전부 신규 추가, 기존 API 파괴 없음)

```swift
public enum RenderBlock: Identifiable, Equatable, Hashable, Sendable {
    case heading(id: Int, level: Int, inlines: [RenderInline])
    case paragraph(id: Int, inlines: [RenderInline])
    case blockQuote(id: Int, blocks: [RenderBlock])
    case orderedList(id: Int, startIndex: UInt, items: [RenderListItem])
    case unorderedList(id: Int, items: [RenderListItem])
    case codeBlock(id: Int, language: String?, code: String)
    case table(id: Int, alignments: [RenderTable.Alignment?], head: [RenderTableCell], rows: [[RenderTableCell]])
    case thematicBreak(id: Int)
    case htmlBlock(id: Int, rawHTML: String)

    public var id: Int { get }
}

public struct RenderListItem: Identifiable, Equatable, Hashable, Sendable {
    public let id: Int
    public let checkbox: Bool?      // nil = 일반 항목, true/false = GFM 태스크 리스트
    public let blocks: [RenderBlock]
    public init(id: Int, checkbox: Bool?, blocks: [RenderBlock])
}

public enum RenderTable {
    public enum Alignment: Equatable, Hashable, Sendable { case left, center, right }
}

public struct RenderTableCell: Equatable, Hashable, Sendable {
    public let inlines: [RenderInline]
    public let colspan: UInt        // 1 = 일반, >1 = 병합, 0 = 앞 셀에 덮인 자리
    public let rowspan: UInt
    public init(inlines: [RenderInline], colspan: UInt = 1, rowspan: UInt = 1)
}

public enum RenderInline: Equatable, Hashable, Sendable {
    case text(String)
    case emphasis([RenderInline])
    case strong([RenderInline])
    case strikethrough([RenderInline])
    case code(String)
    case link(destination: String?, title: String?, children: [RenderInline])
    case image(source: String?, title: String?, altText: String)
    case lineBreak
    case softBreak
    case inlineHTML(String)
}

public enum MarkdownRenderer {
    public static func render(_ markdown: String) -> [RenderBlock]
}
```

SPEC §1.1 대비 추가한 것은 `Equatable`/`Hashable` 채택(테스트 비교 + SwiftUI 사용 편의)과 `RenderListItem`/`RenderTableCell`의 public `init`뿐이다. 시그니처 자체는 SPEC 그대로.

## SPEC §1.3 매핑 표 커버리지

| swift-markdown 타입 | RenderTree 매핑 | 구현 | 테스트 |
|---|---|---|---|
| `Heading` (`.level`) | `.heading` | O | `testHeadingMapsLevelAndInlines`, `testHeadingLevelsOneThroughSix` |
| `Paragraph` | `.paragraph` | O | `testParagraph` |
| `BlockQuote` | `.blockQuote` | O | `testBlockQuoteHoldsNestedBlocks` |
| `OrderedList` (`.startIndex`) | `.orderedList` | O | `testOrderedListCarriesStartIndex`, `testOrderedListDefaultStartIndexIsOne` |
| `UnorderedList` | `.unorderedList` | O | `testUnorderedList`, `testNestedListInsideListItem` |
| `ListItem` (`.checkbox`) | `RenderListItem.checkbox` | O | `testListItemCheckboxMapsTaskList` |
| `CodeBlock` (`.language`, `.code`) | `.codeBlock` | O | `testFencedCodeBlockKeepsLanguageAndCode`, `testCodeBlockWithoutLanguage` |
| `Table`/`Head`/`Body`/`Row`/`Cell` (`.colspan`,`.rowspan`) | `.table` | O | `testTableHeadRowsAndAlignments`, `testTableCellSpans` |
| `ThematicBreak` | `.thematicBreak` | O | `testThematicBreak` |
| `Text` | `.text` | O | `testParagraph` 외 다수 |
| `Emphasis` | `.emphasis` | O | `testEmphasis` |
| `Strong` | `.strong` | O | `testStrong`, `testNestedInlineContainers` |
| `Strikethrough` (GFM) | `.strikethrough` | O | `testStrikethrough` |
| `InlineCode` | `.code` | O | `testInlineCode` |
| `Link` | `.link` | O | `testLinkWithTitle` |
| `Image` | `.image` | O | `testImage` |
| `LineBreak`/`SoftBreak` | `.lineBreak`/`.softBreak` | O | `testHardLineBreak`, `testSoftBreak` |

§1.4 제외/단순화 항목: `HTMLBlock`/`InlineHTML`는 raw 문자열만 보존(`testHTMLBlockPreservesRawStringWithoutParsing`, `testInlineHTMLPreservesRawString`), 각주는 일반 텍스트로 통과(`testFootnoteSyntaxFallsThroughAsPlainText`), `BlockDirective`/`CustomBlock`/`Doxygen*`/`SymbolLink`는 기본 `ParseOptions`에서 생성되지 않아 별도 코드 없음(변환기의 `default:`가 무시).

## id 규칙 구현 방식

`RenderTreeBuilder`가 카운터 **2개**를 들고 문서를 깊이 우선 + document order로 재귀 순회한다. 컨테이너(blockQuote/list)는 **자식으로 내려가기 전에** 자기 id를 먼저 가져가므로 id 순서 = document order다.

- **헤딩 인덱스** (`nextHeadingID`): 0부터, `Heading` 노드를 만날 때만 증가. 재귀 순회이므로 blockquote/리스트 항목 안의 heading도 센다 → SPEC §2.3 계약 충족. `testHeadingIDCountsHeadingsOnlyNotAllBlocks`(문단과 섞여도 0,1,2), `testHeadingIDCountsNestedHeadingsRecursively`(중첩 포함 0,1,2,3), `testHeadingIDIsUnaffectedByLeadingNonHeadingBlocks`로 검증.
- **opaque 카운터** (`nextOpaqueID`): heading 이외 모든 block + 모든 `RenderListItem`이 document order로 소비. 외부에서 의미 부여 금지.

### SPEC과 다르게 판단한 지점 (1건)

**SPEC §1.1은 opaque 카운터를 "document order 전체를 도는 단일 증가 카운터"라고만 적었는데, 그대로 0부터 시작시키면 heading id와 값이 충돌한다.** 예: `lead in\n\n# Only heading` → 문단 opaque id 0, heading 인덱스도 0. 두 값이 같은 `RenderBlock.id` 공간에 있으므로 SPEC §3.1의 `ForEach(blocks)` / `.id(block.id)`에서 중복 id가 되고, §4.2의 `proxy.scrollTo(headingID)`가 엉뚱한 문단으로 튈 수 있다.

**대응**: `render(_:)`가 먼저 문서 전체의 `Heading` 개수 `H`를 세고(재귀 pre-pass), opaque 카운터를 `0`이 아니라 **`H`부터** 시작시킨다. 결과적으로 heading id는 `0..<H`, opaque id는 `H...` 로 두 공간이 겹치지 않는다. SPEC의 의도("document order로 증가하는 opaque 값, ForEach 유일성 확보")는 그대로 지키고 시작점만 옮긴 최소 변경이며, 헤딩 인덱스 계약(§2.3)에는 영향이 없다(heading id 계산식 자체는 불변 — Outline 쪽 독립 구현과 여전히 일치해야 한다). `testAllBlockIDsAreUniqueAcrossHeadingAndOpaqueSpaces`가 이 불변식을 지킨다.

그 외 SPEC 이탈 없음.

## 빌드/테스트 결과

```
$ swift build --package-path MarkdownViewerCore
Build complete! (0.54s)        # 경고 0

$ swift test --package-path MarkdownViewerCore
Executed 35 tests, with 0 failures (0 unexpected)   # RenderTreeTests 33 + 기존 MarkdownOutlineTests 2
```

Xcode 26.6 설치·라이선스 동의 완료 상태라 `swift test`가 실제로 실행됐다(환경 제약으로 인한 skip 아님). Swift 6 언어 모드에서 컴파일되며 모든 public 타입이 `Sendable`이다.

## App(및 다음 트랙)이 알아야 할 점

1. **`MarkdownRenderer.render(_:)`가 App 렌더러(Track D)의 유일한 진입점**이다. App은 `import Markdown` 하지 말 것 — 모든 타입이 `MarkdownViewerCore` 자체 타입으로 감싸져 있다.
2. **`ForEach`/`.id()`**: `RenderBlock`은 `Identifiable`이라 `ForEach(blocks)`가 바로 된다. id는 문서 전체에서 유일하다(중첩 blockquote/list 내부까지 포함). 스크롤 앵커로는 **heading의 id만** 쓸 것 — 나머지는 opaque다.
3. **테이블 span 처리**: `colspan`/`rowspan`이 `0`인 셀은 "앞 셀에 덮인 자리"라는 뜻이므로 렌더링 시 건너뛰어야 한다(빈 셀을 그리면 안 됨). 일반 셀은 둘 다 `1`.
4. **`alignments` 배열 길이**가 열 개수와 다를 수 있다(파서가 채우는 값 그대로 전달). 인덱싱 시 범위 체크 필요.
5. **`codeBlock.code`는 끝에 개행이 붙어 있다**(swift-markdown 원문 그대로). 렌더링 전 `trimmingCharacters(in: .newlines)` 등이 필요할 수 있다.
6. **`htmlBlock` / `inlineHTML`은 파싱되지 않은 raw 문자열**이다. SPEC §1.4대로 이스케이프된 monospace plain text로만 표시할 것.
7. **각주(`[^1]`)는 일반 텍스트**로 들어온다 — App에서 각주 전용 UI를 만들 근거 데이터가 없다(SPEC 스코프 조정 1).
8. **Track B(Outline)와의 패리티 게이트**: 이 브랜치와 Track B가 모두 머지된 뒤, SPEC §2.3의 패리티 테스트(골든 fixture에서 `MarkdownOutline.extract`의 id 시퀀스 == `MarkdownRenderer.render`의 `.heading` id 시퀀스)를 추가·실행해야 한다. 이번 브랜치에는 그 테스트가 없다(Track B 코드가 아직 없어 작성 불가).
