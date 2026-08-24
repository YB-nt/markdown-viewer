# 25 — App 트랙 요약: iPhone 이중 백 셰브런 제거 + Rename을 Files 탭으로 이동

입력: `_workspace/24_input.md` (Core 스킵, App 단독 트랙)

## 소비한 Core API

변경 없음. 기존과 동일하게 `MarkdownRenderer.render(_:)`, `MarkdownOutline.extract(from:)`, `RenderBlock`, `OutlineItem`만 사용한다. `MarkdownViewerCore`의 public API 추가/변경은 필요하지 않았고, App 타겟이 `import Markdown`을 하는 곳도 없다(기존과 동일).

## 변경된 파일

| 파일 | 변경 내용 |
|------|-----------|
| `MarkdownViewer/Views/ContentView.swift` | compact detail 컬럼의 back chevron을 `sidebar.left` 툴바 버튼으로 대체(`CompactDetailChrome`), iOS의 `DocumentGroup` 문서 타이틀 메뉴 억제(`DocumentTitleMenuSuppression`), Files 탭 행에 rename 컨텍스트 메뉴/스와이프 액션 + rename·에러 알림 추가 |
| `MarkdownViewer/RecentDocumentsStore.swift` | `rename(_:to:)` / `RenameError` / 이름 정규화(`sanitize`) / `NSFileCoordinator` 기반 이동(`move`) 추가 |

새 소스 파일은 추가하지 않았다.

## 요구사항 1 — iPhone 한 화면에 "<" 하나만

**처리 방식.** `CompactDetailChrome` ViewModifier를 detail 컬럼에 걸어, `isCompactSidebar`가 참일 때만:

- `.navigationBarBackButtonHidden(true)` — 접힌 split view의 detail 컬럼 back 버튼("<")을 제거
- `.toolbar { ToolbarItem(placement: .topBarLeading) { Button { compactColumn = .sidebar } label: { Label("Outline", systemImage: "sidebar.left") } } }` — 같은 자리에 같은 목적지(아웃라인/사이드바)의 버튼을 chevron이 아닌 아이콘으로 다시 놓음

**왜 이렇게 했는가.**

- 기존 코드 주석이 경고한 "`.toolbar(.hidden, for: .navigationBar)`를 걸면 Show Sidebar 컨트롤까지 사라진다"는 문제를 피하려면 바 자체를 숨겨서는 안 된다. 바는 유지하고 그 안의 버튼만 교체하는 것이 요청사항(내비게이션 기능 유지 + chevron 하나)을 동시에 만족하는 유일한 조합이다.
- regular 폭(iPad/macOS)은 `isCompactSidebar == false`이므로 modifier가 `content`를 그대로 통과시킨다. iPad의 floating back 버튼 관련 기존 트레이드오프(F-3)는 손대지 않았다 — 별건이며 24_input 범위 밖.
- `.navigationBarBackButtonHidden`이 regular 폭에서는 split view의 floating 버튼에 닿지 않는다는 기존 주석은 여전히 유효하다. compact에서는 split view가 실제 `NavigationStack`으로 collapse되므로 일반적인 push된 뷰의 back 버튼이 되고, 이 modifier가 정상적으로 닿는다 — 이것이 두 폭을 다르게 처리한 이유다.

**결과 예상.** 문서 화면에는 `DocumentGroup`의 "<"(파일 브라우저로) 하나만 남고, 그 아래 바에는 `sidebar.left` 아이콘 버튼이 놓인다. 바 자체는 여전히 2단이지만 "<" 글리프는 화면당 하나다(사용자 요청 문구: "한 페이지에 < 표시는 하나만").

## 요구사항 2 — Rename을 Files 탭으로 이동 + 전 플랫폼 통일

### 2-a. 자체 rename UI (완료, 3개 플랫폼 공통 코드)

- Files 탭의 각 행에 **컨텍스트 메뉴**("Rename…", "Remove from Recents") + **트레일링 스와이프 액션**("Rename", `pencil`). `contextMenu`는 macOS 우클릭 / iOS 롱프레스로, `swipeActions`는 iOS 스와이프로 동작한다. `swipeActions`는 macOS에서도 컴파일되며 단지 트리거되지 않으므로 `#if os(...)` 분기가 필요 없다 — 플랫폼 분기 최소화 원칙에 맞다.
- 행 전체가 우클릭/탭 타겟이 되도록 `.frame(maxWidth: .infinity, alignment: .leading)` + `.contentShape(Rectangle())`를 추가했다(기존에는 텍스트 폭만 히트 영역이었음).
- rename 입력은 `TextField`를 담은 `.alert`로 받는다 — iOS/iPadOS/macOS 모두에서 동일하게 동작하는 유일한 표준 프레젠테이션이다. 실패는 별도 `.alert`("Couldn't Rename")로 보여준다.
- 두 alert 모두 `sidebar`(VStack)에 붙였다. `filesList`에 붙이면 세그먼티드 피커가 Outline으로 바뀔 때 alert가 같이 사라진다.
- 실패 메시지 표시는 `Task { @MainActor in ... }`로 한 턴 미뤘다. 첫 alert를 닫는 것과 같은 업데이트에서 두 번째 alert를 올리면 SwiftUI가 이를 삼켜 rename이 조용히 실패한 것처럼 보인다.

### 2-b. 실제 파일시스템 rename + 스토어 추적 (완료)

`RecentDocumentsStore.rename(_ document:to:) throws -> URL`:

1. **이름 정규화(`sanitize`)** — 공백 트림, 빈 이름/`.`으로 시작하는 이름/`/`·`:` 포함 이름 거부. 확장자를 빼고 입력하면 원본 확장자를 다시 붙인다(`chapter-1.md` → "Chapter 2" 입력 → `Chapter 2.md`). 확장자를 명시하면 그대로 존중한다.
2. **덮어쓰기 방지** — 목적지에 파일이 있으면 `RenameError.destinationExists`. 단 대소문자만 바뀌는 경우(`notes.md` → `Notes.md`)는 대소문자 비구분 볼륨에서 자기 자신을 "이미 존재"로 오판하므로 이 검사를 건너뛰고 이동에 맡긴다.
3. **이동** — `NSFileCoordinator`의 `coordinate(writingItemAt:options:.forMoving, writingItemAt:options:.forReplacing:)` 안에서 `item(at:willMoveTo:)` → `FileManager.moveItem` → `item(at:didMoveTo:)`. `FileManager`를 직접 호출하지 않은 이유는 2-c 참조.
4. **스토어 갱신** — 리스트 내 **같은 인덱스 자리에서** 새 URL + 새 북마크로 교체(맨 앞으로 끌어올리지 않음 — rename은 "열었다"가 아니므로 최근순 정렬을 흔들면 안 된다). 목적지 경로를 이미 가리키던 유령 엔트리는 중복이 되므로 제거한다. 새 북마크 생성이 실패하면 사라진 경로를 가리키는 엔트리를 남기느니 삭제한다.
5. macOS 샌드박스 대비 `startAccessingSecurityScopedResource()`를 감쌌다(현재 이 프로젝트에 entitlements 파일이 없어 비샌드박스 빌드이므로 `false`를 반환하는 no-op이지만, 기존 북마크 코드의 `#if os(macOS)` 보안 스코프 처리와 일관성을 맞춤).

`RecentDocument`는 `id: URL`이므로 URL이 바뀌면 `List`가 다른 행으로 인식하고 자연스럽게 리프레시된다. `@Published documents` 갱신 + `persist()`로 `UserDefaults` 북마크도 새 경로로 갱신된다.

### 2-c. 현재 열려 있는 문서의 rename

**스코프에 포함했고, `NSFileCoordinator` 경유 이동으로 대응했다.** `DocumentGroup`이 잡고 있는 `UIDocument`/`NSDocument`는 file presenter로 등록되어 있으므로, coordinated move + `item(at:willMoveTo:)`/`didMoveTo:` 통지를 받으면 스스로 새 경로를 따라간다. `FileManager.moveItem`만 직접 호출했다면 presenter 몰래 파일이 사라져 저장/재읽기 시점에 문제가 생길 수 있었다.

**다만 런타임 미검증이다**(아래 "검증 한계" 참조). 최소 보장은 유지된다: 이 경로는 예외를 던지지 않고 `RenameError`로만 실패하며, 열려 있지 않은 최근 문서의 rename은 그와 무관하게 동작한다. 열린 문서의 화면 상단 표시 이름이 즉시 갱신되지 않을 가능성은 남아 있다(`ContentView`는 파일명을 직접 그리지 않으므로 본문 렌더링에는 영향 없음).

### 2-d. 시스템 Rename UI 제거

`DocumentTitleMenuSuppression` modifier로 iOS에서 `.toolbar(removing: .title)`을 적용했다 — `DocumentGroup`의 문서 타이틀 메뉴(파일명 알약 + 그 메뉴의 "Rename")를 제거하는 공개 API다.

**한계 2가지를 명시한다:**

1. **`toolbar(removing:)`는 iOS 18.0 / macOS 15.0부터다.** 이 프로젝트의 배포 타겟은 iOS 17.0이라 `if #available(iOS 18.0, *)`로 감쌌다. **iOS 17 기기에서는 시스템 rename 알약이 그대로 남는다** — 문서 타이틀 바는 `UIDocumentBrowserViewController` 소유라 SwiftUI에서 제어할 수 있는 더 이른 공개 API가 없다. 우리 Files 탭 rename은 iOS 17에서도 정상 동작하므로 기능적 결손은 아니고, iOS 17에서만 진입점이 하나 더 보이는 상태다.
2. **macOS에는 의도적으로 적용하지 않았다.** macOS에서 대응물은 윈도우 타이틀바(프록시 아이콘)이고, `.toolbar(removing: .title)`을 걸면 rename 부가기능만이 아니라 **문서 이름 자체가 타이틀바에서 사라진다**. 이전 QA(`22_qa_report_ios.md`)가 macOS 윈도우 타이틀에 문서명이 나오는 것을 정상 동작으로 확인한 바 있어, 그것을 없애는 것은 요청 범위를 넘어선다고 판단했다.

## xcodegen 재생성 여부

- `project.yml` **변경 없음**. 새/삭제된 소스 파일이 없고(기존 2개 파일 편집만), `sources: - path: MarkdownViewer`가 디렉토리 전체를 가리키므로 갱신할 것이 없다.
- 워크트리에는 `.xcodeproj`가 gitignore되어 존재하지 않았으므로 빌드를 위해 `xcodegen generate`를 1회 실행했다(생성물은 커밋되지 않음).

## 빌드 검증

전체 Xcode 26.6 (Build 17F113) 사용. 세 destination 모두 `** BUILD SUCCEEDED **`:

```
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build                              → BUILD SUCCEEDED
xcodebuild -scheme MarkdownViewer_iOS  -destination 'platform=iOS Simulator,name=iPhone 17' build        → BUILD SUCCEEDED
xcodebuild -scheme MarkdownViewer_iOS  -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build → BUILD SUCCEEDED
```

Swift 6 언어 모드(`SWIFT_VERSION: 6.0`) 기준 에러/신규 경고 없음. `NSFileCoordinator` accessor 블록이 non-escaping으로 어노테이트되어 있지 않아 지역 변수 캡처가 Swift 6 동시성 검사에 걸리므로, 에러를 밖으로 빼는 데 `MoveOutcome` 박스 클래스를 썼다(파일 내 주석에도 기재).

## 검증 한계 (QA에 넘김)

시뮬레이터 **실행**까지는 확인했으나(iPhone 17에 install + launch, 크래시 없이 문서 브라우저 렌더링), **UI 조작이 불가능**했다: 이 환경의 `osascript`에 보조 접근(accessibility) 권한이 없어 합성 탭을 보낼 수 없고(`-25211`), `simctl openurl`로 호스트 경로 파일을 열면 문서가 열리는 대신 Files "Save as" 임포트 시트가 뜬다. 따라서 아래 3가지는 **코드 정합성 근거로만** 주장하며 실측이 아니다 — QA가 확인해야 한다:

1. compact 문서 화면에 "<"가 정확히 1개인지 (= `.navigationBarBackButtonHidden(true)`가 collapse된 split view의 detail back 버튼에 실제로 닿는지). 닿지 않으면 chevron 1개 + 우리 버튼이 아니라 chevron 2개 + 우리 버튼 3개가 될 수 있다 — 그 경우 detail 바를 `.toolbar(.hidden)`으로 숨기고 `safeAreaInset` 오버레이 버튼으로 가는 대안을 검토해야 한다.
2. `sidebar.left` 버튼 탭 시 `compactColumn = .sidebar`로 실제 아웃라인 화면 복귀가 되는지.
3. iOS 26 시뮬레이터에서 `.toolbar(removing: .title)`이 `DocumentGroup`의 rename 알약을 실제로 제거하는지.
4. Files 탭 rename의 실동작(스와이프/컨텍스트 메뉴 → 알림 → 디스크상 파일명 변경 → 목록 갱신), 특히 **현재 열려 있는 문서**를 rename했을 때 크래시/문서 뷰 파손이 없는지.
