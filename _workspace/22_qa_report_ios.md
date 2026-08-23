# QA 리포트 22 — 커밋 `4f8eca9` 독립 재검증 (iOS/iPadOS/macOS)

입력: `_workspace/21_app_summary.md` (App 에이전트 주장) · 근거 리포트 `_workspace/19_qa_report_ios.md`
대상: `4f8eca9` (`project.yml` + `ContentView.swift` + `OutlineTreeView.swift`) · Core 무변경
작업 방식: **격리 없이 메인 트리** · 소스 무변경(`git status` clean) · 2026-08-24

## 요약

| 항목 | 판정 |
|------|------|
| FAIL-1 레터박스 | **통과** — 독립 재현으로 해소 확인 |
| FAIL-2 아웃라인 비반응 | **통과** — 행 탭 / fold chevron 모두 동작 |
| FAIL-3 흰 배경 | **통과** — 6.69:1 (WCAG AA 충족) |
| FAIL-4 내비 바 이중 | **부분 통과** — iPad back 버튼 잔존(의도), iPhone 문서 화면은 여전히 2단 |
| macOS 회귀 | **통과** — `4f8eca9~1` A/B 대조로 무회귀 확인 |
| iPad 회귀 | **통과** |
| 빌드 3종 + Core | **통과** |
| **`PLAN.md` 6.4** | **체크 가능** (근거는 하단 결론) |

에이전트 주장은 **대부분 정확했다.** 다만 iPhone 내비 바 항목 서술은 과대 진술이고(아래 F-1), FAIL-4 트레이드오프 결론은 방향은 맞되 대안 검토가 불완전하다(F-3).

---

## 검증 환경

```
xcodebuild 26.6 (17F113) / iOS 26.5 (23F77)
iPhone 17            E2524D52-4CA6-42A7-B861-FB2112738683
iPad Pro 13-inch (M5) D68E64E4-7749-4371-9114-A270B07761AF
```

**독립성 확보:** 에이전트의 `UIDriver`/`axdrive.swift`를 재사용하지 않고 별도 하네스를 새로 작성했다.
- macOS: `scratchpad/qa22_ax.swift`, `qa22_scroll.swift` (AX API 직접 구동)
- iOS: `scratchpad/QA22Driver/` (XCUITest, `XCUIApplication(bundleIdentifier:)`로 설치된 앱 구동)
- 픽셀 계측: `scratchpad/qa22_region.swift` (WCAG 상대휘도 대비 계산)
- 저장소 파일은 스크린샷 산출물 외에 무변경. `xcodegen generate`도 내가 직접 실행했다.

---

## 통과

### 1. diff ↔ `21_app_summary.md` 서술 일치 — 통과

`git show 4f8eca9` 전문을 읽고 대조했다. 요약의 5개 변경 서술이 실제 코드와 모두 일치한다.
`project.yml`에 `INFOPLIST_KEY_UILaunchScreen_Generation: YES` 1줄 추가, `ContentView`에 `preferredCompactColumn`/`isCompactSidebar`/compact 분기/`CompactSidebarChrome`, `OutlineTreeView`에 `Activation` enum + `RowTapActivation`/`RowTapBackground`. 미기재 변경이나 은닉 변경 없음.

### 2. Core 무변경 재확인 — 통과

```
swift build --package-path MarkdownViewerCore   Build complete! (0.30s)
swift test  --package-path MarkdownViewerCore   Executed 46 tests, with 0 failures
```
주장대로 46/46 그대로다.

### 3. 빌드 3종 — 통과 (`xcodegen generate`를 직접 재실행한 뒤)

```
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'                    ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS   -destination '...,name=iPhone 17'                ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS   -destination '...,name=iPad Pro 13-inch (M5)'    ** BUILD SUCCEEDED **
```

### 4. 경계면 / 레이어 규칙 — 통과

- `MarkdownViewerCore/Sources/`에 `import SwiftUI|UIKit|AppKit` **없음**
- `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) **없음**
- `project.yml`의 `sources: - path: MarkdownViewer`는 디렉토리 단위 → 실제 12개 `.swift` 전부 포함. 이번 커밋은 파일 추가/삭제가 없어 동기화 이슈 없음
- Core public 심볼(`OutlineItem`, `MarkdownOutline`, `RenderBlock`, `MarkdownRenderer` 등) 사용 방식 무변경. §2.3 패리티 게이트 경로(`OutlineItem.id` → `selection` → `scrollTo` → `RenderBlock.id`)에 중간 변환이 끼어들지 않았음을 코드로 확인

### 5. FAIL-1 (레터박스) — 통과

빌드 산출물에서 직접 확인(에이전트 주장과 독립):
```
MarkdownViewer.app/Info.plist :  UILaunchScreen = Dict { }     ← 생성됨
```
실행 계측:
```
이전(19번): Window (0.0, 135.5, 402.0, 603.0)    ← 2:3 레터박스
지금       : Window (0.0,   0.0, 402.0, 874.0)    ← 전체 화면
SCREEN(스크린샷) = 402x874
```

### 6. FAIL-2 (아웃라인 비반응) — 통과

iPhone 17 실측:

| 항목 | 19번(이전) | 지금 |
|------|-----------|------|
| 문서 열었을 때 첫 화면 | 아웃라인만, 본문 도달 불가 | **본문 표시** (`BODY VISIBLE ON OPEN=true`, `scrollViews=4`, 이전 0) |
| 아웃라인 행 | `hittable: false` | **`hittable: true`** |
| 행 탭 결과 | 무반응 | **문서로 이동 + 해당 헤딩으로 스크롤** |
| fold chevron | `hittable: false` | **`hittable: true`, 동작** |

행 탭(`Chapter 3 — Tables`) 후:
```
bodyVisible=true
'Chapter 3 — Tables' 본문 헤딩 frame=(24.0, 184.0, 209.7, 28.7)   ← 크롬(y=170) 바로 아래
'A plain GFM table' visible=true      ← Chapter 3 구간에 도달
intro paragraph visible=false          ← 문서 최상단에서 벗어남
```
fold chevron(`Chapter 1`) 프레스 후:
```
rows 10 -> 7
사라진 항목: 1.1 Nested heading / 1.1.1 Third level / 1.2 Lists   ← 정확히 그 서브트리만
navbars 그대로 ["QA-Sample"]  ← 아웃라인 화면 유지, 문서로 튀지 않음
언폴드 -> 10 복원
```
스크린샷(`22_screenshots_ios/iphone17/30_after_fold.png`)에서 `Chapter 3 — Tables` 행에 자체 선택 하이라이트(`theme.divider`)가 그려진 것도 육안 확인.

### 7. FAIL-3 (흰 배경) — 통과

픽셀 실측(WCAG 상대휘도 기준):

| 영역 | 이전(19번 스크린샷 재계측) | 지금 |
|------|--------------------------|------|
| 아웃라인 리스트 행 배경 | `#FFFFFF` 95.6% | **`#404651` 93.3%** |
| 행 텍스트 | `#D0D0D0` | `#D9D9D9` |
| **텍스트/배경 대비** | **≈1.6:1** | **6.69:1** (AA 4.5:1 충족) |
| Files 탭 행 | 동일 증상 | **6.69:1** |

주의: 이번 스크린샷들은 본문 페인까지 포함해 전 화면이 균일하게 +12~17/채널 밝아져 있다(`#25282B`→`#313539`, `#313640`→`#404651`). 이는 **캡처 파이프라인 아티팩트**다 — 에이전트의 21번 iPad 스크린샷에서도 동일하게 재현되며, 팔레트 토큰 자체는 무변경이다. 따라서 절대 색상값이 아니라 **대비비**를 판정 근거로 삼았다.

### 8. macOS 회귀 — 통과 (`4f8eca9~1` 실제 빌드 A/B 대조)

주장을 믿지 않고 부모 커밋을 별도 워크트리에 빌드해 나란히 실행·비교했다(검증 후 워크트리 제거).

**코드 레벨 — `.rowTap` 경로가 macOS에서 진짜 no-op인지:**
```
isCompactSidebar      → #else false            (macOS는 항상 false)
  → activation        = .listSelection
  → handlesOwnTap     = (activation == .rowTap) = false
  → RowTapActivation(isEnabled:false)  → return content   (onTapGesture 미부착)
  → RowTapBackground(isEnabled:false)  → return content   (listRowBackground 미부착)
CompactSidebarChrome  → #else content          (toolbar 미변경)
```
macOS 경로에 새 제스처·배경이 **하나도** 추가되지 않음을 확인했다.

**실행 레벨 — 트랙 E 3대 경로 재확인 (AX API):**
```
사이드바 정체성 : AXOutline [Sidebar]           ← .listStyle(.sidebar) 유지
행 10개, 부모 행에만 chevron

E-1 행 선택 → 본문 스크롤
   "Markdown Viewer QA"      선택 → 문서 최상단 헤딩 y=650
   "Chapter 1 — Inline styles" 선택 → 해당 헤딩 y=650, 문서 상단은 y=524로 밀림
   "Chapter 3"/"Chapter 4"    선택 → 초반 콘텐츠 y가 음수로, 문서 끝 클램프
   → scrollTo(anchor:.top)가 매번 뷰포트 최상단(y≈650)에 헤딩을 정확히 안착

E-2 chevron 폴드 (독립성)
   rows 10 → 7, 사라진 항목 = Chapter 1 서브트리만
   selection ["Chapter 2 — Code"] → ["Chapter 2 — Code"]   ← 선택 유지
   본문 프로브 위치 불변                                     ← 스크롤 안 움직임

E-3 언폴드 → rows 10 복원, selection 유지, 본문 불변
E-4 재선택 → 본문 다시 스크롤 (프로브 y 1262 등장)
Files 탭 → 7행 표시 후 Outline 복귀 시 rows 10 + selection 유지
```
**A/B 육안 대조**(`22_screenshots_ios/macos/`): 사이드바 세그먼티드·아웃라인 트리·들여쓰기·팔레트(#212426 본문 / #2B2F38 사이드바) 모두 baseline과 동일. `.navigationTitle` 제거가 macOS 윈도우 타이틀에 영향 없음도 확인(양쪽 다 `QA22.md` — DocumentGroup이 이미 제공하던 값).

### 9. iPad 회귀 — 통과

```
Window (0,0,1032,1376) 전체 화면 · 2단 레이아웃 · 선택 없이도 본문 표시
사이드바 행 'Chapter 3' hittable=true → 탭
   본문 헤딩 'Chapter 3 — Tables' y=1193.5 → 686.5   ← 스크롤 발생(문서 끝 클램프)
   cells reporting isSelected=1                       ← 선택 상태가 접근성에 노출됨
fold: rows 10 → 7 (Chapter 1 서브트리만) → 언폴드 10 복원
사이드바 숨김/복원 왕복: rows 10 → 0 → 10
Files 탭 정상
```
ref 기준: ref3 2단 레이아웃 ✓ / ref2 접이식 중첩 아웃라인 ✓ / ref1 다크 팔레트·인라인 스타일·인용문·리스트·코드블록·표(colspan/rowspan 포함) ✓ — 19번 리포트의 iPad 통과 판정 대비 **회귀 없음**.

### 10. FAIL-4 트레이드오프 주장 — **검증됨 (에이전트 주장이 맞다)**

"`.toolbar(.hidden, for: .navigationBar)`로 back 버튼을 없애면 사이드바 복귀 수단까지 사라진다"는 주장을 **구조적으로 직접 재현**했다. 사이드바 토글이 어느 내비 바에 속하는지 상태별로 계측:

```
[사이드바 표시 중]
  BAR '...NavigationStackHosting' frame=(0, 86, 1032, 54)     ← detail 컬럼 바
      button 'Back'          frame=(270, 86, 44, 44)          ← 문제의 떠 있는 back 버튼
  BAR '...NavigationStackHosting' frame=(10, 86, 240, 54)     ← sidebar 컬럼 바
      button 'Hide Sidebar'  frame=(191.5, 90, 54.5, 36)      ← 토글은 여기 있음

[사이드바 숨김 후]
  BAR '...NavigationStackHosting' frame=(0, 86, 1032, 54)     ← detail 컬럼 바
      button 'Show Sidebar'  frame=(14, 90, 36, 36)           ← 토글이 detail 바로 이동!
      button 'Back'          frame=(66, 86, 44, 44)
```

즉 사이드바가 접히면 `Show Sidebar`가 **detail 컬럼의 내비 바로 옮겨온다.** 그 바를 숨기면 복귀 수단이 사라진다 — 에이전트의 `toggle still present: false` 측정과 논리적으로 일치한다. **이 트레이드오프 판단 자체는 타당하다.**

---

## 실패 / 지적 (전부 비블로킹)

### F-1 — iPhone 문서 화면은 여전히 내비 바 2단 (에이전트 서술 과대)

`21_app_summary.md` 표의 "내비 바: `["QA-Sample","Outline"]` 2단 → **아웃라인 화면 `["QA-Sample"]` 1단**"은 **아웃라인 화면에 한해서만** 참이다. iPhone에서 문서를 열었을 때 착지하는 **문서 화면은 여전히 2단**이다:

```
navbars on open = ["QA-Sample"@y=62 h54, "_TtGC7SwiftUI32NavigationStackHosting"@y=116 h54]
→ 콘텐츠 시작 y≈170 (874pt 중 약 19%)
```
`22_screenshots_ios/iphone17/20_after_row_tap.png`에서 **원형 back 버튼 2개가 세로로 겹쳐 있고**, 반투명 바 아래로 코드블록 텍스트가 비쳐 보인다.

다만 FAIL-4의 실질(=같은 곳으로 가는 back 2개)은 **해소됐다**: 바깥 `Back`은 파일 브라우저로, 안쪽 `QA-Sample`은 아웃라인으로 — 서로 다른 목적지다. 안쪽 바는 compact에서 아웃라인 복귀의 유일한 경로이므로 제거 대상도 아니다.

**조치:** 코드 수정 불필요. `21_app_summary.md`/후속 문서의 문구만 "아웃라인 화면 한정"으로 정정할 것. 26% → 19%로 개선된 것은 사실.

### F-2 — iOS 내비 바 타이틀·상태 바가 라이트 외형으로 렌더링 (대비 2.22:1) — **이번 커밋이 만든 문제 아님**

```
내비 바 'QA-Sample' 영역 : 배경 #404651 / 글리프 #000000 → 2.22:1
상태 바 시계 '12:23'     : 배경 #404651 / 글리프 #000000 → 2.22:1
```
WCAG AA(4.5:1)는 물론 대형 텍스트 기준(3:1)에도 미달이다. FAIL-3(1.6:1)과 **같은 계열의 가독성 결함**이 크롬 쪽에 남아 있다.

**단, 회귀가 아니다.** 수정 이전 스크린샷(`19_screenshots_ios/iphone17_launchscreen_patched/02_outline.png`)의 동일 영역을 재계측한 결과 **완전히 동일한 `#404651`/`#000000`/2.22:1**이었다. 이전에는 리스트가 순백이라 이 문제가 묻혀 있었고, 리스트가 어두워지면서 드러난 것이다.

**원인 및 조치(후속 트랙 권장):** 앱이 `.preferredColorScheme(.dark)`를 어디에도 걸지 않아 시스템 크롬(상태 바·내비 바·세그먼티드 컨트롤)이 라이트 외형으로 그려진다. SPEC §3.2 "시스템 colorScheme과 무관하게 다크"와 어긋난다. `MarkdownViewerApp`의 `DocumentGroup` 콘텐츠 또는 `ContentView` 최상위에 `.preferredColorScheme(.dark)` 한 줄이면 상태 바 글리프·내비 바 타이틀·세그먼티드 컨트롤이 함께 다크로 정렬된다. **이번 커밋의 병합을 막을 사유는 아니다.**

### F-3 — FAIL-4 iPad 잔여 이슈의 "대안이 더 나쁘다" 결론은 과함 (판단 보완)

에이전트가 기각한 두 대안(`.navigationBarBackButtonHidden`, `.toolbar(.hidden)`)은 기각이 **타당하다**(위 10항에서 직접 재현). 그러나 검토되지 않은 제3의 대안이 있고, 그쪽이 현상 유지보다 낫다.

실제 피해는 "버튼이 존재하는 것"이 아니라 **버튼이 본문 글자를 가리는 것**이다(`22_screenshots_ios/ipad_pro13/20_after_row_tap.png`에서 `1.2 Lists` 헤딩을 가림 — 19번 리포트가 지적한 그대로 재현됨). 그리고 이 버튼은 **스크롤과 무관하게 고정**이다:

```
문서 최상단일 때 : BackButton frame=(270, 86, 44, 44)
스크롤한 뒤     : BackButton frame=(270, 86, 44, 44)   ← 동일
```

따라서 detail의 스크롤 콘텐츠에 상단 인셋(`.safeAreaInset(edge: .top)` 약 48pt, 또는 `.contentMargins(.top, 48, for: .scrollContent)`)을 iOS regular 폭에 한해 주면, **어떤 컨트롤도 제거하지 않은 채** 본문이 버튼 아래로 지나가는 현상만 없앨 수 있다. 세로 공간 48pt를 내주는 게 유일한 비용이다.

**결론:** 잔여 이슈로 남기는 결정 자체는 수용 가능(비블로킹·미관). 다만 "대안이 더 나쁘다"는 단정은 근거가 불완전하며, 위 인셋 방식을 **후속 개선 항목으로 등록**할 것을 권장한다. 이번 커밋을 되돌리거나 막을 사유는 아니다.

---

## 미검증 (환경 제약 / 범위 밖)

- **실기기(디바이스)**: 시뮬레이터만 사용. 미보유.
- **실제 손가락 터치**: XCUITest 합성 이벤트로만 측정. 다만 이전에 `hittable:false`로 실패하던 요소가 이번엔 `hittable:true`로 실제 상태 변화를 일으켰으므로 신뢰도는 높다. 육안/수동 확인 1회는 여전히 권장.
- **iPad Slide Over(compact 폭 iPad)**: 미측정. 분기 기준이 `horizontalSizeClass`이므로 iPhone과 같은 `.rowTap` 경로를 타도록 **코드상으로는** 되어 있으나 실행 확인은 못 했다.
- **이미 선택된 헤딩을 compact에서 다시 탭했을 때**: `onActivate`가 매번 발화해 문서로 복귀한다는 코드 주석의 설계 주장을 실행으로 확인하지 못했다(`selection` 무변화 → `onChange` 미발화 → detail의 `.onAppear` 캐치업에 의존하는 경로).
- **Dynamic Type / VoiceOver / 가로 방향**: 미측정.
- **Files 탭 행 열기**: v1 스텁(SPEC §5), 범위 밖.

---

## 결론 — `PLAN.md` 6.4 체크 가능 여부

**체크해도 된다. 현재 6.4에 달린 "iOS(iPhone/iPad)는 시뮬레이터 런타임 미설치로 미검증 — macOS 한정 확인" 단서는 제거할 수 있다.**

근거:
1. 6.4의 요구사항은 "`ref1/ref2/ref3`와 실제 렌더링 결과 육안 비교"다. **macOS·iPad·iPhone 세 폼팩터 모두** 실행 스크린샷으로 대조를 마쳤고(`_workspace/22_screenshots_ios/`), ref1(다크 팔레트·인라인 스타일) / ref2(접이식 중첩 아웃라인) / ref3(2단 레이아웃, iPhone은 CLAUDE.md 규정대로 스택으로 collapse) 기준을 모두 만족한다.
2. 19번 리포트가 6.4 보류 사유로 든 것은 **블로킹 결함 2건(FAIL-1/FAIL-2)** 이었고, 둘 다 이번에 독립 재현으로 해소를 확인했다.
3. **iPad back 버튼은 체크 보류 사유가 되지 않는다.** ⓐ 미관 문제이지 기능 차단이 아니고(모든 컨트롤이 도달 가능), ⓑ 제거 시 사이드바 복귀 불가라는 트레이드오프를 내가 직접 계측해 확인했으며, ⓒ 그럼에도 무해한 완화책(F-3의 상단 인셋)이 존재하므로 영구 결함이 아니라 **후속 개선 항목**으로 분류하는 것이 맞다.

**단, 문서 갱신 시 함께 처리할 것:**
- `21_app_summary.md`의 iPhone 내비 바 표현을 "아웃라인 화면 한정"으로 정정 (F-1)
- 알려진 비블로킹 잔여 이슈 2건을 `CLAUDE.md`의 "What's not built yet"에 등록:
  - iPad detail 페인의 떠 있는 back 버튼이 본문을 가림 (완화책: 상단 인셋)
  - iOS 시스템 크롬이 라이트 외형으로 렌더링되어 2.22:1 (해결책: `.preferredColorScheme(.dark)`) — **이번 커밋과 무관한 선재 결함**

## 산출물

```
_workspace/22_qa_report_ios.md                     이 리포트
_workspace/22_screenshots_ios/iphone17/            iPhone 17 실측 (00 열기 / 10 아웃라인 / 20 행탭 / 30 폴드 / 40 Files / 50 복귀)
_workspace/22_screenshots_ios/ipad_pro13/          iPad Pro 13-inch (M5) 회귀
_workspace/22_screenshots_ios/macos/               macOS A/B (baseline = 4f8eca9~1, postfix = 4f8eca9)
```
