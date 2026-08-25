# QA 리포트 28 — 커밋 `b3e31a2` 재검증 (FAIL-1 / FAIL-2 수정 확인)

입력: `_workspace/26_qa_report.md`(이전 QA) · `_workspace/27_app_summary.md`(App 에이전트 주장)
대상: `b3e31a2` — `MarkdownViewer/RecentDocumentsStore.swift`, `MarkdownViewer/Views/ContentView.swift` · Core 무변경
작업 방식: **격리 없이 메인 트리** · 저장소 소스 무변경 · 2026-08-24

## 요약

| 항목 | 판정 |
|------|------|
| **FAIL-1 — 열린 문서 rename 시 iOS/iPadOS 영구 프리즈** | **PASS (해결됨)** — iPhone 0.07~0.08s, iPad 0.07s 응답. 프리즈 재현 안 됨 |
| **FAIL-2 — 시스템 Rename 필 억제 무효** | **PASS (해결됨)** — 메뉴 항목 `Rename` 소멸, 메뉴 자체가 안 열림 |
| 회귀 — 열려 있지 않은 문서 rename (iOS/iPadOS/macOS) | 통과 |
| 회귀 — 중복 이름 거부 알림 (iOS/iPadOS/macOS) | 통과 |
| 회귀 — macOS 열린 문서 rename + 윈도우 타이틀 추종 | 통과 |
| 추가 — 열린 문서 **연속 2회** rename (스토어 재포인팅) | 통과 (신규 검증) |
| 빌드 3종 + Core `swift build`/`swift test` | 통과 |
| 경계면 / 레이어 규칙 / `project.yml` 동기화 | 통과 |
| `27_app_summary.md` 서술 정확도 | 정확 — 검증한 모든 주장이 실측과 일치 |

**결론: 26번 리포트의 블로킹 결함 FAIL-1과 FAIL-2는 모두 실제로 해결됐다.** 잔여 한계(필/셰브런 컨트롤 잔존)는 App 에이전트가 보고한 그대로이며 비블로킹이다.

---

## 검증 환경 / 방법

```
Xcode 26.6 (17F113) / iOS 26.5 시뮬레이터 런타임
iPhone 17             E2524D52-4CA6-42A7-B861-FB2112738683
iPad Pro 13-inch (M5) D68E64E4-7749-4371-9114-A270B07761AF
macOS 실행: Debug 빌드 직접 실행 (비샌드박스)
```

- **iOS/iPadOS**: 19/22/26번과 같은 방식 — 스크래치패드에 별도 XCUITest 하네스(`QA28`, 앱 `Host` + UI 테스트 번들 `Driver`)를 새로 만들고 `XCUIApplication(bundleIdentifier: "com.markdownviewer.app.MarkdownViewer-iOS")`로 이미 설치된 앱을 구동. **저장소 파일 무변경.**
- **macOS**: 26번 리포트의 AX API 드라이버(`/tmp/qa26mac/axdrive.swift`)를 스크래치패드로 복사해 재빌드, 우클릭 컨텍스트 메뉴 · 시트 · 키 입력을 직접 구동(`AXIsProcessTrusted=true`).
- 테스트 문서는 시뮬레이터의 `group.com.apple.FileProvider.LocalStorage/File Provider Storage/`에 주입. 테스트마다 앱 종료 + `UserDefaults` plist 삭제 + 문서 원복(`reset.sh`)으로 상태 초기화.
- **프리즈 판정 기준**: rename 확정 직후 AX 질의(`app.buttons.count`) 왕복 시간 측정, 30초 한도. 26번의 프리즈에서는 XCTest가 `"process main thread busy for 30.0s"`를 뱉었다 — 이번 실행에서는 **어느 케이스에서도 이 메시지가 나오지 않았다.**

### 바이너리 신선도 (26번 리포트의 함정 회피)

26번이 경고한 DerivedData 오탐을 피하기 위해 `xcodebuild -showBuildSettings`의 `TARGET_BUILD_DIR`로 경로를 확보했다:

```
iOS   /Users/yyb/Library/Developer/Xcode/DerivedData/MarkdownViewer-aobgaxdtjrnddebtafxshabccdyc/Build/Products/Debug-iphonesimulator/MarkdownViewer.app
macOS  …/Build/Products/Debug/MarkdownViewer.app
```

추가로 설치 바이러니가 **정말 새 코드인지** 심볼로 확인했다 (Xcode 26 디버그 빌드는 앱 코드가 `MarkdownViewer.debug.dylib`에 있으므로 메인 실행 파일이 아니라 dylib을 봐야 한다):

```
_$s…RecentDocumentsStoreC4move…tYaKFZ      ← move   : async throws static  ✓
_$s…RecentDocumentsStoreC6rename_2to…tYaKF ← rename : async throws         ✓
```

`tYaKF`(= `async throws`) 접미사가 붙어 있으므로 구 동기 버전이 아니다.

---

## 통과

### 1. FAIL-1 — 현재 열려 있는 문서 rename — **PASS (두 기기 모두)**

26번 리포트의 재현 절차 그대로: 문서를 연 뒤 → (iPhone) `sidebar.left` 버튼 → Files 탭 → 맨 위(방금 연) 행 롱프레스 → `Rename…` → 새 이름 → `Rename`.

**iPhone 17**

```
Rename 확정 → AX 응답까지          0.08s          (26번: 영구 정지, 7분 이상)
디스크        QA-Sample.md → QA-OpenRenamed.md    (호스트 ls 확인)
Files 행      'QA-OpenRenamed.md' 등장 / 'QA-Sample.md' 소멸
실패 알림     없음
내비 타이틀   bar[0] id='QA-Sample' → id='QA-OpenRenamed'
              필 라벨 'QA-Sample, Actions Menu' → 'QA-OpenRenamed, Actions Menu'
rename 후 조작
  아웃라인 행 탭 → 문서 화면 복귀     OK
  본문 스크롤(swipeUp ×2)             OK
  Files ↔ Outline 탭 전환             OK
  app state = 4 (foreground running)
```

**iPad Pro 13-inch (M5)**

```
Rename 확정 → AX 응답까지          0.07s
디스크        QA-Sample.md → QA-OpenRenamed.md
내비 타이틀   bar[0] id='QA-OpenRenamed', bar[1] id='QA-OpenRenamed'  ← 2단 모두 추종
              (rename 전 bar[1]은 id='_TtGC7SwiftUI32NavigationStackHosting'였다)
우측 문서 페인 계속 렌더 중 / 스크롤·탭 전환 OK / app state = 4
```

육안 확인: `28_screenshots/iphone17/11_back_on_document.png` — 타이틀이 `QA-OpenRenamed`이고 본문이 정상 렌더된다.

**타이틀 추종은 `NSFileCoordinator`를 유지한 판단의 성과다.** 26번은 macOS에서만 관측했던 presenter 추종이 iOS/iPadOS에서도 동일하게 동작함을 이번에 확인했다 — 코디네이터를 버리고 `FileManager.moveItem`으로 되돌렸다면 얻지 못했을 결과다.

### 2. FAIL-1 추가 검증 — 열린 문서 **연속 2회** rename — **PASS (신규)**

26번 리포트에 없던 케이스를 추가했다. 첫 rename 후 스토어가 엔트리·북마크를 새 URL로 재포인팅하지 못하면 두 번째 rename이 사라진 경로를 대상으로 삼는다:

```
iPhone 17
  1회차  QA-Sample.md → QA-Step1.md   응답 0.08s  알림 0건  내비 타이틀 'QA-Step1'
  2회차  QA-Step1.md  → QA-Step2.md   응답 0.07s  알림 0건  내비 타이틀 'QA-Step2'
  디스크 최종: QA-Step2.md            app state = 4
```

2회차의 rename 알림 `TextField`가 `'QA-Step1.md'`로 시드된 것까지 확인했다 — 스토어가 실제로 새 URL을 들고 있다는 뜻이다.

### 3. FAIL-2 — 시스템 Rename 메뉴 항목 — **PASS**

문서를 연 상태에서 상단 파일명 필을 탭한 직후 계측:

```
iPhone 17 / iPad Pro 13-inch (M5) 동일
  필 버튼 존재            true   label='QA-Sample, Actions Menu'
  필 탭 후 menus count    0      ← 메뉴가 아예 열리지 않는다
  menuItems count         0
  menuItems['Rename']     false
  buttons['Rename']       false
  라벨이 정확히 'Rename'인 임의 요소  false
```

26번에서는 같은 지점에서 `AXMenuItem label='Rename' frame=(72, 83.7, 250, 42)`가 나왔다. **`Rename` 진입점은 완전히 사라졌다.**

육안 확인: `28_screenshots/iphone17/41_pill_tapped.png` — 필을 탭했는데 화면에 아무 메뉴도 뜨지 않는다.

### 4. 회귀 — 열려 있지 않은 문서 rename — **통과 (3플랫폼)**

```
iPhone 17               QA-Other.md → QA-OtherRenamed.md   응답 0.04s  행 갱신  state=4
iPad Pro 13-inch (M5)   QA-Other.md → QA-OtherRenamed.md   응답 0.08s  행 갱신  state=4
macOS (창을 닫아 presenter 해제한 문서)
                        MacOther.md → MacOther28.md        디스크·행 갱신  알림 없음
```

### 5. 회귀 — 중복 이름 거부 알림 — **통과 (3플랫폼)**

`commitRename`에서 기존의 "실패 알림 한 턴 미루기" 별도 `Task`가 제거됐으므로 중점 확인했다. **알림은 3플랫폼 모두 정상적으로 뜬다** — 전체 호출이 이미 `Task` 안이라 첫 알림 해제와 두 번째 알림이 같은 업데이트에 겹치지 않는다는 App 에이전트의 설명이 실측과 일치한다.

```
iPhone 17              alert label='Couldn't Rename'
                       text='“QA-Other.md” already exists in this folder.'   응답 0.03s  state=4
iPad Pro 13-inch (M5)  동일 (응답 0.04s)
macOS                  AXSheet 'Couldn't Rename' / '“MacOther28.md” already exists in this f…'
                       디스크 무변경 (MacOpen28.md 그대로)
```

### 6. macOS — 열린 문서 rename 시 윈도우 타이틀 추종 — **통과 (회귀 없음)**

```
윈도우 타이틀 BEFORE = 'MacOpen.md'
  우클릭 컨텍스트 메뉴 → 'Rename…' → 'MacOpen28' 입력 → Rename
윈도우 타이틀 AFTER  = 'MacOpen28.md'      ← NSDocument presenter 추종 유지
디스크               : MacOpen.md → MacOpen28.md
Files 행             : 'MacOpen28.md'
AX 왕복 시간         : 0.52 / 0.21 / 0.27 / 0.27초 — 정지 없음
```

코디네이션을 백그라운드 큐로 옮긴 뒤에도 macOS의 presenter 통지가 그대로 동작한다. 컨텍스트 메뉴 항목(`Rename…` / `Remove from Recents`)과 rename 시트의 시드값(`value='MacOpen.md'`)도 26번과 동일하게 정상이다.

### 7. 빌드 / Core — 통과

```
xcodebuild -version                                                                  Xcode 26.6 (17F113)
swift build --package-path MarkdownViewerCore                                        Build complete!
swift test  --package-path MarkdownViewerCore                                        46 tests, 0 failures
xcodegen generate                                                                    OK
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'                ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS -destination '…,name=iPhone 17'                ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS -destination '…,name=iPad Pro 13-inch (M5)'    ** BUILD SUCCEEDED **
```

Swift 6 언어 모드에서 동시성 경고 없음 — `nonisolated static func move` + `withCheckedThrowingContinuation` 조합이 `@MainActor` 클래스의 격리를 깨지 않는다.

### 8. 경계면 / 레이어 규칙 — 통과

- `MarkdownViewerCore/Sources/`에 `import SwiftUI|UIKit|AppKit` **없음**
- `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) **없음**
- Core public API 무변경 — `b3e31a2`는 `MarkdownViewerCore/` 파일을 하나도 건드리지 않았다. App은 기존과 동일하게 `MarkdownRenderer.render(_:)` / `MarkdownOutline.extract(from:)` / `RenderBlock` / `OutlineItem`만 소비한다. Core public 심볼 8개(`MarkdownOutline`, `MarkdownRenderer`, `RenderBlock`, `RenderInline`, `RenderTable`, `OutlineItem`, `RenderListItem`, `RenderTableCell`) 모두 변동 없음.
- `project.yml` 무변경이 맞다 — 신규/삭제 소스 파일 없고 `sources: - path: MarkdownViewer`가 디렉토리 단위다.

### 9. 소스 리뷰 — 이번 수정의 구조적 타당성

`RecentDocumentsStore.swift:184-217`의 `move`가 `nonisolated static … async throws`로 바뀌고 본문 전체가 `DispatchQueue.global(qos: .userInitiated).async` 안으로 들어갔다. 26번이 제안한 수정안과 구조가 동일하며, 다음 두 가지를 별도로 확인했다:

- **`await`를 가로지르는 `defer`** (`RecentDocumentsStore.swift:111-112`) — `startAccessingSecurityScopedResource()`/`stop…` 쌍이 `try await Self.move(…)`를 사이에 두고 있다. 보안 스코프는 스레드가 아니라 **프로세스 단위 참조 카운트**이므로 스레드 홉을 넘어도 안전하다. App 에이전트의 설명이 맞다.
- **`await` 이후 인덱스 재계산** (`RecentDocumentsStore.swift:128`) — `documents.firstIndex(where:)`를 `await` **뒤에** 계산한다. 중단 중 다른 메인 액터 작업(`record()` 등)이 `documents`를 바꿔도 낡은 인덱스를 쓰지 않는다. 위 §2(연속 2회 rename)가 이 경로를 실제로 통과시킨다.

---

## 실패 (수정 필요)

**없음.** 26번 리포트가 제기한 FAIL-1 / FAIL-2 / FAIL-3 세 건 모두 이번 커밋에서 해소됐고, 이번 재검증에서 새로 발견된 블로킹 결함도 없다.

---

## 지적 (비블로킹, 수정 선택)

### N-1 — 파일명 필/셰브런 컨트롤 자체는 남는다 (App 에이전트 보고와 **일치**)

문서 화면 상단에 `QA-Sample ⌄` 형태의 필이 그대로 있고, 탭하면 아무 일도 일어나지 않는다(빈 메뉴라 메뉴가 열리지도 않는다). App 에이전트가 "알약/셰브런 자체는 남지만 메뉴 내용이 비어 눌러도 아무 일도 안 일어난다"고 보고한 잔여 한계는 **실측과 정확히 일치한다.**

요청의 핵심(시스템 rename 진입점 제거)은 달성됐으므로 블로킹이 아니다. 다만 UX 관점에서는 "눌러도 반응 없는 컨트롤"이 남은 상태이며, 완전 제거는 `UINavigationItem.renameDelegate` / `documentProperties` 등 UIKit 개입이 필요하다는 설명도 타당해 보인다(별도 판단 사안).

### N-2 — 26번의 N-1(메인 액터 동기 파일 I/O)은 **부분 해소**

프리즈 원인이던 코디네이션은 백그라운드로 갔지만, `FileManager.default.fileExists`(`RecentDocumentsStore.swift:118`)와 `makeBookmark`의 `bookmarkData`(`:290-307`)는 여전히 메인 액터에서 동기 호출된다. 로컬 볼륨에서는 지연이 관측되지 않았고 프리즈와 무관하므로 비블로킹이다. App 에이전트도 이 점을 스스로 "부분 해소"로 명시했다 — 서술이 정확하다.

### N-3 — 26번의 N-2(macOS 접근성 트리의 죽은 Rename 액션)는 **그대로**

이번 macOS AX 덤프에서도 동일하게 관측된다:

```
AXRow  actions=["AXShowDefaultUI", "AXShowAlternateUI", "Name:Rename\nTarget:0x0\nSelector:(null)"]
AXCell actions=["Name:Rename\nTarget:0x0\nSelector:(null)"]
```

이번 라운드 범위 밖으로 명시됐으므로 실패가 아니라 미조치 항목이다.

### N-4 — 26번의 N-3(라이트 외형 크롬, 22번 F-2)도 **그대로**

`28_screenshots/iphone17/41_pill_tapped.png`에서 상태 바 시계와 내비 타이틀이 검은 글리프로 렌더된다. 이번 커밋과 무관한 선재 결함이며, App 에이전트가 "다른 세션(markdown-viewer-2e)이 별도 브랜치에서 다루는 중"이라고 밝힌 그대로다 — 아래 N-5 참조.

### N-5 — **[주의]** 검증 도중 다른 세션이 같은 워킹 트리에 파일을 썼다

세션 시작 시점 `git status`는 `?? _workspace/23_input.md` 하나뿐이었으나, 검증 도중 다음이 나타났다:

```
M  MarkdownViewer/MarkdownViewerApp.swift        (+19줄, .preferredColorScheme(.dark) + DarkWindowChrome)
A  MarkdownViewer/Views/DarkWindowChrome.swift   (신규 54줄)
```

파일 타임스탬프는 **2026-08-24 21:13:28** — F-2(라이트 크롬)를 다루는 다른 세션의 산출물로 보인다. **이번 QA 결과는 이 변경의 영향을 받지 않았다.** 근거:

```
macOS 실행 바이너리      2026-08-24 21:01:06   ← 21:13:28 이전
iOS 시뮬레이터 dylib     2026-08-24 21:01:12   ← 21:13:28 이전
두 바이너리의 DarkWindowChrome 심볼 개수 = 0 / 0
`ContentView.swift`·`RecentDocumentsStore.swift`는 워킹 트리에서 무변경 = 정확히 b3e31a2
```

즉 이 리포트의 모든 실측은 **순수 `b3e31a2`**에 대한 것이다. 다만 **지금 시점 이후로 `xcodebuild`를 다시 돌리면 커밋되지 않은 다크 크롬 작업이 섞여 들어간다** — 다음 검증자/오케스트레이터는 빌드 전에 `git status`를 확인하기 바란다. (저장소 정리는 이 QA의 권한 밖이라 손대지 않았다.)

---

## 미검증 (환경 제약 / 범위 밖)

- **실기기**: 시뮬레이터·로컬 Mac만 사용. 미보유.
- **iOS 17 실런타임**: 설치된 런타임은 iOS 26.5뿐. `if #available(iOS 18.0, *)`의 **else 분기**(iOS 17에서 `.toolbarTitleMenu { EmptyView() }`만 적용되는 경로)는 실행 확인 불가. `toolbarTitleMenu`가 iOS 16+ API라 컴파일·적용은 되겠으나 iOS 17에서 `Rename` 항목이 실제로 사라지는지는 확인하지 못했다.
- **샌드박스 macOS 빌드**: entitlements 파일이 없어 비샌드박스로만 실행. `startAccessingSecurityScopedResource()` 경로는 실질 no-op 상태에서만 검증됐다 — 샌드박스 빌드에서 `await`를 가로지르는 스코프 유지가 실제로 동작하는지는 미검증(이론상 안전하다는 근거는 위 §9).
- **iCloud Drive / 네트워크 볼륨 / 외장 볼륨의 rename**: 로컬 `File Provider Storage`와 스크래치패드 경로에서만 검증. 느린 볼륨에서 코디네이션이 오래 걸릴 때 UI가 어떻게 보이는지(진행 표시 없음) 미확인.
- **iPad Slide Over(compact 폭 iPad)**: 미측정. `isCompactSidebar`가 참이 되어 코드상 iPhone과 같은 경로를 타지만 실행 확인은 못 했다.
- **rename 진행 중 앱 백그라운드 전환 / 문서 닫기**: `Task`가 살아 있는 동안의 생명주기 경합은 미측정.
- **VoiceOver / Dynamic Type / 가로 방향**: 미측정.

---

## 최종 판정

| 26번 리포트 항목 | 이번 판정 |
|------------------|-----------|
| FAIL-1 (블로킹) — 열린 문서 rename 시 iOS/iPadOS 영구 프리즈 | **PASS — 해결됨** |
| FAIL-2 — 시스템 Rename 필 억제 무효 | **PASS — 해결됨** |
| FAIL-3 — `25_app_summary.md` 서술 부정확 2건 | **해소** — `27_app_summary.md`가 실측 기반으로 정정본을 수록했고, 정정 내용이 이번 재측정과 일치한다 |

`_workspace/24_input.md`의 "rename 기능은 모든 환경에 적용해줘"는 **이제 충족됐다.** iPhone / iPad / macOS 세 환경 모두에서 열린 문서·열리지 않은 문서 rename이 정상 동작하고, 중복 이름은 거부되며, 문서 타이틀이 새 이름을 따라간다. 릴리스 블로킹 항목은 남아 있지 않다.

## 산출물

```
_workspace/28_qa_report.md                                         이 리포트
_workspace/28_screenshots/iphone17/01_document_open.png            문서 오픈 직후
_workspace/28_screenshots/iphone17/03_files_tab.png                Files 탭
_workspace/28_screenshots/iphone17/ctx_menu.png                    롱프레스 컨텍스트 메뉴
_workspace/28_screenshots/iphone17/rename_alert.png                rename 알림
_workspace/28_screenshots/iphone17/10_after_rename.png             열린 문서 rename 직후 (프리즈 없음)
_workspace/28_screenshots/iphone17/11_back_on_document.png         타이틀 'QA-OpenRenamed' 추종 + 본문 정상
_workspace/28_screenshots/iphone17/12_after_scroll.png             rename 후 스크롤 동작
_workspace/28_screenshots/iphone17/13_tab_switch.png               rename 후 탭 전환 동작
_workspace/28_screenshots/iphone17/22_after_nonopen_rename.png     비열린 문서 rename 성공
_workspace/28_screenshots/iphone17/31_duplicate_alert.png          중복 이름 거부 알림
_workspace/28_screenshots/iphone17/40_document.png                 필 탭 전
_workspace/28_screenshots/iphone17/41_pill_tapped.png              FAIL-2 해결 — 필 탭해도 메뉴 없음
_workspace/28_screenshots/iphone17/50_after_rename_pass1.png       연속 rename 1회차
_workspace/28_screenshots/iphone17/51_after_rename_pass2.png       연속 rename 2회차
_workspace/28_screenshots/ipad_pro13/…                             위와 대응하는 iPad 계측 (17장)
```
