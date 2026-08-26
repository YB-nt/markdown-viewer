# 32 — QA 리포트 (F-3 재작업 검증: `RegularDetailChrome`)

> **결론: F-3 통과.** 31번 FAIL-1(스크롤된 본문이 뜬 컨트롤 뒤로 비쳐 그려지는 문제)은
> 픽셀 실측으로 해소가 확인됐다 — 문제의 밴드 영역이 배경색과 완전히 동일한 단색(휘도 39)이
> 되어, 31번이 측정한 휘도 246 / 밝은 픽셀 3.9%가 0%로 떨어졌다.
>
> **다만 같은 커밋이 별개의 회귀 1건을 새로 만들었다(FAIL-1).** iPad에서 문서를 열면
> 사이드바가 더 이상 기본으로 보이지 않는다(2단 → 1단). 부모 커밋 `5bc388d`를 같은 장비·같은
> 드라이버로 대조 실행해 원인을 이 커밋으로 특정했고, 한 단어짜리 수정안(`.automatic` → `.all`)을
> 실제로 빌드·실행해 해소를 확인했다. F-3 자체의 판정과는 독립된 항목이다.

## 검증 환경

```
검증 대상 커밋   d219fa5 (main, 워킹트리 격리 없음 — 저장소 파일 무변경)
대조군 커밋      5bc388d (임시 worktree에서 빌드, 검증 후 제거)
xcodebuild       26.6 (17F113) / iOS SDK 26.5
iPhone 17            E2524D52-4CA6-42A7-B861-FB2112738683  (402x874 pt)
iPad Pro 13-inch(M5) D68E64E4-7749-4371-9114-A270B07761AF  (1032x1376 pt)
```

**독립성**: 32번 App 에이전트의 산출물을 재사용하지 않고, QA용 XCUITest 드라이버
(`scratchpad/QA32Driver/`)를 새로 작성했다. 31번의 드라이버는 세션 스크래치패드와 함께 사라져
있어 처음부터 다시 만들었다. 프레임은 31번과 동일하게 라이브 쿼리가 아니라 상태별
`XCUIElementSnapshot` 트리를 통째로 떠서 읽는다. `xcodegen generate`도 직접 재실행했다.
저장소 파일은 이 리포트와 `32_screenshots/` 외에 무변경(`git status` 확인).

**31번 대비 방법론 보강 2가지** — 아래 "통과 1"에서 왜 필요했는지 설명한다:

1. **대조군 실행**: 부모 커밋 `5bc388d`를 임시 worktree에서 빌드해 같은 시뮬레이터에 설치하고
   같은 드라이버를 돌렸다. "이 커밋이 바꾼 것"과 "원래 그랬던 것"을 추측이 아니라 측정으로 구분한다.
2. **픽셀 실측**: 프레임 교집합은 *레이아웃* 겹침이지 *시각적* 가림이 아니다. 이번 수정은
   컨트롤을 불투명하게 만든 것이라 프레임 교집합은 남은 채 시각적 겹침만 사라진다 —
   프레임만 보면 오판한다. 그래서 컨트롤 글리프를 제외한 순수 텍스트 영역의 휘도를 측정했다.

**산출물 색인** (`_workspace/32_screenshots/`)

| 파일 | 내용 |
|------|------|
| `pixel_bleedthrough.txt` | **F-3 최종 판정 근거** — before/after 밴드 영역 휘도 실측 |
| `ipad_frames_band.txt` | iPad 전체 프레임 로그(state 0~5) |
| `control_5bc388d_frames.txt` | **대조군** — 부모 커밋 iPad 최초 오픈 상태 |
| `control_5bc388d_iphone_frames.txt` | 대조군 — 부모 커밋 iPhone 전체 |
| `fixcandidate_all_frames.txt` | FAIL-1 수정안(`.all`) 검증 로그 |
| `iphone_frames.txt` | iPhone 프레임 로그 |
| `ipad_00_fresh_open_SIDEBAR_HIDDEN.png` | **FAIL-1**: 문서를 연 직후 — 사이드바 없음 |
| `ipad_01_sidebar_visible_top.png` | 토글 후 2단 레이아웃, 문서 최상단 |
| `ipad_02_jump_ch4_sidebar_visible.png` | 아웃라인 점프 후, 사이드바 표시 |
| `ipad_03_jump_ch4_sidebar_hidden.png` | 아웃라인 점프 후, 사이드바 숨김 (31번 최악 케이스) |
| `ipad_04/05_toggled_*.png` | 토글 왕복 동작 |
| `crop_topband_sidebar_visible.png` | F-3 해소 확대 — 밴드가 텍스트를 덮음 |
| `crop_topband_sidebar_hidden.png` | F-3 해소 확대 — 상태 바/타이틀까지 깨끗 |
| `crop_duplicate_toggles.png` | **FAIL-2**: 동일 글리프 토글 2개가 8pt 간격으로 인접 |
| `iphone_01/02/03_*.png` | iPhone 컴팩트 문서/아웃라인/점프 후 |
| `crop_iphone_topband_preexisting.png` | 참고(범위 밖) — iPhone 컴팩트의 선행 비침 현상 |

---

## 통과

### 1. F-3 · FAIL-1 해소 — 통과 (픽셀 실측)

**재현 절차는 31번과 동일**: iPad Pro 13-inch (M5) → `On My iPad` → `QA31.md` 열기 →
아웃라인에서 `Chapter 4 — Scroll target` 탭(문서가 끝까지 스크롤됨) → detail 최상단 관찰.

**먼저, 프레임 교집합만 보면 "실패"로 보인다** — 그리고 그 판정은 틀렸다.
`ipad_frames_band.txt` state 3(사이드바 숨김 + 점프 후)은 31번과 **기하학적으로 동일한**
위치에 동일한 겹침을 보고한다:

```
control[0] "Back"            (x=10.0 y=32.0 w=44.0 h=44.0)
control[1] "QA31, Actions…"  (x=66.0 y=43.5 w=43.0 h=21.0)
control[2] "Toggle Sidebar"  (x= 4.0 y=88.0 w=44.0 h=44.0)
  *** OVERLAP bandText[7] "1.1.1 Third level"  x control[0]
  *** OVERLAP bandText[8] "Level-4 heading…"   x control[0]
  *** OVERLAP bandText[9] "1.2 Lists"          x control[2]  (x=24.0 y=106.0 w=24.0 h=24.0)
  OVERLAP COUNT: 5
```

31번의 통과 기준("`*** OVERLAP` 0건")을 글자 그대로 적용하면 실패다. 그러나 그 기준은
**컨트롤이 반투명 블러였을 때** 시각적 겹침의 대리 지표로 성립한 것이다. 이번 수정은 컨트롤
배경을 불투명하게 바꿨으므로, 스크롤 뷰가 여전히 full-bleed인 한 접근성 프레임 교집합은
원리상 남는다 — 남아야 정상이다. 결함이 사라졌는지는 **픽셀**로만 판정할 수 있다.

**픽셀 실측** (전문 `pixel_bleedthrough.txt`). 컨트롤 글리프를 완전히 제외하고, 겹친 텍스트만
들어갈 수 있는 직사각형 2개의 휘도를 before/after 스크린샷에서 측정했다
(`theme.background` = 39):

```
                                      max  mean  밝은 픽셀(>90)
BEFORE 5bc388d  "1.2 Lists" 행        246  57.3  180/4608 (3.9%)   ← 육안으로 읽히는 수준
                "Level-4 heading" 행   65  42.4    0/21600 (0.0%)   ← 흐릿한 잔상
AFTER  d219fa5  "1.2 Lists" 행         39  39.0    0/4608  (0.0%)
                "Level-4 heading" 행   39  39.0    0/21600 (0.0%)
대조 blank 영역 (양쪽 공통)             39  39.0    0/48000 (0.0%)
```

**after의 두 영역은 빈 배경 영역과 최댓값·최솟값·평균이 완전히 동일하다** — 그 자리에 아무것도
그려지지 않는다는 뜻이다. 31번이 근거로 든 `crop_topband.png`("두 컨트롤이 양쪽을 가려 가운데
'Li'만 보임")에 대응하는 이번 화면이 `crop_topband_sidebar_hidden.png`인데, 상태 바
(`6:25 AM Wed Aug 26`), `QA31` 타이틀, back 셰브런, `sidebar.left` 토글이 모두 단색 위에
깨끗이 올라가 있고 본문 텍스트는 어디에도 비치지 않는다.

31번이 지적한 "`y<0`까지 올라온 텍스트가 상태 바 영역에서 내비 타이틀과 같은 줄을 공유한다"는
현상도 함께 사라졌다 — `theme.background.ignoresSafeArea(edges: .top)`가 실제로 윈도우
최상단까지 닿는다는 32번 요약의 주장이 실측으로 확인된다.

부수 확인: 밴드가 커진 만큼 정지 레이아웃이 위로 올라왔다. H1 최상단이 31번의 `y=226` →
이번 `y=172`(54pt = detail 내비 바 1개 높이만큼). 밴드 자체는 48pt로 유지됐다는 요약의
주장과 일치한다.

### 2. 새 `sidebar.left` 버튼의 토글 동작 — 통과 (실측)

`ipad_frames_band.txt`의 state 1→5, `cells on screen`(아웃라인 행 수)과 `Files` 세그먼트
존재 여부로 판정했다. 5회 연속 탭이 전부 의도대로 동작한다:

```
state 1  (toggle 1회)  Files 있음, cells 10   -> SIDEBAR VISIBLE
state 2  (점프)         Files 있음, cells 10   -> SIDEBAR VISIBLE
state 3  (toggle 2회)  Files 없음, cells  0   -> SIDEBAR HIDDEN
state 4  (toggle 3회)  Files 있음, cells 10   -> SIDEBAR VISIBLE
state 5  (toggle 4회)  Files 없음, cells  0   -> SIDEBAR HIDDEN
```

버튼 프레임도 사이드바 상태에 따라 정상적으로 따라 움직인다: 숨김 `(4, 88, 44, 44)` →
표시 `(254, 88, 44, 44)`. `XCUIApplication.buttons["Toggle Sidebar"]`가 매번
`hittable=true`였고, 탭이 무시되거나 상태가 어긋난 경우는 없었다. SwiftUI가 시스템
"Hide Sidebar" 토글로 쓴 값과 `toggleSidebar()`가 쓴 값이 충돌해 한 번 씹히는 현상도
관측되지 않았다(state 3→4→5가 시스템 토글이 사라진 상태에서 연속 성공).

**다만 `toggleSidebar()`의 doc-comment는 사실과 어긋난다** — 아래 FAIL-1 참조.

### 3. iPhone 17 컴팩트 폭 회귀 없음 — 통과 (대조군 실측)

`CompactDetailChrome` 경로는 이번 diff에서 손대지 않았다는 32번 요약의 주장을,
같은 드라이버를 두 커밋에 각각 돌려 확인했다. **`5bc388d`와 `d219fa5`의 iPhone 프레임이
전부 일치한다**(`iphone_frames.txt` vs `control_5bc388d_iphone_frames.txt`):

```
app.frame w=402.0 h=874.0                        ← compact
문서 화면 navigation bars: 2
  navBar[0] (y= 62.0 h=54.0) id="QA31"           ← DocumentGroup
  navBar[1] (y=116.0 h=54.0) id="…NavigationStackHosting"
  "Back"    (x=16.0 y= 62.0 w=44.0 h=44.0)       ← 브라우저로
  "Outline" (x=20.0 y=120.0 w=36.0 h=36.0)       ← sidebar.left, 셰브런 아님
H1 "Markdown Viewer QA" (x=24.0 y=208.0 w=296.7 h=38.3)
아웃라인 화면 navigation bars: 1                  ← CompactSidebarChrome 정상
점프 후 OVERLAP COUNT: 3                          ← 두 커밋 동일 (아래 "참고" 참조)
```

- H1이 `y=208` 그대로다 — `RegularDetailChrome`이 컴팩트에서 비활성이라는 것이 수치로
  확인된다(regular에서는 `y=172`로 달라진다). `isRegularWidthSplit`가 `.compact`에서
  false라는 주장이 실측과 일치하고, `#if os(iOS)` 분기를 다시 쓴 것이 컴팩트를 건드리지 않았다.
- 24/28번 트랙의 이중 셰브런 제거 로직도 무손상(문서 화면 두 번째 바는 `sidebar.left`,
  아웃라인 화면은 내비 바 1개).
- `Toggle Sidebar` 버튼이 컴팩트에는 존재하지 않는다(`all buttons`에 없음) — 의도대로다.

### 4. 3개 destination 빌드 — 통과

```
MarkdownViewer_iOS   / iPad Pro 13-inch (M5)   ** BUILD SUCCEEDED **
MarkdownViewer_iOS   / iPhone 17               ** BUILD SUCCEEDED **
MarkdownViewer_macOS / platform=macOS          ** BUILD SUCCEEDED **
```
Swift 경고 0건(로그의 `warning:` 3건은 전부 `appintentsmetadataprocessor`의
"No AppIntents.framework dependency found" — 툴체인 잡음).

### 5. Core 무변경 · 레이어 분리 규칙 — 통과

```
git show d219fa5 --stat            → MarkdownViewerCore/ 변경 0건
                                     (변경 파일은 ContentView.swift, 32_app_summary.md 2개뿐)
swift build --package-path MarkdownViewerCore                       Build complete! (1.77s)
grep -rn "import SwiftUI|import UIKit|import AppKit" MarkdownViewerCore/Sources/   → 0건
grep -rn "^import Markdown$" MarkdownViewer/                                       → 0건
```
경계면 대조: 이번 diff가 소비하는 Core 심볼은 `RenderBlock` / `OutlineItem` /
`MarkdownRenderer.render` / `MarkdownOutline.extract`뿐이고 호출부가 전혀 바뀌지 않았다
(diff는 `ContentView`의 뷰 계층·상태만 건드린다). 32번 요약의 "소비한 Core API: 없음"과 일치.

### 6. `xcodegen generate` 동기화 — 통과

`project.yml` 무변경이지만 직접 재실행 → 성공, 추적 파일 diff 0건(`.xcodeproj`는 gitignore).
`ContentView.swift`는 신규 파일이 아니라 기존 파일 수정이므로 `sources` 갱신 불필요.

### 7. iPad에서 문서 브라우저로 돌아가는 경로 유지 — 통과 (실측)

`.toolbar(.hidden, for: .navigationBar)`가 detail의 바를 통째로 내리므로, DocumentGroup의
"브라우저로 돌아가기" 경로까지 함께 사라져 사용자가 문서에 갇힐 위험이 있었다. 실측 결과
**갇히지 않는다** — 숨겨지는 것은 split view가 detail 위에 띄우던 바뿐이고, DocumentGroup
자신의 바는 별개로 남는다. 6개 상태 전부에서 확인:

```
control[0] (x=10.0 y=32.0 w=44.0 h=44.0) label="Back" id="BackButton"
navBar[0]  (x=0.0 y=32.0 w=1032.0 h=54.0) id="QA31"
```

31번 대조군에서는 detail 안에도 `BackButton`이 하나 더 있었고(`(270, 86, 44, 44)`),
이번에 사라진 것은 그 두 번째 쪽이다.

---

## 실패 (수정 필요)

### FAIL-1 · iPad에서 문서를 열면 사이드바가 더 이상 기본으로 보이지 않는다 (신규 회귀)

`MarkdownViewer/Views/ContentView.swift:30` (`columnVisibility` 초기값)
+ 호출부 `ContentView.swift:91-94`

**증상**: iPad Pro 13-inch에서 `QA31.md`를 열면 아웃라인 사이드바 없이 문서 1단만 나온다.
`ipad_00_fresh_open_SIDEBAR_HIDDEN.png`, `ipad_frames_band.txt` state 0:

```
--- state 0: freshly opened document, nothing touched ---
  all buttons (3): "Back", "QA31, Actions Menu", "Toggle Sidebar"
  sidebar marker "Files" absent -> SIDEBAR HIDDEN
  cells on screen: 0
```

**대조군으로 원인을 이 커밋에 특정했다.** 부모 커밋 `5bc388d`를 임시 worktree에서 빌드해
**같은 시뮬레이터·같은 문서·같은 드라이버로 연속 실행**한 결과
(`control_5bc388d_frames.txt`):

```
--- CONTROL (5bc388d): freshly opened document, nothing touched ---
  sidebar marker "Files" (x=18.0 y=146.0 w=112.0 h=32.0) -> SIDEBAR VISIBLE
  cells on screen: 10
  topmost detail text: "Markdown Viewer QA" (x=274.0 y=226.0 …)
```

즉 **이전에는 2단으로 열리던 것이 이번 커밋 이후 1단으로 열린다.** 이는 SPEC/`ref3.png`가
규정한 iPad 기본 레이아웃(좌 사이드바 + 우 렌더 페인)에 어긋나고, 아웃라인이 이 앱의 핵심
기능인 만큼 첫 화면에서 사라진 영향이 작지 않다.

**원인**: `NavigationSplitView`에 `columnVisibility` 바인딩을 **넘겼다는 사실 자체**가
SwiftUI의 자동 적응을 바꾼다. 값이 `.automatic`이어도 마찬가지다 — 바인딩이 없을 때
(`5bc388d`) regular width에서 두 컬럼으로 해소되던 것이, 바인딩이 붙으면 detail-only로
해소된다. `ContentView.swift:22-28`의 doc-comment는 정반대를 단정한다:

> `.automatic` … **must stay there** … that is the value under which
> `NavigationSplitView` does its own adaptation — two columns on macOS and
> regular-width iPad

이 문장은 실측으로 반증됐다. 같은 오해가 `toggleSidebar()`의 doc-comment
(`ContentView.swift:174-176`)에도 이어진다:

> `.automatic` counts as "showing" … **so the first tap hides.**

실제로는 첫 탭이 **연다**(state 0 숨김 → state 1 표시). 로직은 정상 동작하지만 서술이 틀렸다.

**수정 방법 — 검증 완료**: 초기값을 `.all`로 바꾸면 해소된다.

```swift
// ContentView.swift:30
@State private var columnVisibility: NavigationSplitViewVisibility = .all
```

이 한 줄만 바꿔 임시 worktree에서 빌드·설치·실행해 확인했다
(`fixcandidate_all_frames.txt`):

```
  sidebar marker "Files" (x=18.0 y=146.0 w=112.0 h=32.0) -> SIDEBAR VISIBLE
  cells on screen: 10
  topmost detail text: "Markdown Viewer QA" (x=274.0 y=172.0 …)   ← 172 = 밴드 유지됨
```

**2단 기본 레이아웃이 복구되면서 F-3 수정(불투명 밴드)은 그대로 살아 있다** — H1이 `y=172`로
`5bc388d`의 `226`이 아니다. 컴팩트에서는 `columnVisibility`가 무시되고
`preferredCompactColumn`이 지배하므로 iPhone 영향은 없다(위 통과 3의 근거와 동일).
수정 시 `ContentView.swift:22-28`과 `174-176`의 doc-comment도 함께 정정할 것.

### FAIL-2 · 사이드바가 열려 있을 때 동일 글리프 토글 2개가 8pt 간격으로 인접한다

`MarkdownViewer/Views/ContentView.swift:508-560` (`RegularDetailChrome`의 `band`)

`ipad_01_sidebar_visible_top.png`, 확대 `crop_duplicate_toggles.png`,
`ipad_frames_band.txt` state 1:

```
control[2] (x=191.5 y=90.0 w=54.5 h=36.0) label="Hide Sidebar"   ← 시스템, 사이드바 컬럼 소유
control[6] (x=254.0 y=88.0 w=44.0 h=44.0) label="Toggle Sidebar" ← 이번에 추가, detail 소유
```

두 컨트롤은 **8pt 떨어져 나란히 있고, 같은 `sidebar.left` 글리프이며, 누르면 둘 다 사이드바를
숨긴다.** 확대 이미지에서 사실상 구분되지 않는다.

32번 요약(및 `RegularDetailChrome`의 doc-comment)은 이 수정의 근거로
"**They are redundant.** Both put the sidebar back, side by side, 52pt apart"를 들며 두
컨트롤을 하나로 합쳤다고 서술한다. 실제로 합쳐진 것은 **detail 컬럼이 갖고 있던 두 개**
(back 셰브런 + "Show Sidebar")이고, 사이드바 컬럼 자신의 시스템 토글은 그대로 남아 있다.
그 결과 사이드바가 열린 상태에서는 중복이 **해소된 게 아니라 형태만 바뀌었다** —
이전에는 "셰브런 + 토글"(서로 다른 글리프, 서로 다른 동작)이었고 지금은 "토글 + 토글"
(같은 글리프, 같은 동작)이다.

이는 이 프로젝트가 이미 결함으로 판정한 패턴이다 — `CompactDetailChrome`의 doc-comment
(`ContentView.swift:424-426`)가 컴팩트에서 셰브런 2개를 없앤 근거로 든 문장이 그대로 적용된다:

> Two identical glyphs pointing at different places read as a rendering bug rather
> than as two controls.

여기서는 심지어 가리키는 곳조차 같다.

**수정 방법** (택1):

1. 사이드바가 보이는 동안에는 자체 버튼을 숨긴다 — 어차피 시스템 토글이 같은 일을 하고,
   자체 버튼이 반드시 필요한 상황은 사이드바가 *닫혀 있을 때*(시스템 토글이 사라진 상태)뿐이다.
   `RegularDetailChrome`에 현재 `columnVisibility`를 넘겨 `.detailOnly`일 때만 버튼을 그리고,
   밴드(불투명 배경)는 두 경우 모두 유지한다 — 밴드가 F-3 수정의 본체이므로 버튼과 함께
   사라지면 안 된다.
2. 또는 사이드바 컬럼 쪽 시스템 토글을 `.toolbar(.hidden, for: .navigationBar)`로 마저 내리고
   자체 버튼 하나만 남긴다. 단 이 경우 사이드바 컬럼의 다른 툴바 아이템까지 함께 내려가므로
   `CompactSidebarChrome`이 이미 겪은 부작용을 재확인해야 한다.

FAIL-1의 `.all` 수정을 적용하면 **앱을 열자마자 이 중복이 보이게 되므로**, 두 항목은 함께
처리하는 것이 좋다.

---

## 미검증 (환경 제약)

### macOS 실행 시 사이드바 기본 표시 여부 — **FAIL-1과 같은 위험이 있으나 측정 못 함**

이번 라운드에서 가장 중요한 미검증 항목이다. 31번 QA는 macOS 무영향을 "`isRegularWidthSplit`가
`#if os(iOS)` 밖에서 `false`라 조건부 컴파일 시점에 no-op"이라는 구조적 근거로 판정했고,
그 논리는 `RegularDetailChrome`에 대해서는 이번에도 유효하다(`ContentView.swift:520-530`의
`#else content #endif`).

**그러나 그 논리가 `columnVisibility`에는 적용되지 않는다.** 이 바인딩은 `#if` 밖에 있고
(`ContentView.swift:30`, `91-94`) macOS 빌드에도 그대로 컴파일된다. FAIL-1에서 확인했듯
회귀의 원인은 "바인딩에 무엇을 쓰느냐"가 아니라 **"바인딩이 존재하느냐"** 이므로,
"macOS에서는 아무도 이 값에 쓰지 않는다"(32번 요약)는 것은 안전의 근거가 되지 못한다.
macOS도 사이드바가 숨겨진 채 열릴 가능성이 있고, macOS에는 이를 되돌릴 자체 버튼조차 없다
(`isRegularWidthSplit == false`라 `RegularDetailChrome`이 no-op).

측정 시도와 실패 사유:
- `xcodebuild test`로 macOS XCUITest 실행 → `The test runner failed to initialize for UI
  testing. (Underlying Error: Timed out while enabling automation mode.)` — 이 환경의
  터미널에 UI 자동화 권한이 없다.
- `screencapture -l <windowid>` → `could not create image from window` (31번과 동일).
  전체 화면 캡처(`screencapture -D 1`)는 성공하지만 **MarkdownViewer 창이 화면에 올라오지
  않는다** — `open -a`로 실행하면 프로세스는 뜨는데(`pgrep` 확인) 창이 전면에 나타나지 않아
  캡처에 잡히지 않는다.

**따라서 "macOS 무영향"을 이번 라운드에서는 주장할 수 없다.** FAIL-1을 `.all`로 고치면
macOS에서도 두 컬럼이 기본이 되므로 이 위험까지 함께 닫힌다 — 그것이 `.all`을 권하는
두 번째 이유다. 사람 손이 닿는 환경에서 macOS 앱을 한 번 열어 확인해 주는 것이 확실하다.

### 큰 iPhone 가로 방향(regular 폭)

`isRegularWidthSplit`가 true가 되어 `RegularDetailChrome`이 적용되는 경로. 시뮬레이터 회전
조작이 `simctl`/XCUITest 조합으로 안정적으로 재현되지 않아 이번에도 측정하지 못했다
(31번과 동일). F-3 수정과 FAIL-1 모두 regular 폭 전반의 동작이므로 **이 경로도 같은 결과를
보일 것으로 예상**되나 실측은 없다.

---

## 참고 (범위 밖, 이번 변경과 무관)

**iPhone 컴팩트에서는 F-3와 같은 종류의 비침이 여전히 남아 있다 — 다만 선행 상태다.**
`crop_iphone_topband_preexisting.png`를 보면 `Chapter 3 — Tables`가 `Outline` 버튼 뒤로,
코드 블록 텍스트가 상태 바 뒤로 비쳐 보인다. 컴팩트의 두 내비 바는 시스템 머티리얼(블러)이라
스크롤된 본문이 그대로 읽힌다.

이번 커밋의 회귀가 **아니다** — `5bc388d` 대조군에서 프레임 3건 겹침이 완전히 동일하게
재현된다(`control_5bc388d_iphone_frames.txt`). 31번 QA가 컴팩트의 *스크롤된* 상태를 측정하지
않아 드러나지 않았을 뿐이다. `RegularDetailChrome`이 regular 폭에서 해결한 문제와 정확히
같은 문제이므로, 향후 별도 트랙에서 컴팩트에도 같은 처방(불투명 배경)을 적용할지 판단할 만하다.
이번 판정에는 포함하지 않는다.

`DocumentTitleMenuSuppression`이 적용됐음에도 `"QA31, Actions Menu"` 버튼 자체는 접근성
트리에 남아 있다(iPad `(66, 43.5, 43, 21)`, iPhone `(72, 73.7, 42.7, 20.7)`). 메뉴 내용이
비었을 뿐 컨트롤은 존재한다. 28번 트랙 소관이고 두 커밋에서 동일하므로 이번 회귀가 아니다.

---

## 오케스트레이터에게 권고

1. **F-3은 종결 가능** — `CLAUDE.md`의 "What's not built yet"에서 iPad back 버튼 겹침 항목을
   해결로 갱신해도 된다. 근거는 `32_screenshots/pixel_bleedthrough.txt`.
2. **FAIL-1 + FAIL-2를 한 트랙으로 묶어 swiftui-app-engineer에 넘길 것.** FAIL-1은 한 줄
   (`.automatic` → `.all`)이고 이미 실행 검증까지 끝났으며, 이를 적용하는 순간 FAIL-2(중복
   토글)가 앱 첫 화면에 노출되므로 따로 고치면 두 번 일하게 된다. 함께 `ContentView.swift:22-28`
   / `174-176`의 반증된 doc-comment도 정정.
3. **재QA는 이번 절차를 그대로 재사용**하되 두 가지를 유지할 것: (a) 판정은 프레임 교집합이
   아니라 `pixel_bleedthrough.txt` 방식의 휘도 측정으로 — 불투명 크롬에서는 프레임 겹침이
   정상적으로 남는다. (b) "이 커밋이 바꾼 것"을 주장할 때는 부모 커밋 대조군을 함께 돌릴 것 —
   이번 FAIL-1과 "참고"의 iPhone 비침을 가른 것이 대조군이었다.
4. **macOS는 사람 확인이 필요하다** — 이 환경에서는 UI 자동화·창 캡처가 모두 막혀 있다.
   `.all` 수정을 적용하면 위험이 닫히므로, 최소한 수정 후 한 번 열어보는 것으로 충분하다.
