# 53_qa_report — 열린 문서 탭 바 (`OpenDocumentTabBar`) 경계면 QA

- 대상 커밋: `e9d54ad` (main, 메인 워킹트리)
- 사양: `_workspace/51_input.md` / 구현 요약: `_workspace/52_app_summary.md`
- 변경 파일: `MarkdownViewer/Views/OpenDocumentTabBar.swift`(신규 180줄),
  `MarkdownViewer/Views/ContentView.swift`(수정)
- 툴체인: Xcode 26.6 (Build 17F113)

**요약: FAIL 2건 (둘 다 비차단, 수정 권고). 차단 결함 없음.**

---

## 통과

### 1. 빌드 3종 — PASS (실제 재실행)

에이전트 주장을 그대로 믿지 않고 QA가 직접 재실행했다. 로그 인용:

| 명령 | 결과 라인 | exit |
|------|----------|------|
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | `** BUILD SUCCEEDED **` | 0 |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | `** BUILD SUCCEEDED **` | 0 |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | `** BUILD SUCCEEDED **` | 0 |
| `swift build --package-path MarkdownViewerCore` | `Build complete! (1.61s)` | 0 |

- `error:` 매칭 라인 **0건** (세 로그 모두).
- 소스 관련 `warning:` **0건**. 로그에 남은 warning 2건은 전부
  `appintentsmetadataprocessor ... No AppIntents.framework dependency found` —
  이 프로젝트와 무관한 상시 노이즈다.
- 오케스트레이터가 언급한 SourceKit의 `No such module MarkdownViewerCore` 진단은
  **인덱스 노이즈가 맞다**. 실제 컴파일 로그에 해당 오류 없음.
- 정직한 단서: iPad 빌드는 `SwiftCompile` 0건(iPhone 빌드 산출물 재사용).
  두 destination이 동일 타깃/SDK/arch(arm64 iOS Simulator)라 정상 동작이며,
  실제 컴파일 검증은 iPhone 빌드 1회 + macOS 빌드 1회(각 `SwiftCompile` 6건)로
  이뤄졌다. 결함 아님.
- 신규 파일이 실제로 두 플랫폼 타깃에 컴파일됐음이 로그로 확인됨:
  `SwiftCompile normal arm64 Compiling OpenDocumentTabBar.swift (in target 'MarkdownViewer_iOS' ...)`
  및 동일 라인의 `'MarkdownViewer_macOS'` 버전.

### 2. 레이어 분리 — PASS

| 검사 | 명령 | 결과 |
|------|------|------|
| Core의 UI 독립성 | `grep -rn "import SwiftUI\|import UIKit\|import AppKit" MarkdownViewerCore/Sources/` | 0건 |
| App의 swift-markdown 직접 의존 | `grep -rn "^import Markdown$" MarkdownViewer/` | 0건 |
| 탭 바의 Core 유출 | `OpenDocumentTabBar.swift` 임포트 | `import SwiftUI` 단 1줄 |
| 불필요한 `#if os(...)` | `grep -n "#if os" MarkdownViewer/Views/OpenDocumentTabBar.swift` | **0건** |

`OpenDocumentTabBar`는 `MarkdownViewerCore`를 임포트하지 않고 Core 타입을 하나도
참조하지 않는다 — 순수 App 계층 뷰이며 Core 경계면을 건드리지 않는다.
Core 변경 없음도 확인(`git show --stat e9d54ad`: 변경 파일 3개 중 소스는
`ContentView.swift` / `OpenDocumentTabBar.swift` 둘뿐).
`ContentView.swift`의 `import MarkdownViewerCore`는 기존 그대로이고
(`RenderBlock`/`OutlineItem`/`MarkdownRenderer`/`MarkdownOutline`) 이번 diff에서
Core API 호출부는 한 줄도 바뀌지 않았다.

### 3. `WorkspaceStore` 단일 진실 소스 — PASS

`OpenDocumentTabBar.swift` 전체를 읽고 상태 선언을 전수 확인했다:

- `@State` / `@StateObject` / `@ObservedObject` / 캐시 배열 — **0개**.
  뷰의 저장 프로퍼티는 `let workspace: WorkspaceStore`와 `let hostDocumentName: String`
  둘뿐이고, 나머지는 전부 `private static let` 상수(28/36/160pt)다.
- `TabItem`(:176-179)은 `(id: URL?, name: String)`짜리 private 뷰 모델일 뿐,
  매 `body`마다 `tabs`(:66-69)에서 새로 만들어진다. 저장하지 않는다.
- 호출하는 API가 사이드바와 **완전히 동일**:

| 탭 바 호출부 | 대응하는 사이드바 호출부 |
|---|---|
| `workspace.open(url)` (`OpenDocumentTabBar.swift:170`) | `workspace.open(file.url)` (`WorkspaceSidebar.swift:86`) |
| `workspace.close(url)` (`:132`) | `workspace.close(file.url)` (`WorkspaceSidebar.swift:88`) |
| `workspace.activateHostDocument()` (`:164`) | `workspace.activateHostDocument()` (`WorkspaceSidebar.swift:71`) |

- 활성 판정식도 동일: 탭은 `workspace.activeDocumentID == item.id` (`:98`),
  사이드바 파일 행은 `workspace.activeDocumentID == file.url`
  (`WorkspaceSidebar.swift:83`), 호스트 행은 `workspace.activeDocumentID == nil`
  (`WorkspaceSidebar.swift:68`). 탭의 호스트 항목은 `id == nil`이므로 같은 식이
  같은 결과를 낸다 — 매핑 계층이 없다.
- `WorkspaceStore`는 `@Observable`(`WorkspaceStore.swift:52-54`)이고 탭 바는
  `body` 안에서 `openDocuments`/`activeDocumentID`를 직접 읽으므로
  (`tabs`/`tab(_:)` 모두 `body`에서 호출) Observation 추적이 걸린다.
  `let workspace:`로 받은 것은 `WorkspaceFilesSection`(`WorkspaceSidebar.swift:35`)과
  같은 패턴이며 `@Observable`에서는 정상이다.
- 호스트 문서 이름은 `ContentView.hostDocumentName`(`ContentView.swift:252-254`,
  `documentURL?.lastPathComponent ?? "Current Document"`) 한 곳에서 파생되어
  사이드바 고정 행(`:394`)과 탭 바(`:132`) **양쪽에 같은 값**이 주입된다.
  기존 인라인 표현식이 이 프로퍼티로 교체된 것도 diff에서 확인.

→ 별도 저장소 없음, 별도 데이터 모델 없음, 양방향 동기화는 `@Observable` 무효화로
자연 보장. 단일 진실 소스 요구 충족.
단, 다중 창에서 항목 **집합**이 사이드바와 어긋나는 경계 사례가 있다 — F-1 참조.

### 4. 사양 준수 — PASS (F-1/F-2 제외)

| 사양 (`51_input.md`) | 구현 위치 | 판정 |
|---|---|---|
| 2개 이상일 때만 표시 | `if items.count > 1` (`:73`). `items = [호스트] + openDocuments`이므로 워크스페이스 문서 0개면 count==1 → `body`가 아무것도 방출하지 않음 | PASS |
| 미표시 시 레이아웃 불변 | ViewBuilder의 `if`가 빈 뷰를 내고 `VStack(spacing: 0)`이라 추가 간격 0 | PASS(구조적) |
| 호스트 문서도 탭에 포함 | `TabItem(id: nil, name: hostDocumentName)`을 무조건 선두에 (`:67`) | PASS |
| 호스트 탭 ✕ 없음 | `if let url = item.id { ...✕... }` (`:130-146`) — 호스트는 `id == nil` | PASS |
| 위치: 렌더 본문 바로 위, 디테일 페인 내부 | `ContentView.swift:129-133`, `VStack(spacing: 0) { OpenDocumentTabBar; ScrollViewReader {...} }` | PASS |
| 가로 스크롤 / 고정 폭 강제 없음 | `ScrollView(.horizontal, showsIndicators: false)` (`:74`). 폭은 콘텐츠 크기, 제목만 `maxWidth: 160` 상한 + `.truncationMode(.middle)` (`:117-118`) | PASS |
| 탭 탭 → 문서 전환 | `activate(_:)` (`:162-171`) — `id == nil`이면 `activateHostDocument()`, 아니면 `open(url)`. `open`은 이미 열린 파일이면 재활성화만 하고 디스크를 다시 읽지 않음(`WorkspaceStore.swift:211-216`), `@discardableResult`이므로 반환값 무시도 경고 없음 | PASS |
| 활성 탭 강조가 `MarkdownTheme.dark` 팔레트 | `theme.divider`(0x3D424D) fill (`:156-159`) — `WorkspaceRow`가 활성 행에 쓰는 `listRowBackground(isActive ? theme.divider : .clear)`(`WorkspaceSidebar.swift:244`)와 **동일 토큰**. 스트립 배경은 `theme.sidebarBackground`(`:88`)이며 `MarkdownTheme.swift:16`이 이 토큰을 "Sidebar/**tab-bar** chrome"으로 이미 정의해 둠 | PASS |
| 색만으로 상태 전달 금지 | 활성 시 `.semibold` + `doc.text.fill` 글리프 + `theme.foreground` 3중 신호 (`:112-120`) | PASS |
| 크롬 통합: 겹침/블리드스루 없음 | `overlay`/`safeAreaInset`이 아니라 `VStack` **형제**로 배치. `RegularDetailChrome`(48pt 밴드)이 `VStack` 전체에 적용되므로(`ContentView.swift:177-185`) 순서가 밴드 → 스트립 → 문서. `ScrollView` 프레임이 밴드 아래에서 시작하므로 스크롤된 본문이 밴드/스트립 뒤로 지나갈 수 없음 | PASS(구조적, 픽셀 미실측 — 미검증 U-2) |
| compact iPhone 자리 | `CompactDetailChrome`이 split view 자체 바를 숨기므로(`ContentView.swift:191`, `:493-508`) 남는 바는 `DocumentGroup`의 54pt 하나. 스트립은 그 아래 36pt | PASS(구조적) |
| `#if os(...)` 남용 없음 | 탭 바에 0건 | PASS |

`.background(theme.background)` → `.background(theme.background.ignoresSafeArea())`
변경(`ContentView.swift:170`)도 타당하다: 이전엔 이 fill이 안전 영역 밖까지 뻗는
`ScrollView`의 것이었고 `VStack`은 안전 영역에서 멈추므로, 없으면 홈 인디케이터
아래에 미도색 띠가 생긴다. 배경은 레이아웃에 관여하지 않으므로 위치는 불변.
색이 `theme.background` 하나뿐이라 최악의 경우에도 무해.

### 5. `project.yml` ↔ 파일트리 — PASS

- `project.yml`의 `sources: [- path: MarkdownViewer]`는 **디렉터리 글롭**이므로
  새 파일 명시 추가가 불필요하다. `git show --stat e9d54ad`에 `project.yml`이
  없는 것이 정확하다 — 변경할 게 없었다.
- 글롭이 실제로 새 파일을 잡았다는 증거는 추측이 아니라 빌드 로그다:
  두 플랫폼 타깃 모두에서 `Compiling OpenDocumentTabBar.swift` 라인 확인(위 §1).
- `MarkdownViewer/Views/` 실제 10개 파일 전부 타깃에 포함됨. 누락 없음.
- `packages.MarkdownViewerCore.path: MarkdownViewerCore` ↔ 실제 SwiftPM 패키지
  일치, `dependencies: [- package: MarkdownViewerCore]` 유지.
- 작업 트리 상태: `project.yml` 미변경(`git status` clean).

### 6. 접근성 (이번 라운드 요구 수준) — PASS

`51_input.md`가 명시적으로 in-process AX 트리 실측을 면제하고
`.accessibilityLabel`/`.accessibilityAddTraits` 수준으로 충분하다고 했다. 그 기준에서:

- 탭 본체: `.accessibilityLabel(item.name)` — 파일명으로 개별 식별 (`:124`)
- 탭 본체: `.accessibilityAddTraits(isActive ? [.isButton, .isSelected] : .isButton)`
  — 활성 탭이 `.isSelected`로 전달 (`:125`)
- 닫기: `.accessibilityLabel("Close \(item.name)")` — 파일명 포함이라
  `_workspace/46_qa_report.md` F-2("다섯 행이 전부 Close라 구분 불가")를 반복하지 않음 (`:145`)
- 탭과 ✕가 **형제 `Button` 2개**(중첩 아님, `:108`/`:131`) → 보조기술에서 별도
  정지점 2개. macOS의 "중첩 컨트롤이 클릭을 못 받는" 문제도 회피 —
  `WorkspaceRow`가 지키는 규칙과 동일.
- F-4(`_workspace/50_qa_report.md`)의 함정이 구조적으로 부재함을 확인:
  그 결함은 `List` 행 + `.accessibilityElement(children: .ignore)` 조합에서 나온
  프레임 축소였는데, 탭 스트립에는 `List`도 `.ignore`도 없다
  (`grep` 확인: `OpenDocumentTabBar.swift`에 `accessibilityElement` 0건).
  따라서 ✕를 별도 요소로 남긴 판단이 이 뷰에서는 올바르다 — 사이드바에서
  로터 액션으로 우회해야 했던 이유가 여기엔 적용되지 않는다.

---

## 실패 (수정 필요)

두 건 모두 **비차단**이다. 병합을 되돌릴 사유는 아니며, 후속 수정 대상으로 남긴다.

### F-1. 다중 창에서 호스트 문서 탭이 중복되고, 그때 사이드바와 항목 집합이 어긋난다 (중간)

**위치**: `MarkdownViewer/Views/OpenDocumentTabBar.swift:59-69`

```swift
/// No de-duplication against the host's own URL. The sidebar already keeps
/// the host file out of its scanned list (`WorkspaceFilesSection.listedFiles`),
/// so the only way the same file could appear twice is a code path that does
/// not exist — ...
private var tabs: [TabItem] {
    [TabItem(id: nil, name: hostDocumentName)]
        + workspace.openDocuments.map { TabItem(id: $0.id, name: $0.name) }
}
```

**무엇이 어긋났나**: 주석이 "존재하지 않는 코드 경로"라고 단언한 그 경로가 **실제로
존재한다**. `WorkspaceStore`는 앱 전역 단일 인스턴스이고
(`MarkdownViewerApp.swift:14`, `@State private var workspace = WorkspaceStore()` →
모든 `DocumentGroup` 씬에 `.environment(workspace)`), `openDocuments`/
`activeDocumentID`가 **창 간에 공유**된다. 반면 `hostDocumentURL`은 창마다 다르다.

재현 경로 (macOS 다중 창, iPad 다중 씬):

1. 워크스페이스 루트 아래의 `X.md`를 창 A로 연다 (창 A의 호스트 = `X.md`).
2. 같은 루트 아래 `Y.md`를 창 B로 연다 (창 B의 호스트 = `Y.md`).
3. 창 B의 사이드바에서 `X.md` 행을 탭한다. 창 B의 `listedFiles`는 자기 호스트
   (`Y.md`)만 걸러내므로(`WorkspaceSidebar.swift:51-57`) `X.md`가 목록에 있고,
   `workspace.open(X)`가 실행되어 `openDocuments`에 `X`가 들어간다.
4. **창 A**를 본다. 탭 스트립이 `["X.md"(id: nil, 호스트), "X.md"(id: X URL)]` —
   같은 파일에 탭 2개. 게다가 강조되는 쪽은 두 번째 탭이고 호스트 탭은 비활성으로
   보인다(`activeDocumentID == X`이므로).
5. 같은 순간 창 A의 사이드바는 `X.md`를 **1개**(고정 호스트 행)만 보여준다 —
   `listedFiles`가 걸러냈기 때문. 즉 사이드바 1개 vs 탭 2개로
   `51_input.md`의 "사이드바와 동일한 항목 집합을 탭으로도 노출" 요구가 깨진다.

부수 효과로 창 A는 열지도 않은 파일 때문에 탭 스트립이 생긴다(count가 2가 되므로).

**주의**: 근본 원인인 "`activeDocumentID`가 창 간 공유되어 창 B의 조작이 창 A의
렌더 내용까지 바꾼다"는 것은 이번 작업이 만든 게 아니라 2026-08-27 워크스페이스
기능의 기존 설계다(`_workspace/44_qa_report.md`에도 다중 창 항목은 없다). 다만
**중복 탭 자체는 이번 기능이 새로 만든 가시적 증상**이고, 위 주석은 사실과 다르다.

**수정 방법** (둘 다 필요, 한쪽만 하면 활성 탭이 사라진다):

1. `ContentView`가 `hostDocumentName`뿐 아니라 `documentURL`도 넘기고
   (`ContentView.swift:130-133`), `tabs`에서 호스트와 같은 파일을 가리키는
   `openDocuments` 항목을 제외한다. 정규화는 사이드바와 **같은 방식**을 써서
   두 목록이 같은 기준으로 판단하게 한다 (`WorkspaceSidebar.swift:52-56`):

   ```swift
   let host = hostDocumentURL?.resolvingSymlinksInPath().standardizedFileURL
   let others = workspace.openDocuments.filter {
       $0.id.resolvingSymlinksInPath().standardizedFileURL != host
   }
   ```

2. 그렇게 걸러낸 URL이 `activeDocumentID`일 때 **호스트 탭을 활성으로** 판정하도록
   `tab(_:)`의 `isActive`(`:98`)를 보정한다. 안 하면 4번 상황에서 활성 탭이
   하나도 없는 채로 문서만 렌더된다.

3. `:59-65`의 주석에서 "a code path that does not exist" 단언을 다중 창 사실관계로
   교체한다. (근본 해결 — `openDocuments`/`activeDocumentID`를 씬 단위로 분리 —
   은 워크스페이스 기능 전체를 건드리므로 이번 범위 밖으로 본다.)

### F-2. 비활성 탭 레이블이 사이드바 톤과 어긋나고 12pt 본문 대비 기준 미달 (낮음)

**위치**: `MarkdownViewer/Views/OpenDocumentTabBar.swift:120`

```swift
.foregroundStyle(isActive ? theme.foreground : theme.secondaryForeground)
```

**무엇이 어긋났나**: `51_input.md`는 "기존 워크스페이스 사이드바의 강조 방식과 톤을
맞출 것"을 요구했는데, 사이드바 행은 활성/비활성과 무관하게 제목을 **항상**
`theme.foreground`로 그리고 굵기만 바꾼다(`WorkspaceSidebar.swift:275-276`:
`.font(... weight: isActive ? .semibold : .regular)` + `.foregroundStyle(theme.foreground)`).
탭 스트립만 비활성 레이블을 `secondaryForeground`로 흐리게 만들어 톤이 갈린다.

실측 대비(팔레트 값은 `MarkdownTheme.swift:32-41`, WCAG 상대휘도 계산):

| 대상 | 대비 |
|---|---|
| 비활성 탭 레이블 `7E8488` on `313640` (12pt) | **3.20:1** — AA 본문 4.5:1 미달 |
| 사이드바 비활성 행 제목 `D0D0D0` on `313640` (12pt, 비교군) | 7.86:1 |
| 활성 탭 레이블 `D0D0D0` on `3D424D` | 6.53:1 — 통과 |

탭 레이블은 파일을 식별하는 **주요 텍스트**이지 캡션이 아니므로, 앱 전반이
`secondaryForeground`를 보조 텍스트에 쓰는 관례(브레드크럼, 사이드바 캡션 10pt)를
그대로 적용할 자리가 아니다.

**수정 방법**: 비활성 탭 레이블도 `theme.foreground`로 두고, 상태 구분은 이미 있는
세 신호(굵기 `.semibold`, `doc.text.fill` 글리프, `theme.divider` 배경 fill)에
맡긴다. 아이콘만 `secondaryForeground`로 남기면 사이드바 행의 처리
(`WorkspaceSidebar.swift:270`)와 정확히 같아진다.

```swift
// 예: 텍스트는 foreground 고정, 글리프만 흐리게
Image(systemName: isActive ? "doc.text.fill" : "doc.text")
    .foregroundStyle(isActive ? theme.foreground : theme.secondaryForeground)
Text(item.name)
    .foregroundStyle(theme.foreground)
```

**참고(결함 아님)**: 활성 탭 배경 `theme.divider` vs 스트립 배경
`sidebarBackground`는 **1.20:1**로 WCAG 1.4.11(비텍스트 3:1) 아래지만, 이는
사이드바 활성 행의 fill과 완전히 동일한 값이라 "톤 일치" 요구는 충족하며, 상태가
색 fill 단독으로 전달되지 않으므로(굵기+글리프+텍스트색) 실패로 보지 않는다.

---

## 미검증 (환경 제약)

아래는 **실패가 아니다.** 이 환경에서 검증 수단이 없거나 이번 라운드 범위 밖이다.

- **U-1. 세 플랫폼 어디서도 화면으로 탭을 눌러보지 않았다.** 탭이 2개 이상이 되려면
  워크스페이스 폴더를 실제로 등록해야 하는데, 그 경로가
  `NSOpenPanel`(macOS) / `UIDocumentPickerViewController` 폴더 모드(iOS) 시트라
  이 환경에서 몰 수 없다 — `_workspace/44_qa_report.md` M-1/M-2와 동일한 제약
  (macOS 화면 캡처는 검은 프레임, 접근성은 창 0개로 보고). 따라서 탭 전환,
  ✕ 닫기, 활성 강조의 **실제 동작**은 코드 대조로만 확인됐다.
- **U-2. 레이아웃 수치 미실측.** 36pt 스트립이 iPad의 48pt 밴드 / iPhone의 54pt
  `DocumentGroup` 바와 실제로 겹치지 않는지, 본문이 정확히 36pt 아래로 밀리는지는
  픽셀로 재지 않았다. 근거는 `VStack` 형제 배치라 겹칠 수 없다는 **구조적** 논증뿐이다.
- **U-3. `.background(...ignoresSafeArea())` 변경의 시각적 결과.** 회귀 예방 목적의
  수정인데, 원래 미도색 띠가 생겼을지 자체를 화면으로 확인하지 않았다.
- **U-4. in-process `UIAccessibility` 트리 실측.** `_workspace/51_input.md`가 이번
  라운드에 명시적으로 요구하지 않은 항목이라 수행하지 않았다(과도한 검증 비용 회피).
  `.accessibilityLabel`/`.accessibilityAddTraits` 선언 수준까지만 확인했다.
  F-4의 원인 조합(`List` 행 + `.ignore`)이 이 뷰에 부재하다는 점은 구조적으로 확인됨(§6).
- **U-5. macOS GUI 클릭스루 / 실제 VoiceOver 커서 주행.** 이 환경의 상시 제약
  (`_workspace/50_qa_report.md` M-1/M-2와 동일).
- **U-6. `.frame(maxWidth: 160)`의 실제 동작.** 짧은 파일명이 160pt를 강제로
  차지하지 않고 콘텐츠 폭에 맞는지는 수평 `ScrollView` 안의 제안 폭에 달려 있어
  코드만으로 단정할 수 없다. SwiftUI 규칙상 짧은 이름은 짧은 탭이 되는 것이 맞지만
  실측하지 않았다.

---

## 참고 관찰 (결함 아님, 판단 필요)

- **브레드크럼 중복**: `ContentView.breadcrumb`(`:267-282`)가 스크롤 영역 안에서
  활성 파일명을 다시 표시한다. 탭 스트립이 같은 정보를 항상 보이는 위치에 두게
  됐으므로, 탭이 떠 있는 동안 브레드크럼은 중복 정보다. 제거/조건부화 여부는
  UX 판단 사항이라 QA가 결정하지 않는다.
- **창 간 활성 문서 공유**(F-1 근본 원인): 창 B에서 파일을 열면 창 A의 렌더 내용도
  바뀐다. 이번 기능이 만든 게 아니라 워크스페이스 기능의 기존 설계이며,
  기존 QA 문서 어디에도 기록돼 있지 않아 여기 남긴다.
