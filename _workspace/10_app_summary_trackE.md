# 10_app_summary_trackE.md — Track E (아웃라인 UX) 산출물 요약

PLAN Phase 4 (4.1 접이식 트리 / 4.2 스크롤 이동). **App 타겟만 변경**, Core는 한 줄도 건드리지 않았다.

## 소비한 Core API

`import MarkdownViewerCore`만 사용하고 `import Markdown`은 없다 (레이어 분리 유지).

| API | 사용처 |
|---|---|
| `MarkdownOutline.extract(from:) -> [OutlineItem]` | `ContentView.reload(_:)` — 문서 변경 시 1회 추출해 `@State var outline`에 보관 |
| `OutlineItem.children` | `OutlineTreeView.visibleRows` — **Track B의 중첩 트리를 실제로 소비하는 첫 코드**. 기존 플랫 리스트는 이 필드를 읽지 않아 `##` 이하가 사이드바에 안 보였다 |
| `OutlineItem.id` (헤딩 인덱스) | `List` selection tag → `ScrollViewReader.scrollTo(_:anchor:)` 인자. §2.3 패리티 게이트 덕에 **매핑 테이블 없이 그대로 사용** |
| `OutlineItem.level` | 사이드바 폰트 램프 (`OutlineTypography.row(level:)`) |
| `MarkdownRenderer.render(_:)` / `RenderBlock` | 기존 그대로 (변경 없음) |

## 변경된 파일

### 신규

| 파일 | 역할 |
|---|---|
| `MarkdownViewer/Views/OutlineTreeView.swift` | 접이식 헤딩 트리. 트리 평탄화(`visibleRows`) + `OutlineRow`(chevron 버튼 + 타이틀) + 사이드바 전용 폰트/들여쓰기 상수 |

### 수정

| 파일 | 변경 내용 |
|---|---|
| `MarkdownViewer/Views/ContentView.swift` | ① `outlineList`를 플랫 `List(...)` → `List(selection:)` + `OutlineTreeView`로 교체(+ 헤딩 없는 문서용 "No headings" 빈 상태) ② detail pane을 `ScrollViewReader`로 감싸고 `onChange(of: selectedHeading)`에서 `proxy.scrollTo(_, anchor: .top)` ③ `outline` / `selectedHeading` / `collapsedHeadings` 상태 추가 ④ `onAppear`/`onChange(of: document.text)` 본문을 `reload(_:)`로 통합 ⑤ 사이드바 컬럼 최소/기본 폭 지정 |

`NavigationSplitView` 구조, Files 탭, 테마, `blocks` 상태는 그대로 두었다. Core·`project.yml` 무변경.

## SPEC §4.1 스케치에서 벗어난 점 (중요)

**`DisclosureGroup`을 쓰지 않았다.** SPEC §4.1 예시대로 구현했더니 실행 화면에서 다음이 재현됐다:

> `DisclosureGroup`의 **label이 행 탭을 접기 동작으로 삼켜버린다.** 부모 헤딩 제목을 클릭해 그 섹션으로 이동하려 하면, 이동 대신 그 헤딩의 자식들이 접혔다.

label을 `.buttonStyle(.plain)` 버튼 → `.buttonStyle(.borderless)` 버튼 → `List(selection:)`용 `.tag()` 행 — **세 가지 모두 실제 앱에서 시도했고 전부 같은 결과**(앞의 둘은 선택+접기가 동시에, 세 번째는 접기만 되고 선택은 아예 안 됨). 즉 SPEC 스케치대로면 자식이 있는 헤딩은 클릭 이동이 불가능하다.

그래서 **접기는 명시적인 chevron 버튼**이 담당하고, 행 자체는 평범한 선택 가능한 `List` 행으로 남겼다. Finder/Xcode 사이드바와 같은 역할 분담이고, 제목이 점프 링크로 동작하는 `ref2.png`의 UX와도 맞는다. 재귀는 뷰 대신 트리 평탄화 함수(`visibleRows`)로 옮겼는데, `List` selection이 `ForEach` 콘텐츠에서 직접 보이는 행의 `.tag`만 인식하기 때문이다(뷰가 자기 자신을 재귀 호출하면 선택이 동작하지 않았다 — 이것도 실행으로 확인).

이 판단은 되돌릴 수 있게 코드 주석(`OutlineTreeView` "Why not `DisclosureGroup`")에 근거와 함께 남겨 뒀다.

## 그 외 설계 결정

- **접힘 상태는 반전 저장** (`collapsed: Set<Int>` = 닫힌 항목). 문서를 열자마자 `ref2.png`처럼 트리 전체가 펼쳐진 상태가 되고, 아웃라인을 미리 순회해 집합을 채울 필요가 없다.
- **들여쓰기는 `level`이 아니라 트리 `depth` 기준**. 기존 플랫 리스트의 12pt 스텝을 그대로 계승했다. 레벨 스킵(`#` 바로 아래 `###`)일 때 depth와 level이 갈리는데, 그 구분은 폰트 램프(h1 13pt semibold / h2 12pt medium / 그 외 12pt regular)가 담당한다.
- **selection을 `List`에 건 이유**: 네이티브 하이라이트·방향키 이동이 공짜로 따라오고, **컴팩트 iPhone 폭에서 `NavigationSplitView`가 detail 컬럼을 push하는 조건이 바로 사이드바 `List`의 selection 바인딩**이다 — PLAN 5.2가 "트랙 E에서 함께 해소 필요"로 넘긴 항목이 여기서 같이 풀린다(단, iOS 런타임 미설치로 **실측은 못 함**, 아래 참고).
- **아웃라인도 `@State`로 캐시**. 기존 코드는 `body`가 평가될 때마다 `MarkdownOutline.extract`를 다시 돌렸는데, 이제 selection 변경·접기/펼치기마다 `body`가 재평가되므로 그대로 뒀으면 상호작용마다 전체 재파싱 비용을 냈을 것이다.
- **사이드바 컬럼 폭 `min: 180, ideal: 240`** — 지시받은 범위(아웃라인 탭 + 스크롤 배선)를 살짝 넘는 한 줄이라 밝혀 둔다. 기본 ~150pt에서는 트리 들여쓰기 때문에 깊은 행이 "Chapte…"로 잘려 4.1이 사실상 못 쓸 수준이었다(스크린샷으로 확인). 범위 밖으로 판단되면 이 한 줄만 되돌리면 된다.
- **문서 텍스트 변경 시 selection/접힘 초기화**. 둘 다 헤딩 인덱스 키인데 편집으로 번호가 밀릴 수 있다.

## xcodegen 재생성 여부

- 재생성 **함** (`xcodegen generate` 성공). `project.yml`의 `sources: - path: MarkdownViewer`가 디렉토리 전체를 잡으므로 신규 파일 1개에 대한 `project.yml` 수정은 불필요했고 실제로 수정하지 않았다.

## 검증 결과

| 검증 | 결과 |
|---|---|
| `swift build --package-path MarkdownViewerCore` | 성공 (Core 무변경) |
| `swift test --package-path MarkdownViewerCore` | 46/46 통과 |
| `xcodegen generate` | 성공 |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | **BUILD SUCCEEDED** (앱 타겟 경고 0) |
| iOS Simulator 빌드 | **미검증** — iOS 26.5 런타임 미설치(기존 환경 갭). `#if os(...)` 분기 0개, 사용 API 전부 iOS 17 / macOS 14 이상 |

### 실행 육안 검증 (macOS, 다단계 헤딩 문서)

H1/H2/H3/H4 혼합 + blockquote 안 헤딩 + 리스트 안 헤딩으로 구성한 테스트 문서로 확인:

| 항목 | 결과 |
|---|---|
| 중첩 트리 표시 | 11개 헤딩이 depth별로 들여쓰기되어 전부 표시 (기존엔 top-level만 보였음) |
| 문서 열자마자 전체 펼침 | 확인 (`ref2.png` 대로) |
| chevron 클릭 → 접기 | "Chapter 2" 접으니 하위 4개 행이 사라지고 chevron 방향 전환. **본문 스크롤 안 움직이고 다른 행의 선택도 유지** |
| chevron 클릭 → 다시 펼치기 | 하위 행 복원 + 이전 선택 하이라이트도 복원 |
| 행 클릭 → 스크롤 이동 | **동작 확인.** "Chapter 1" 클릭 시 해당 헤딩이 pane 최상단으로 이동, 행은 파란 selection 하이라이트 |
| blockquote 안 헤딩("Quoted heading") 점프 | **동작 확인.** `MarkdownDocumentView`는 top-level 블록에만 `.id()`를 걸지만, 중첩 블록도 `ForEach`의 `RenderBlock.id` identity로 앵커가 등록되어 `scrollTo`가 찾아간다 |
| 문서 끝 근처 헤딩 | 스크롤이 최대 오프셋에서 클램프됨(맨 위로 못 올라감) — `ScrollView` 정상 동작 |

검증 방법 주의: **AppleScript `click at`은 이 검증에 신뢰할 수 없다.** SwiftUI `List` 행에 대해 좌표 아래 요소가 아니라 가장 가까운 actionable 자손에 AXPress를 보내서, 제목을 눌러도 chevron이 눌린 것처럼 동작한다(초기에 "선택이 안 된다"고 잘못 판단할 뻔했다). `CGEvent` 기반 실제 마우스 다운/업으로 다시 확인해 위 결과를 얻었다.

## 범위 밖으로 남긴 것 / 인계 사항

1. **cmd+클릭 새 창 분리** — SPEC §4.2 명시적 보류. 구현 안 함.
2. **컴팩트 iPhone 폭 detail push** — selection 바인딩으로 조건은 갖췄으나 iOS 런타임 미설치로 **실측 불가**. 시뮬레이터가 생기면 PLAN 5.2와 함께 확인 필요.
3. **같은 행 재클릭 시 재스크롤 안 됨** — `List` selection이 바뀌지 않으므로 `onChange`가 안 뜬다. 본문을 손으로 스크롤한 뒤 같은 헤딩을 다시 눌러 되돌아오는 동작은 v1에 없다. 필요하면 selection과 별개의 "점프 요청" 카운터를 두는 방식이 자연스럽다.
4. **접힘 상태가 문서 재파싱 시 초기화** — 뷰어라 텍스트 변경이 드물어 v1에서는 그대로 둔다.
