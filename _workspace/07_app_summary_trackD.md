# 07_app_summary_trackD.md — Track D (App 렌더러) 산출물 요약

## 소비한 Core API

App 타겟은 `import MarkdownViewerCore`만 사용하며 `import Markdown`은 없다 (레이어 분리 유지).
Core는 **한 줄도 수정하지 않았다.**

| API | 사용처 |
|---|---|
| `MarkdownRenderer.render(_ markdown: String) -> [RenderBlock]` | `ContentView` — `onAppear` / `onChange(of: document.text)`에서 1회 파싱 후 `@State private var blocks`에 보관 |
| `RenderBlock` (9개 케이스 전부: heading/paragraph/blockQuote/orderedList/unorderedList/codeBlock/table/thematicBreak/htmlBlock) | `RenderBlockView`의 `switch` |
| `RenderBlock.id` (`Identifiable`) | `MarkdownDocumentView`의 `ForEach(blocks)` + `.id(block.id)` |
| `RenderListItem` (`id`, `checkbox`, `blocks`) | `RenderBlockView.list(_:marker:)` — `checkbox`는 `checkmark.square`/`square` SF Symbol |
| `RenderTable.Alignment` (`left`/`center`/`right`) | `MarkdownTableView` → `HorizontalAlignment` 매핑 |
| `RenderTableCell` (`inlines`, `colspan`, `rowspan`) | `MarkdownTableView` — **`colspan == 0` 또는 `rowspan == 0` 셀은 렌더링하지 않고 스킵** (Track A QA 권고 4번 반영), `colspan > 1`은 `.gridCellColumns(_:)` |
| `RenderInline` (10개 케이스 전부) | `InlineTextBuilder` — 재귀적으로 `Text` 합성 |
| `MarkdownOutline.extract(from:)` | 기존 사이드바 코드 그대로 유지 (변경 없음) |

### 헤딩 스크롤 앵커 (Track E 준비)

`MarkdownDocumentView`의 최상위 `ForEach`가 모든 블록에 `.id(block.id)`를 건다. heading의 `id`는
Core가 보장하는 `0..<H` 헤딩 인덱스이고 다른 블록의 opaque id는 그 위 범위에서 시작하므로
(`MarkdownRenderer.swift` 14행 주석) 두 id 공간이 겹치지 않는다. 따라서 Track E(4.2)는
`ScrollViewReader.scrollTo(outlineItem.id)`만 추가하면 되고, 별도 매핑 테이블이 필요 없다.

## 변경된 파일

### 신규

| 파일 | 역할 |
|---|---|
| `MarkdownViewer/Views/MarkdownDocumentView.swift` | 최상위 렌더 뷰. `LazyVStack` + `ForEach(blocks)` + `.id(block.id)`, 팔레트/기본 폰트/`textSelection` 적용 |
| `MarkdownViewer/Views/RenderBlockView.swift` | `RenderBlock` switch 분기(재귀). blockquote 좌측 rule, 리스트 마커 컬럼, 코드/HTML 블록 컨테이너 |
| `MarkdownViewer/Views/MarkdownTableView.swift` | `Grid` 기반 테이블. 병합 placeholder 셀 스킵 + `colspan` + 컬럼 정렬 |
| `MarkdownViewer/Views/InlineTextBuilder.swift` | `[RenderInline] -> Text` 재귀 합성 + `InlineStyle`(font/bold/italic/strikethrough/underline) |
| `MarkdownViewer/Views/MarkdownTypography.swift` | 폰트 램프(`heading(level:)`, `body`, `code`)와 레이아웃 상수(`MarkdownLayout`) |

### 수정

| 파일 | 변경 내용 |
|---|---|
| `MarkdownViewer/Views/ContentView.swift` | `AttributedString(markdown:)` 임시 렌더러(`renderedMarkdown` 프로퍼티) **삭제** → 디테일 페인이 `MarkdownDocumentView(blocks:)`를 표시. `NavigationSplitView` 구조/사이드바 탭 구성은 그대로. 사이드바에 `MarkdownTheme.dark` 크롬 색 적용(`sidebarBackground` + `scrollContentBackground(.hidden)`) |

Core(`MarkdownViewerCore/`)와 `project.yml`은 무변경.

## 테마 적용 (Track C 산출물 첫 소비)

`MarkdownTheme.dark`는 지금까지 아무도 쓰지 않던 상수였는데, 이번에 8개 토큰이 전부 소비된다.
SPEC §3.2대로 `@Environment` 주입 없이 `MarkdownTheme.dark`를 직접 참조한다.

| 토큰 | 적용 위치 |
|---|---|
| `background` | 디테일 페인 `ScrollView` 배경 |
| `foreground` | 본문 텍스트 전역 `foregroundStyle` |
| `secondaryForeground` | blockquote 본문, 리스트 마커/체크박스 |
| `blockquoteBorder` | blockquote 좌측 2pt 세로 rule (accent bar 아님) |
| `codeBackground` / `codeForeground` | 코드 블록·raw HTML 블록 컨테이너, 인라인 코드 칩 배경 |
| `divider` | `thematicBreak`, 테이블 행 구분선/테두리 |
| `sidebarBackground` | 사이드바 크롬 |

- **링크**: 별도 accent color 없이 `foreground` + `.underline()` (SPEC §3.2 실측 반영). 링크 열기(클릭)는 v1 범위 밖이라 `destination`은 의도적으로 미사용.
- **blockquote 이탤릭**: 컨테이너 `.italic()` 대신 `InlineStyle.italic`으로 내려보낸다 — `Text`가 자체 `.font(_:)`를 지정하면 컨테이너의 italic 트레이트가 사라지기 때문(빌드는 통과하지만 조용히 렌더가 틀어지는 함정).
- **각주**: Core가 각주를 별도 노드로 만들지 않으므로(`testFootnoteSyntaxFallsThroughAsPlainText`) `[^1]` 마커/정의가 일반 문단 텍스트로 출력된다 — 실행 화면에서 확인함. 별도 UI 없음.

## xcodegen 재생성 여부

- 재생성 **함** (`xcodegen generate` 성공). `project.yml`의 `sources: - path: MarkdownViewer`가 디렉토리 전체를 잡으므로 신규 5개 파일에 대한 `project.yml` 수정은 불필요했고, 실제로 수정하지 않았다.

## 검증 결과

| 검증 | 결과 |
|---|---|
| `swift build --package-path MarkdownViewerCore` | 성공 (Core 무변경) |
| `swift test --package-path MarkdownViewerCore` | 46/46 통과 |
| `xcodegen generate` | 성공 |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | **BUILD SUCCEEDED** |
| `xcodebuild ... test` | 실행 불가 — `Scheme MarkdownViewer_macOS is not currently configured for the test action` (앱 타겟에 테스트 타겟이 없음, Track D 이전부터의 상태) |
| iOS Simulator 빌드 | **미검증** — iOS 26.5 런타임 미설치(CLAUDE.md "Environment"에 기록된 기존 환경 갭). 코드에 `#if os(...)` 분기가 없고 iOS 17 / macOS 14 공통 API만 사용 |
| 실행 육안 확인 | 빌드된 `MarkdownViewer.app`에 샘플 문서를 열어 스크린샷 확인 — heading 램프, bold/italic/link 밑줄/strikethrough/인라인 코드 칩, blockquote(dim+italic+좌측 rule), 순서/비순서/중첩 리스트, task list 체크박스, 코드 블록, 테이블(헤더 bold + 컬럼 정렬 left/center/right 적용 확인), 각주 plain text, `---` 구분선, raw HTML 블록, soft break 공백화 전부 정상 |

## 사용한 API 가용성 (배포 타겟 iOS 17 / macOS 14 기준)

`Grid`/`GridRow`/`gridCellColumns`/`gridColumnAlignment`/`gridCellUnsizedAxes` (iOS 16+/macOS 13+),
`Font.monospaced()` (iOS 16+/macOS 13+), `scrollContentBackground(_:)` (iOS 16+/macOS 13+),
2-파라미터 `onChange(of:_:)` (iOS 17+/macOS 14+) — 모두 배포 타겟 이상. `#if os(...)` 분기 0개.

## 범위 밖으로 남긴 것 / 다음 트랙 인계 사항

1. **아웃라인 사이드바가 여전히 플랫 리스트** — Track B에서 `OutlineItem`이 중첩 트리(`children`)로 바뀌었는데
   `ContentView.outlineList`는 아직 `List(...)` 플랫 렌더라서 **top-level heading만 보인다**(실행 화면에서
   `# Lorem ipsum`만 표시되고 `## Illa tamen simplicia`는 안 보임). Track E(4.1) `DisclosureGroup`/
   `List(children:)` 작업에서 반드시 해소해야 한다. Track D 범위 밖이라 손대지 않았다.
2. **스크롤 이동 로직** — Track E(4.2). 앵커(`.id(block.id)`)만 노출해 둠.
3. **문법 강조** — 범위 밖(SPEC §1.4).
4. **`rowspan > 1` 테이블** — SwiftUI `Grid`에 rowspan 대응 API가 없어, 행 병합 셀은 시작 행에만 그려지고
   아래 행은 셀이 하나 줄어든 채 렌더된다(placeholder 스킵 규칙을 그대로 따른 결과). GFM 표준 표에서는
   발생하지 않는 케이스라 v1에서는 그대로 둔다.
5. **이미지** — `RenderInline.image`는 alt text(없으면 title/source)를 이탤릭 텍스트로 표시한다. 실제 이미지
   로딩은 별도 트랙 주제.
