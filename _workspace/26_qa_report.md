# QA 리포트 26 — 커밋 `7cfb4f0` 검증 (이중 셰브런 제거 + Files 탭 Rename)

입력: `_workspace/24_input.md`(요청) · `_workspace/25_app_summary.md`(App 에이전트 주장)
대상: `7cfb4f0` — `MarkdownViewer/Views/ContentView.swift`, `MarkdownViewer/RecentDocumentsStore.swift` · Core 무변경
작업 방식: **격리 없이 메인 트리** · 저장소 소스 무변경(`git status`는 `_workspace/` 신규 파일만) · 2026-08-24

## 요약

| 항목 | 판정 |
|------|------|
| 빌드 3종 + Core build/test | **통과** |
| 경계면 / 레이어 규칙 / `project.yml` 동기화 | **통과** |
| 요구사항 1 — iPhone 한 화면에 "<" 하나 | **통과** (AX 계측 + 스크린샷) |
| `sidebar.left` 버튼 → 아웃라인 이동 | **통과** |
| iPad / macOS 회귀 | **통과** |
| Files 탭 rename UI (컨텍스트 메뉴 / 스와이프) 3플랫폼 | **통과** |
| Rename 실동작 — **열려 있지 않은** 문서 | **통과** (iOS/iPadOS/macOS 전부) |
| Rename 실동작 — **현재 열려 있는** 문서 | **FAIL-1 (블로킹)** — iOS/iPadOS에서 **앱 영구 프리즈**. macOS는 정상 |
| 시스템 Rename 필 억제 | **FAIL-2** — iOS 17 제약이 아님. iOS 26.5에서도 무효 |
| `25_app_summary.md` 서술 정확도 | **FAIL-3 (경미)** — 2건 부정확 |

App 에이전트가 "런타임 미검증"으로 넘긴 4개 항목 중 **2개가 실제로 깨져 있었다.**

---

## 검증 환경 / 방법

```
Xcode 26.6 (17F113) / iOS 26.5 시뮬레이터 런타임
iPhone 17             E2524D52-4CA6-42A7-B861-FB2112738683
iPad Pro 13-inch (M5) D68E64E4-7749-4371-9114-A270B07761AF
macOS 실행: Debug 빌드 직접 실행 (비샌드박스)
```

- **iOS**: 19/22번 리포트와 같은 방식 — 스크래치패드에 별도 XCUITest 하네스(`QA26Driver`)를 새로 만들고 `XCUIApplication(bundleIdentifier: "com.markdownviewer.app.MarkdownViewer-iOS")`로 이미 설치된 앱을 구동. 저장소 파일 무변경.
- **macOS**: 스크래치패드에 AX API 드라이버(`/tmp/qa26mac/axdrive.swift`)를 새로 작성해 우클릭 컨텍스트 메뉴 · 시트 · 키 입력을 직접 구동(`AXIsProcessTrusted=true` 확인).
- **프리즈 진단**: 멈춘 프로세스에 호스트 `sample`을 걸어 메인 스레드 콜스택 확보.
- 테스트 문서는 시뮬레이터의 `group.com.apple.FileProvider.LocalStorage/File Provider Storage/`에 주입(19번 리포트와 동일 경로).

> **주의 — 다음 검증자를 위한 함정.** 이 프로젝트의 DerivedData 디렉토리가 4개 존재하고(`MarkdownViewer-{ajunc…,bztef…,hbgdt…,aobga…}`), `find`로 아무거나 집으면 **어제 빌드된 구 바이너리를 설치**하게 된다. 첫 시도에서 실제로 이 오탐이 났다(구 바이너리로 "`CompactDetailChrome` 미적용" 결론). 반드시 `xcodebuild -showBuildSettings`의 `TARGET_BUILD_DIR`로 경로를 얻을 것. 또한 Xcode 26의 디버그 빌드는 앱 코드가 `MarkdownViewer.debug.dylib`에 들어 있으므로, 메인 실행 파일에 `strings`/`nm`을 걸면 앱 심볼이 하나도 안 나온다.

---

## 통과

### 1. 빌드 / Core — 통과

```
swift build --package-path MarkdownViewerCore                                        Build complete!
swift test  --package-path MarkdownViewerCore                                        46 tests, 0 failures
xcodegen generate                                                                    OK
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'                ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS -destination '…,name=iPhone 17'                ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS -destination '…,name=iPad Pro 13-inch (M5)'    ** BUILD SUCCEEDED **
```

### 2. 경계면 / 레이어 규칙 — 통과

- `MarkdownViewerCore/Sources/`에 `import SwiftUI|UIKit|AppKit` **없음**
- `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) **없음**
- Core public API 무변경 — 이번 커밋은 Core 파일을 건드리지 않았고, App은 기존과 동일하게 `MarkdownRenderer.render(_:)` / `MarkdownOutline.extract(from:)` / `RenderBlock` / `OutlineItem`만 소비
- `project.yml` 무변경이 맞다 — 신규/삭제 소스 파일 없음, `sources: - path: MarkdownViewer`가 디렉토리 단위이므로 동기화 이슈 없음

### 3. 요구사항 1 — iPhone 컴팩트 폭 "<" 정확히 1개 — **통과**

문서를 연 직후 iPhone 17 실측:

```
navBar count = 2
  bar[0] id='QA-Sample'                       frame=(0, 62, 402, 54)
     btn[0] id='BackButton' label='Back'      frame=(16, 62, 44, 44)   ← DocumentGroup, 파일 브라우저로
     btn[1] label='QA-Sample, Actions Menu'   frame=(72, 73.7, 90.7, 20.7)
  bar[1] id='_TtGC7SwiftUI32NavigationStackHosting'  frame=(0, 116, 402, 54)
     btn[0] label='Outline'                   frame=(20, 120, 36, 36)  ← sidebar.left 아이콘 버튼

buttons with 'back' in label : 1      (수정 전에는 2 — 아래 대조 참조)
images with 'chevron' in id  : 0      (문서 화면 기준)
```

수정 전(구 바이너리)에서 같은 계측을 돌리면 `bar[1]`에 `id='BackButton' label='QA-Sample'`이 그대로 있었고 `Outline` 버튼은 없었다. 즉 `.navigationBarBackButtonHidden(true)`가 collapse된 split view의 detail back 버튼에 **실제로 닿는다** — App 에이전트가 "닿지 않으면 셰브런 2개 + 버튼 3개가 될 수 있다"고 우려한 시나리오는 발생하지 않았다.

육안 확인: `26_screenshots/iphone17/01_document_open_top_crop.png` — 상단에 원형 "<" 1개, 그 아래 `sidebar.left` 아이콘 1개. **"<" 글리프는 화면당 1개.**

부수 사실(변화 없음, 비블로킹): 내비 바는 여전히 2단(62–170pt, 874pt 중 ≈19%)이다. 사용자 요청은 "< 표시 개수"였고 그 기준은 충족한다.

### 4. `sidebar.left` 버튼 → 아웃라인 화면 이동 — **통과**

```
[탭 전] navBar count=2, 본문 렌더 중
[탭 후] navBar count=1  (CompactSidebarChrome가 사이드바 컬럼 바를 숨김)
        Files/Outline 세그먼티드 표시, 아웃라인 행 10개 렌더
        'Chapter 1 — Inline styles' exists=true
```
스크린샷 `26_screenshots/iphone17/10_after_outline_button_tap.png` — 아웃라인 트리가 정상 표시되고, 이 화면에도 "<"는 1개다.

### 5. iPad / macOS 회귀 — **통과**

iPad Pro 13-inch (M5), 문서 오픈 직후:

```
navBar count = 3
  bar[0] 'QA-Sample'                (0, 32, 1032, 54)   BackButton 'Back' + Actions Menu
  bar[1] NavigationStackHosting     (0, 86, 1032, 54)   BackButton 'Back'  ← 기존 F-3 떠 있는 버튼, 그대로
  bar[2] NavigationStackHosting     (10, 86, 240, 54)   'Hide Sidebar'
buttons labelled 'Outline' = 1      ← 세그먼티드 하나뿐. CompactDetailChrome 미적용 확인
```
22번 리포트의 iPad 계측과 **완전히 동일**하다(같은 프레임 `(270, 86, 44, 44)`의 back 버튼 포함). regular 폭은 이번 변경의 영향을 받지 않는다. 아웃라인 행 탭도 `hittable=true`로 동작.

macOS: 2단 레이아웃 · 사이드바 세그먼티드 · 아웃라인 트리 · 다크 팔레트 모두 유지(`26_screenshots/macos/10_after_rename_of_open_doc.png`). 새 modifier 3개 모두 macOS에서 `content`를 그대로 통과시키는 코드 경로이므로 구조적으로도 무영향.

### 6. Files 탭 rename UI — 3플랫폼 전부 **통과**

| 플랫폼 | 진입 방식 | 결과 |
|--------|-----------|------|
| iPhone | 롱프레스 컨텍스트 메뉴 | `Rename…` / `Remove from Recents` 둘 다 표시 |
| iPhone | 트레일링 스와이프 | `Button id='pencil' label='Rename'` 표시, 탭하면 알림 표시 |
| iPad | 롱프레스 컨텍스트 메뉴 | 동일하게 표시 |
| macOS | 우클릭 컨텍스트 메뉴 | `AXMenuItem 'Rename…'` / `'Remove from Recents'` 표시·동작 |

rename 알림은 3플랫폼 모두 `TextField`가 현재 파일명으로 시드된 채 정상 표시(`value='QA-Sample.md'` / `'MacOther.md'`).

### 7. Rename 실동작 — **열려 있지 않은** 최근 문서 — **통과**

iPhone 17 (`QA-Other.md`를 먼저 열어 recents에 넣고 → `QA-Sample.md`를 열어 현재 문서로 만든 뒤 → `QA-Other.md`를 스와이프 rename):

```
디스크 : QA-Other.md  →  QA-Renamed.md          (호스트에서 ls로 확인)
목록   : 'QA-Renamed.md' 행 등장, 'QA-Other.md' 사라짐, 위치 유지
실패 알림 없음 / app state=4 (foreground running)
```

macOS(윈도우를 닫아 presenter를 해제한 문서): `MacOther.md → MacRenamed.md` 성공, 목록 갱신, 앱 정상.

부가로 런타임 검증한 `RecentDocumentsStore` 로직 2건:

- **확장자 재부착** — `MacRenamed.md`에 "NoExtension" 입력 → 디스크에 `NoExtension.md` 생성. `sanitize`가 의도대로 동작.
- **덮어쓰기 거부 + 지연 알림** — 이미 존재하는 `MacOpenRenamed.md`로 rename 시도 → `Couldn't Rename` / "“MacOpenRenamed.md” already exists in this folder." 시트 표시. `commitRename`이 두 번째 알림을 `Task { @MainActor }`로 한 턴 미룬 처리도 실제로 필요했고 정상 동작한다.

### 8. macOS는 **열려 있는 문서** rename도 정상 — 통과

```
MacOpen.md (창이 열려 있는 상태) → "MacOpenRenamed.md" 입력 → Rename
  디스크        : MacOpenRenamed.md               ✓
  윈도우 타이틀 : 'MacOpen.md' → 'MacOpenRenamed.md'  ✓ (NSDocument presenter가 파일을 따라감)
  Files 행      : 'MacOpenRenamed.md'             ✓
  본문          : 계속 렌더 중, 앱 응답            ✓
```
`NSFileCoordinator` 경유 이동을 택한 설계 판단 자체는 **macOS에서 정확히 의도대로 작동한다.**

---

## 실패 (수정 필요)

### FAIL-1 — **[블로킹]** iOS/iPadOS에서 현재 열려 있는 문서를 rename하면 앱이 영구 프리즈

**증상.** iPhone 17과 iPad Pro 13-inch 양쪽에서 100% 재현. Files 탭에서 **현재 열려 있는 문서** 행의 rename을 확정(`Rename` 버튼)하는 순간 메인 스레드가 멈추고 앱이 완전히 응답 불능이 된다. 알림은 닫히지만 **파일명은 바뀌지 않고**, 목록도 그대로이며, 이후 어떤 탭도 받지 않는다. 강제 종료 외에 복구 수단이 없다. 관측 시점 기준 7분 이상 대기해도 풀리지 않았다(타임아웃 복구 아님).

```
XCTest  : "Unable to perform work on main run loop, process main thread busy for 30.0s"
디스크  : QA-Sample.md 그대로 (iPhone) / QA-Sample.md 그대로 (iPad)
스크린샷: 26_screenshots/iphone17/30_FAIL_frozen_after_renaming_open_doc.png
          26_screenshots/ipad_pro13/20_FAIL_frozen_after_renaming_open_doc.png
          26_screenshots/ipad_pro13/21_FAIL_frozen_live.png
```

**원인 — 멈춘 프로세스의 메인 스레드 콜스택(호스트 `sample`, iPhone·iPad 동일):**

```
closure #2 in ContentView.sidebar.getter          ContentView.swift:195
  ContentView.commitRename()                       ContentView.swift:234
    RecentDocumentsStore.rename(_:to:)             RecentDocumentsStore.swift:117
      static RecentDocumentsStore.move(_:to:)      RecentDocumentsStore.swift:169
        -[NSFileCoordinator coordinateWritingItemAtURL:options:writingItemAtURL:options:error:byAccessor:]
          -[NSFileCoordinator(NSPrivate) _blockOnAccessClaim:withAccessArbiter:]
            _dispatch_semaphore_wait_slow
              semaphore_wait_trap                  ← 영구 대기
```

전형적인 `NSFileCoordinator` 메인 스레드 데드락이다. `RecentDocumentsStore`는 `@MainActor`이고 `move`가 **동기** `coordinate(writingItemAt:…)`를 호출한다. 이동 대상 파일에는 `DocumentGroup`이 잡고 있는 `UIDocument`가 file presenter로 등록되어 있고, 코디네이터는 그 presenter가 접근권을 내려놓기를 기다린다. 그런데 `UIDocument`의 relinquish 처리는 결국 메인 큐를 필요로 하고, 메인 큐는 지금 이 `coordinate` 호출이 붙잡고 있다 → 서로 기다린다.

macOS에서 같은 코드가 통과하는 이유는 `NSDocument`의 presenter 처리가 메인 큐를 요구하지 않기 때문이다. **즉 이 결함은 "코디네이션을 쓴 것"이 아니라 "코디네이션을 메인 스레드에서 동기로 쓴 것"이 원인이며, iOS/iPadOS 한정이다.**

**사용자 영향이 큰 이유.** 이 앱은 `DocumentGroup(viewing:)`이라 문서를 하나 열어야만 사이드바(=Files 탭)에 도달할 수 있다. 그리고 방금 연 그 문서는 `recentDocuments.record(url)`에 의해 **항상 Files 목록 맨 위**에 있다. 즉 "파일을 열고 → Files 탭에서 맨 위 파일 이름을 바꾼다"는 **가장 자연스러운 조작 경로가 곧 프리즈 경로**다. 24_input의 요구사항 2("rename 기능은 모든 환경에 적용")는 iOS/iPadOS에서 충족되지 않았다.

**수정 방법.** 코디네이션을 메인 스레드 밖으로 빼면 된다(`FileManager.moveItem` 직접 호출로 되돌리는 것은 **권장하지 않음** — macOS에서 presenter가 파일을 따라가는 이점이 실측으로 확인됐다).

`RecentDocumentsStore.swift:161-188`의 `move`를 백그라운드에서 수행하고 결과만 메인으로 돌려받도록 바꾼다. 예:

```swift
// nonisolated: 메인 액터 밖에서 실행되어야 한다.
private nonisolated static func move(_ source: URL, to destination: URL) async throws {
    try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
        DispatchQueue.global(qos: .userInitiated).async {
            //  … 기존 coordinator.coordinate(…) 본문 그대로 …
            //  메인 큐가 비어 있으므로 presenter가 응답할 수 있고 데드락이 풀린다.
        }
    }
}
```

이에 맞춰 `rename(_:to:)`를 `async throws -> URL`로 바꾸고(`RecentDocumentsStore.swift:97`), `ContentView.commitRename()`(`ContentView.swift:230-242`)은 `Task { @MainActor in try await … }`로 감싸면 된다. 스토어 갱신(`documents[index] = …` / `persist()`)은 지금처럼 메인 액터에서 수행한다.

**검증 시 반드시 재현할 것:** ① 문서를 연 뒤 Files 탭에서 **그 문서 자신**을 rename → 프리즈 없이 완료되는가, ② 완료 후 문서 화면이 계속 살아 있는가(macOS처럼 타이틀이 새 이름을 따라가는지도 확인), ③ 열려 있지 않은 문서 rename이 여전히 동작하는가.

### FAIL-2 — 시스템 Rename 필 억제가 **동작하지 않음**. 원인은 iOS 17 배포 타겟이 아니다

`25_app_summary.md` §2-d는 "`toolbar(removing:)`가 iOS 18+라서 iOS 17 기기에서만 시스템 rename 알약이 남는다"고 보고했으나, **iOS 26.5 시뮬레이터에서도 그대로 남아 있다.** `.toolbar(removing: .title)`은 이 화면에 아무 효과가 없다.

```
문서 화면: Button label='QA-Sample, Actions Menu'  frame=(72, 73.7, 90.7, 20.7)   ← 알약 그대로
알약 탭  : AXMenuItem label='Rename'  frame=(72, 83.7, 250, 42)                   ← Rename 그대로 제공
스크린샷 : 26_screenshots/iphone17/50_FAIL_system_rename_menu_still_present.png
```

이유는 배포 타겟이 아니라 **적용 지점**으로 보인다. 이 타이틀 바는 `DocumentGroup`의 문서 브라우저가 소유하며, `ContentView`의 `NavigationSplitView`에 건 `.toolbar(removing: .title)`이 거기까지 닿지 않는다.

**실측한 대안(격리 복사본에서 프로브 2회, 저장소 무변경):**

| 프로브 | 변경 | 결과 |
|--------|------|------|
| A | `DocumentTitleMenuSuppression`을 `detail:` 컬럼 콘텐츠에도 추가 적용 | **무효** — `Rename` 메뉴 항목 그대로 |
| B | `.toolbar(removing: .title)`에 **`.toolbarTitleMenu { EmptyView() }`** 추가 | **유효** — `'Rename' menu item exists=false` |

프로브 B에서도 파일명 알약(셰브런) 자체는 남는다 — 메뉴 내용만 비게 되므로 "눌러도 아무것도 안 나오는 컨트롤"이 된다. 완전 제거는 아니지만 **요청의 핵심(시스템 rename 진입점 제거)은 달성**된다. 알약까지 없애려면 UIKit(`UINavigationItem.renameDelegate` / `documentProperties`) 레벨 개입이 필요해 보이며, 이는 별도 판단 사안이다.

또한 `if #available(iOS 18.0, *)` 가드는 유지해도 무방하나(`toolbarTitleMenu`는 iOS 16+), **"iOS 17 때문에 어쩔 수 없다"는 문서 서술은 사실이 아니므로 정정 필요.**

### FAIL-3 — `25_app_summary.md` 서술 부정확 2건 (문서만 수정)

1. §2-d — "iOS 18+에서는 제거된다 / iOS 17에서만 남는다" → **어떤 iOS 버전에서도 제거되지 않았다**(위 FAIL-2). 문서를 실측 결과로 정정할 것.
2. §2-c — "열려 있는 문서 rename을 `NSFileCoordinator` 경유 이동으로 **대응했다**" + "최소 보장은 유지된다: 예외를 던지지 않고 `RenameError`로만 실패한다" → 실제로는 **실패조차 하지 못하고 앱이 멈춘다**(FAIL-1). "대응했다"가 아니라 "미검증 위험"이었다.

---

## 지적 (비블로킹, 수정 선택)

### N-1 — `rename`이 메인 액터에서 동기 파일 I/O를 한다

FAIL-1을 고쳐 코디네이션을 백그라운드로 옮기면 자연히 해소되지만, 별개로 `RecentDocumentsStore`가 `@MainActor`인 채 `FileManager.moveItem`·`bookmarkData`를 동기 호출하는 구조는 느린 볼륨(네트워크 드라이브, iCloud Drive)에서 그대로 UI 정지로 이어진다. FAIL-1 수정 시 같은 범위에서 함께 정리하는 것이 좋다.

### N-2 — macOS 접근성 트리에 죽은 "Rename" 액션이 노출된다

`.swipeActions`가 macOS에서 "트리거되지 않을 뿐"이라는 App 에이전트의 설명은 시각적으로는 맞지만, 접근성 트리에는 남는다:

```
AXRow  actions=["AXShowDefaultUI", "AXShowAlternateUI", "Name:Rename\nTarget:0x0\nSelector:(null)"]
```

`Target:0x0 / Selector:(null)` — VoiceOver 사용자에게 아무 동작도 하지 않는 액션이 행마다 하나씩 보인다. `#if os(iOS)` 분기를 피한 판단 자체는 합리적이나, 무해하다는 서술은 접근성 관점에서는 정확하지 않다.

### N-3 — 기존 F-2(라이트 외형 크롬)는 이번 커밋에서도 그대로

`26_screenshots/iphone17/30_FAIL_frozen_after_renaming_open_doc.png`의 Files/Outline 세그먼티드가 흰 알약으로, 상태 바·내비 타이틀은 검은 글리프로 렌더된다. 22번 리포트 F-2와 동일한 선재 결함이며 이번 변경과 무관하다(`.preferredColorScheme(.dark)` 미적용).

---

## 미검증 (환경 제약 / 범위 밖)

- **실기기**: 시뮬레이터·로컬 Mac만 사용. 미보유.
- **iOS 17 실런타임**: 설치된 런타임은 iOS 26.5뿐. FAIL-2의 "iOS 17에서는 어떤가"는 확인 불가 — 다만 iOS 26.5에서 이미 무효이므로 결론(배포 타겟 탓이 아님)에는 영향 없다.
- **샌드박스 macOS 빌드**: entitlements 파일이 없어 비샌드박스로만 실행. `startAccessingSecurityScopedResource()` 경로는 실질 no-op 상태에서만 검증됐다.
- **iPad Slide Over(compact 폭 iPad)**: 미측정. `isCompactSidebar`가 참이 되므로 코드상 iPhone과 같은 경로를 타지만 실행 확인은 못 했다.
- **FAIL-1 수정본 검증**: 저장소 소스를 고치지 않았으므로 위 수정안은 제안이며 실측되지 않았다(프로브는 FAIL-2 대안에 대해서만 수행).
- **iCloud Drive / 외장 볼륨의 rename**: 로컬 `File Provider Storage`와 `/tmp`에서만 검증.
- **VoiceOver / Dynamic Type / 가로 방향**: 미측정.

---

## 결론

**요구사항 1(이중 "<" 제거)은 완전히 충족됐다** — iPhone 컴팩트 폭 문서·아웃라인 화면 모두 "<" 정확히 1개, `sidebar.left` 버튼으로 아웃라인 왕복 동작, iPad/macOS 무회귀. 이 부분만 놓고 보면 병합 가능한 품질이다.

**요구사항 2(Files 탭 rename)는 절반만 충족됐다.** UI·정규화·중복 방지·스토어 추적은 3플랫폼에서 잘 동작하지만, iOS/iPadOS에서 **가장 흔한 조작 경로(연 문서를 바로 rename)가 앱을 영구 정지시킨다.** FAIL-1은 릴리스 블로킹으로 분류하며, `_workspace/24_input.md`의 "rename 기능은 모든 환경에 적용해줘"는 아직 미달이다.

**후속 트랙 권장 순서:** ① FAIL-1(코디네이션 백그라운드화) → ② FAIL-2(`toolbarTitleMenu { EmptyView() }`) → ③ FAIL-3 문서 정정. ①·② 수정 후 이 리포트의 재현 절차로 재검증 필요.

## 산출물

```
_workspace/26_qa_report.md                                              이 리포트
_workspace/26_screenshots/iphone17/00_document_open_one_chevron.png     전체 화면 (셰브런 1개)
_workspace/26_screenshots/iphone17/01_document_open_top_crop.png        상단 크롭 — "<" 1개 + sidebar.left
_workspace/26_screenshots/iphone17/10_after_outline_button_tap.png      버튼 탭 → 아웃라인 화면
_workspace/26_screenshots/iphone17/20_files_tab.png                     Files 탭
_workspace/26_screenshots/iphone17/21_context_menu.png                  롱프레스 컨텍스트 메뉴
_workspace/26_screenshots/iphone17/22_rename_alert.png                  rename 알림
_workspace/26_screenshots/iphone17/30_FAIL_frozen_after_renaming_open_doc.png   FAIL-1 프리즈
_workspace/26_screenshots/iphone17/40_swipe_action.png                  스와이프 Rename
_workspace/26_screenshots/iphone17/41_rename_nonopen_success.png        비열린 문서 rename 성공
_workspace/26_screenshots/iphone17/50_FAIL_system_rename_menu_still_present.png FAIL-2
_workspace/26_screenshots/ipad_pro13/00_document_open.png               iPad 회귀
_workspace/26_screenshots/ipad_pro13/10_files_tab.png
_workspace/26_screenshots/ipad_pro13/11_context_menu.png
_workspace/26_screenshots/ipad_pro13/20_FAIL_frozen_after_renaming_open_doc.png FAIL-1 (iPad)
_workspace/26_screenshots/ipad_pro13/21_FAIL_frozen_live.png
_workspace/26_screenshots/macos/00_context_menu.png                     우클릭 컨텍스트 메뉴
_workspace/26_screenshots/macos/10_after_rename_of_open_doc.png         열린 문서 rename 성공 (타이틀 추종)
_workspace/26_screenshots/macos/20_duplicate_name_rejected.png          덮어쓰기 거부 알림
```
