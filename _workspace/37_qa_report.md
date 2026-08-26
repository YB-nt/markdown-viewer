# 37 — QA 리포트: iPhone 컴팩트 문서 화면 단일 내비게이션 바 (`3aaf14e`)

- **대상 커밋**: `3aaf14e` "fix: collapse the iPhone document screen to a single navigation bar"
- **검증 위치**: 메인 워킹트리 `/Users/yyb/project/claude-project/markdown-viewer` (격리 없음), 작업 트리 clean
- **툴체인**: Xcode 26.6 (17F113), iOS 26.5 시뮬레이터, iPhone 17 (402x874pt) / iPad Pro 13-inch (M5)
- **드라이버**: `_workspace/37_screenshots/QA37Tests.swift.txt` (36번 App 산출물 재사용 없이 새로 작성).
  프레임은 상태별 whole-tree `XCUIElementSnapshot`에서, 아웃라인 행 탭은 **일부러 라이브 쿼리**로 —
  36번이 보고한 함정(호스팅 컨트롤러 2개 동시 생존)의 증상이 정확히 "라이브 쿼리가 detail 본문을
  열거"이므로 그 자체를 탐지기로 쓴다.
- **대조군**: `3aaf14e~1` 트리를 `git archive`로 추출해 별도 앱으로 빌드(`QA37Control`) — 회귀/기존
  이슈 판별용.
- 원시 로그: `_workspace/37_screenshots/iphone_frames.txt`, `ipad_frames.txt`,
  `iphone_titlemenu_frames.txt`, `iphone_rename_frames.txt`, `iphone_swipe_frames.txt`

---

## 통과

### 1. 문서(detail) 화면 내비 바 = 1개, 컨트롤 3개 모두 그 안에 (요청 1) — 통과

`iphone_frames.txt` L3-29, 스크린샷 `iphone_00_document.png`:

```
navigation bars: 1
  navBar[0] (x=0.0 y=62.0 w=402.0 h=54.0 maxY=116.0) id="QA31"
  navBar[0] controls (3):
    (x=16.0  y=62.0  w=44.0  h=44.0)  label="Back"               id="BackButton"
    (x=76.0  y=66.0  w=36.0  h=36.0)  label="Outline"            id=""
    (x=128.0 y=73.7  w=42.7  h=20.7)  label="QA31, Actions Menu" id=""
total nav-bar band height: 54.0pt
H1 "Markdown Viewer QA" (x=24.0 y=154.0 ...)
all buttons (3): "Back", "Outline", "QA31, Actions Menu"
```

- 프레임 교집합으로 **세 컨트롤 모두 `navBar[0]` 내부**임을 단언(`XCTAssertTrue`, 통과).
- 크롬 108pt → 54pt, H1 `y=208` → `y=154`. 36번 요약 수치와 **완전 일치**(독립 측정).
- `Outline` 글리프는 `sidebar.left`이며 `Back`(셰브런)과 60pt 떨어져 있다 — 24/28 트랙의
  "동일 셰브런 2개" 회귀 없음(스크린샷 육안 확인).
- 6회 왕복 후 상태(L206-239)에서도 여전히 바 1개 / 컨트롤 3개.

### 2. 아웃라인 화면 = 여전히 바 1개, 4번째 컨트롤 누출 없음 (요청 2) — 통과

6회 왕복 **매 회차** 아웃라인 화면을 덤프해 확인(L32-204). 6/6 모두:

```
navigation bars: 1
  navBar[0] (x=0.0 y=62.0 w=402.0 h=54.0) id="QA31"
  navBar[0] controls (2): "Back"(x=16) · "QA31, Actions Menu"(x=72)
Q2 "Outline" toolbar item present in the outline screen's bar: false
```

- 바 안의 컨트롤은 `Back` + `Actions Menu` 2개뿐. `Outline` 툴바 아이템은
  `isDetailShowing == false`일 때 회수되어 **바에 나타나지 않는다** — 요약의 주장이 실측으로 확인됨.
- 화면상 나머지 `Files`/`Outline`은 y=122의 세그먼티드 피커(`chrome=false`)로, 툴바 아이템이 아니다.
- `Actions Menu`의 x좌표가 문서 화면 128 → 아웃라인 화면 72로 이동 = `Outline` 아이템이 실제로
  빠졌다는 독립 증거.
- 스크린샷 `iphone_01_outline_rt1.png` / `iphone_11_outline_rt6.png`.

### 3. 36번이 자백한 함정의 재현 시도 — 재현되지 않음 (요청 3) — 통과

문서 → 아웃라인 → 헤딩 탭 → 아웃라인 → 다른 헤딩 탭 … 을 **6회** 연속 실행
(`Chapter 4 — Scroll target`, `Chapter 1 — Inline styles`, `Chapter 3 — Tables`, `1.2 Lists`,
`Chapter 2 — Code`, `1.1 Nested heading`), 마지막에 `Back`으로 브라우저 복귀.

```
OUTLINE-ROW TAP SUCCESSES: 6/6
```

회차별(L54-204) 측정:

| 회차 | 아웃라인 바 | 라이브 쿼리 detail 본문 누출 | 행 라이브 매치 | 탭 후 문서 복귀 | Outline 버튼 복귀 |
|---|---|---|---|---|---|
| 1 | 1 | 0 | 1 | true | true |
| 2 | 1 | 0 | 1 | true | true |
| 3 | 1 | 0 | 1 | true | true |
| 4 | 1 | 0 | 1 | true | true |
| 5 | 1 | 0 | 1 | true | true |
| 6 | 1 | 0 | 1 | true | true |

- **누출 지표 0/6**: 아웃라인이 떠 있는 동안 `staticTexts` 라이브 쿼리로 detail 본문 마커
  ("Paragraph text under a level-2 heading…", "A fenced block with no language tag.")를 찾으면
  매치 0건. 36번이 기술한 "호스팅 컨트롤러 2개 생존" 징후가 나타나지 않는다.
- **행 라이브 매치가 매회 정확히 1건**: 후보가 사이드바 행 하나뿐이라(예: RT1 `x=44.0 y=594.2
  w=146.3 h=14.3`) 문서 헤딩과의 모호성 자체가 발생하지 않았다. 즉 `.toolbar` 무조건 부착 +
  `ToolbarItem` 내부 분기가 실제로 스택 identity를 안정화시켰다.
- 탭이 씹히거나 잘못된 화면으로 간 사례 0건. 5회 이상 요구 대비 6/6.
- 스크롤 이동도 함께 확인: 2~6회차는 대상 헤딩이 `y=130`(바 `maxY=116` 바로 아래)에 정착.
  1회차만 `y=608.7`로 언더슛하는데, **이는 `34_qa_report` 베이스라인(부모 커밋)과 동일 동작**
  이다(34 로그 state 2: `Chapter 3 — Tables` y=108 → `Chapter 4`가 같은 위치). 이번 변경의
  회귀 아님. (첫 점프만 언더슛하는 기존 현상, 이번 트랙 스코프 밖.)

### 4. iPad 회귀 없음 (요청 4) — 통과

`34_qa_report.md` 기준선(`QA34Driver/out_ipad/ipad_frames.txt`)과 9개 상태 전부 대조 — **수치 완전 일치**:

| 상태 | 34 베이스라인 | 37 실측 |
|---|---|---|
| 0 fresh open | 바 2개 · Files 표시 · H1 (274,172) · 토글 own=0 system=1 total=1 · OVERLAP 0 | 동일 |
| 1 Ch4 점프 | 바 2개 · H1 y=-329 · own=0 system=1 · OVERLAP 0 | 동일 |
| 2 collapse | 바 1개 · Files 숨김 · H1 (24,-260) · own=1 system=0 · OVERLAP 5 | 동일 |
| 3/5/7 토글 | 바 2개 · own=0 system=1 · OVERLAP 0 | 동일 |
| 4/6/8 토글 | 바 1개 · own=1 system=0 · OVERLAP 5 | 동일 |

- **F-3 유지**: 문서 최초 개봉 시 사이드바 기본 표시(2단), 사이드바 토글은 어느 상태에서도
  **항상 정확히 1개**(own+system=1) — 중복 토글 0건.
- collapse 상태의 `OVERLAP 5`는 34번이 이미 승인한 기존 지표(프레임 교집합; F-3의 불투명 밴드로
  픽셀 비침은 해소된 상태)이며 값이 변하지 않았다.
- `isCompactSidebar`가 iPad regular에서 false이므로 `CompactDetailChrome`/`CompactDocumentBarItems`
  는 도달하지 않는다 — 위 수치가 이를 뒷받침.

### 5. DocumentGroup 브라우저 복귀 + Rename 무손상 (요청 5) — 통과

**브라우저 복귀** (`iphone_frames.txt` L273-296, `iphone_22_browser.png`):
`Back` 탭 → `FullDocumentManagerViewControllerNavigationBar` 출현, `Recents`/`Shared`/`Browse`
버튼 존재. `Q5 reached the document browser: true`.

**시스템 Rename 메뉴 — 계속 비어 있음** (`iphone_titlemenu_frames.txt`):
문서 화면의 `QA31, Actions Menu` 필(pill)을 실제로 탭했다. 탭 후 스냅샷에 메뉴가 전혀 뜨지 않고
버튼 목록은 그대로 `"Back", "Outline", "QA31, Actions Menu"` 3개, `TITLE-MENU RENAME ITEMS: 0`.
`DocumentTitleMenuSuppression`이 여전히 유효하다(스크린샷 `iphone_titlemenu_open.png`).

**Files 탭 rename — 실제 왕복 수행** (`iphone_rename_frames.txt`, `rename_0*.png`):

```
state 0 Files 탭            buttons: "Back","QA31, Actions Menu","Files","Outline"
state 1 행 롱프레스          컨텍스트 메뉴 buttons: "Rename…","Remove from Recents"
state 2 rename 알림          buttons: "Cancel","Rename" + 텍스트 필드 존재
state 3 QA31renamed 입력 후   RENAME APPLIED: true — 열려 있는 문서 타이틀도
                            "QA31renamed, Actions Menu"로 즉시 갱신 (b3e31a2의 데드락 수정 유지)
state 4 QA31로 원복          FIXTURE RESTORED: true
```
디스크에서도 확인: `.../File Provider Storage/QA31.md` 원상 복구됨.

### 6. 빌드 / Core 무변경 / 레이어 분리 (요청 6) — 통과

```
MarkdownViewer_macOS / platform=macOS                       ** BUILD SUCCEEDED **  (rc=0)
MarkdownViewer_iOS   / iPhone 17                            ** BUILD SUCCEEDED **  (rc=0)
MarkdownViewer_iOS   / iPad Pro 13-inch (M5)                ** BUILD SUCCEEDED **  (rc=0)
swift build --package-path MarkdownViewerCore               Build complete!
swift test  --package-path MarkdownViewerCore               Executed 46 tests, 0 failures
xcodegen generate                                           Created project (project.yml 무변경)
```
Swift 경고 0건(로그의 유일한 `warning:`는 `appintentsmetadataprocessor`의 AppIntents 미사용 안내).

경계면 대조("양쪽 동시 읽기"):

- `git diff 3aaf14e~1 3aaf14e -- MarkdownViewerCore/ project.yml` → **0건**. Core 무변경, 새 `.swift`
  파일 없음 → `project.yml`의 `sources: [MarkdownViewer]` 디렉토리 지정으로 12개 앱 소스 전부 커버.
- Core public 심볼(`OutlineItem{id,level,title,children}`, `MarkdownOutline.extract(from:)`,
  `RenderBlock`, `RenderListItem`, `RenderTable`, `RenderTableCell{inlines,colspan,rowspan}`,
  `RenderInline`, `MarkdownRenderer.render(_:)`)과 App 소비처
  (`ContentView.swift:202-203`, `MarkdownDocumentView`, `MarkdownTableView`, `OutlineTreeView`)
  대조 — 이름/타입/인자 순서 모두 일치, 이번 커밋이 건드린 라인 없음.
- `grep "import SwiftUI\|UIKit\|AppKit" MarkdownViewerCore/Sources/` → 0건.
- `grep "^import Markdown$" MarkdownViewer/` → 0건.
- 신규/변경 모디파이어(`CompactDetailChrome`, `CompactDocumentBarItems`) 모두 `#if os(iOS)` +
  `isEnabled(isCompactSidebar)` 이중 게이트 → macOS/iPad regular 경로 무영향(빌드 + iPad 실측이 뒷받침).

### 7. 컴팩트 바 블러 비침 — 노출 증가 없음, 오히려 감소 (요청 7, 가볍게) — 통과

스크롤 상태 픽셀 측정(글리프를 피한 `x=200..390` 띠, `32_qa_report`와 동일 방법):

```
AFTER  3aaf14e (바 1개)   바 밴드 y62..116   max= 85  mean=42.2  px>90:   0 / 92340 (0.0%)
                          (구 바#2 자리 y116..170) max=208 mean=39.1  px>90:  35 (바 밖 = 정상 본문)
BEFORE ae27a28 (바 2개)   바#1  y62..116     max= 51  mean=40.1  px>90:   0
                          바#2  y116..170    max=114  mean=41.0  px>90: 426 / 92340 (0.5%)
```

- 블러 띠가 108pt → 54pt로 짧아지면서 **비침 노출 면적이 줄었다**. 비침 자체는 남아 있으나
  (스크린샷 `iphone_21_scrolled_band.png`에서 "Chapter 1 — Inline styles" 유령 문자 확인),
  기존 이슈이며 이번 변경이 악화시키지 않았다. 36번 요약의 "노출 면적 감소" 주장과 일치.
- 이번 트랙 스코프 밖이므로 여기까지만 확인.

---

## 실패 (수정 필요)

### FAIL-1 (낮음, 문서 전용) — `CompactDetailChrome` doc-comment의 "엣지 스와이프로 문서에 돌아갈 수 있다"는 서술이 실측과 어긋남

`MarkdownViewer/Views/ContentView.swift:461-464`:

```swift
/// `navigationBarBackButtonHidden` is no longer needed either: there is no bar
/// left to draw a back button in. Back-to-the-outline is the same edge swipe the
/// outline screen has always relied on to get back to the document, plus the
/// Outline button in the remaining bar.
```

실측(`iphone_swipe_frames.txt`, `iphone_swipe_01.png`/`02.png`): 아웃라인 화면에서 좌측 엣지
스와이프를 **2가지 제스처 형태**(느린 held drag + 빠른 flick)로 각각 2회 시도 → 4회 모두 아웃라인
화면에 그대로 머무름(`sidebar marker "Files": PRESENT`, `EDGE SWIPE RETURNED TO THE DOCUMENT: false`).
즉 헤딩을 고르지 않고 아웃라인에서 문서로 돌아오는 경로는 화면상 존재하지 않는다
(`Back`은 브라우저로 나간다).

**회귀는 아니다** — 동일 테스트를 부모 커밋(`3aaf14e~1`) 대조 빌드(`QA37Control`)에서 실행한 결과
역시 4회 모두 실패. 이 커밋 이전부터 같은 상태였고, 이번 변경이 만든 문제가 아니다. 다만 새로
추가된 doc-comment가 "엣지 스와이프가 그 역할을 한다"고 **사실이 아닌 근거를 남긴** 것이므로,
다음 트랙이 이 서술을 믿고 판단하지 않도록 정정이 필요하다.

**수정 방법(택1)**:
1. (최소) doc-comment에서 해당 문장을 삭제하거나 "아웃라인에서 문서로 돌아오는 유일한 경로는
   헤딩 선택이다 — 엣지 스와이프는 측정상 동작하지 않음(37번 QA)"로 정정.
2. (기능) 실제로 되돌아가는 경로를 주고 싶다면, 아웃라인 화면에서만 나타나는
   `ToolbarItem(placement: .topBarLeading)`(예: `chevron.left`가 아닌 `doc.text` 계열 글리프,
   셰브런 중복 방지)을 `CompactDocumentBarItems`의 `else` 분기에 추가 — 단 이 경우 요청 2의
   "4번째 컨트롤 없음" 조건과 상충하므로 별도 판단 필요.

*주의*: XCUITest의 합성 엣지 제스처가 UIKit screen-edge pan을 항상 재현한다고 보장할 수는 없다.
그러나 (a) 두 제스처 형태 모두 실패, (b) 대조 빌드에서도 동일 결과라는 점에서, 최소한
"doc-comment가 검증되지 않은 주장을 담고 있다"는 결론은 확정적이다.

---

## 미검증 (환경 제약)

- **macOS 런타임 동작**: `xcodebuild ... -destination 'platform=macOS' build`는 성공했으나, 이번
  변경이 macOS UI에 미치는 영향은 정적 근거(`#if os(iOS)` 게이트)로만 확인했고 실제 앱 실행
  스냅샷은 찍지 않았다. 이번 변경은 iOS-only 경로이므로 위험은 낮다고 판단하나, "실측 통과"로
  분류하지는 않는다.
- **실기기(iPhone/iPad 하드웨어)**: 시뮬레이터만 사용. 엣지 스와이프(FAIL-1)처럼 제스처 인식이
  걸린 항목은 실기기에서 결과가 다를 여지가 있다.
- **`preferredColorScheme` 이외의 접근성 상태**(Dynamic Type 확대, VoiceOver 포커스 순서에서
  단일 바로 합쳐진 3개 컨트롤의 읽기 순서)는 이번 요청 범위 밖이라 측정하지 않았다.

---

## 결론

**판정: 통과** — 요청 1~7의 핵심 주장이 모두 독립 실측으로 확인됐다. iPhone 컴팩트 문서 화면은
실제로 내비 바 1개(54pt)이고 `Back`/`Outline`/`Actions Menu` 3개 컨트롤이 그 안에 병합돼 있으며,
아웃라인 화면은 바 1개를 유지하고 4번째 컨트롤이 새지 않는다. 36번이 스스로 기록한 함정
(호스팅 컨트롤러 2중 생존 → 아웃라인 행 탭 실패)은 6회 왕복 전부에서 재현되지 않았다(누출 지표
0/6, 탭 성공 6/6). iPad는 34번 기준선과 9개 상태 수치가 완전히 일치하고, 브라우저 복귀·시스템
Rename 억제·Files 탭 rename 왕복 모두 정상이며, 3개 destination 빌드와 Core 46개 테스트가 통과한다.
유일한 지적 사항 FAIL-1은 동작 회귀가 아니라 새로 추가된 doc-comment의 사실관계 오류로, 병합을
막지 않되 다음 App 트랙에서 문장 정정(또는 의도적 기능 추가)이 필요하다.
