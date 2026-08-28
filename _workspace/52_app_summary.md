# 52_app_summary — 열린 문서 탭 바 (App 단독)

`_workspace/51_input.md` 구현. Core 변경 없음 — `import MarkdownViewerCore`는 기존
`ContentView`의 것 그대로이고, 이번 작업이 새로 소비한 Core API는 없다.

## 소비한 Core API

없음. 이 기능이 읽고 쓰는 상태는 전부 App 타겟의 `WorkspaceStore`(`@Observable`)다:

| API | 용도 |
|-----|------|
| `WorkspaceStore.openDocuments: [OpenDocument]` | 탭 목록(호스트 제외분) |
| `WorkspaceStore.activeDocumentID: URL?` | 활성 탭 판정 (`nil` == 호스트 문서) |
| `WorkspaceStore.open(_:) -> Bool` | 탭 전환(이미 열린 파일이면 재활성화만, 디스크 재읽기 없음) |
| `WorkspaceStore.close(_:)` | 탭의 ✕ |
| `WorkspaceStore.activateHostDocument()` | 호스트 탭 전환 |

새 저장소·새 데이터 모델을 만들지 않았다. 탭 항목 타입 `OpenDocumentTabBar.TabItem`은
`(id: URL?, name: String)`짜리 private 뷰 모델일 뿐이고, 진실 소스는 전적으로
`WorkspaceStore`의 배열이다.

## 변경된 파일

### 신규: `MarkdownViewer/Views/OpenDocumentTabBar.swift`

디테일 페인 상단의 가로 탭 스트립.

- **항목 집합**: `[호스트 문서] + workspace.openDocuments`(열린 순서). 호스트 탭은
  `documentURL`이 없어도 **항상** 포함한다 — 사이드바의 고정 행은 URL이 있어야 생기지만
  (리스트 행의 신원이 URL이므로), 탭은 이름만 있으면 되고, 빼면 URL 없는 문서를 가진
  창에서 "떠날 수는 있는데 돌아올 수 없는" 상태가 된다. 그 외 항목 집합은 사이드바와
  동일하다.
- **표시 조건**: `items.count > 1`, 즉 워크스페이스로 연 문서가 하나라도 있을 때만.
  아니면 `body`가 아무것도 방출하지 않아(EmptyView) 디테일 페인 레이아웃은 이 기능 이전과
  완전히 동일하다.
- **레이아웃**: `ScrollView(.horizontal, showsIndicators: false)` + `HStack`. 높이만
  36pt로 고정(`ScrollView`는 양축 greedy라 고정하지 않으면 문서와 세로 공간을 나눠 갖는다).
  탭 자체 폭은 내용 크기이며 제목만 `maxWidth: 160`으로 상한을 둬 중간 생략 truncation.
  고정 폭 강제 없음, 넘치면 가로 스크롤.
- **강조 톤**: 활성 탭 배경 = `theme.divider` — `WorkspaceRow`가 활성 사이드바 행에 쓰는
  것과 같은 fill. 여기에 semibold + `doc.text.fill` 글리프 + `theme.foreground`(비활성은
  `theme.secondaryForeground`)를 더해 색 대비만으로 판별하지 않아도 되게 했다.
- **닫기**: 워크스페이스 문서 탭만 ✕. 호스트 탭은 ✕ 없음(사이드바 고정 행과 동일).
- **접근성**: 탭 본체와 ✕는 **형제 관계의 두 `Button`**(중첩 금지 — macOS에서 안쪽 컨트롤이
  클릭을 못 받는 문제, `WorkspaceRow` 주석의 규칙). 각각
  `.accessibilityLabel(파일명)` / `.accessibilityLabel("Close 파일명")`, 활성 탭에는
  `.isSelected` trait. `List` 밖이라 F-4의 `.accessibilityElement(children: .ignore)`
  프레임 축소 함정이 적용되지 않으므로 탭과 닫기를 **일부러 두 개의 별도 요소로** 남겼다
  (51_input의 "닫기 컨트롤이 별도로 식별 가능" 요구 그대로).

### 변경: `MarkdownViewer/Views/ContentView.swift`

- `detail:` 클로저를 `VStack(spacing: 0) { OpenDocumentTabBar(...); ScrollViewReader {...} }`로
  재구성. 탭 스트립을 `overlay`/`safeAreaInset`이 아니라 **형제로 위에** 둔 이유:
  전자는 스크롤 콘텐츠 위에 겹쳐 그려지고, 그게 정확히 `RegularDetailChrome` 주석이 기록한
  실패(스크롤된 본문이 떠 있는 크롬을 통과해 비쳐 보임)다. `VStack`은 `ScrollView`의 프레임
  자체를 줄이므로 본문이 탭 뒤로 지나갈 수 없다.
- `RegularDetailChrome`/`.background`를 `ScrollView`가 아니라 `VStack` 전체에 적용.
  → iPad regular에서 순서가 **밴드(48pt, 사이드바 토글) → 탭 스트립 → 문서**가 되어 기존
  크롬 위에 얹히지 않는다. 이 modifier는 `ScrollViewReader`의 proxy를 쓰지 않으므로 밖으로
  옮겨도 다른 동작 변화는 없다. `CompactDetailChrome`도 그대로 `VStack`에 적용.
- `.background(theme.background)` → `.background(theme.background.ignoresSafeArea())`.
  이전엔 이 fill이 `ScrollView`의 것이었고 스크롤 뷰 프레임은 안전 영역 밖까지 뻗지만
  `VStack`은 안전 영역에서 멈춘다 — 그대로 두면 홈 인디케이터 아래에 없던 미도색 띠가 생긴다.
  배경은 레이아웃에 관여하지 않으므로 위치는 변하지 않는다.
- `hostDocumentName` computed property 추가. 사이드바 고정 행과 탭이 호스트 문서를 같은
  이름(폴백 `"Current Document"` 포함)으로 부르도록 한 군데로 모은 것. `sidebarRows`의
  기존 인라인 표현식을 이걸로 교체.

compact iPhone 자리 확보: `CompactDetailChrome`이 split view 자신의 바를 숨기고 있고
`DocumentGroup`의 바(y=62, h=54)만 남아 있으므로, 탭 스트립은 그 바 바로 아래 안전 영역
상단에 36pt를 차지한다 — 겹치는 바가 없다. (실측이 아니라 코드/기존 측정 기반 추론이다,
아래 미검증 항목 참조.)

## 크롬 통합 요약

| 플랫폼 | 위에서부터 |
|--------|-----------|
| macOS | 윈도우 툴바 → **탭 스트립** → 문서 |
| iPad (regular) | 상태바 위까지 불투명한 `RegularDetailChrome` 밴드 48pt → **탭 스트립 36pt** → 문서 |
| iPhone (compact) | `DocumentGroup` 내비게이션 바 54pt(Back / Outline / Actions) → **탭 스트립 36pt** → 문서 |

`#if os(...)` 분기는 이번 작업에서 **추가하지 않았다** — 탭 스트립은 세 플랫폼에서 같은
코드다.

## 사이드바 정합성

탭과 사이드바가 어긋날 수 없는 구조다: 탭은 자체 상태를 하나도 갖지 않고
`workspace.openDocuments`/`activeDocumentID`를 매 `body`마다 읽으며, 탭 탭/닫기는
사이드바 행이 호출하는 것과 **동일한 메서드**(`open`/`close`/`activateHostDocument`)를
호출한다. `WorkspaceStore`는 `@Observable`이라 어느 쪽에서 바꾸든 두 뷰가 같이 무효화된다.
`WorkspaceRow`의 `isActive`도 `workspace.activeDocumentID == file.url`이라 판정식이 같다.

## project.yml / xcodegen

`project.yml`의 `sources: [- path: MarkdownViewer]`가 디렉터리 글롭이므로 새 파일을 명시
추가할 필요 없음 — **project.yml 변경 없음**. 다만 이 worktree에 `.xcodeproj`가 없어
(gitignore 대상) `xcodegen generate`는 실행했다. 성공.

## 빌드 결과 (전부 실제 실행, Xcode 26.6 / Build 17F113)

| 명령 | 결과 |
|------|------|
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | `** BUILD SUCCEEDED **` |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | `** BUILD SUCCEEDED **` |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | `** BUILD SUCCEEDED **` |

`error:` grep 결과 0건, 새 파일 관련 경고 없음. 최종 소스 상태로 세 개 모두 재실행해서
확인한 결과다(중간에 `ignoresSafeArea` 수정이 있었으므로).

## 미검증 항목

정직하게 적는다 — 아래는 **빌드만 통과했고 화면으로 확인하지 않았다**:

1. **탭 스트립의 실제 렌더링/터치**: 세 플랫폼 어디서도 실행해 클릭해보지 않았다. 탭 전환,
   ✕ 닫기, 활성 강조가 화면에서 의도대로 보이는지는 `swift-boundary-qa`의 시뮬레이터 실측
   대상이다. (워크스페이스 폴더를 실제로 열어야 탭이 2개 이상이 되는데, 그 경로는
   `UIDocumentPickerViewController`/`NSOpenPanel` 시트라 이 환경에서 직접 몰기 어렵다 —
   `_workspace/44_qa_report.md` M-1/M-2와 같은 제약.)
2. **레이아웃 수치**: 위 표의 36pt 스트립이 iPad 밴드/ iPhone 내비게이션 바와 실제로
   겹치지 않는지, 문서 본문이 아래로 정확히 36pt 밀리는지는 **측정하지 않았다**. 구조상
   `VStack` 형제이므로 겹칠 수 없다는 것이 근거이고, 픽셀 측정이 아니다.
3. **접근성 트리 실측**: 51_input이 이번 라운드에 요구하지 않은 항목. `.accessibilityLabel`
   /`.accessibilityAddTraits` 수준으로만 처리했고, in-process `UIAccessibility` 워크는
   돌리지 않았다. 다만 F-4의 원인이었던 `List` 행 + `.ignore` 조합이 여기엔 없다는 점은
   구조적으로 확인된다.
4. **`.background(...ignoresSafeArea())` 변경의 시각적 결과**: 회귀 방지 목적의 예방적
   수정인데, 원래 미도색 띠가 생겼을지 여부 자체를 화면으로 확인하지 않았다. 색은 어차피
   `theme.background` 하나뿐이라 최악의 경우에도 무해하다.
