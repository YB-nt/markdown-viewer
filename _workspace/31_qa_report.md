# 31 — QA 리포트 (F-2 다크 크롬 / F-3 iPad back 버튼 겹침)

> **결론: F-2 통과 / F-3 실패.** F-2(다크 크롬)는 실행 화면으로 해소를 확인했다.
> F-3(iPad back 버튼 겹침)은 **해결되지 않았다** — 48pt `safeAreaInset`이 정지 상태만
> 개선했고, 문서를 스크롤한 순간 22번 리포트가 지적한 겹침이 그대로 재현된다(FAIL-1, 프레임 실측).

## 검증 환경

```
검증 대상 커밋   5bc388d (main, 워킹트리 격리 없음)
xcodebuild       26.6 (17F113) / iOS SDK 26.5 (23F81a)
iPhone 17            E2524D52-4CA6-42A7-B861-FB2112738683  (402x874 pt)
iPad Pro 13-inch(M5) D68E64E4-7749-4371-9114-A270B07761AF  (1032x1376 pt)
```

**독립성**: 30번 App 에이전트의 산출물을 재사용하지 않고, QA용 XCUITest 드라이버
(`scratchpad/QA31Driver/`, `XCUIApplication(bundleIdentifier:)`로 설치된 앱 구동)를 새로
작성했다. 프레임은 라이브 쿼리가 아니라 상태별 `XCUIElementSnapshot` 트리를 통째로 떠서
읽는다(트리가 움직이는 동안 `allElementsBoundByIndex` 순회가 throw하는 것을 피하기 위함).
`xcodegen generate`도 직접 재실행했다. 저장소 파일은 이 리포트와 `31_screenshots/` 외에 무변경.

**산출물 색인** (`_workspace/31_screenshots/`)

| 파일 | 내용 |
|------|------|
| `ipad_01_launch_browser.png` | F-2: 문서 브라우저 + 상태 바 다크(흰 글리프) |
| `ipad_03_after_open.png` | F-2: 문서 화면, 내비 타이틀 흰색 / 사이드바 표시 |
| `ipad_04_sidebar_collapsed.png` | 사이드바 collapse, 문서 최상단 (겹침 없음) |
| `ipad_07_collapsed_top.png` | 같은 상태 재확인 |
| `ipad_08_jump_ch4_sidebar_visible.png` | **FAIL-1**: 아웃라인 점프 후, 사이드바 표시 |
| `ipad_09_jump_ch4_collapsed.png` | **FAIL-1**: 아웃라인 점프 후, 사이드바 collapse |
| `crop_topband_sidebar_visible.png` | FAIL-1 확대 — back 버튼이 `1.2 Lists`를 가림 |
| `crop_topband.png` | FAIL-1 확대 — 두 컨트롤이 `1.2 Lists` 양쪽을 가림 |
| `ipad_frames_band.txt` | iPad 전체 프레임 로그(밴드 텍스트 × 컨트롤 교집합 포함) |
| `ipad_frames_jump.txt` | 직전 라운드 프레임 로그 |
| `iphone_01_document.png` / `iphone_02_outline.png` | iPhone 컴팩트 문서/아웃라인 화면 |
| `iphone_frames.txt` | iPhone 프레임 로그 |

---

## 통과

### 1. Core 무변경 — 통과

```
swift build --package-path MarkdownViewerCore   Build complete! (1.75s)
swift test  --package-path MarkdownViewerCore   Executed 46 tests, with 0 failures
```
`git show 5bc388d --stat`에 `MarkdownViewerCore/` 경로 변경 0건. 30번 요약의 "Core 무변경" 주장과 일치.

### 2. 레이어 분리 규칙 — 통과

```
grep -rn "import SwiftUI|import UIKit|import AppKit" MarkdownViewerCore/Sources/   → 0건
grep -rn "^import Markdown$" MarkdownViewer/                                       → 0건
grep -rn "DarkWindowChrome" MarkdownViewer/ project.yml MarkdownViewerCore/        → 0건
```
`DarkWindowChrome.swift`는 실제로 삭제됐고 잔존 참조도 없다. F-2가 UIKit 브릿지에서 빌드
세팅으로 교체되면서 App 타겟의 `UIViewRepresentable` 의존이 하나 줄었다.

### 3. `xcodegen generate` 동기화 — 통과

`project.yml` 변경 후 직접 재실행 → 성공, 추적 파일 diff 0건(`.xcodeproj`는 gitignore).
생성된 `project.pbxproj`의 **4개 빌드 컨피그 전부**에 키가 들어간다:

```
project.pbxproj:261,346,368,390   INFOPLIST_KEY_UIUserInterfaceStyle = Dark;
```

### 4. 3개 destination 빌드 — 통과

```
MarkdownViewer_macOS / platform=macOS                          ** BUILD SUCCEEDED **
MarkdownViewer_iOS   / iPhone 17                               ** BUILD SUCCEEDED **
MarkdownViewer_iOS   / iPad Pro 13-inch (M5)                   ** BUILD SUCCEEDED **
```
Swift 경고 0건(로그의 `warning:` 3건은 전부 `appintentsmetadataprocessor`의
"No AppIntents.framework dependency found" — 툴체인 잡음).

### 5. F-2 · 빌드 산출물 Info.plist — 통과

iPhone/iPad 두 빌드 모두:
```
$ /usr/libexec/PlistBuddy -c "Print :UIUserInterfaceStyle" .../MarkdownViewer.app/Info.plist
Dark
```
`UILaunchScreen`도 함께 유지됨(24번 트랙 회귀 없음).

### 6. F-2 · 실행 시 다크 렌더 — 통과 (실측)

`31_screenshots/ipad_01_launch_browser.png` (iPad Pro 13" 시뮬레이터, 앱 실행 직후):

- **상태 바 글리프가 전부 흰색** — 시계 `8:44 PM Tue Aug 25`, Wi-Fi, `100%`, 배터리.
  22번 리포트 F-2가 문제 삼은 "검은 글리프 / 대비 2.22:1(사이드바 대비 1.70:1)" 상태가 해소됐다.
- `UIDocumentBrowserViewController` 자체가 다크로 렌더 — 배경 `#000`~`#1C1C1E` 계열,
  `Recents / Shared / Browse` 세그먼티드 컨트롤과 `Select`/`On My iPad` 레이블이 흰색.
  `.preferredColorScheme(.dark)`가 닿지 못하던 영역까지 커버된다는 30번 요약의 주장이 실측으로 확인된다.

`31_screenshots/ipad_03_after_open.png` (문서 열린 상태):
- 내비 바 타이틀 `QA31`과 그 옆 chevron이 흰색, 상태 바도 흰색 유지.

### 7. F-3 · back 버튼 프레임 재현 + **문서 최상단(스크롤 오프셋 0)** 겹침 해소 — 통과 (실측)

> 이 항목은 **스크롤하지 않은 상태에만** 해당한다. 스크롤한 상태는 FAIL-1에서 실패다.

전문: `31_screenshots/ipad_frames_band.txt` (state 1 / state 4).

```
app.frame w=1032.0 h=1376.0

state 1: 사이드바 표시, 문서 최상단
  control[0] BackButton   (x=270.0 y=86.0 w=44.0 h=44.0 maxY=130.0)   ← 22번 리포트 측정치와 완전 일치
  H1 "Markdown Viewer QA" (x=274.0 y=226.0 w=297.0 h=38.5)
  OVERLAP: NONE (수직 간격 96.0pt)

state 3/4: 사이드바 collapse
  control[0] BackButton    (x=66.0 y=86.0 w=44.0 h=44.0 maxY=130.0)
  control[1] "Show Sidebar"(x=14.0 y=90.0 w=36.0 h=36.0 maxY=126.0)
  H1 "Markdown Viewer QA"  (x=24.0 y=226.0 w=297.0 h=38.5)
  OVERLAP BackButton   : NONE (수직 간격 96.0pt)
  OVERLAP Show Sidebar : NONE (수직 간격 100.0pt)
```

- back 버튼은 22번 리포트가 기록한 `(270, 86, 44, 44)` 그대로다 — **버튼을 건드리지 않았다**는
  30번 요약의 주장이 실측으로 확인된다.
- 사이드바를 collapse하면 버튼이 x=270 → x=66으로 이동하고 `Show Sidebar` 토글이 x=14에 함께 뜬다.
  **두 컨트롤 모두 문서 텍스트와 교집합 0** — 22번 F-3이 지적한 겹침이 이 상태에서 해소됐다.
- 48pt 인셋의 적정성: 버튼 하단 130pt, 본문 첫 블록 상단 226pt → 여유 96pt. 인셋을 빼면
  178pt로 **여전히 130pt보다 아래** — 즉 이 상태(문서 최상단)는 원래 겹치던 케이스가 아니었다.
  진짜 케이스(스크롤 후)는 FAIL-1 참조.

### 8. iPhone 17 컴팩트 폭 회귀 없음 — 통과 (실측)

전문 `31_screenshots/iphone_frames.txt`, 화면 `31_screenshots/iphone_01_document.png`,
`iphone_02_outline.png`.

```
app.frame w=402.0 h=874.0                       ← compact
문서 화면 navigation bars: 2
  navBar[0] (y= 62.0 h=54.0) id="QA31"          ← DocumentGroup
  navBar[1] (y=116.0 h=54.0) id="…NavigationStackHosting"
문서 화면 상단 버튼 3개:
  "Back"               (x=16.0 y= 62.0 w=44.0 h=44.0)   ← 브라우저로
  "QA31, Actions Menu" (x=72.0 y= 73.7)
  "Outline"            (x=20.0 y=120.0 w=36.0 h=36.0)   ← sidebar.left, 셰브런 아님
H1 "Markdown Viewer QA" (x=24.0 y=208.0 w=296.7 h=38.3)
아웃라인 화면 navigation bars: 1                 ← CompactSidebarChrome 정상 동작
  버튼: Back / Actions Menu / Files / Outline / Collapse section
```

- **`RegularDetailTopInset`이 컴팩트에서 비활성인 것이 수치로 확인된다**: navBar[1] 하단 170pt
  바로 아래 H1이 208pt에 놓인다(간격 38pt). 인셋이 잘못 적용됐다면 ~256pt여야 한다.
  `isRegularWidthSplit`가 `.compact`에서 false라는 주장이 실측과 일치.
- 24/28번 트랙의 **이중 셰브런 제거 로직 무손상**: 문서 화면의 두 번째 바에 있는 것은
  `sidebar.left`(`Outline`)이지 두 번째 `<`가 아니고, 아웃라인 화면은 내비 바가 1개다.
- **F-2도 iPhone에서 확인**: 상태 바(`11:07`, Wi-Fi, 배터리)와 `QA31` 타이틀 모두 흰색.

### 9. macOS 무영향 — 통과 (구조적)

- `isRegularWidthSplit`는 `#if os(iOS)` 밖에서 무조건 `false`(`ContentView.swift:76-82`)이므로
  `RegularDetailTopInset`은 macOS에서 컴파일 시점에 no-op이다. 런타임 분기가 아니라 조건부
  컴파일이라 회귀 여지가 없다.
- `.preferredColorScheme(.dark)`는 유지 — macOS의 유일한 레버라는 30번 요약의 주장이 맞다.
- macOS 빌드 성공 + 앱 실행(`pgrep` 확인) + 문서 열기까지 확인. 픽셀 캡처는 아래 "미검증" 참조.

---

## 실패 (수정 필요)

### FAIL-1 · F-3 미해결 — 스크롤 오프셋이 0이 아닌 순간 문서 텍스트가 여전히 back 버튼 뒤로 그려진다

`MarkdownViewer/Views/ContentView.swift:464-477` (`RegularDetailTopInset`)
+ 호출부 `ContentView.swift:110`

**판정: 48pt `safeAreaInset`은 문제를 옮겼을 뿐 없애지 못했다.**

`safeAreaInset(edge: .top)`이 바꾸는 것은 스크롤 뷰 **콘텐츠의 정지 정렬선**이다. 스크롤 뷰
자체는 여전히 윈도우 최상단까지 full-bleed이고, 스페이서가 `Color.clear`라서 **위로 스크롤된
콘텐츠는 그 48pt 띠를 그대로 통과해 그려진다**. 즉 문서가 한 번이라도 스크롤되는 순간
(뷰포트보다 긴 문서에서는 정상 사용 경로) 본문 텍스트가 떠 있는 버튼 뒤로 지나간다.

**재현 절차** (iPad Pro 13-inch (M5), iOS 26.5):
1. 앱 실행 → `On My iPad` → `QA31.md` 열기.
2. 아웃라인에서 `Chapter 4 — Scroll target` 행을 탭(문서가 끝까지 스크롤됨).
3. detail 페인 최상단을 본다.

**결과 — 프레임 교집합이 0이 아니다** (XCUITest `XCUIElementSnapshot` 실측,
전문 `31_screenshots/ipad_frames_band.txt`):

```
사이드바 표시:
  control[0] "Back"          (x=270.0 y= 86.0 w=44.0 h=44.0)
  bandText[9] "1.2 Lists"    (x=274.0 y=106.0 w=74.5 h=24.0)
  *** OVERLAP                (x=274.0 y=106.0 w=40.0 h=24.0)   ← 헤딩 폭의 54%

사이드바 collapse:
  control[0] "Back"          (x= 66.0 y= 86.0 w=44.0 h=44.0)
  control[1] "Show Sidebar"  (x= 14.0 y= 90.0 w=36.0 h=36.0)
  bandText[9] "1.2 Lists"    (x= 24.0 y=106.0 w=74.5 h=24.0)
  *** OVERLAP x Back         (x= 66.0 y=106.0 w=32.5 h=24.0)
  *** OVERLAP x Show Sidebar (x= 24.0 y=106.0 w=26.0 h=20.0)   ← 합계 78% 가림
```

- 스크린샷 근거: `31_screenshots/crop_topband_sidebar_visible.png` (back chevron이 "1.2"를 가려
  "Lists"만 보임 — **22번 리포트 F-3 스크린샷과 같은 그림**),
  `31_screenshots/crop_topband.png` (두 컨트롤이 양쪽을 가려 가운데 "Li"만 보임).
- 같은 스냅샷에서 detail 텍스트 **16개**가 `y<220` 밴드에 그려져 있고, 그중 6개는 `y<0`
  (화면 밖), `1.1.1 Third level`(y=29.5)과 `Level-4 heading…`(y=62.0)은 **상태 바 영역**에
  그려져 `QA31` 내비 바 타이틀과 같은 줄을 공유한다. 스크롤 콘텐츠가 클리핑 없이 최상단까지
  올라온다는 증거다.
- 대조군: 스크롤 오프셋 0인 state 1/4에서는 `detail texts drawn above y=220: 0` — 겹침 없음.
  즉 **정지 상태만 개선됐고 스크롤된 상태는 그대로다**.

**30번 요약의 근거가 어긋난 지점**: 요약(53-55행)은 불투명 밴드를 기각하며
"detail 컬럼이 full-bleed라 띠 위에 여전히 그려지는 텍스트와 사이에 잘린 선이 생긴다"고 했다.
그 관찰(텍스트가 띠 위에도 그려진다)은 **정확하지만**, 결론이 뒤집혔다 — 그건 투명 스페이서를
고르는 근거가 아니라 **띠가 safe area 안이 아니라 윈도우 최상단까지 닿아야 한다는 근거**다.

**구체적 수정 방법** (택1):

1. `RegularDetailTopInset`을 인셋 + 불투명 오버레이 조합으로 바꾼다. 인셋은 지금처럼 콘텐츠를
   내리고, 버튼 하단(130pt)까지를 덮는 띠를 **`ignoresSafeArea(edges: .top)`으로 윈도우
   최상단부터** 깔아 스크롤된 텍스트를 실제로 가린다:
   ```swift
   content
       .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 48) }
       .overlay(alignment: .top) {
           theme.background
               .frame(height: 48)
               .ignoresSafeArea(edges: .top)   // 상태 바 영역까지 확장
       }
   ```
   (`theme`를 modifier로 넘겨야 하므로 `MarkdownTheme` 프로퍼티 추가 필요.)
2. 또는 detail `ScrollView`에 `.scrollEdgeEffectStyle`/`.toolbarBackground`처럼 시스템이
   제공하는 스크롤 엣지 처리를 쓰거나, detail 콘텐츠를 `NavigationStack`으로 감싸 실제 내비 바가
   콘텐츠를 인셋하고 가리게 한다.
3. 최소 조치로 문제를 "겹침 없음"까지는 못 가더라도 **가독성 손상만 줄이려면** 스페이서를
   `.background(.regularMaterial)` 정도로 바꾸는 것도 가능하나, 상태 바 영역 텍스트는 남는다.

**부수 관찰 — 48pt 자체는 정지 상태 기준으로는 적정**: 스크롤 오프셋 0에서 버튼 하단 130pt,
H1 상단 226pt로 96pt 여유. 인셋이 없었다면 178pt로 여전히 겹치지 않았을 것이므로, **48pt가
해결한 케이스는 원래 문제가 아니었던 케이스**다. 값을 키우는 것으로는 이 결함이 해결되지 않는다.

### FAIL-2 · `30_app_summary.md`의 F-3 서술이 실측과 불일치

같은 파일 51-52행: "safe area를 48pt 내리면 첫 블록도, **아웃라인에서 점프한 헤딩도** 버튼의
130pt 하단 밖에 놓인다" — 앞 절반은 맞지만 뒷 절반은 실측으로 반증됐다(FAIL-1).
에이전트 스스로 "F-3은 실행으로 확인하지 못했다"(92행)고 명시했으므로 은폐는 아니지만,
`ContentView.swift:449-452`의 doc-comment와 `5bc388d` 커밋 메시지에도 같은 미검증 주장이
단정형으로 들어가 있어 **수정과 함께 문구도 정정해야 한다**.

---

## 미검증 (환경 제약)

### macOS 실행 화면 캡처

`screencapture -l <windowid>` → `could not create image from window`.
이 환경의 터미널에 **화면 기록(Screen Recording) 권한이 없어** macOS 앱 창을 픽셀로
캡처할 수 없다. `osascript`를 통한 System Events 접근도 접근성 권한이 없어 120초 무응답으로 걸린다.
macOS 앱 프로세스가 실행 중인 것(`pgrep`)과 문서를 연 것(창 타이틀 `QA31-mac.md`,
`CGWindowListCopyWindowInfo`로 확인)까지는 확인했다. macOS 무영향 판정은 위 9항의
**구조적 근거**(조건부 컴파일)로 내렸고, 픽셀 대조는 하지 못했다.

### 큰 iPhone 가로 방향(regular 폭)

`isRegularWidthSplit`가 true가 되어 인셋이 적용되는 경로. 시뮬레이터 회전 조작이
`simctl`/XCUITest 조합으로 안정적으로 재현되지 않아 이번 라운드에서 측정하지 못했다.
FAIL-1이 regular 폭 전반의 문제이므로 **이 경로도 같은 결함을 가질 것으로 예상**되나 실측은 없다.

---

## 참고 (범위 밖, 이번 변경과 무관)

빌드된 iOS `Info.plist`에 `CFBundleDocumentTypes` / `UTImportedTypeDeclarations` /
`LSSupportsOpeningDocumentsInPlace`가 **하나도 없다**. `DocumentGroup`이 런타임에 브라우저를
구성하므로 앱 안에서 여는 것은 되지만, Files 앱에서 `.md`를 이 앱으로 넘기는 연결은 생기지 않는다.
이번 커밋과 무관한 선행 상태라 실패로 분류하지 않는다.

`project.yml:43`의 "Ignored by the macOS build" 주석은 **효과 기준으로는 맞지만 표현이 느슨하다**:
키는 macOS 번들의 `Info.plist`에도 실제로 들어간다(`UIUserInterfaceStyle => "Dark"` 확인).
네이티브 AppKit 앱(`vtool -show-build` → `platform MACOS`, Catalyst 아님)이라 읽히지 않아
무해할 뿐이다. 정확히 쓰면 "iOS 전용 키라 macOS 빌드에서는 무시된다(플리스트에는 포함됨)".

---

## 오케스트레이터에게 권고

1. **F-3 재작업 필요** — swiftui-app-engineer에 FAIL-1의 수정안 1번(인셋 + `ignoresSafeArea`
   불투명 오버레이)을 넘긴다. 재작업 후 QA는 이번에 만든 절차를 그대로 재사용하면 된다:
   문서 열기 → 아웃라인에서 `Chapter 4 — Scroll target` 탭 → `y<220` 밴드의 detail 텍스트와
   떠 있는 컨트롤의 프레임 교집합을 확인. 통과 기준은 `*** OVERLAP` 라인 0건.
2. **F-2는 종결 가능** — `CLAUDE.md`의 "What's not built yet"에서 F-2 항목을 해결로 갱신해도 된다.
   F-3 항목은 남겨두되 "48pt 인셋으로 정지 상태는 개선됐으나 스크롤 상태는 미해결"로 갱신하는 것이 정확하다.
3. `ContentView.swift:449-452`의 doc-comment와 `5bc388d` 커밋 메시지의 "every heading jumped to
   from the outline land clear of it" 주장은 반증됐으므로 수정 시 함께 정정할 것.
