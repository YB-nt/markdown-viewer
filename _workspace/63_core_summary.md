# 63 — Core Summary: 문서 내 텍스트 검색 (`MarkdownTextSearch`)

날짜: 2026-09-01
담당: swift-core-engineer
입력: `_workspace/62_input.md` 작업 3 (Core 부분)
브랜치: `worktree-agent-aa6892fd2ea34313f` (base `95bf1f5`)

## 변경 파일

| 파일 | 상태 |
|------|------|
| `MarkdownViewerCore/Sources/MarkdownViewerCore/MarkdownTextSearch.swift` | 신규 |
| `MarkdownViewerCore/Tests/MarkdownViewerCoreTests/MarkdownTextSearchTests.swift` | 신규 |

기존 파일 수정 없음. `Package.swift` 무변경 — **새 의존성 없음** (`apple/swift-markdown` 그대로가 유일한 외부 의존).
`Foundation` + `Markdown` 만 import. UIKit/AppKit/SwiftUI 없음.

## Public API 변경

추가만 있고 기존 시그니처 변경/삭제는 없다. App 기존 코드는 그대로 컴파일된다.

```swift
public struct MarkdownSearchMatch: Equatable, Hashable, Sendable {
    /// 이 매치를 포함하는 섹션의 heading index. 첫 heading 이전이면 nil.
    public let headingIndex: Int?
    /// 1-base 소스 라인 번호.
    public let lineNumber: Int
    /// lineText 내 매치의 Character(확장 자소 군집) 오프셋, half-open.
    public let matchRange: Range<Int>
    /// 매치가 있는 소스 라인 전체(개행 제외) — 스니펫용.
    public let lineText: String

    public init(headingIndex: Int?, lineNumber: Int, matchRange: Range<Int>, lineText: String)
}

public enum MarkdownTextSearch {
    public static func matches(
        in text: String,
        query: String,
        caseSensitive: Bool = false
    ) -> [MarkdownSearchMatch]
}
```

### 입력 명세와의 차이 2건 (의도적)

1. `62_input.md` 는 필드명을 `columnRange` 로 적었으나 오케스트레이터 지시대로 **`matchRange`** 로 확정했다. 단위도 UTF-16 이 아니라 **`Character`** 로 확정 — `Array(match.lineText)[match.matchRange]` 가 정확히 매치 문자열이다(테스트 `testMatchRangeIndexesTheReportedLineText` 로 고정).
2. `Hashable` 을 추가로 채택했다. App 이 `ForEach(matches, id: \.self)` 로 쓸 수 있게 하려는 것 — Core 가 임의의 `UUID` id 를 만들지 않기 위한 선택이다(패키지 규칙: 파싱마다 값이 달라지는 id 금지). `Identifiable` 은 채택하지 않았다.

## heading index 매핑 구현 방식

정규식으로 `#` 를 세지 않고 **swift-markdown AST 의 `SourceRange` 를 사용**한다.

1. `Document(parsing: text)` — 기본 `ParseOptions`(빈 집합). `.disableSourcePosOpts` 는 opt-in 이므로 소스 위치가 켜져 있고, `MarkdownRenderer`/`MarkdownOutline` 과 동일한 파싱 조건이다.
2. `MarkdownOutline.extract` 와 **동일한 규칙**의 재귀 document-order 순회로 모든 `Heading` 노드를 0부터 번호매김한다(blockquote/list item 안 heading 포함). `Heading` 의 자식은 inline 뿐이므로 그 아래로는 내려가지 않는다 — `MarkdownOutline.collectHeadings` 와 같은 형태.
3. 각 heading 의 시작 라인은 `heading.range?.lowerBound.line` (1-base). `(headingIndex, startLine)` 경계 배열을 만든다. 단조 증가하도록 `max(line, 직전 startLine)` 으로 클램프해 두었다(단일 전진 커서의 전제 보장).
4. 라인을 1번부터 훑으며 `startLine <= 현재 라인` 인 마지막 경계의 index 를 현재 섹션으로 삼는다. `<=` 이므로 **heading 자기 라인의 매치는 그 heading 에 속한다**. 첫 경계 이전 라인은 `nil`.

결과적으로 코드펜스/들여쓰기 코드블록 안의 `# ...` 는 cmark 가 `Heading` 노드를 만들지 않으므로 애초에 카운트되지 않는다(테스트 2건으로 고정).

`MarkdownOutline`/`MarkdownRenderer` 의 private 헬퍼를 재사용하지 **않고** 독립 순회를 한 번 더 구현했다. 이는 SPEC §2.3 parity gate 정신을 그대로 따른 것 — 세 경로가 각자 유도하고 테스트로 대조한다(`testHeadingIndexParityWithOutline`).

### 라인 분리 규칙

`components(separatedBy: .newlines)` 를 쓰지 않는다. Foundation 의 `.newlines` 는 U+000B/U+000C/U+0085/U+2028/U+2029 에서도 끊어서 AST 의 `SourceRange` 라인 번호와 어긋난다. cmark 와 동일하게 `\n`, `\r\n`, `\r` 에서만 끊는 자체 분리기를 쓴다(Swift 는 CRLF 를 이미 단일 `Character` 로 묶으므로 lookahead 불필요). 후행 개행이 빈 라인을 하나 더 만들지 않는다. CRLF 문서 테스트 있음.

### 대소문자 처리

라인 전체를 `lowercased()` 한 사본에서 검색하지 않는다 — 소문자화가 자소 군집 수를 바꾸면 오프셋이 원본 `lineText` 의 엉뚱한 곳을 가리키게 된다. 대신 `Character` 단위로 `lhs.lowercased() == rhs.lowercased()` 비교를 한다(로케일 비민감). 오프셋이 항상 원본과 1:1 이다.

## App 이 알아야 할 점

### 스크롤 앵커

`headingIndex` 는 **기존 아웃라인 점프가 쓰는 것과 완전히 같은 id 공간**이다 (`OutlineItem.id` == `RenderBlock.heading(id:)`). 그래서 App 쪽 신규 매핑 코드가 필요 없다:

```swift
if let anchor = match.headingIndex {
    proxy.scrollTo(anchor, anchor: .top)   // OutlineTreeView 탭 처리와 동일 경로
} else {
    // 첫 heading 이전 매치 — 문서 최상단으로
}
```

`headingIndex == nil` 은 "문서 도입부(첫 heading 이전)" 또는 "heading 이 아예 없는 문서"를 뜻하므로, 상단 스크롤 폴백을 반드시 하나 두어야 한다.

### 하이라이트

`matchRange` 는 `lineText` 기준 **`Character` 오프셋**이다. `String.Index` 로 바꿀 때:

```swift
let chars = Array(match.lineText)
let matched = String(chars[match.matchRange])
```
`AttributedString`/`NSRange` 로 옮길 때는 UTF-16 오프셋이 아님에 주의(그대로 `NSRange` 에 넣으면 이모지·결합 문자가 있는 라인에서 어긋난다).

주의: `matchRange`/`lineNumber` 는 **렌더 트리가 아니라 원본 마크다운 소스** 좌표다. `RenderBlock`/`RenderInline` 의 텍스트는 마크업이 제거된 상태라 소스 라인의 오프셋과 1:1 대응하지 않는다. 그래서 `62_input.md` 가 말한 "최소 요건"(섹션 스크롤 + 검색바 스니펫/카운트)은 이 API 만으로 바로 되지만, `InlineTextBuilder` 안에서 span 배경색을 칠하는 상위 요건은 **App 이 렌더된 문자열에 대해 같은 쿼리를 다시 substring 검색**해서 처리하는 편이 안전하다(Core 의 `matchRange` 를 렌더 텍스트에 그대로 적용하지 말 것). 카운트/이동/스크롤의 진실 원천은 Core 매치 배열로 두면 된다.

### 그 외

- 반환 배열은 라인 오름차순 → 같은 라인이면 오프셋 오름차순. 매치 간 겹침 없음. 그래서 "n/m" 표시와 다음/이전 이동은 그냥 배열 인덱스 이동이다.
- 쿼리는 **트리밍하지 않는다**. 공백만인 쿼리는 `[]` 이지만 `" the "` 는 앞뒤 공백까지 포함해 검색한다(의도).
- 순수 함수라 문서 전환/`reload` 시 별도 무효화 API 가 필요 없다 — App 이 텍스트가 바뀌면 다시 호출하고 인덱스만 리셋하면 된다. 디바운스는 App 몫.
- `Sendable` 이므로 백그라운드에서 계산해 넘겨도 된다.

## 빌드/테스트 결과

```
swift build --package-path MarkdownViewerCore
→ Build complete! (6.58s)   ※ 경고 없음

swift test --package-path MarkdownViewerCore
→ Executed 68 tests, with 0 failures (0 unexpected)
   Test Suite 'All tests' passed
```

이 머신에는 전체 Xcode(26.6)가 있어 `swift test` 가 실제로 실행됐다 — XCTest 모듈 부재로 인한 환경 제약 없음. 기존 46개(Outline/RenderTree/Parity) + 신규 22개 = 68개 전부 통과.

### 신규 테스트 22건 (`MarkdownTextSearchTests`, 전부 PASS)

기본
1. `testFindsSingleSubstringMatch` — 단일 매치의 line/range/lineText/headingIndex
2. `testMatchRangeIndexesTheReportedLineText` — `Array(lineText)[matchRange]` == 매치 문자열
3. `testNoMatchReturnsEmpty`
4. `testMatchInsideAnEmptyDocumentReturnsEmpty` — 빈 문서

대소문자
5. `testCaseInsensitiveByDefault` — `Swift`/`SWIFT`/`swift` 3건
6. `testCaseSensitiveMatchesOnlyExactCase` — 소문자 쿼리 1건만
7. `testCaseSensitiveMatchesTheCapitalisedForm`

순서·반복
8. `testMatchesAreOrderedByLineThenOffset` — (1,0)(1,20)(3,0)
9. `testRepeatedTokenOnOneLineYieldsSeparateNonOverlappingMatches` — 한 라인 2건, range 비겹침
10. `testSelfOverlappingQueryAdvancesPastEachMatch` — `"aaaa"` / `"aa"` → `0..<2`, `2..<4`

빈 쿼리
11. `testEmptyQueryReturnsEmpty`
12. `testWhitespaceOnlyQueryReturnsEmpty` — 스페이스/탭/개행

heading index
13. `testMatchBeforeFirstHeadingHasNilHeadingIndex` — nil, 그다음 0
14. `testMatchesCarryTheirSectionHeadingIndex` — [0,1,2]
15. `testMatchOnAHeadingLineBelongsToThatHeading` — heading 자기 라인 → 그 heading
16. `testHeadingsNestedInBlockQuoteAndListAreCounted` — blockquote/list 안 heading 포함 [0,1,2], 아웃라인 ids [0,1,2,3] 동시 확인
17. `testDocumentWithoutHeadingsHasNilHeadingIndexThroughout`

코드블록
18. `testHashInsideFencedCodeBlockIsNotCountedAsHeading` — 펜스 안 `# not a heading` 이 인덱스를 밀지 않음([0,1], 오작동 시 [1,2])
19. `testFencedCodeContentIsStillSearchable` — 코드 내용 자체는 검색됨
20. `testIndentedCodeBlockHashIsNotCountedAsHeading` — 4-space 들여쓰기 코드블록도 동일

라인 엔딩
21. `testCRLFLineEndingsKeepLineNumbersAlignedWithHeadings` — CRLF 문서에서 라인 번호/heading index/스니펫 모두 정합

parity gate
22. `testHeadingIndexParityWithOutline` — heading + blockquote heading + list heading + 펜스 + 테이블 + `---` 섞인 문서에서 `MarkdownOutline.extract` 의 ids `[0,1,2,3]` 와 검색이 매기는 headingIndex 집합/최댓값+1 이 일치, 첫 heading 이전 매치만 nil

## 알려진 한계

1. **여러 줄 쿼리 미지원.** 라인 단위로 매칭하므로 개행이 포함된 쿼리는 절대 매치되지 않는다(검색바 UI 상 실질적 제약 아님). 라인 경계를 넘는 문구(마크다운 소스에서 소프트랩된 문장)도 마찬가지로 찾지 못한다.
2. **소스 좌표이지 렌더 좌표가 아니다.** `**bold**` 를 검색하면 소스의 별표까지 포함해 매치되고, 반대로 렌더 화면에서 붙어 보이는 `bold` 는 소스에서 `**` 로 갈라져 있다. 위 "하이라이트" 항목 참조.
3. **Setext heading**(`Title\n=====`)의 경계 라인은 텍스트 줄이다 — 밑줄 줄의 매치도 그 heading 섹션으로 잡힌다. 정상 동작이지만 명시해 둔다.
4. **로케일 비민감 비교.** `lowercased()` 기반이라 터키어 dotless i 같은 로케일 규칙, 악센트 제거(`é`↔`e`), 정규화(NFC/NFD 혼재) 폴딩은 하지 않는다. 지시대로 단순 유지.
5. **naive O(n·m) 스캔.** 라인당 최악 (라인길이 × 쿼리길이). 뷰어 규모 문서에서는 무시 가능하지만, 매우 긴 문서에 아주 짧은 쿼리를 매 키 입력마다 던지면 App 쪽 디바운스가 필요하다(이미 `62_input.md` 가 요구).
6. **소스 위치가 없는 문서.** `heading.range` 가 nil 인 경우(파싱 밖에서 구성한 트리 — 이 경로에서는 발생 불가) 해당 heading 은 경계에서 빠지되 인덱스는 소비해, 번호가 `OutlineItem.id` 와 어긋나지 않게 방어해 두었다.
