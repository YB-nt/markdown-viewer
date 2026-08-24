# App 요약 27 — `26_qa_report.md` FAIL-1 / FAIL-2 수정 + FAIL-3 문서 정정

입력: `_workspace/26_qa_report.md` (QA) · 기준 커밋 `7cfb4f0`
대상: `MarkdownViewer/RecentDocumentsStore.swift`, `MarkdownViewer/Views/ContentView.swift` · **Core 무변경**
검증: iPhone 17 / iPad Pro 13-inch (M5) 시뮬레이터 + macOS 실행 바이너리, 전부 실측 · 2026-08-24

## 요약

| 항목 | 결과 |
|------|------|
| FAIL-1 — 열린 문서 rename 시 iOS/iPadOS 영구 프리즈 | **해결. iPhone·iPad 실측 확인** |
| FAIL-2 — 시스템 Rename 필 억제 무효 | **해결. iOS 실측 확인** (알약 자체는 잔존 — 아래 한계 참조) |
| FAIL-3 — `25_app_summary.md` 서술 2건 부정확 | **정정본 아래 수록** |
| 빌드 3종 (macOS / iPhone / iPad) + Core `swift test` | **전부 통과** |
| 회귀 — 열려 있지 않은 문서 rename | **통과** (실측) |
| 회귀 — 중복 이름 거부 알림 | **통과** (실측) |
| 회귀 — macOS 열린 문서 rename + 윈도우 타이틀 추종 | **통과** (실측) |

## 소비한 Core API

변경 없음. 기존과 동일하게 `MarkdownRenderer.render(_:)` / `MarkdownOutline.extract(from:)` / `RenderBlock` / `OutlineItem`만 사용한다. 이번 수정은 전부 App 타겟 내부(파일 이동 스레딩 + 툴바 modifier)이므로 Core에 요청할 신규 API도 없다.

## 변경된 파일

### 1. `MarkdownViewer/RecentDocumentsStore.swift` — FAIL-1

- `move(_:to:)`를 `private nonisolated static func … async throws`로 변경. 본문을 `withCheckedThrowingContinuation` + `DispatchQueue.global(qos: .userInitiated).async` 안으로 이동했다. `NSFileCoordinator` 사용 자체와 `item(at:willMoveTo:)` / `item(at:didMoveTo:)` 통지는 **그대로 유지** — QA가 실측한 "presenter가 파일을 따라간다"는 이점을 잃지 않기 위해서다(`FileManager.moveItem` 직접 호출로 되돌리지 않았다).
- `rename(_:to:)`를 `async throws -> URL`로 변경하고 호출부를 `try await Self.move(…)`로 바꿨다. 검증(`sanitize` / `destinationExists`)과 스토어 갱신(`documents[index] = …`, `persist()`, `record`)은 **여전히 메인 액터에서** 수행된다 — `documents`는 메인 액터 밖에서 건드리지 않는다.
- `startAccessingSecurityScopedResource()` / `defer { stop… }` 쌍은 `await`를 가로질러 유지된다(스코프는 스레드가 아니라 프로세스 단위라 안전).
- 데드락 메커니즘과 "왜 코디네이터를 버리지 않았는가"를 `move`의 doc comment에 기록했다.

### 2. `MarkdownViewer/Views/ContentView.swift` — FAIL-1 + FAIL-2

- `commitRename()`이 `Task { @MainActor in try await recentDocuments.rename(…) }`로 호출하도록 변경. `renameText`는 Task 진입 전에 지역 변수로 읽어 알림 해제와의 경합을 없앴다. 기존의 "실패 알림을 한 턴 미루는" 별도 `Task`는 제거했다 — 전체 호출이 이미 `Task` 안이라 같은 업데이트에서 두 번째 알림이 뜨는 일이 없고, 이 점은 아래 실측으로 확인했다.
- `DocumentTitleMenuSuppression`에 **`.toolbarTitleMenu { EmptyView() }`** 를 추가(QA 프로브 B). `toolbarTitleMenu`는 iOS 16+이므로 iOS 17 배포 타겟 전 구간에 가용성 가드 없이 적용하고, `if #available(iOS 18.0, *)` 가드는 `toolbar(removing: .title)` 절반에만 남겼다. 적용 지점은 기존과 동일(`NavigationSplitView`).
- 같은 modifier의 doc comment를 실측 결과로 재작성했다(아래 FAIL-3 정정 1과 동일 내용).

## xcodegen 재생성 여부

**`project.yml` 변경 없음** — 소스 파일 추가/삭제가 없고 `sources: - path: MarkdownViewer`가 디렉토리 단위다. 그래도 워크트리에 `.xcodeproj`가 없었으므로 `xcodegen generate`를 1회 실행해 생성했다(생성물은 gitignore 대상).

## 실측 검증

검증 하네스는 **스크래치패드에만** 만들었고 저장소 파일은 건드리지 않았다(19/22/26번 리포트와 같은 방식): 별도 xcodegen 프로젝트 `QA27`의 UI 테스트 번들 2개(iOS `Driver`, macOS `MacDriver`)가 `XCUIApplication(bundleIdentifier:)`로 이미 설치·실행 중인 앱을 구동한다.

```
Xcode 26.6 / iOS 26.5 시뮬레이터
iPhone 17             E2524D52-4CA6-42A7-B861-FB2112738683
iPad Pro 13-inch (M5) D68E64E4-7749-4371-9114-A270B07761AF
macOS                 Debug 빌드 직접 실행 (비샌드박스)
```

바이너리는 26번 리포트의 함정 경고대로 `xcodebuild -showBuildSettings`의 `TARGET_BUILD_DIR`에서 가져와 설치했다(`…/MarkdownViewer-agjohifavhrnepbtmfrfiqhhdrax/…`).

### ① 열린 문서를 Files 탭에서 rename → 프리즈 없이 완료 — **통과**

QA가 지정한 재현 절차 그대로: 문서를 연 뒤 → `sidebar.left` 버튼 → Files 탭 → 맨 위(방금 연) 행 롱프레스 → `Rename…` → 새 이름 입력 → `Rename`.

```
iPhone 17
  Rename 탭 → 앱 응답까지 0.72초   (프리즈 감지 루프 25초 한도, 즉시 통과)
  디스크   : QA-Sample.md → QA-OpenRenamed.md      (호스트 ls 확인)
  Files 행 : 'QA-OpenRenamed.md'로 갱신
  app state = 4 (foreground running)

iPad Pro 13-inch (M5)
  Rename 탭 → 앱 응답까지 0.82초
  디스크   : QA-Sample.md → QA-OpenRenamed.md
  Files 행 : 갱신, app state = 4
```

수정 전에는 같은 지점에서 메인 스레드가 영구 정지했고 XCTest가 "process main thread busy for 30.0s"를 뱉었다. 이번 실행에서는 그 메시지가 나오지 않았다.

### ② 완료 후 문서 화면이 계속 살아 있는가 — **통과, 그리고 기대 이상**

iPhone/iPad 모두 rename 직후 **내비게이션 타이틀이 새 이름(`QA-OpenRenamed`)으로 바뀌었고** 본문 렌더링이 그대로 유지됐다. 즉 `NSFileCoordinator`를 유지한 덕분에 iOS의 `UIDocument` presenter도 macOS와 똑같이 파일을 따라간다 — 코디네이터를 버리지 않은 판단이 iOS에서도 값을 한다는 뜻이다. iPad 스크린샷에서는 2개 내비 바의 타이틀이 모두 갱신되고 우측 문서 페인이 계속 렌더 중임을 확인했다.

### ③ 열려 있지 않은 문서 rename — **통과 (회귀 없음)**

`QA-Other.md`를 먼저 열어 recents에 넣고 → `QA-Sample.md`를 열어 현재 문서로 만든 뒤 → `QA-Other.md` 행을 rename:

```
디스크   : QA-Other.md → QA-OtherRenamed.md
Files 행 : 'QA-OtherRenamed.md' 등장, app state = 4
```

### ④ macOS — 윈도우 타이틀이 새 이름을 따라가는가 — **통과 (회귀 없음)**

```
window title BEFORE = 'MacOpen.md'
  우클릭 컨텍스트 메뉴 → 'Rename…' → 'MacOpenRenamed' 입력 → Rename
window title AFTER  = 'MacOpenRenamed.md'      ← presenter 추종 유지
디스크              : MacOpen.md → MacOpenRenamed.md
Files 행            : 'MacOpenRenamed.md', app state = 4
```

코디네이션을 백그라운드 큐로 옮긴 뒤에도 `NSDocument` presenter 통지가 그대로 동작한다.

### ⑤ FAIL-2 — 시스템 Rename 메뉴 항목 — **통과**

iPhone 17에서 문서를 연 뒤 파일명 알약을 탭:

```
title pill exists : true   label='QA-Sample, Actions Menu'
menuItems['Rename'] exists = false
buttons['Rename']   exists = false
all menu items      = []                ← 메뉴가 완전히 비었다
```

스크린샷상 알약을 탭해도 메뉴가 아예 뜨지 않는다. QA 프로브 B의 예측과 일치한다.

### ⑥ 회귀 — 중복 이름 거부 알림 — **통과**

`commitRename`의 알림 지연 방식을 바꿨으므로 별도 확인했다. iPhone에서 `QA-Sample.md`를 이미 존재하는 `QA-OtherRenamed.md`로 rename 시도:

```
"Couldn't Rename" 알림 표시  = true
메시지 = "“QA-OtherRenamed.md” already exists in this folder."
app state = 4
```

`Task { @MainActor in … }` 한 겹만으로도 첫 알림 해제와 두 번째 알림이 같은 업데이트에 겹치지 않는다.

### 빌드

```
swift build --package-path MarkdownViewerCore                                     Build complete!
swift test  --package-path MarkdownViewerCore                                     46 tests, 0 failures
xcodegen generate                                                                 OK
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'             ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS   -destination '…,name=iPhone 17'           ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS   -destination '…,iPad Pro 13-inch (M5)'    ** BUILD SUCCEEDED **
```

Swift 6 언어 모드(`SWIFT_VERSION: 6.0`)에서 동시성 경고 없이 통과한다 — `nonisolated static` + continuation 조합이 `@MainActor` 클래스의 격리를 깨지 않는다.

## FAIL-3 — `_workspace/25_app_summary.md` 서술 정정

25번 파일은 그대로 두고(당시 기록으로서의 가치가 있으므로) 여기에 정정본을 남긴다.

### 정정 1 — 25_app_summary.md §2-d

> **틀린 서술:** "`toolbar(removing:)`가 iOS 18+ API라, iOS 18 이상에서는 시스템 rename 알약이 제거되고 iOS 17 배포 타겟에서만 남는다."

**사실:** 배포 타겟과 무관했다. QA가 iOS 26.5 시뮬레이터에서 실측한 결과 `.toolbar(removing: .title)`은 **어떤 iOS 버전에서도 이 화면에 효과가 없었다.** 원인은 API 가용성이 아니라 **적용 지점**이다 — 그 타이틀 바는 `DocumentGroup`의 문서 브라우저가 소유하고 있어 `ContentView`가 건 툴바 modifier가 닿지 않는다. QA의 프로브 A(같은 modifier를 detail 컬럼에도 추가 적용)도 무효였다.

**이번 수정:** `.toolbarTitleMenu { EmptyView() }`를 함께 걸어 메뉴 내용을 비웠고, iOS 26.5 실측에서 `Rename` 항목이 사라진 것을 확인했다(위 ⑤). `toolbarTitleMenu`는 iOS 16+이므로 iOS 17 배포 타겟 전 구간에서 동작하며, 가용성 가드는 `toolbar(removing:)` 쪽에만 남겼다.

**잔여 한계 (명시):** 파일명 알약과 셰브런 컨트롤 자체는 화면에 남는다 — 눌러도 빈 메뉴라 아무 일도 일어나지 않는 상태다. 요청의 핵심(시스템 rename 진입점 제거)은 달성했으나 "컨트롤까지 제거"는 아니다. 완전 제거는 `UINavigationItem.renameDelegate` / `documentProperties` 등 UIKit 레벨 개입이 필요하고, `DocumentGroup`이 그 내비게이션 아이템을 소유하고 있어 SwiftUI에서 잡을 후크가 없다 — 별도 판단 사안으로 남긴다.

### 정정 2 — 25_app_summary.md §2-c

> **틀린 서술:** "열려 있는 문서의 rename을 `NSFileCoordinator` 경유 이동으로 **대응했다**" + "최소 보장은 유지된다 — 예외를 던지지 않고 `RenameError`로만 실패한다."

**사실:** 대응이 아니라 **미검증 위험**이었고, 실제로는 실패조차 하지 못했다. iOS/iPadOS에서 앱이 영구 프리즈했다(강제 종료 외 복구 불가, iPhone·iPad 100% 재현). "RenameError로만 실패한다"는 최소 보장은 성립하지 않았다 — 실패 경로에 도달하지 못했기 때문이다. macOS만 정상이었다.

정확한 원인은 "코디네이터를 쓴 것"이 아니라 **"코디네이터를 메인 스레드에서 동기로 쓴 것"** 이다. `coordinate(writingItemAt:…)`는 등록된 file presenter가 접근권을 내려놓을 때까지 블로킹하는데, iOS의 `UIDocument` presenter는 그 처리를 메인 큐에서 한다. 메인 액터에서 동기 호출하면 둘이 서로를 기다린다. macOS의 `NSDocument` presenter는 메인 큐를 요구하지 않아 우연히 통과했을 뿐이다.

**이번 수정으로 해결됐는가: 예.** 코디네이션만 백그라운드 큐로 옮겼고(코디네이터는 유지), iPhone·iPad 실측에서 프리즈 없이 완료 + 문서 화면 생존 + 타이틀 추종을 확인했다(위 ①②). macOS 동작에도 회귀가 없다(④).

## 남는 한계 / 미검증

- **알약 컨트롤 잔존** — 위 정정 1 참조. 빈 메뉴가 열리는 컨트롤이 문서 화면 상단에 남는다.
- **실기기 미검증** — 시뮬레이터와 로컬 Mac만 사용.
- **iOS 17 실런타임 미검증** — 설치된 런타임은 iOS 26.5뿐. 다만 `toolbarTitleMenu`가 iOS 16+ API이고 가용성 가드 밖에 있으므로 17에서도 컴파일·적용된다.
- **iCloud Drive / 네트워크 볼륨 미검증** — 로컬 `File Provider Storage`와 스크래치패드 경로에서만 확인. 느린 볼륨에서는 이번 수정이 오히려 이득이다(코디네이션이 더 이상 메인 스레드를 막지 않는다).
- **N-1 부분 해소** — QA 지적 N-1("메인 액터에서 동기 파일 I/O")의 핵심인 코디네이션은 백그라운드로 갔지만, `bookmarkData` / `fileExists` 호출은 여전히 메인 액터에 있다. 프리즈 원인이 아니었고 실측상 지연이 관측되지 않아 이번 범위에서는 손대지 않았다.
- **N-2 미조치** — macOS 접근성 트리에 노출되는 죽은 "Rename" 스와이프 액션. 이번 라운드 범위 밖.
- **N-3 미조치** — 라이트 외형 크롬(F-2). 다른 세션(markdown-viewer-2e)이 별도 브랜치에서 다루는 중이라 의도적으로 건드리지 않았다. 같은 이유로 iPad 인셋(F-3)도 그대로 두었다.
- **iPad Slide Over(compact 폭 iPad) 미측정.**
