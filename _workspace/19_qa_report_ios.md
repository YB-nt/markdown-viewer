# QA 리포트 19 — iOS / iPadOS 실기(시뮬레이터) 검증

입력: `_workspace/18_input.md` · 소스 변경 없음 · 메인 워킹트리 · 2026-08-23

## 요약

| 플랫폼 | 판정 |
|--------|------|
| **iPadOS (regular 폭)** | **통과** — ref1/ref2/ref3 UX가 macOS와 동등하게 재현됨. 팔레트는 ref1과 픽셀 단위로 일치. |
| **iOS (iPhone, compact 폭)** | **실패** — 블로킹 결함 2건 + 가독성 결함 1건. **문서를 열 수는 있으나 렌더링된 본문에 도달할 방법이 전혀 없음.** |

`PLAN.md` 6.4는 **아직 체크하면 안 된다** (iPhone 레그 실패).

---

## 검증 환경 / 실행 로그

```
xcodebuild 26.6 (17F113)
runtime : iOS 26.5 (26.5 - 23F77)
devices : iPhone 17            E2524D52-4CA6-42A7-B861-FB2112738683  → Booted
          iPad Pro 13-inch (M5) D68E64E4-7749-4371-9114-A270B07761AF  → Booted
locale  : 두 기기 모두 en-US 로 변경 후 재부팅 (기본 ko-KR 라벨이 자동화에 불안정)
install : xcrun simctl install <udid> .../Debug-iphonesimulator/MarkdownViewer.app  → OK (양쪽)
launch  : xcrun simctl launch <udid> com.markdownviewer.app.MarkdownViewer-iOS      → pid 획득, 크래시 없음
```

### 테스트 문서 주입 방법

`DocumentGroup(viewing:)`이라 문서를 열어야 렌더링을 볼 수 있는데, iOS 시뮬레이터에는 파일 푸시 명령이 없다.
각 기기의 **"On My iPhone/iPad" 로컬 파일 프로바이더 컨테이너**에 직접 복사하는 방법이 가장 안정적이었다.

```
<Device>/data/Containers/Shared/AppGroup/<group.com.apple.FileProvider.LocalStorage>/File Provider Storage/QA-Sample.md
```

문서 원본: `_workspace/19_screenshots_ios/QA-Sample.md`
(헤딩 4단 중첩 10개 · 굵게/기울임/인라인코드/취소선/링크 · 인용문 · 중첩 불릿/번호/태스크 리스트 · 언어태그 있는/없는 코드블록 · 정렬 지정 GFM 표 · colspan+rowspan 표)

### UI 조작 방법 (중요 — 결함 판정의 신뢰도와 직결)

호스트 GUI 자동화는 이 머신의 TCC 권한 때문에 사용 불가였다 (`screencapture` → 전체 검정, System Events → Simulator 윈도우 0개).
대신 **XCUITest 하네스를 스크래치패드에 별도 생성**해 `XCUIApplication(bundleIdentifier:)`로 이미 설치된 앱을 구동했다. **저장소 파일은 하나도 건드리지 않았다.**

```
/private/tmp/claude-501/.../scratchpad/UIDriver/   (project.yml + 더미 앱 + DriveTests.swift)
```

스크린샷·접근성 트리는 러너 컨테이너의 `Documents/`에 기록한 뒤 호스트로 복사했다.

**측정 중 걸러낸 오염원 2가지** (초기 실행에서 오탐을 유발했음 — 최종 결과에는 제거된 상태):
- iOS 26 "QuickPath 키보드 소개" 시스템 시트가 화면 하단 절반을 덮음 → `Continue` 자동 탭으로 해제
- 문서명 인라인 편집 필드가 first responder를 가져가 소프트 키보드가 올라옴 → escape로 해제
최종 실행은 전부 `keyboards: 0`, 방해 시트 없음 상태에서 측정했다.

---

## 통과

### iPadOS (regular 폭) — `_workspace/19_screenshots_ios/ipad_pro13/`

- **ref3 대비 2단 레이아웃**: 좌 아웃라인 사이드바 + 우 렌더링 페인이 macOS와 동등하게 표시됨. 아무것도 선택하지 않은 최초 상태에서도 본문이 이미 보인다 (`intro paragraph visible with no selection: true`, frame `(274.0, 228.5, 731.0, 41.0)`). → `31_two_column.png`
- **ref1 대비 다크 팔레트 — 픽셀 단위 일치**:

  | 항목 | ref1.png | iPad 실측 |
  |------|----------|-----------|
  | 본문 배경 | `#25282B` (83.7%) | `#25282B` (78.1%) |
  | 본문 텍스트 | `#D0D0D0` | `#D0D0D0` |
  | 사이드바 | — | `#313640` |
  | 코드블록 패널 | — | `#2B2F35` |

- **ref2 대비 접이식 아웃라인**: 4단 깊이 들여쓰기, 부모 행에만 chevron 표시, 리프 행 chevron은 `Disabled` 상태로 자리만 유지 → 제목 정렬 유지. `Chapter 1` chevron 탭 시 `1.1 / 1.1.1 / 1.2`가 **정확히 그 서브트리만** 사라짐:
  ```
  before: [... "Chapter 1 — Inline styles", "1.1 Nested heading", "1.1.1 Third level", "1.2 Lists", "Chapter 2 — Code", ...]
  after:  [... "Chapter 1 — Inline styles", "Chapter 2 — Code", ...]
  ```
  → `21_after_fold.png`
- **아웃라인 추출 정확도**: 문서의 헤딩 10개가 순서대로 전부 나옴 — `Markdown Viewer QA / Chapter 1 — Inline styles / 1.1 Nested heading / 1.1.1 Third level / 1.2 Lists / Chapter 2 — Code / Chapter 3 — Tables / 3.1 After the tables / Chapter 4 — Scroll target / 4.1 Last leaf`.
- **SPEC §4.2 헤딩 스크롤**: `Chapter 3 — Tables` 선택 → 해당 헤딩으로 스크롤 + 행 하이라이트 확인. `Chapter 4` 선택, 다시 최상단 `Markdown Viewer QA` 선택 모두 동작 (`End of document` 프로브 y좌표가 `1308.5 → 1791.5`로 이동). → `41_scrolled_to_*.png`
- **인라인 스타일 (ref1)**: 굵게 / 기울임 / 인라인 코드 칩 / 취소선 / 밑줄 링크 전부 렌더링.
- **인용문**: 좌측 세로 룰 + 흐린 이탤릭 — ref1과 동일한 처리.
- **리스트**: 중첩 불릿, 번호 매기기, 태스크 리스트 체크박스(체크/비체크) 모두 정상.
- **코드블록**: 언어 태그 유무 무관하게 고정폭 + 어두운 패널. 태그 없는 블록의 들여쓰기/다중 공백 보존 확인.
- **표**: 정렬 지정 표에서 좌/중앙/우 정렬이 실제로 다르게 적용됨. colspan 표는 `spans two columns`가 A+B 두 칸을 차지하고 `z`가 C에, rowspan 표는 다음 행의 A열이 비고 `s`/`t`가 B/C에 배치 — 파서 계약대로 렌더링됨.
- **Files 탭 / 최근 문서**: iOS에서도 `documentConfiguration?.fileURL`이 해석되어 열었던 문서가 기록됨 (iPhone `live_now.png`에서도 동일 확인).
- **크래시 없음**: 두 기기 모두 실행/문서 열기/스크롤 전 구간에서 크래시·행 없음.
- **`#if os(...)` 부재에 대한 기존 판단**: 렌더러(본문 렌더링) 쪽은 실제로 문제 없음이 확인됐다 — iPad 렌더링 결과가 macOS와 동일. **단, 아래 실패 항목들은 렌더러가 아니라 `ContentView`의 사이드바/셸 레이어에서 발생**하며, 이 부분은 플랫폼 분기 없이는 동작이 갈린다는 것이 이번에 드러났다.

### 공통

- iPad는 런치 스크린 키 유무와 무관하게 전체 화면 (`1032x1376`) — 아래 FAIL-1의 영향을 받지 않음.

---

## 실패 (수정 필요)

### FAIL-1 — iPhone에서 앱이 레거시 레터박스 모드로 실행됨 (블로킹, iPhone 전용)

**증상**: iPhone 17 화면은 `402x874pt`인데 앱 윈도우가 `{{0.0, 135.5}, {402.0, 603.0}}`. 위아래에 검은 띠가 남고 앱은 절대 전체 화면이 되지 않는다. `402:603 = 2:3`, 즉 원조 iPhone 종횡비 호환 모드다.

- 근거: `_workspace/19_screenshots_ios/iphone17_asbuilt/live_now.png`, `14_sidebar.png` (검은 띠 육안 확인)
- 접근성 트리: `Window (Main), {{0.0, 135.5}, {402.0, 603.0}}`

**원인**: 빌드된 `MarkdownViewer.app/Info.plist`에 `UILaunchScreen` / `UILaunchStoryboardName`이 **둘 다 없다**. `project.yml`이 `GENERATE_INFOPLIST_FILE: YES`만 켜고 런치스크린 생성 키를 켜지 않아서, Xcode 템플릿이 자동으로 넣어주는 항목이 빠졌다. 런치 스크린이 없는 앱을 iOS는 구형 앱으로 간주해 호환 스케일링한다.

**증명**: 저장소 파일을 건드리지 않고 커맨드라인 빌드 설정만 덮어써서 재빌드했더니 레터박스가 사라졌다.
```
xcodebuild -scheme MarkdownViewer_iOS ... INFOPLIST_KEY_UILaunchScreen_Generation=YES build
→ Info.plist에 <key>UILaunchScreen</key> 생성됨
→ Window (Main) == {{0.0, 0.0}, {402.0, 874.0}}   (전체 화면)
```

**수정 방법** — `project.yml:19` `targets.MarkdownViewer.settings.base`에 한 줄 추가 후 `xcodegen generate`:
```yaml
        INFOPLIST_KEY_UILaunchScreen_Generation: YES
```

### FAIL-2 — iPhone compact 폭에서 아웃라인 사이드바가 완전히 비반응 (블로킹, iPhone 전용)

**증상**: 아웃라인 행을 탭해도 **아무 일도 일어나지 않는다.** 선택 하이라이트 없음, detail 푸시 없음. 접이식 chevron(진짜 `Button`)도 반응하지 않는다.

FAIL-1을 패치한 빌드 + 방해 시트/키보드 전부 제거한 상태(`keyboards: 0`)에서 측정한 최종 결과:

```
[행 선택]  navbars before: ["QA-Sample", "Outline"]
           navbars after:  ["QA-Sample", "Outline"]      ← 변화 없음
           detail body visible: false
           row hittable: false   frame: (16.0, 508.3, 370.0, 52.0)
[chevron]  exists: true  hittable: false  frame: (44.0, 320.3, 12.0, 12.0)
           before/after 행 목록 완전 동일 (changed: false)
[전체]     app.scrollViews.count == 0    ← detail의 ScrollView가 아예 인스턴스화되지 않음
```

- `.tap()`, 요소 중심 좌표 탭, 윈도우 정규화 절대좌표 탭 **세 방식 모두** 실패.
- 같은 하네스로 **같은 화면의 Files/Outline 세그먼티드 컨트롤은 정상 동작** → 터치 좌표 변환 자체는 정상.
- 같은 하네스 + 같은 바이너리로 **iPad에서는 전부 정상** (`row hittable: true`, chevron `hittable: true`, 접기 동작, 스크롤 동작).
- 근거 스크린샷: `iphone17_launchscreen_patched/11_after_select.png`, `21_after_fold.png`

**사용자 영향**: iPhone에서 문서를 열면 아웃라인만 보이고 **렌더링된 본문에 도달할 경로가 전혀 없다.** 사이드바의 back 버튼 2개는 둘 다 문서 브라우저로 되돌아갈 뿐이다. v1 기능의 핵심이 iPhone에서 사용 불가 상태.

**추정 메커니즘 (가설 — App 엔지니어 확인 필요)**: `NavigationSplitView`가 compact에서 collapse되면 사이드바 컬럼이 "사이드바"로서의 의미를 잃는다. 그 결과 (a) `.listStyle(.sidebar)`가 iOS 기본 inset-grouped로 격하되고(FAIL-3의 원인이기도 함) (b) `List(selection:)`이 편집 모드에서만 동작하는 iOS 기본 선택 의미로 되돌아가 탭이 먹지 않는 것으로 보인다. macOS의 AppKit 리스트는 클릭으로 선택되므로 트랙 E의 macOS QA가 이 경로를 통과시켰다.

**검토할 수정 방향** (`MarkdownViewer/Views/ContentView.swift:130` + `OutlineTreeView.swift:33-36`):
1. 행을 `NavigationLink(value: row.item.id)`로 감싸고 detail 컬럼에 `.navigationDestination(for:)`을 두는 방식 — collapse 시 푸시가 SwiftUI 기본 동작으로 보장됨.
2. `OutlineRow`에 명시적 `.onTapGesture { selection = item.id }`를 추가 (단 `OutlineTreeView.swift:10-19` 문서 주석이 "탭 핸들러를 쓰지 않는 이유"를 길게 설명하므로, 채택 시 그 주석도 함께 갱신해야 함).
3. `NavigationSplitView(preferredCompactColumn:)`로 compact에서 detail을 루트로 두고 아웃라인을 별도 진입점으로 제공.

어느 쪽이든 **macOS 회귀 재확인이 필수**다 (트랙 E가 macOS에서 검증한 경로를 건드리게 됨).

### FAIL-3 — iPhone compact 폭에서 사이드바 리스트가 흰 배경으로 렌더링되어 판독 불가 (iPhone 전용)

**증상**: 아웃라인/Files 리스트 영역만 다크 테마를 벗어나 **순백 카드**로 그려지고, 행 텍스트는 `theme.foreground`(`#D0D0D0`)를 그대로 유지해 사실상 읽을 수 없다.

픽셀 실측 (`iphone17_launchscreen_patched/11_after_select.png`):
```
사이드바 크롬 영역 : #313640 100.0%          ← 정상 (iPad 사이드바와 동일)
아웃라인 리스트 영역: #FFFFFF  96.4%          ← 결함
행 텍스트          : #D0D0D0
```
`#D0D0D0` on `#FFFFFF` 명도 대비 ≈ **1.6:1** (WCAG AA 최소 4.5:1). ref1/ref2의 다크 UX와 정반대.

**원인**: `.scrollContentBackground(.hidden)`는 스크롤 뷰의 배경만 감춘다. collapse된 컬럼에서 iOS가 적용하는 inset-grouped **행(row) 배경**은 감춰지지 않는다.

**수정 방법**:
- `ContentView.swift:130-134` (`outlineList`) — `List` 내부 행에 `.listRowBackground(Color.clear)` 추가, 또는 iOS에서 `.listStyle(.plain)` 사용.
- `ContentView.swift:150-160` (`filesList`) — 동일 처리 필요 (같은 증상, `iphone17_asbuilt/live_now.png`에서 확인).

### FAIL-4 — 내비게이션 바 이중 표시 (양 플랫폼, 비블로킹)

**증상**: `DocumentGroup`이 이미 제공하는 내비게이션 바("QA-Sample") 위에 `ContentView`의 `.navigationTitle(sidebarTab.rawValue)`("Outline")가 **또 하나의 바**를 쌓는다. 같은 곳(문서 브라우저)으로 가는 back 버튼이 2개 생긴다.

- iPhone: 접근성 트리상 `NavigationBar 'QA-Sample'` @ y=213.4 + `NavigationBar 'Outline'` @ y=281.2. 874pt 화면에서 콘텐츠 시작 전 약 **230pt(≈26%)** 를 소비.
- iPad: `navbars: ["QA-Sample", "_TtGC7SwiftUI32NavigationStackHosting", "Outline"]`. 추가로 **detail 페인 좌상단에 원형 back 버튼이 본문 위에 떠서 겹친다** — `41_scrolled_to_Chapter_3_-_Tables.png`에서 `1.2 Lists` 헤딩을 가림.

**수정 방법**: `ContentView.swift:41`의 `.navigationTitle`을 `.navigationBarTitleDisplayMode(.inline)`와 함께 쓰거나, 사이드바 탭 이름은 이미 세그먼티드 컨트롤이 보여주므로 제거를 검토. ref3에도 사이드바 위 별도 타이틀 바는 없다.

---

## 미검증 (환경 제약)

- **실제 손가락 터치**: FAIL-2는 XCUITest 합성 이벤트로 측정했다. 세 가지 탭 방식이 모두 실패했고, 동일 하네스가 iPad와 iPhone 세그먼티드 컨트롤에서는 성공했으므로 신뢰도는 높지만, 사람이 직접 만진 것은 아니다. 수정 후 재검증 시 육안/수동 확인 1회를 권장.
- **실기기(디바이스)**: 시뮬레이터만 사용. 실기기 미보유/미연결.
- **FAIL-1 수정본의 정식 검증**: 커맨드라인 빌드 설정 덮어쓰기로만 증명했다. `project.yml`에 실제로 반영한 뒤 `xcodegen generate` → 재빌드 경로는 미실행 (소스 변경 금지 범위).
- **수정 후 macOS 회귀**: 이번 트랙에서 macOS는 재실행하지 않았다 (소스 변경이 없었으므로 회귀 가능성 없음). FAIL-2/3 수정 시에는 반드시 macOS 재검증 필요.
- **Core 빌드 / 경계면 정합성 재검증**: 소스 변경이 없어 이번 트랙 범위 밖. 직전 상태는 `_workspace/17_qa_report.md` 유효.
- **Dynamic Type / VoiceOver / 가로 방향 / iPad Slide Over(compact 폭 iPad)**: 미측정. 특히 iPad Slide Over는 iPad에서도 compact 폭이 되므로 FAIL-2/3이 재현될 가능성이 높다 — 수정 시 함께 확인할 것.
- **Files 탭 행 열기**: v1 스텁(SPEC §5)이라 미검증 대상.
- **ref2의 cmd+click 점프**: iOS에는 cmd+click이 없다. 동등 동작인 단순 탭으로 검증했다(iPad 통과 / iPhone 실패).

---

## 산출물 경로

```
_workspace/19_qa_report_ios.md                          이 리포트
_workspace/19_screenshots_ios/QA-Sample.md              주입한 테스트 문서
_workspace/19_screenshots_ios/ipad_pro13/               iPad 스크린샷 (통과 근거)
  02_outline.png                                        아웃라인 사이드바
  11_after_select.png                                   행 선택 결과
  21_after_fold.png                                     Chapter 1 접기 결과
  31_two_column.png                                     ref1/ref3 대조용 2단 레이아웃 전경
  41_scrolled_to_Chapter_3_-_Tables.png                 헤딩 스크롤 + 표(colspan/rowspan)
  41_scrolled_to_Chapter_4_-_Scroll_target.png
  41_scrolled_to_Markdown_Viewer_QA.png
  02_outline_asbuilt_no_launchscreen.png                런치스크린 키 없는 빌드(iPad는 영향 없음)
_workspace/19_screenshots_ios/iphone17_asbuilt/         저장소 현재 소스 그대로의 iPhone (레터박스 상태)
  live_now.png, 14_sidebar.png, 10_opened.png 등
_workspace/19_screenshots_ios/iphone17_launchscreen_patched/   FAIL-1만 임시 패치한 iPhone
  02_outline.png, 11_after_select.png, 21_after_fold.png
  keyboard_interference_example*.png                    측정에서 걸러낸 오염 사례(참고용)
```

---

## 오케스트레이터에게 제안하는 후속 조치

**1. 문서 갱신은 지금 해도 되는 것과 아직 안 되는 것이 갈린다.**

지금 바로 고쳐도 되는 것 (doc-only, trunk 정책상 브랜치 없이 커밋 가능):
- `CLAUDE.md` Commands 섹션의 존재하지 않는 디바이스명
  - `iPhone 16` → `iPhone 17`
  - `iPad Pro 13-inch (M4)` → `iPad Pro 13-inch (M5)`
  - 이 머신에서 실제 사용 가능한 전체 목록: iPhone 17 / 17 Pro / 17 Pro Max / 17e / Air, iPad Pro 13-inch (M5) / 11-inch (M5), iPad mini (A17 Pro), iPad Air 13-inch (M4) / 11-inch (M4), iPad (A16)
- `CLAUDE.md` Environment 섹션의 "iOS Simulator builds still fail — the iOS 26.5 platform runtime isn't downloaded" → 런타임 설치 완료, 빌드·실행 모두 됨으로 갱신

**아직 하면 안 되는 것**:
- `CLAUDE.md` "iOS/iPadOS is unverified" 문구를 단순히 "verified"로 바꾸면 안 된다. 정확한 현재 상태는 **"iPadOS는 실기 검증 통과, iPhone(compact 폭)은 미해결 결함 3건"**이다.
- `PLAN.md` 6.4 체크박스는 **체크하지 말 것** — iPhone 레그가 실패다.

**2. 후속 에이전트 호출 제안**

- `swiftui-app-engineer` — FAIL-1(`project.yml` 런치스크린 키), FAIL-2(compact 폭 아웃라인 비반응, 세 가지 수정 방향 중 택1), FAIL-3(`listRowBackground`), FAIL-4(중복 내비게이션 바). 전부 App 타겟/`project.yml` 범위이며 **Core 변경은 불필요하다.**
- Core 에이전트 호출 불필요 — 렌더 트리/아웃라인 추출은 iPad에서 ref1~3 기준을 전부 만족했다.
- 수정 후 재검증 시: iPhone 17 실기 재확인 + **macOS 회귀** + 가능하면 iPad Slide Over(compact 폭 iPad)까지.
