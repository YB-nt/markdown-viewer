# markdown-viewer 기술 스팩

`PLAN.md`의 Phase 1~6을 구현 가능한 타입/API 수준으로 구체화한 문서. 작성 전 vendored `swift-markdown` 소스(`MarkdownViewerCore/.build/checkouts/swift-markdown`)의 실제 AST 노드를 확인했으며, 그 과정에서 PLAN.md 대비 **스코프 조정이 필요한 지점**을 발견해 아래에 명시했다.

## 스코프 조정 (PLAN.md 대비)

1. **각주(footnote) 미지원** — swift-markdown의 public Swift AST에는 `FootnoteReference`/`FootnoteDefinition` 타입이 없고, `ParseOptions`에도 footnote 확장 플래그가 없다 (`Parser/ParseOptions.swift`: `parseBlockDirectives`, `parseSymbolLinks`, `disableSmartOpts`, `parseMinimalDoxygen`, `disableSourcePosOpts`뿐). 하위 `cmark-gfm` C 라이브러리는 footnote 확장을 갖고 있지만 Swift 래퍼가 노출하지 않는다. **PLAN.md 1.3의 각주 지원은 Phase 1 범위에서 제외**한다. 직접 파싱하려면 커스텀 확장/포크가 필요한데 이는 "minimal dependencies" 원칙(CLAUDE.md)에 위배되므로, v1에서는 각주 문법(`[^1]`)을 일반 텍스트로 통과시키는 것을 명시적 fallback으로 채택한다.
2. **아웃라인 heading 워크가 top-level만 순회** — 기존 `MarkdownOutline.extract`는 `document.children`만 순회해 blockquote(`> # heading`)나 리스트 내부에 중첩된 heading을 놓친다. Phase 2에서 **재귀 워크로 교체**해야 한다 (§2.2).
3. **테마는 다크 단일, 전환 UI 없음** — 사용자 확정 결정. `ref/img/ref1.png`와 `ref/img/ref_color_pallet.png`에서 실제 픽셀 색상을 샘플링한 결과 두 레퍼런스 모두 **채도 낮은 슬레이트/그래파이트 계열 단색 팔레트**이고(강조색·컬러 신택스 하이라이팅 없음), 링크도 별도 색상 없이 본문색+밑줄로만 구분됨을 확인했다. `MarkdownTheme`는 라이트 변형이나 `colorScheme` 대응 없이 **고정 상수 1세트**로 구현한다 (§3.2).

## 1. Core — `MarkdownRenderTree` (PLAN Phase 1)

### 1.1 타입 정의 (`MarkdownViewerCore/Sources/MarkdownViewerCore/RenderTree.swift`)

```swift
public enum RenderBlock: Identifiable, Sendable {
    case heading(id: Int, level: Int, inlines: [RenderInline])
    case paragraph(id: Int, inlines: [RenderInline])
    case blockQuote(id: Int, blocks: [RenderBlock])
    case orderedList(id: Int, startIndex: UInt, items: [RenderListItem])
    case unorderedList(id: Int, items: [RenderListItem])
    case codeBlock(id: Int, language: String?, code: String)
    case table(id: Int, alignments: [RenderTable.Alignment?], head: [RenderTableCell], rows: [[RenderTableCell]])
    case thematicBreak(id: Int)
    case htmlBlock(id: Int, rawHTML: String)   // §1.4 참고 — 렌더링 시 escaped plain text로만 표시

    public var id: Int { /* switch로 각 case의 id 추출 */ }
}

public struct RenderListItem: Identifiable, Sendable {
    public let id: Int
    /// nil = 일반 리스트 항목, true/false = GFM 태스크 리스트 체크 상태 (`ListItem.checkbox`에서 매핑)
    public let checkbox: Bool?
    public let blocks: [RenderBlock]
}

public struct RenderTableCell: Sendable {
    public let inlines: [RenderInline]
    public let colspan: UInt
    public let rowspan: UInt
}

public enum RenderInline: Sendable {
    case text(String)
    case emphasis([RenderInline])
    case strong([RenderInline])
    case strikethrough([RenderInline])   // GFM
    case code(String)
    case link(destination: String?, title: String?, children: [RenderInline])
    case image(source: String?, title: String?, altText: String)
    case lineBreak
    case softBreak
    case inlineHTML(String)   // raw로 보존, 렌더링은 §1.4 참고
}
```

- `id`는 AST를 document order로 순회하며 발급하는 **단일 증가 카운터**로 채번한다 (block/inline 공통 카운터가 아니라 **block에만** 부여 — inline은 SwiftUI 쪽에서 `ForEach` index로 충분).
- `Table.columnAlignments` (`Table.ColumnAlignment: left/center/right`, nullable)를 `RenderTable.Alignment`로 그대로 매핑.

### 1.2 API

```swift
public enum MarkdownRenderer {
    public static func render(_ markdown: String) -> [RenderBlock]
}
```

내부적으로 `Document(parsing: markdown)`을 `MarkupWalker` 또는 커스텀 재귀 함수로 순회해 위 타입으로 변환. `ParseOptions`는 기본값(빈 옵션 세트)만 사용 — `parseBlockDirectives` 등 DocC 전용 옵션은 켜지 않는다.

### 1.3 매핑 대상 AST 노드 (확인 완료된 실제 타입 기준)

| swift-markdown 타입 | RenderTree 매핑 |
|---|---|
| `Heading` (`.level`) | `.heading` |
| `Paragraph` | `.paragraph` |
| `BlockQuote` | `.blockQuote` |
| `OrderedList` (`.startIndex`) | `.orderedList` |
| `UnorderedList` | `.unorderedList` |
| `ListItem` (`.checkbox: Checkbox?`) | `RenderListItem.checkbox` |
| `CodeBlock` (`.language`, `.code`) | `.codeBlock` |
| `Table` / `Table.Head` / `Table.Body` / `TableRow` / `TableCell` (`.colspan`, `.rowspan`) | `.table` |
| `ThematicBreak` | `.thematicBreak` |
| `Text` | `.text` |
| `Emphasis` | `.emphasis` |
| `Strong` | `.strong` |
| `Strikethrough` (GFM) | `.strikethrough` |
| `InlineCode` | `.code` |
| `Link` | `.link` |
| `Image` | `.image` |
| `LineBreak` / `SoftBreak` | `.lineBreak` / `.softBreak` |

### 1.4 명시적으로 제외/단순화하는 노드

- `HTMLBlock` / `InlineHTML`: HTML을 실제 파싱/렌더링하지 않는다 (WKWebView 없이 SwiftUI-only 원칙, CLAUDE.md). raw 문자열을 보존해 두되, App 레이어에서는 이스케이프된 plain text/monospace로만 표시.
- `BlockDirective`, `CustomBlock`, `Doxygen*` 계열: DocC 전용 — 워크 대상에서 무시 (parse 시 `parseBlockDirectives` 옵션을 켜지 않으므로 애초에 생성되지 않음).
- `SymbolLink`: DocC 전용 — 무시.
- 각주: §스코프 조정 1 참고, v1 미지원.

### 1.5 XCTest 매핑 (`MarkdownViewerCoreTests/RenderTreeTests.swift`)

각 표의 행마다 최소 1개 테스트 케이스(입력 마크다운 → 기대 `RenderBlock`/`RenderInline`). 실행은 CLAUDE.md 환경 caveat(CLT-only, `swift test`는 풀 Xcode 필요)로 인해 이 머신에서는 컴파일만 확인 가능 — 실제 실행 검증은 보류.

## 2. Core — 중첩 아웃라인 (PLAN Phase 2)

### 2.1 타입 변경

```swift
public struct OutlineItem: Identifiable, Equatable, Sendable {
    public let id: Int          // §2.3: RenderBlock.heading(id:)와 동일한 채번 규칙 공유
    public let level: Int
    public let title: String
    public var children: [OutlineItem]
}
```

`children` 필드 추가가 기존 API를 깨는 breaking change이므로, 호출부(`ContentView.swift`의 `List(MarkdownOutline.extract(...))`)도 Phase 4에서 같이 갱신해야 한다 (PLAN Phase 3/4와 연동).

### 2.2 재귀 워크 + nesting 알고리즘

- **재귀 워크**: `document.children`이 아니라 전체 서브트리(`document.descendants` 상당)를 document order로 순회하며 모든 `Heading` 노드를 수집 — blockquote/list 내부 heading도 포함 (§스코프 조정 2).
- **Nesting**: "열린 헤딩 스택" 알고리즘 — 평평한 `(level, title, id)` 시퀀스를 순서대로 스캔하며, 레벨 L인 헤딩은 스택에서 레벨 < L인 가장 최근 헤딩의 자식이 되고, 없으면 루트. 표준 Markdown TOC 생성 알고리즘과 동일.

### 2.3 ID 공유 — Phase 4 스크롤 이동의 전제조건

`MarkdownOutline`과 `MarkdownRenderer`가 **서로 다른 독립 워크**로 각자 heading을 카운트하면, 같은 문서라도 두 워크의 순회 규칙이 조금이라도 어긋날 경우(§스코프 조정 2 반영 여부 등) id가 어긋나 "아웃라인 클릭 → 본문 스크롤"이 잘못된 위치로 이동하는 버그가 생긴다. **`OutlineItem.id`는 반드시 `MarkdownRenderer.render(_:)`가 만든 `RenderBlock.heading(id:)`와 동일한 소스에서 파생**되어야 한다 — 구현 옵션:
- (권장) `MarkdownOutline.extract`가 markdown 문자열을 직접 재파싱하지 않고, **먼저 만들어진 `[RenderBlock]`을 순회**해 heading만 추려 트리로 변환. 이렇게 하면 파싱은 1회, id 소스는 자동으로 단일화.
- App 레이어 API: `MarkdownOutline.extract(from:)`의 시그니처를 `MarkdownOutline.build(from blocks: [RenderBlock]) -> [OutlineItem]`으로 변경.

## 3. App — SwiftUI 렌더러 (PLAN Phase 3)

### 3.1 뷰 구조

```swift
struct MarkdownDocumentView: View {
    let blocks: [RenderBlock]
    var body: some View {
        LazyVStack(alignment: .leading, spacing: 12) {
            ForEach(blocks) { block in
                RenderBlockView(block: block)
                    .id(block.id)   // §4.2 스크롤 앵커
            }
        }
    }
}
```

- `RenderBlockView`: `RenderBlock`을 switch해 `Text`(heading/paragraph — inline은 재귀적으로 `AttributedString` 조합 or `Text` 연결), `VStack`+좌측 보더 오버레이(blockquote), `ForEach`(list), 모노스페이스 `ScrollView(.horizontal)`(code block), `Grid`(table, macOS 13+/iOS 16+ API) 로 분기.
- Inline → `Text` 변환은 재귀 함수 `func text(_ inlines: [RenderInline]) -> Text`로 구현 (SwiftUI `Text`는 `+` 연산자로 합성 가능).

### 3.2 테마 — 다크 단일 고정 팔레트

**전환 UI/라이트 변형 없음.** `MarkdownTheme`은 `@Environment`로 주입 가능한 여러 값 중 하나가 아니라, **컴파일 타임에 고정된 단일 상수**로 정의한다 — 스위칭 가능한 테마 시스템 자체를 만들지 않는다.

팔레트 값은 `ref/img/ref1.png`(앱 자체 렌더링 목업)와 `ref/img/ref_color_pallet.png`(에디터 UI 크롬)를 픽셀 샘플링해 산출:

| 토큰 | 값 | 근거 (샘플링 출처) |
|---|---|---|
| `background` | `#25282B` | ref1.png 본문 배경 |
| `sidebarBackground` | `#313640` | ref_color_pallet.png 사이드바/탭바 크롬 배경 (본문보다 살짝 밝은 톤) |
| `foreground` | `#D0D0D0` | ref1.png heading/paragraph/bold/link 텍스트 (전부 동일 색 — link도 별도 강조색 없음) |
| `secondaryForeground` | `#7E8488` | ref1.png blockquote 텍스트 (본문 대비 어둡게 dim 처리, 별도 hue 없음) |
| `divider` | `#3D424D` | ref_color_pallet.png 크롬 영역 경계선 |
| `blockquoteBorder` | `#30353B` | ref1.png blockquote 좌측 라인 — 배경보다 아주 살짝(RGB +11) 밝은 정도로, 컬러 바가 아니라 거의 안 보이는 미묘한 구분선 |
| `codeBackground` | `#313640` | `sidebarBackground`와 동일 토큰 재사용 (별도 근거 없음 — 코드 블록은 ref1/ref_color_pallet에 직접 등장하지 않아 주변 톤에서 유추) |
| `codeForeground` | `#D0D0D0` | `foreground`와 동일 (신택스 하이라이팅 없음, §1.4 "문법 강조는 범위 밖"과 일관) |

```swift
struct MarkdownTheme {
    static let dark = MarkdownTheme(
        background: Color(hex: 0x25282B),
        sidebarBackground: Color(hex: 0x313640),
        foreground: Color(hex: 0xD0D0D0),
        secondaryForeground: Color(hex: 0x7E8488),
        divider: Color(hex: 0x3D424D),
        blockquoteBorder: Color(hex: 0x30353B),
        codeBackground: Color(hex: 0x313640),
        codeForeground: Color(hex: 0xD0D0D0)
    )

    let background: Color
    let sidebarBackground: Color
    let foreground: Color
    let secondaryForeground: Color
    let divider: Color
    let blockquoteBorder: Color
    let codeBackground: Color
    let codeForeground: Color
}
```

- 뷰에서는 `.environment(\.markdownTheme, ...)` 같은 주입 없이 **`MarkdownTheme.dark`를 직접 참조**한다 — 스위칭 지점을 만들지 않기 위해 DI조차 생략.
- **링크**: `foreground` + `.underline()`만 사용, 별도 `linkColor` 토큰 없음 (ref1.png 실측 반영, §스코프 조정 3).
- **blockquote**: 왼쪽에 `blockquoteBorder` 색상의 1~2pt 세로 바 + 본문을 `secondaryForeground`로 렌더링. 컬러 강조 바가 아니라 배경과 거의 구분 안 되는 은은한 라인이라는 점을 구현 시 유의 (진한 accent color로 대체하지 말 것).
- macOS의 실제 다크 모드 여부(`colorScheme`)와 무관하게 항상 이 팔레트를 사용 — 시스템이 라이트 모드여도 앱은 이 다크 팔레트 고정.

## 4. App — 아웃라인 UX (PLAN Phase 4)

### 4.1 접이식 트리

```swift
struct OutlineTreeView: View {
    let items: [OutlineItem]
    @Binding var selection: Int?
    var body: some View {
        ForEach(items) { item in
            if item.children.isEmpty {
                Button(item.title) { selection = item.id }
            } else {
                DisclosureGroup(item.title) {
                    OutlineTreeView(items: item.children, selection: $selection)
                }
            }
        }
    }
}
```

### 4.2 스크롤 이동

`ContentView`의 detail pane을 `ScrollViewReader`로 감싸고, `selection` 변경을 `onChange`로 관찰해 `proxy.scrollTo(selection, anchor: .top)` 호출. anchor id는 §2.3에서 공유된 `OutlineItem.id == RenderBlock.heading(id:)`.

cmd+클릭(새 창/분리 열람) 동작은 macOS `NavigationSplitView` 구조상 별도 창 분리가 자연스럽지 않으므로 **v1은 일반 클릭 = 스크롤 이동으로 단순화**하고, cmd+클릭 특수 동작은 PLAN에 없는 추가 스코프로 명시적으로 보류.

## 5. App — Files 탭 (PLAN Phase 5)

- v1 스텁 범위: "최근 연 문서" 목록만. `RecentDocumentsStore`(`UserDefaults` 기반, URL bookmark 배열 저장)를 App 타겟에 신규 추가.
- 사이드바 상단에 `Picker`(Files/Outline 세그먼트) 추가, 선택에 따라 `List(recentDocuments)` ↔ `OutlineTreeView` 전환.
- 파일 트리 탐색기(디렉터리 브라우징)는 **범위 밖** — PLAN.md 5.1의 "최소 스텁"에 해당.

## 6. 검증 매핑

| 스팩 섹션 | 검증 방법 |
|---|---|
| §1 RenderTree | `swift build --package-path MarkdownViewerCore` + XCTest 작성(실행은 Xcode.app 필요, 보류 가능) |
| §2 Outline | 동일 + blockquote 중첩 heading 케이스 테스트 필수 (스코프 조정 2 회귀 방지) |
| §3 SwiftUI 렌더러 | `xcodegen generate` → `xcodebuild build` (풀 Xcode 필요), `ref1.png` 육안 대조 |
| §4 아웃라인 UX | 시뮬레이터/실기기 수동 확인: 클릭 시 스크롤 위치 정확성 |
| §5 Files 탭 | `ref3.png` 대조, 최근 문서 목록 지속성(재실행 후 유지) 확인 |
| 전체 | `swift-boundary-qa` 서브에이전트로 Core↔App 시그니처 정합성 점검 |

## 진행 방식

이 문서는 `PLAN.md`의 각 Phase를 구현 착수 가능한 수준으로 구체화한 것으로, `markdown-viewer-harness`의 Core/App 서브에이전트에게 그대로 입력으로 전달 가능하다. §1(Core RenderTree)이 §3(App 렌더러)의 선행 조건이고, §2(Outline 재구성)가 §4(스크롤 이동)의 선행 조건이므로 PLAN.md의 Phase 순서(1→2→3→4→5)를 그대로 따른다.
