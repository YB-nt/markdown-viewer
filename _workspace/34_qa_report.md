# 34 — QA 리포트 (`ae27a28` 검증: 32번 FAIL-1 / FAIL-2 수정)

> **결론: FAIL-1 해소 · FAIL-2 해소 · F-3 회귀 없음. 실패 항목 0건.**
>
> - **FAIL-1 (iPad 2단 기본 레이아웃) — 통과.** 문서를 열면 사이드바가 보인다
>   (`cells on screen: 10`, `Files` 마커 존재). 부모 커밋 `d219fa5`를 같은 시뮬레이터·같은
>   드라이버로 대조 실행하면 같은 지점에서 `cells: 0` / `Files` 부재로 회귀가 그대로
>   재현되므로, 바뀐 것이 이 커밋임이 측정으로 확정된다.
> - **FAIL-2 (중복 토글) — 통과.** iPad 9개 상태 전부에서 사이드바 토글이 **정확히 1개**다
>   (사이드바 표시 시 시스템 `Hide Sidebar`, 숨김 시 밴드의 `Toggle Sidebar`). 대조군은
>   사이드바가 보이는 4개 상태 전부에서 **2개, 간격 8.0pt**로 재현된다.
> - **F-3 (스크롤 본문 비침) — 회귀 없음.** 32번의 휘도 실측 방식으로 재측정: 사이드바
>   숨김·표시 **양쪽 모두** 밴드 영역이 배경과 완전히 동일한 단색(휘도 39, 밝은 픽셀 0.0%).
>
> **추가로, 32번이 "미검증 · 사람 확인 필요"로 남긴 macOS 항목을 이번에 실측으로 닫았다.**
> 접근성 API(`AXIsProcessTrusted() == true`)로 창 트리를 읽고 창을 주 디스플레이로 옮겨
> `screencapture`까지 성공시켰다. macOS는 `ae27a28`에서 2단 + 토글 1개로 정상이며,
> **대조군 `d219fa5`도 이미 2단이었다** — 즉 FAIL-1은 iPad 전용이었고, 32번이 우려한
> "macOS도 사이드바가 숨겨진 채 열릴 가능성"은 실측으로 **반증**됐다.

## 검증 환경

```
검증 대상 커밋   ae27a28 (main, 메인 워킹트리 격리 없음 — 저장소 파일 무변경)
대조군 커밋      d219fa5 (임시 detached worktree에서 빌드, 검증 후 제거)
xcodebuild       26.6 (17F113)
iPhone 17            E2524D52-4CA6-42A7-B861-FB2112738683  (402x874 pt)
iPad Pro 13-inch(M5) D68E64E4-7749-4371-9114-A270B07761AF  (1032x1376 pt)
문서             QA31.md (두 시뮬레이터에 이미 존재, 헤딩 10개)
```

**독립성**: 33번 App 트랙의 산출물을 재사용하지 않고 QA용 XCUITest 드라이버를 새로
작성했다(스크래치패드 `QA34Driver/`). 프레임은 라이브 쿼리가 아니라 상태별
`XCUIElementSnapshot` 트리를 통째로 떠서 읽으므로 한 상태가 하나의 일관된 그림이다.
`xcodegen generate`도 직접 재실행했다. 저장소 파일은 이 리포트와 `34_screenshots/` 외
무변경(`git status` 확인).

**32번의 방법론 교훈 2가지를 그대로 승계했다**:

1. **판정은 픽셀 휘도로.** 불투명 크롬에서는 접근성 프레임 교집합이 정상적으로 남는다 —
   실제로 이번에도 사이드바 숨김 상태의 `OVERLAP COUNT`는 5건이다. 이 숫자로 판정하면
   오판이므로, 컨트롤 글리프를 제외한 직사각형의 휘도로 판정했다.
2. **대조군 동시 실행.** 부모 커밋 `d219fa5`를 임시 worktree에서 빌드해 같은 시뮬레이터에
   설치하고 같은 드라이버를 돌렸다. iPad·iPhone·macOS 3종 모두 대조군을 실행했다.

**측정 사각형에서 컨트롤 글리프를 제외한 방법** (이전 시도가 혼선을 겪었다고 지적된 부분):

- *사이드바 숨김* 상태 — 32번이 쓴 사각형을 그대로 재사용했다. 접근성 프레임이 텍스트가
  같은 자리에 떨어졌음을 확인해 준다(`bandText[8]` Level-4 heading `y=62..80`,
  `bandText[9]` `1.2 Lists` `x=24..98 y=106..130`). 그 열의 유일한 컨트롤은
  `Toggle Sidebar (x=4..48)` 하나뿐이고, 측정 사각형은 `x=50..98` / `x=120..420`이라
  글리프를 포함하지 않는다.
- *사이드바 표시* 상태 — **이번 라운드에 새로 필요해진 측정이다**(밴드가 버튼 없이 그려지는
  분기가 새로 생겼으므로). 이 상태에서는 화면의 모든 컨트롤이 `x<246`이고 detail 컬럼이
  `x=250`에서 시작하므로, `x>=274` 사각형은 **글리프를 아예 포함할 수 없다.**

**산출물 색인** (`_workspace/34_screenshots/`)

| 파일 | 내용 |
|------|------|
| `pixel_bleedthrough.txt` | **F-3 최종 판정 근거** — 사이드바 숨김/표시 양쪽 휘도 실측 |
| `ipad_frames.txt` | iPad 전체 프레임 로그(state 0~8, 토글 7회) |
| `control_d219fa5_ipad_frames.txt` | **대조군** — 부모 커밋 iPad 동일 시퀀스 |
| `control_d219fa5_iphone_frames.txt` | 대조군 — 부모 커밋 iPhone 전체 |
| `iphone_frames.txt` | iPhone 프레임 로그 |
| `ipad_00_fresh_open_SIDEBAR_VISIBLE.png` | **FAIL-1 해소** — 문서를 연 직후 2단 |
| `control_d219fa5_ipad_00_fresh_open_SIDEBAR_HIDDEN.png` | **대조군** — 같은 시점 1단 |
| `control_d219fa5_ipad_02_DUPLICATE_TOGGLES.png` | **대조군** — 토글 2개가 8pt 간격 |
| `ipad_01_jump_ch4_sidebar_visible.png` | 아웃라인 점프 후, 사이드바 표시 |
| `ipad_02_jump_ch4_sidebar_hidden.png` | 아웃라인 점프 후, 사이드바 숨김 (F-3 최악 케이스) |
| `ipad_03_toggled_back_visible.png` | 토글 왕복 — 다시 표시, 토글 1개 |
| `iphone_00/01/02_*.png` | iPhone 컴팩트 문서/아웃라인/점프 후 |
| `macos_ae27a28_window.png` | **macOS 실측** — 2단 + 토글 1개 |
| `macos_control_d219fa5_window.png` | **macOS 대조군** — 부모 커밋도 2단 |
| `macos_ax_trees.txt` | 두 macOS 빌드의 접근성 트리(마커 + 구조) |

---

## 통과

### 1. FAIL-1 · iPad 2단 기본 레이아웃 복구 — 통과 (대조군 실측)

`MarkdownViewer/Views/ContentView.swift:30` (`columnVisibility = .all`)

**대상 커밋** (`ipad_frames.txt` state 0, `ipad_00_fresh_open_SIDEBAR_VISIBLE.png`):

```
--- state 0: freshly opened document, nothing touched ---
  sidebar marker "Files" (x=18.0 y=146.0 w=112.0 h=32.0 maxY=178.0) -> SIDEBAR VISIBLE
  cells on screen: 10
  topmost detail text: "Markdown Viewer QA" (x=274.0 y=172.0 w=297.0 h=38.5 maxY=210.5)
  all buttons (15): "Back", "QA31, Actions Menu", "Hide Sidebar", "Files", "Outline",
                    "Collapse section" x10
```

**대조군** `d219fa5` (`control_d219fa5_ipad_frames.txt` state 0):

```
  sidebar marker "Files" absent -> SIDEBAR HIDDEN
  cells on screen: 0
  topmost detail text: "Markdown Viewer QA" (x=24.0 y=172.0 w=297.0 h=38.5 maxY=210.5)
  SIDEBAR-TOGGLE INVENTORY: own("Toggle Sidebar")=1 system=0 total=1
```

32번이 보고한 회귀가 대조군에서 독립적으로 재현되고, 대상 커밋에서 사라진다.
`ref3.png` / SPEC의 iPad 기본 레이아웃(좌 사이드바 + 우 렌더 페인)이 복구됐다.

**F-3 수정이 함께 살아 있다**: H1의 `y=172`가 두 커밋에서 동일하다(31번 이전의 `226`이
아님). 즉 `.all`로 되돌린 것이 밴드를 없애지 않았다 — 바뀐 것은 detail 컬럼의 시작
`x` 좌표(24 → 274)뿐이다.

### 2. FAIL-2 · 중복 사이드바 토글 제거 — 통과 (대조군 실측)

`ContentView.swift:516` (`isSidebarHidden` 파라미터) + 호출부 `:124` + `band` `:550`

드라이버가 매 상태마다 사이드바를 토글하는 컨트롤을 전수 집계한다
(`own` = 밴드의 `"Toggle Sidebar"`, `system` = 사이드바 컬럼의 `"Hide/Show Sidebar"`).

**대상 커밋 — 9개 상태 전부 `total=1`**, 즉 둘 다 뜨는 상태도 둘 다 없는 상태도 없다:

| state | 사이드바 | own | system | total |
|-------|---------|-----|--------|-------|
| 0 (최초 오픈) | VISIBLE | 0 | 1 | **1** |
| 1 (Ch.4 점프) | VISIBLE | 0 | 1 | **1** |
| 2 (토글 1회)  | HIDDEN  | 1 | 0 | **1** |
| 3 (토글 2회)  | VISIBLE | 0 | 1 | **1** |
| 4 (토글 3회)  | HIDDEN  | 1 | 0 | **1** |
| 5 (토글 4회)  | VISIBLE | 0 | 1 | **1** |
| 6 (토글 5회)  | HIDDEN  | 1 | 0 | **1** |
| 7 (토글 6회)  | VISIBLE | 0 | 1 | **1** |
| 8 (토글 7회)  | HIDDEN  | 1 | 0 | **1** |

**대조군 `d219fa5` — 사이드바가 보이는 4개 상태(2·4·6·8) 전부에서 32번이 보고한 그대로**:

```
  SIDEBAR-TOGGLE INVENTORY: own("Toggle Sidebar")=1 system("Hide/Show Sidebar")=1 total=2
    own    (x=254.0 y=88.0 w=44.0 h=44.0) label="Toggle Sidebar"
    system (x=191.5 y=90.0 w=54.5 h=36.0) label="Hide Sidebar"
    *** TWO SIDEBAR TOGGLES ON SCREEN, horizontal gap = 8.0pt
```

`control_d219fa5_ipad_02_DUPLICATE_TOGGLES.png` vs
`ipad_03_toggled_back_visible.png`로 육안 대조도 된다.

**밴드는 버튼과 함께 사라지지 않았다** — 수정의 본체가 밴드라는 점이 지켜졌다.
아래 4번(픽셀 실측)이 근거다.

### 3. 사이드바 show/hide 왕복 시 버튼 전환 — 통과 (7회 연속 실측)

요청 기준(5회 이상)을 넘겨 **연속 7회** 토글했고 7회 모두 의도대로 동작했다. 양방향
핸드오프가 모두 성립한다: 탭 → 사이드바 사라짐 + 밴드 버튼 나타남, 재탭 → 사이드바
나타남 + 밴드 버튼 사라짐. 버튼 프레임도 상태를 따라 움직인다
(숨김 `(4, 88, 44, 44)` ↔ 표시 시 밴드 버튼 없음). 탭이 무시되거나 상태가 어긋난 경우는
없었다.

**이번 수정이 실제로 의존하는 계약을 실측으로 확인했다.** `isSidebarHidden`는
`columnVisibility == .detailOnly`로 계산되므로(`ContentView.swift:124`), 사용자가
**시스템** `"Hide Sidebar"`를 눌렀을 때 SwiftUI가 이 바인딩에 정확히 `.detailOnly`를
써 주어야만 밴드 버튼이 나타난다. 다른 케이스를 쓰면 사이드바도 없고 버튼도 없는
막다른 상태가 된다 — 코드 리뷰로는 확정할 수 없는 지점이다.

state 1(사이드바 표시) → 드라이버가 **시스템 `Hide Sidebar`를 탭** → state 2에서
`own=1`. 즉 SwiftUI가 `.detailOnly`를 정확히 써 준다. `toggleSidebar()`의 갱신된
doc-comment("SwiftUI가 사이드바 컬럼 자신의 토글에서 값을 써 준다")가 실측과 일치한다.

### 4. F-3 · 스크롤 본문 비침 회귀 없음 — 통과 (픽셀 휘도 실측)

**먼저, 프레임 교집합만 보면 이번에도 "실패"로 보인다** — 32번과 같은 이유로 그 판정은
틀렸다. 사이드바 숨김 상태의 state 2/4/6/8은 매번 `OVERLAP COUNT: 5`를 보고한다:

```
    bandText[7] (x=24.0 y=29.5 ...) "1.1.1 Third level"
      *** OVERLAP bandText[7] x control[0] "Back"
    bandText[9] (x=24.0 y=106.0 ...) "1.2 Lists"
      *** OVERLAP bandText[9] x control[2] "Toggle Sidebar"
```

스크롤 뷰가 full-bleed인 한 불투명 크롬 아래로 프레임은 남는다 — 남아야 정상이다.

**픽셀 실측** (전문 `pixel_bleedthrough.txt`, `theme.background` = 39):

```
                                                    max  mean  밝은 픽셀(>90)
사이드바 숨김  "Level-4 heading" 행 (x120..420,y62..80)   64  39.0   0/21600 (0.0%)
              "1.2 Lists" 행       (x50..98, y106..130)  39  39.0   0/4608  (0.0%)
              blank 대조 영역      (x600..900,y40..80)    39  39.0   0/48000 (0.0%)
사이드바 표시  "1.1.1 Third level" 행 (x274..395,y29..50)  39  39.0   0/10164 (0.0%)
              "Level-4 heading" 행   (x274..675,y62..80)  39  39.0   0/28872 (0.0%)
              "1.2 Lists" 행       (x274..350,y106..130)  39  39.0   0/7296  (0.0%)
              blank 대조 영역      (x700..1000,y40..80)   39  39.0   0/48000 (0.0%)
```

모든 사각형이 빈 배경 영역과 최댓값·최솟값·평균이 완전히 동일하다 — 그 자리에 아무것도
그려지지 않는다. 참고로 31번은 같은 `"1.2 Lists"` 사각형에서 `max=246` / 밝은 픽셀 3.9%
(육안으로 읽히는 수준)를 측정했다.

**요청받은 핵심 확인 지점**: 이번 커밋이 버튼 유무 분기를 새로 넣었으므로 *사이드바가
보이는* 상태의 밴드를 새로 측정해야 했다. 그 상태에서도 flat 39다 — 버튼을 숨기는
`if isSidebarHidden` 분기가 밴드의 불투명 배경까지 지우지는 않았다는 뜻이고,
33번 요약의 "밴드는 유지"라는 주장이 실측으로 확인된다.

### 5. iPhone 17 컴팩트 폭 회귀 없음 — 통과 (대조군 프레임 완전 일치)

`CompactDetailChrome` 경로가 이번 diff와 무관하다는 주장을, 같은 드라이버를 두 커밋에
각각 돌려 확인했다. **두 로그가 파일 브라우저의 파일 타임스탬프 한 줄을 빼면
완전히 동일하다**(`diff iphone_frames.txt control_d219fa5_iphone_frames.txt`):

```
2c2
<   candidate[0] (...) label="QA31, md, 11:17 AM, 2 KB"
---
>   candidate[0] (...) label="QA31, md, 7:47 AM, 2 KB"
```

주요 수치도 32번의 컴팩트 측정과 그대로 일치한다:

```
app.frame w=402.0 h=874.0                          ← compact
문서 화면 navigation bars: 2
  "Back"    (x=16.0 y= 62.0 w=44.0 h=44.0)         ← 브라우저로
  "Outline" (x=20.0 y=120.0 w=36.0 h=36.0)         ← sidebar.left, 셰브런 아님
H1 "Markdown Viewer QA" (x=24.0 y=208.0 ...)       ← regular(172)과 다름 = 밴드 비활성
아웃라인 화면 navigation bars: 1                    ← CompactSidebarChrome 정상
SIDEBAR-TOGGLE INVENTORY: own=0 system=0 total=0   ← 컴팩트에는 둘 다 없음(의도대로)
```

`isRegularWidthSplit`가 컴팩트에서 false이므로 `RegularDetailChrome`의 새 파라미터가
컴팩트를 건드리지 않는다는 것이 수치로 확인된다.

### 6. macOS — 통과 (32번의 "미검증" 항목을 이번에 실측으로 닫음)

32번은 UI 자동화 실패 + 창 캡처 실패로 macOS를 측정하지 못했고, 특히 `columnVisibility`
바인딩이 `#if` 밖이라 **macOS도 1단으로 열릴 위험**이 있다고 경고했다. 이번에 다음 경로로
실제 측정에 성공했다:

1. `AXIsProcessTrusted()` → `true` (접근성 API 사용 가능. `System Events` 경유
   AppleScript는 여전히 빈 값을 반환하지만, 직접 `AXUIElement` API는 동작한다)
2. 창이 주 디스플레이 밖(`x=3115`)에 열려 캡처에 안 잡히던 것이 32번의 실패 원인이었다 —
   `AXUIElementSetAttributeValue(kAXPositionAttribute)`로 `(100,100)` 1200x800으로
   옮기자 `screencapture -x -l <windowid>`가 성공했다.

**결과 — `ae27a28`** (`macos_ae27a28_window.png`, `macos_ax_trees.txt`):

```
AXWindow/AXStandardWindow (x=100 y=100 w=1200 h=800) "QA31.md"
  AXSplitGroup (w=1200)
   AXGroup/AXHostingView (x=108 w=240)        ← 사이드바 컬럼, 존재함
    AXRadioGroup "Sidebar" [ "Files", "Outline" ]
    AXOutline "Sidebar"  → AXRow x10 (Markdown Viewer QA … 4.1 Last leaf)
   AXSplitter (x=348)
   AXGroup/AXHostingView → AXScrollArea (x=348 w=952)   ← detail 컬럼
  MARKER "Hide Sidebar" as AXButton (x=301 y=100 w=47 h=52)   ← 토글 1개뿐
  MARKER "Toggle Sidebar" → 없음                                ← RegularDetailChrome no-op
```

**2단이 기본이고, 사이드바 토글은 창 툴바의 시스템 버튼 1개뿐이며, 다크 팔레트가 적용된다.**
`isRegularWidthSplit`가 macOS에서 false라 `RegularDetailChrome`이 no-op이라는 구조적
주장이 접근성 트리로 확인된다(`"Toggle Sidebar"` 부재).

**그리고 대조군 `d219fa5`도 이미 2단이었다** (`macos_control_d219fa5_window.png`,
같은 트리 124노드, 마커 동일, `"Hide Sidebar"` 1개). 두 빌드가 동시에 뜨지 않도록
대상 앱을 종료하고 `pgrep`로 실행 중인 바이너리 경로가 대조군 하나뿐임을 확인한 뒤
측정했다.

**따라서 32번이 우려한 macOS 위험은 실제로 존재하지 않았다** — FAIL-1은 iPad regular
width 전용 회귀였다. 32번의 권고 4("사람이 한 번 열어 확인")는 이제 불필요하다.

### 7. 3개 destination 빌드 — 통과

```
MarkdownViewer_iOS   / iPad Pro 13-inch (M5)   ** BUILD SUCCEEDED **
MarkdownViewer_iOS   / iPhone 17               ** BUILD SUCCEEDED **
MarkdownViewer_macOS / platform=macOS          ** BUILD SUCCEEDED **
```

### 8. Core 무변경 · 레이어 분리 규칙 · 경계면 — 통과

```
git show ae27a28 --stat -- MarkdownViewerCore project.yml   → 변경 0건
swift build --package-path MarkdownViewerCore               Build complete!
swift test  --package-path MarkdownViewerCore               Executed 46 tests, 0 failures
grep -rn "import SwiftUI|import UIKit|import AppKit" MarkdownViewerCore/Sources/   → 0건
grep -rn "^import Markdown$" MarkdownViewer/                                       → 0건
xcodegen generate                                           → 성공, 추적 파일 diff 0건
```

경계면 대조("양쪽 동시 읽기"): `ContentView.swift`가 소비하는 Core 심볼은
`RenderBlock`(:38) / `OutlineItem`(:42) / `MarkdownRenderer.render`(:194) /
`MarkdownOutline.extract`(:195) 네 개뿐이고, 넷 다 Core에 `public`으로 존재하며
(`MarkdownRenderer.swift`, `RenderTree.swift`, `MarkdownOutline.swift`) 이번 diff는
호출부를 전혀 건드리지 않았다 — 변경 범위는 `ContentView`의 뷰 상태와
`RegularDetailChrome`의 파라미터뿐. 33번 요약의 "소비한 Core API: 없음"과 일치한다.
`ContentView.swift`는 신규 파일이 아니므로 `project.yml`의 `sources` 갱신도 불필요하다.

---

## 실패 (수정 필요)

**없음.** FAIL-1 / FAIL-2 / F-3 세 항목 모두 통과했고, 이번 라운드에서 새로 발견된
회귀도 없다.

---

## 미검증 (환경 제약 / 범위)

### 1. 큰 iPhone 가로 방향(regular 폭)

`isRegularWidthSplit`가 true가 되어 `RegularDetailChrome`이 적용되는 또 하나의 경로.
시뮬레이터 회전이 `simctl`/XCUITest 조합으로 안정적으로 재현되지 않아 31·32번에 이어
이번에도 측정하지 못했다. FAIL-2 수정과 F-3 모두 regular 폭 전반의 동작이므로 iPad와
같은 결과가 예상되나 실측은 없다.

### 2. 토글 전환의 애니메이션 품질 (33번 요약이 확인을 권한 항목)

버튼이 나타났다 사라지는 **전환이 시각적으로 튀지 않는지**는 판정하지 않았다. 드라이버는
각 탭 후 2초 대기해 **정착된 상태**만 캡처하므로, 중간 프레임(밴드 버튼의 fade와 컬럼
슬라이드의 타이밍 어긋남 등)은 이 측정에 잡히지 않는다. 정착 상태의 정합성은 7회 왕복
전부 정상이다(통과 3). xcresult에 화면 녹화 mp4가 남아 있으나 프레임 단위 분석은 하지
않았다 — 사람 눈으로 한 번 보는 것이 가장 확실한 항목이다.

### 3. macOS에서 사이드바 토글을 실제로 눌러 본 왕복 동작

macOS는 **기본 상태**(2단 + 토글 1개)만 실측했고, 툴바 토글을 `AXPress`로 눌러 본 왕복은
하지 않았다. 다만 macOS에서는 `isRegularWidthSplit == false`라 `RegularDetailChrome`이
조건부 컴파일 시점에 no-op이고, 접근성 트리에 `"Toggle Sidebar"`가 아예 없음을 확인했으므로
(통과 6) **FAIL-2가 다루는 "두 버튼" 상황 자체가 macOS에는 성립하지 않는다.** 위험도는
낮다고 판단한다.

---

## 참고 (범위 밖, 이번 변경과 무관)

**iPhone 컴팩트의 비침은 여전히 남아 있다 — 선행 상태.** 점프 후
`OVERLAP COUNT: 3`(`"A fenced block…"` x `Back`, `"Chapter 3 — Tables"` /
`"A plain GFM table…"` x `Outline`)이 대상 커밋과 대조군에서 **완전히 동일**하다. 컴팩트의
두 내비 바는 시스템 머티리얼(블러)이라 스크롤된 본문이 그대로 읽힌다. 32번이 이미
"향후 별도 트랙에서 컴팩트에도 같은 처방(불투명 배경)을 적용할지 판단할 만하다"고 남긴
항목이며, 이번 판정에는 포함하지 않는다.

**`"QA31, Actions Menu"` 버튼은 접근성 트리에 계속 남아 있다**(iPad `(66, 43.5, 43, 21)`,
iPhone `(72, 73.7, 42.7, 20.7)`). `DocumentTitleMenuSuppression`이 메뉴 내용을 비웠을 뿐
컨트롤 자체는 존재한다. 28번 트랙 소관이고 두 커밋에서 동일하므로 이번 회귀가 아니다.

**정리 작업 1건**: 이전에 stall된 QA 시도가 남긴 detached worktree
(`scratchpad/r34/control-d219fa5`, `d219fa5`)가 `git worktree list`에 등록된 채 남아
있었다. 고유한 산출물이 없는 순수 체크아웃임을 확인하고 `git worktree remove --force`
+ `git worktree prune`로 정리했다. 이번 라운드에서 내가 만든 대조군 worktree도 검증 후
제거했다. 현재 `git worktree list`는 메인 워킹트리 하나뿐이다.

---

## 오케스트레이터에게 권고

1. **`ae27a28`은 종결 가능.** FAIL-1 / FAIL-2 / F-3 모두 통과이고 신규 회귀 없음.
   `CLAUDE.md`의 "What's not built yet"에서 **iPad 관련 잔여 항목(플로팅 back 버튼이
   헤딩과 겹침)을 해결로 갱신**해도 된다. 근거는 `34_screenshots/pixel_bleedthrough.txt`와
   `ipad_frames.txt`.
2. **32번이 남긴 macOS "사람 확인 필요" 항목은 삭제해도 된다** — 이번에 접근성 API +
   창 이동 후 `screencapture`로 실측했고, 대조군까지 돌려 macOS는 애초에 영향받지 않았음을
   확인했다. 이 경로(`AXUIElementSetAttributeValue`로 창을 주 디스플레이로 옮긴 뒤 캡처)는
   앞으로 macOS 검증에 재사용할 수 있다 — 이 환경에서 macOS UI를 측정하는 방법이 없다는
   31·32번의 전제는 더 이상 사실이 아니다.
3. **남은 두 항목은 별도 트랙으로 분리할 만하다**: (a) 큰 iPhone 가로(regular 폭) 미측정,
   (b) iPhone 컴팩트의 선행 비침(불투명 밴드를 컴팩트에도 적용할지). 둘 다 이번 커밋의
   결함이 아니다.
