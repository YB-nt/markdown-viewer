# 40 — QA 리포트: Files 탭 제거 + iOS 시스템 rename 복원 (HEAD `cb18d22`)

> **결론: 통과.** 요청된 8개 항목 중 7개 전부 통과, macOS 런타임 1건만 환경 제약으로 미검증.
> QA39가 남긴 유일한 공백(**iPad rename 실제 커밋**)을 이번에 닫았다 — iPad에서도 열려 있는
> 문서를 연속 2회 rename해 디스크 파일명이 실제로 바뀌는 것을 호스트 측 디렉터리 감시로 확인했다.
> 26번 QA FAIL-1(rename 데드락)은 iPhone·iPad 어느 쪽에서도 재현되지 않았다.

검증 위치: **메인 워킹트리**(격리 없음), `/Users/yyb/project/claude-project/markdown-viewer`,
HEAD `cb18d22eba70374045ec494e02da5d94ad301a7f`, working tree clean.
드라이버는 QA39 것을 재사용하지 않고 이 워킹트리를 소스로 하는 새 프로젝트(`QA40Driver`)로
다시 만들어 어서션을 재유도했다. 로그·스크린샷: `_workspace/40_screenshots/`.

---

## 통과

### 1. Files 탭 잔재 완전 제거 — 소스 0건, 런타임 0건

**정적**: `grep -rn "SidebarTab\|RecentDocumentsStore\|filesList\|DocumentTitleMenuSuppression" MarkdownViewer/`
→ 히트 2건이지만 **둘 다 주석**이며, 사라진 모디파이어를 "이제는 없다"고 명시적으로 설명하는
문장이다(`ContentView.swift:160`, `ContentView.swift:328`). 실행 코드 잔재 0건.

- `recentDocuments` / `sidebarTab` / `beginRename` / `commitRename` / `isRenamePresented`
  대소문자 무시 grep → **0건**.
- `MarkdownViewer/RecentDocumentsStore.swift` 부재 확인 (파일 트리: `MarkdownFile.swift`,
  `MarkdownViewerApp.swift`, `Theme/`×2, `Views/`×7).
- `sidebar`는 `outlineList` 한 줄 + `.background`/`.foregroundStyle`뿐 (`ContentView.swift:215-222`).

**런타임** (검사 라벨: `Files`, `No recent documents`, `Remove from Recents`, `Rename…`,
그리고 QA39가 검사하지 않던 **`XCUIElementType.segmentedControl` 자체**를 추가):

| 화면 상태 | 세그먼티드 컨트롤 | Files 잔재 |
|---|---|---|
| iPhone 문서 화면 | 0 | 0 |
| iPhone 아웃라인 화면 | 0 | 0 |
| iPhone rename 2회 후 아웃라인 | 0 | 0 |
| iPad 실행 직후(2단) | 0 | 0 |
| iPad 사이드바 토글 4회 각 상태 | 0 | 0 |
| iPad rename 2회 후 | 0 | 0 |

`iphone_01_outline.png` / `ipad_00_fresh_open.png` 육안 확인: 사이드바에 아웃라인 트리만
있고 세그먼트 컨트롤 없음. iPhone 아웃라인 화면 최상단 셀이 `y=116.0`, 내비 바 바로 아래
**gap 0.0pt** — 피커가 차지하던 자리가 회수된 상태.

### 2. iOS 시스템 rename 실동작 — iPhone (재현 성공)

문서 제목 메뉴(파일명 pill) → **`TITLE-MENU RENAME ITEMS: 1`** (2회 모두). 실제 커밋까지 진행:

```
호스트 측 디렉터리 감시 (0.4s 폴링, _workspace/40_screenshots/disk_timeline_iphone.txt)
16:37:57  QA-Other.md QA-Step2.md QA31.md
16:39:22  QA-Other.md QA-Step2.md QA40iPhoneA.md     ← 1차 rename
16:39:41  QA-Other.md QA-Step2.md QA40iPhoneB.md     ← 2차 rename (이미 한 번 옮긴 파일 대상)
```

- 디스크 파일명 실제 변경 ✅ — `cmp QA40iPhoneB.md QA31.md` → **byte-identical**(1845B).
- 열린 문서 nav bar 타이틀 갱신 ✅ — `navBar[0] id="QA40iPhoneA"` → `"QA40iPhoneB"`,
  툴바 아이템도 `"QA40iPhoneB, Actions Menu"`로 따라감.
- 문서 본문 유지 ✅ — `DOCUMENT STILL RENDERED AFTER RENAME: true` (2회 모두).
- rename 후에도 아웃라인 왕복·헤딩 점프 정상 (`post-rename outline jump: OK`).

### 3. iPad rename **커밋까지** — QA39가 멈춘 지점을 닫음

QA39는 iPad에서 "Rename 메뉴 항목 + 편집 필드 등장"까지만 보고 멈췄다. 원인은 좌표 탭
방식(402x874pt iPhone 키보드 기준)이 1032x1376pt iPad에 안 맞아서였는데, **좌표 탭 자체가
불필요했다**는 것이 이번 프로브(`ipad_keyboard_probe.txt`)의 결론이다:

```
=== SPRINGBOARD tree ===
  keyboards=0 keys=0 textFields=1
  textField (x=59.0 y=37.0 w=280.0 h=34.0) value="QA31"   ← hittable=true
system rename field exists=true hittable=true
  after springboard.typeText("77"): value="77"            ← 동작함
```

QA39가 "`springboard.typeText`는 에러 없이 아무 일도 안 일어남"으로 기록한 것은
**필드를 먼저 탭하지 않았기 때문**이다. `field.tap()` → `springboard.typeText(name)` →
`springboard.typeText("\n")` 순서면 두 기기 모두에서 커밋된다.

```
호스트 측 디렉터리 감시 (_workspace/40_screenshots/disk_timeline_ipad.txt, 최종 런)
16:45:12  QA-Other.md QA-Sample.md QA31.md
16:46:03  QA-Other.md QA-Sample.md QA40iPadA.md     ← 1차 rename
16:46:23  QA-Other.md QA-Sample.md QA40iPadB.md     ← 2차 rename
```

- 제목 메뉴 `RENAME-BEARING ELEMENTS: 1` (`ipad_03_title_menu.png` 육안 확인 — Rename 1건).
- 디스크 반영 ✅, `cmp` → **byte-identical**.
- nav bar 타이틀 갱신 ✅ — `navBar[0] id="QA31"` → `"QA40iPadA"` → `"QA40iPadB"`.
- rename 후 2단 레이아웃·사이드바 아웃라인·헤딩 점프 전부 유지.

### 4. 26번 QA FAIL-1(rename 데드락) 미재현 — iPhone·iPad 둘 다

FAIL-1의 시그니처는 "타임아웃 없는 메인 큐 데드락 — AX 서버가 다시는 응답하지 않음"이므로,
커밋 **직후** 전체 AX 스냅샷 왕복 시간을 측정했다:

| 기기 | 1차 rename 직후 | 2차 rename 직후 |
|---|---|---|
| iPhone 17 | **0.08s** (103 nodes) | **0.10s** (103 nodes) |
| iPad Pro 13" (M5) | **0.14s** (224 nodes) | **0.14s** (219 nodes) |

네 번 모두 앱이 살아 있었고, 이어지는 아웃라인 왕복·헤딩 점프도 정상 동작했다.
`cb18d22`의 주장(코드 경로가 다르다 — 앱 자체 `NSFileCoordinator` 이동이 아니라
`UIDocumentBrowserViewController`의 것)과 일치한다. **2회 연속** rename이 중요한데,
두 번째는 이미 한 번 옮긴 파일을 다시 옮기는, FAIL-1이 깨졌던 바로 그 모양이다.

### 5. 회귀 없음

| 항목 | 측정 |
|---|---|
| iPhone 컴팩트 단일 내비 바 | 문서 화면 `navigation bars: 1`, 한 바 안에 `["Back", "Outline", "QA31, Actions Menu"]` 3개 전부. 아웃라인 화면도 `1` |
| iPhone 아웃라인 헤딩 점프 | `HEADING JUMPS: 3/3` (Chapter 4 / Chapter 1 / 1.2 Lists), rename 2회 후 추가 1회도 성공 |
| iPad 기본 2단 레이아웃 | 실행 직후 `cells=10`, 사이드바 컬럼에 아웃라인 8행 표시 |
| iPad 사이드바 토글 1개 | 토글 4회 왕복 전 구간 `total=1` (숨김 상태 `own=1 system=0`, 표시 상태 `own=0 system=1`) |
| F-3 스크롤 시 비침 없음 | **픽셀 측정**(아래) |

**F-3는 프레임이 아니라 픽셀로 측정했다.** AX 프레임 교차만 보면 스크롤된 본문 노드가
band 안(`y<48`)에 7개 잡히는데, 이것은 결함이 아니라 **설계상 정상**이다 —
`safeAreaInset`은 스크롤 뷰를 클립하지 않으므로 콘텐츠는 실제로 band 뒤에 *배치*되고,
수정의 요지는 band를 불투명하게 만들어 *그려지지* 않게 한 것이다(CLAUDE.md도 "frame
intersection alone under-reports here"로 같은 주의를 기록하고 있다). `ipad_01_jump.png`
(헤딩 점프로 문서가 스크롤된 상태)를 직접 샘플링:

```
F-3 band (detail column, x=270..1030pt, y=86..134pt) — 145,920px
   최다 색상: #25282b ×145,603 (= MarkdownTheme.dark.background)
   최대 휘도 39.6 (= 배경 휘도), 배경+25 초과 픽셀: 0 (0.000%)

대조군: 같은 컬럼 250pt 아래 본문 스트립 (y=340..380pt) — 121,600px
   최다 색상: #25282b ×116,748, #d0d0d0 ×1,696 (= theme.foreground)
   최대 휘도 208.0, 배경+25 초과 픽셀: 3,988 (3.280%)
```

검출기가 실제 본문 텍스트에는 3,988픽셀 반응하는데 band 영역에는 **0픽셀** — 비침 없음.

### 6. 문서 갱신 — 코드 상태와 일치

`CLAUDE.md` / `SPEC.md` / `PLAN.md` 전수 grep(`Files 탭|Files tab|Files/Outline|
RecentDocumentsStore|최근 연 문서|recents`) 결과 **존재하지 않는 기능을 있는 것처럼
서술하는 문구 0건**. 모든 언급이 취소선 처리되었거나 "제거됨"으로 명시돼 있다:

- `SPEC.md` §5 — 제목이 `~~구현됨~~ → **2026-08-26 제거됨**`, 원문 명세는 취소선으로 보존하고
  제거 사유·함께 사라진 것·근거 문서를 인용 블록으로 추가. §5.1(rename 플랫폼 위임) 신설,
  §6 검증 매핑 행도 갱신.
- `PLAN.md` — Phase 5 제목에 되돌림 표기, 5.1 취소선 + 사유, 5.3(시스템 rename 복원) 신설,
  트랙 표의 5.1도 취소선.
- `CLAUDE.md` — "What's built"에서 Files 탭 삭제, "What's not built yet"이 "스텁"이 아니라
  "제거됨 + 사유"로 갱신, `ref3.png` 설명에 "Files 절반은 의도적 divergence" 명시.

**사실 확인**: CLAUDE.md의 "macOS's proxy-icon rename was never touched" 주장을 검증했다.
삭제된 `DocumentTitleMenuSuppression`은 `#if os(iOS) … #else content #endif` 가드였으므로
(`git show cb18d22~1:MarkdownViewer/Views/ContentView.swift:700-715`) macOS에는 애초에
영향이 없었다 — 주장 정확.

### 7. 빌드 / Core 무변경 / 레이어 분리

```
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'                → ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS   -destination '…name=iPhone 17'               → ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS   -destination '…name=iPad Pro 13-inch (M5)'   → ** BUILD SUCCEEDED **
swift build --package-path MarkdownViewerCore                                        → Build complete
swift test  --package-path MarkdownViewerCore                                        → 46/46, 0 failures
xcodegen generate                                                                    → 성공
git diff --stat cb18d22~1 cb18d22 -- MarkdownViewerCore/ project.yml                 → 0건 (무변경)
```

- `project.yml`은 `sources: [path: MarkdownViewer]`로 디렉터리를 통째로 가리키므로 파일 1개
  삭제에 YAML 변경이 불필요하며, `xcodegen generate` 재실행만으로 동기화된다 — 실제로 재생성
  후 3개 destination 모두 빌드 성공하므로 동기화 확인됨.
- 레이어 규칙: `MarkdownViewerCore/Sources/`에 `import SwiftUI|UIKit|AppKit` **0건**,
  `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) **0건**.

**경계면 대조 (양쪽 동시 읽기)** — Core 공개 선언 ↔ App 소비처:

| Core 선언 | App 사용처 | 일치 |
|---|---|---|
| `MarkdownRenderer.render(_ markdown: String) -> [RenderBlock]` | `ContentView.swift:203` `MarkdownRenderer.render(text)` | ✅ 인자 라벨 없음, 반환 `[RenderBlock]` → `@State blocks` |
| `MarkdownOutline.extract(from markdown: String) -> [OutlineItem]` | `ContentView.swift:204` `MarkdownOutline.extract(from: text)` | ✅ |
| `OutlineItem.id: Int` | `OutlineTreeView.swift:70,72,73,76,87,98,132,169,171` (선택/스크롤 앵커) | ✅ §2.3 패리티 게이트대로 `RenderBlock.heading` id와 동일 값 사용 |
| `OutlineItem.level: Int` | `OutlineTreeView.swift:139` `OutlineTypography.row(level: item.level)` | ✅ 타이포그래피용 — `id`와 혼동 없음 |
| `OutlineItem.title: String` | `OutlineTreeView.swift:138` `Text(item.title)` | ✅ |
| `OutlineItem.children: [OutlineItem]` | `OutlineTreeView.swift:99,131` 재귀 평탄화 | ✅ |

이번 변경이 Core API를 하나도 건드리지 않았고(신규 소비 0건), 삭제된 `RecentDocumentsStore`는
Core를 참조하지 않던 App 전용 타입이었으므로 경계면 자체가 변하지 않았다.

### 8. 호스트 설정 — `ConnectHardwareKeyboard = 0` (그대로 둠)

```
$ defaults read com.apple.iphonesimulator ConnectHardwareKeyboard
0
```

QA39가 이 세션 중 껐고, **되돌리지 않았다**. 판단 근거:

- 이번 검증에서 이 값이 **꺼져 있어야 재현되는지는 확인되지 않았다.** 이번에 채택한 경로
  (`field.tap()` + `springboard.typeText`)는 온스크린 키보드 좌표에 의존하지 않으므로,
  하드웨어 키보드가 붙어 있어도 동작할 가능성이 높다(미측정).
- 즉 **오케스트레이터가 세션 종료 전 안전하게 원복해도 무방**할 것으로 보인다.
  원복: `defaults delete com.apple.iphonesimulator ConnectHardwareKeyboard` 후 Simulator.app 재시작.
- 다만 이 설정은 프로젝트 밖 시뮬레이터 사용에도 영향을 주는 **호스트 전역 설정**이므로,
  원복 여부는 QA 판정과 무관하게 오케스트레이터가 결정한다.

---

## 실패 (수정 필요)

**없음.** 이번 트랙에서 발견된 제품 결함 0건.

---

## 미검증 (환경 제약)

### macOS 런타임 (요청 §5)

**Mac 화면이 잠겨 있어 검증 불가.** 실패가 아니라 환경 제약이다:

```
$ ./session                      # CGSessionCopyCurrentDictionary
  CGSSessionScreenIsLocked = 1
  CGSSessionScreenLockedTime = 1787730351
```

잠긴 세션에서는 윈도우 서버가 지오메트리를 내주지 않아 `AXWindow` 프레임이 전부
`(x=0 y=0 w=0 h=0)`로 오고, `screencapture`는 완전 검정 이미지를 반환하며, 문서 윈도우의
AX 서브트리(사이드바 내용)에 도달할 수 없다. 잠금 해제는 사용자 암호가 필요하다.

**그럼에도 확인된 것** (`_workspace/40_screenshots/macos_ax.log`):

- 앱이 실행되고 문서를 **실제로 열었다** — `Window` 메뉴가 `QA40mac.md`를 항목으로 갖는다.
- 메뉴 바 `File` 메뉴에 **`Rename…` 항목이 존재**한다 (AppKit 표준 문서 rename).
  단, 잠긴 세션이라 key window가 없어 `enabled` 상태는 판정 불가.
- macOS 빌드 성공.

**확인 못 한 것**: ① 사이드바에 Outline만 있는지 **육안/AX 확인**, ② 윈도우 타이틀바
**프록시 아이콘** rename 동작.

**보조 근거(런타임 관찰 아님, 코드 동일성 논증)**: macOS는 `isCompactSidebar`가 `#else false`로
하드코딩돼 있어(`ContentView.swift:59-65`) `outlineList`의 **regular-width 분기**
(`List(selection:) { OutlineTreeView }` + `.listStyle(.sidebar)`)를 탄다. 이는 iPad
regular width가 타는 분기와 **동일한 코드**이며, iPad에서 세그먼티드 컨트롤 0건·아웃라인
정상 표시가 런타임 실측됐다. 또 삭제된 `DocumentTitleMenuSuppression`이 `#if os(iOS)`
가드였으므로 macOS의 rename 경로에는 이번 변경이 닿지 않는다. 이 두 가지는 macOS가
정상일 **개연성**을 높이지만, 요청받은 육안 확인을 대체하지는 않는다.

**재검증 방법**: Mac 화면 잠금을 해제한 뒤 `_workspace/40_screenshots/`의 절차대로
앱을 실행하고 `scratchpad/qa40_macos.swift`를 다시 돌리면 된다(스크립트는 그대로 재사용 가능).

---

## 참고 — 다음 에이전트를 위한 관찰 사항 (결함 아님)

1. **QA39의 "타이핑 불가" 결론은 부분적으로 틀렸다.** 시스템 rename 필드는
   `field.tap()`을 먼저 하면 `springboard.typeText`로 iPhone·iPad 모두 구동된다.
   앞으로 이 경로를 검증할 때 402x874pt 좌표 테이블은 불필요하다
   (`_workspace/40_screenshots/ipad_keyboard_probe.txt`).
2. **문서의 검증 범위 문구가 이제 보수적이다.** `CLAUDE.md`와 `PLAN.md` 5.3은 rename 실동작을
   "iPhone 17 실측"으로만 기록하고 있는데, 이번에 iPad 커밋까지 확인됐다. 부정확한 서술은
   아니므로(과대주장이 아니라 과소주장) 실패로 잡지 않았지만, 갱신하면 더 정확해진다.
3. **`CLAUDE.md`의 디렉터리 레이아웃 트리가 선행 stale 상태다** — `Theme/`, `RenderTree.swift`,
   `MarkdownRenderer.swift`, `OutlineTreeView.swift` 등이 빠져 있다. `RecentDocumentsStore.swift`는
   애초에 실려 있지 않았으므로 **이번 변경이 만든 문제가 아니다**. 범위 밖으로 두었다.
4. iPhone 컴팩트에서 스크롤한 본문이 남은 내비 바 블러를 비치는 기존 이슈
   (`_workspace/32_qa_report.md` "참고")는 이번에도 그대로다 — 이번 트랙 범위 밖.

---

## 최종 판정

**통과.** `cb18d22`는 주장한 것을 실제로 했다 — Files 탭은 소스·런타임 양쪽에서 완전히
사라졌고, iOS 시스템 rename은 iPhone과 **iPad 모두에서** 열린 문서를 연속 2회 실제로
이름 변경하며(디스크 반영 + nav bar 갱신, byte-identical), 26번 QA FAIL-1 데드락은
네 번의 커밋 어디에서도 재현되지 않았다(0.08–0.14s 응답). 회귀 없음, 3개 destination 빌드
성공, Core 무변경(46/46), 레이어 규칙 준수, 문서 정확. 제품 결함 0건.
**미해결 항목은 macOS 런타임 육안 확인 1건뿐이며, 이는 Mac 화면 잠금이라는 환경 제약이지
결함이 아니다.**
