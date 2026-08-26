# markdown-viewer 기술 스팩

`PLAN.md`의 Phase 1~6을 구현 가능한 타입/API 수준으로 구체화한 문서. 작성 전 vendored `swift-markdown` 소스(`MarkdownViewerCore/.build/checkouts/swift-markdown`)의 실제 AST 노드를 확인했으며, 그 과정에서 PLAN.md 대비 **스코프 조정이 필요한 지점**을 발견해 아래에 명시했다.

## 스코프 조정 (PLAN.md 대비)

1. **각주(footnote) 미지원** — swift-markdown의 public Swift AST에는 `FootnoteReference`/`FootnoteDefinition` 타입이 없고, `ParseOptions`에도 footnote 확장 플래그가 없다 (`Parser/ParseOptions.swift`: `parseBlockDirectives`, `parseSymbolLinks`, `disableSmartOpts`, `parseMinimalDoxygen`, `disableSourcePosOpts`뿐). 하위 `cmark-gfm` C 라이브러리는 footnote 확장을 갖고 있지만 Swift 래퍼가 노출하지 않는다. **PLAN.md 1.3의 각주 지원은 Phase 1 범위에서 제외**한다. 직접 파싱하려면 커스텀 확장/포크가 필요한데 이는 "minimal dependencies" 원칙(CLAUDE.md)에 위배되므로, v1에서는 각주 문법(`[^1]`)을 일반 텍스트로 통과시키는 것을 명시적 fallback으로 채택한다.
2. **아웃라인 heading 워크가 top-level만 순회** — 기존 `MarkdownOutline.extract`는 `document.children`만 순회해 blockquote(`> # heading`)나 리스트 내부에 중첩된 heading을 놓친다. Phase 2에서 **재귀 워크로 교체**해야 한다 (§2.2).
3. **테마는 다크 단일, 전환 UI 없음** — 사용자 확정 결정. `ref/img/ref1.png`와 `ref/img/ref_color_pallet.png`에서 실제 픽셀 색상을 샘플링한 결과 두 레퍼런스 모두 **채도 낮은 슬레이트/그래파이트 계열 단색 팔레트**이고(강조색·컬러 신택스 하이라이팅 없음), 링크도 별도 색상 없이 본문색+밑줄로만 구분됨을 확인했다. `MarkdownTheme`는 라이트 변형이나 `colorScheme` 대응 없이 **고정 상수 1세트**로 구현한다 (§3.2).
4. **Phase 1/2를 병렬 착수 가능하도록 ID 설계를 "데이터 의존"에서 "계약(contract) 기반 독립 구현"으로 변경** — 최초 설계(구 §2.3)는 `MarkdownOutline`이 `MarkdownRenderer`가 만든 `[RenderBlock]`을 순회해서 만드는 구조라, Phase 2 착수가 Phase 1 완료를 기다려야 했다. 사용자 요청으로 두 Phase를 동시에 진행할 수 있도록 재설계했다 — 상세는 §2.3.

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

- `id`의 의미는 case마다 다르다 (§2.3 "헤딩 인덱스 계약" 참고):
  - **`heading(id:)`만** 문서 전체에서 만나는 `Heading` 노드만 0부터 순서대로 세는 **헤딩 인덱스**를 담는다 — 이 값은 Core 밖(App의 스크롤 앵커, Outline의 `OutlineItem.id`)에서 참조되는 유일한 id이므로 §2.3의 계약을 따라야 한다.
  - 그 외 case(`paragraph`, `blockQuote`, ... )의 `id`는 **document order 전체를 도는 단일 증가 카운터**로, `RenderTree.swift` 내부에서만 의미 있는 opaque 값이다 (SwiftUI `ForEach`/`.id()` 유일성 확보 용도). 외부 모듈이 이 값에 의존하면 안 된다.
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

각 표의 행마다 최소 1개 테스트 케이스(입력 마크다운 → 기대 `RenderBlock`/`RenderInline`). `swift test --package-path MarkdownViewerCore`로 실행까지 확인 가능 (Xcode.app 설치·라이선스 동의 완료 상태, CLAUDE.md Environment 참고).

## 2. Core — 중첩 아웃라인 (PLAN Phase 2)

### 2.1 타입 변경

```swift
public struct OutlineItem: Identifiable, Equatable, Sendable {
    public let id: Int          // §2.3 "헤딩 인덱스 계약"을 독립적으로 구현해 채번 — RenderBlock.heading(id:)를 참조하지 않음
    public let level: Int
    public let title: String
    public var children: [OutlineItem]
}

public enum MarkdownOutline {
    // 시그니처는 최초 버전과 동일하게 유지 — markdown 문자열을 직접 재파싱한다.
    // RenderBlock을 인자로 받지 않으므로 Phase 1 완료를 기다릴 필요가 없다 (§2.3).
    public static func extract(from markdown: String) -> [OutlineItem]
}
```

`children` 필드 추가가 기존 API를 깨는 breaking change이므로, 호출부(`ContentView.swift`의 `List(MarkdownOutline.extract(...))`)도 Phase 4에서 같이 갱신해야 한다 (PLAN Phase 3/4와 연동).

### 2.2 재귀 워크 + nesting 알고리즘

- **재귀 워크**: `document.children`이 아니라 전체 서브트리(`document.descendants` 상당)를 document order로 순회하며 모든 `Heading` 노드를 수집 — blockquote/list 내부 heading도 포함 (§스코프 조정 2).
- **Nesting**: "열린 헤딩 스택" 알고리즘 — 평평한 `(level, title, id)` 시퀀스를 순서대로 스캔하며, 레벨 L인 헤딩은 스택에서 레벨 < L인 가장 최근 헤딩의 자식이 되고, 없으면 루트. 표준 Markdown TOC 생성 알고리즘과 동일.

### 2.3 헤딩 인덱스 계약 — 데이터 의존 대신 "같은 규칙의 독립 구현"

**변경 이력**: 최초 설계는 `MarkdownOutline`이 `MarkdownRenderer`가 만든 `[RenderBlock]`을 순회해서 `OutlineItem`을 만드는 구조였다 (id 소스를 물리적으로 하나로 강제). 이 경우 Phase 2 착수가 Phase 1 완료를 전제로 해서 두 Phase를 병렬로 진행할 수 없었다 — 사용자 요청으로 아래와 같이 재설계했다.

**계약(contract)**: "**헤딩 인덱스**"란, 문서를 전체 서브트리까지 재귀적으로(§2.2의 재귀 워크) document order로 순회하며 **`Heading` 노드만** 만날 때마다 0부터 순서대로 매기는 정수다. 이 규칙 하나만 명세로 고정해 두면, `MarkdownOutline.extract(from:)`과 `MarkdownRenderer.render(_:)`는 **서로의 코드/타입을 전혀 참조하지 않고 각자 markdown 문자열을 독립적으로 파싱·순회**해도 같은 입력에 대해 항상 같은 `id`를 만들어낸다 — 결정론적 순수 함수이기 때문이다.

- `MarkdownOutline.extract(from markdown: String) -> [OutlineItem]`: 원래 시그니처 그대로, `RenderBlock`을 인자로 받지 않는다.
- `RenderBlock.heading(id:)`의 `id`도 이 헤딩 인덱스를 담아야 한다 — `MarkdownRenderer` 내부에서 "전체 block 카운터"와는 **별도의 heading 전용 카운터**를 하나 더 유지해야 함 (§1.1 참고).
- **트레이드오프**: "재귀적으로 Heading 노드를 찾아 순서대로 세는" 워크 로직이 `MarkdownOutline`과 `MarkdownRenderer` 양쪽에 각각 존재하게 되어 약간의 코드 중복이 생긴다. 병렬성과 맞바꾸는 의도된 선택이며, 두 구현이 실제로 일치하는지는 코딩 시점이 아니라 **통합 시점의 패리티 테스트**(아래)로 검증한다.

**패리티 테스트 (두 Phase가 모두 끝난 뒤에만 실행 가능 — §6에도 반영)**: 골든 마크다운 fixture 하나에 대해 `MarkdownOutline.extract(fixture)`를 평평하게 편 id 시퀀스와 `MarkdownRenderer.render(fixture)`에서 `.heading` case만 추린 id 시퀀스가 정확히 일치하는지 XCTest로 확인한다. blockquote/list 내부 중첩 heading을 포함한 fixture로 작성해 §스코프 조정 2 회귀도 같이 방지한다. 이 테스트는 Phase 1·2 코드 작성 자체를 막지 않는다 — "둘 다 머지된 뒤 병합 지점에서 도는 게이트"일 뿐, 각 Phase의 구현 착수 조건이 아니다.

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

`ContentView`의 detail pane을 `ScrollViewReader`로 감싸고, `selection` 변경을 `onChange`로 관찰해 `proxy.scrollTo(selection, anchor: .top)` 호출. anchor id는 §2.3의 헤딩 인덱스 계약에 따라 `OutlineItem.id == RenderBlock.heading(id:)`가 성립한다는 전제 — 이 전제는 §2.3의 패리티 테스트가 통과해야 실제로 보장되므로, Phase 4 착수 전에 패리티 테스트가 먼저 green이어야 한다 (Phase 1·2 "코딩"과는 병렬 가능하지만, Phase 4는 여전히 그 결과물에 의존).

cmd+클릭(새 창/분리 열람) 동작은 macOS `NavigationSplitView` 구조상 별도 창 분리가 자연스럽지 않으므로 **v1은 일반 클릭 = 스크롤 이동으로 단순화**하고, cmd+클릭 특수 동작은 PLAN에 없는 추가 스코프로 명시적으로 보류.

## 5. App — Files 탭 (PLAN Phase 5) — ~~구현됨~~ → **2026-08-26 제거됨**

> **상태: 아래 명세대로 구현했다가 되돌렸다.** 사양 자체를 지우지 않고 남겨 두는 이유는
> "왜 없는가"가 "무엇이었는가"보다 추적하기 어렵기 때문이다.
>
> - **제거 사유**: 사용자가 실제로 써 본 결과 **행을 탭해도 그 문서가 열리지 않는다**는
>   것이 결정적이었다. 열 수 없는 파일 목록은 읽을 수만 있는 목록이고, 그 대가로
>   사이드바에 2-세그먼트 컨트롤이 상주했다. 세그먼트가 하나만 남으면 피커 자체가
>   "이미 보고 있는 것을 다시 고르는" 컨트롤이 되므로 피커도 함께 제거했다.
> - **함께 사라진 것**: `RecentDocumentsStore.swift`(파일 삭제), `SidebarTab`,
>   사이드바 `Picker`, `filesList`, 앱 자체 rename UI(alert 2개 + 상태 4개).
> - **rename 대체**: 이 탭의 rename은 원래 "세 플랫폼에서 똑같이 동작하는 한 벌"이
>   목적이었고, 그래서 iOS의 시스템 Rename 메뉴를 `DocumentTitleMenuSuppression`으로
>   비워 두고 있었다. 탭이 사라지면서 그 억제도 제거해 **iOS 시스템 rename을
>   복원**했다(§5.1). macOS는 원래부터 윈도우 타이틀바 프록시 아이콘이 담당했다.
> - **근거 문서**: `_workspace/38_input.md`(결정), `_workspace/39_app_summary.md`(측정).

원래 명세(구현되었던 내용, 이제는 존재하지 않음):

- ~~v1 스텁 범위: "최근 연 문서" 목록만. `RecentDocumentsStore`(`UserDefaults` 기반, URL bookmark 배열 저장)를 App 타겟에 신규 추가.~~
- ~~사이드바 상단에 `Picker`(Files/Outline 세그먼트) 추가, 선택에 따라 `List(recentDocuments)` ↔ `OutlineTreeView` 전환.~~
- ~~파일 트리 탐색기(디렉터리 브라우징)는 **범위 밖** — PLAN.md 5.1의 "최소 스텁"에 해당.~~

### 5.1 rename — 플랫폼 기본 동작에 위임 (2026-08-26)

앱은 rename UI를 직접 갖지 않는다. 각 플랫폼이 이미 제공하는 것을 그대로 쓴다:

- **iOS/iPadOS**: `DocumentGroup`의 문서 제목 메뉴(내비게이션 바의 파일명 pill)의 "Rename".
  앱 코드에는 이를 위한 아무 모디파이어도 없다 — **아무것도 하지 않는 것**이 구현이다.
- **macOS**: 윈도우 타이틀바의 프록시 아이콘. 원래부터 손대지 않았다.

이 결정으로 §5의 원래 명세가 피하려던 "플랫폼마다 다른 모양의 rename"은 그대로 받아들인다.
사이드바에서 rename을 걸 대상(파일 목록)이 없어진 이상, 통일할 실익이 없기 때문이다.

시스템 rename 경로는 `_workspace/26_qa_report.md` FAIL-1(앱 자체 `NSFileCoordinator` rename이
메인 액터에서 `UIDocument` 파일 프레젠터와 데드락)과 **다른 코드 경로**다 — iPhone 17에서
열려 있는 문서를 연속 2회 rename하고 매번 0.10s 안에 AX 스냅샷이 돌아오는 것으로 확인했다
(`_workspace/39_app_summary.md`).

## 6. 검증 매핑

| 스팩 섹션 | 검증 방법 |
|---|---|
| §1 RenderTree | `swift build --package-path MarkdownViewerCore` + `swift test`로 XCTest 실행 |
| §2 Outline | 동일 + blockquote 중첩 heading 케이스 테스트 필수 (스코프 조정 2 회귀 방지) |
| **§2.3 헤딩 인덱스 패리티** | Phase 1·2가 **모두** 머지된 뒤 실행하는 별도 게이트 — 골든 fixture로 `MarkdownOutline`과 `MarkdownRenderer`의 heading id 시퀀스 일치 확인. Phase 4 착수 전 필수 |
| §3 SwiftUI 렌더러 | `xcodegen generate` → `xcodebuild -scheme MarkdownViewer_macOS build` (CLAUDE.md Commands 참고), `ref1.png` 육안 대조 |
| §4 아웃라인 UX | 시뮬레이터/실기기 수동 확인: 클릭 시 스크롤 위치 정확성 |
| ~~§5 Files 탭~~ | ~~`ref3.png` 대조, 최근 문서 목록 지속성(재실행 후 유지) 확인~~ — **기능 제거됨(2026-08-26)**, 검증 대상 아님. 대신 §5.1 검증: iOS 문서 제목 메뉴에 Rename 항목 존재 + 실제 rename이 디스크에 반영되고 열린 문서가 따라가는지, 그리고 사이드바에 Files 잔재가 0인지 (iPhone/iPad 시뮬레이터 XCUITest) |
| 전체 | `swift-boundary-qa` 서브에이전트로 Core↔App 시그니처 정합성 점검 |

## 진행 방식 — 병렬 실행 트랙

이 문서는 `PLAN.md`의 각 Phase를 구현 착수 가능한 수준으로 구체화한 것으로, `markdown-viewer-harness`의 Core/App 서브에이전트에게 그대로 입력으로 전달 가능하다. §2.3의 재설계로 Phase 1과 2는 더 이상 순차적일 필요가 없다 — 실제 착수 가능 시점 기준으로 트랙을 나누면:

- **트랙 A (Core-RenderTree)**: 1.1 → 1.2 → 1.3 → 1.4. 지금 바로 시작 가능.
- **트랙 B (Core-Outline)**: 2.1(재귀 워크 + nesting, §2.2) → 2.2(유닛 테스트). **트랙 A와 동시에** 지금 바로 시작 가능 — `MarkdownOutline`이 `RenderBlock`을 더 이상 참조하지 않으므로.
- **트랙 C (App-독립)**: 3.4(테마 상수, §3.2) + ~~5.1(Files 탭 `RecentDocumentsStore`)~~ + 5.2(iPhone 컴팩트 폭 확인). RenderTree/Outline 어느 쪽도 참조하지 않으므로 트랙 A·B와 동시에 시작 가능. (5.1은 구현 후 2026-08-26 제거 — §5 참고.)
- **병합 게이트**: 트랙 A·B가 모두 머지되면 §2.3 헤딩 인덱스 패리티 테스트를 돌린다 — 이게 통과해야 다음 단계로 넘어간다.
- **트랙 D (App-렌더러)**: 3.1 → 3.2, 3.3. 트랙 A(RenderBlock 타입·매핑) 완료 후 시작.
- **트랙 E (아웃라인 UX)**: 4.1, 4.2. 트랙 B(`OutlineItem.children`) + 트랙 D(`.id()` 스크롤 앵커) + 패리티 게이트, 셋 다 필요.

병렬로 진행할 때 유일한 파일 충돌 소지는 5.1과 4.1이 둘 다 `ContentView.swift` 사이드바 부분을 건드리는 것 — 로직 의존은 없지만 머지 순서는 신경 쓸 것 (앞선 대화 기록 참고). (5.1이 제거된 지금은 이 충돌 자체가 없어졌다 — 사이드바는 4.1의 아웃라인 하나만 소유한다.)
