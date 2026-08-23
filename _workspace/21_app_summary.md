# App 요약 21 — iPhone compact 폭 결함 4건 수정 (2026-08-24)

입력: `_workspace/20_input.md` (근거: `_workspace/19_qa_report_ios.md`)
범위: `MarkdownViewer/` 앱 타겟 + `project.yml`. **Core 무변경.**
브랜치: `worktree-agent-a14fa3d6fdf73566f` (워크트리 `/Users/yyb/project/claude-project/markdown-viewer/.claude/worktrees/agent-a14fa3d6fdf73566f`)

## 소비한 Core API

**변경 없음** — 기존과 동일한 public API만 사용한다. 새 API 요청 없음.

| API | 사용처 |
|-----|--------|
| `MarkdownRenderer.render(_:) -> [RenderBlock]` | `ContentView.reload(_:)` |
| `MarkdownOutline.extract(from:) -> [OutlineItem]` | `ContentView.reload(_:)` |
| `OutlineItem.{id, level, title, children}` | `OutlineTreeView` / `OutlineRow` |
| `RenderBlock` (id 앵커) | `MarkdownDocumentView` → `ScrollViewReader.scrollTo` |

§2.3 패리티 게이트 경로(`OutlineItem.id` → 선택 → `scrollTo` → `RenderBlock.id`)는 **그대로**다. 중간 변환/별도 id 스킴을 추가하지 않았다. compact 폭에서 선택을 쓰는 *주체*만 `List` → 행 자신으로 바뀌었을 뿐, 값 자체는 동일한 heading index다.

## 변경된 파일

### 1. `project.yml` — FAIL-1 (레터박스)

`targets.MarkdownViewer.settings.base`에 `INFOPLIST_KEY_UILaunchScreen_Generation: YES` 추가.

검증: 빌드 산출물 `Debug-iphonesimulator/MarkdownViewer.app/Info.plist`에 `UILaunchScreen` 딕셔너리 생성 확인(PlistBuddy), 실행 시 윈도우 프레임 `(0,0,402,874)` = iPhone 17 전체 화면 (이전 `(0,135.5,402,603)`).

### 2. `MarkdownViewer/Views/ContentView.swift`

- **FAIL-2 (핵심)**: `NavigationSplitView(preferredCompactColumn: $compactColumn)`, 초기값 `.detail`.
  compact에서 스택 루트가 **문서**가 되고, 아웃라인은 back 버튼 하나 뒤에 있다. 헤딩을 고르면 `onActivate`가 `compactColumn = .detail`로 되돌려 문서로 복귀시킨다. regular 폭에서는 이 값이 무시되므로 **macOS/iPad 레이아웃은 손대지 않는다.**
- **FAIL-2/3**: `outlineList`를 compact / regular 두 분기로 분리 (`isCompactSidebar` = iOS `horizontalSizeClass == .compact`).
  - compact: `List { ... }` + `.listStyle(.plain)` + `OutlineTreeView(activation: .rowTap)`
  - regular(macOS/iPad): 기존 `List(selection:)` + `.listStyle(.sidebar)` 그대로
- **FAIL-3**: `filesList` 행에 `.listRowBackground(Color.clear)` (선택 바인딩이 없는 리스트라 무조건 적용해도 안전).
- **FAIL-4**: 사이드바의 `.navigationTitle(sidebarTab.rawValue)` **제거** + compact에서 `CompactSidebarChrome`(`.toolbar(.hidden, for: .navigationBar)`)로 collapse된 split view의 중복 바 제거.
- detail에 `.onAppear` 스크롤 캐치업 추가: compact에서는 선택이 **먼저** 일어나고 detail이 **나중에** 푸시되므로 기존 `onChange`를 놓친다. regular에서는 `selectedHeading`이 nil인 상태로 appear하므로 no-op.

### 3. `MarkdownViewer/Views/OutlineTreeView.swift`

- `OutlineTreeView.Activation` enum 도입: `.listSelection`(기본, macOS/iPad) / `.rowTap`(compact).
- `selection: Binding<Int?>`, `onActivate: (Int) -> Void` 파라미터 추가.
- `OutlineRow`: `.rowTap`일 때만 `RowTapActivation`(`.onTapGesture`)과 `RowTapBackground`(`.listRowBackground` 투명/선택색 + separator tint)를 붙인다. `.listSelection`에서는 두 modifier 모두 **완전한 no-op**이라 macOS 경로에 새 제스처·배경이 전혀 추가되지 않는다.
- `.tag(row.item.id)`는 두 모드 모두 유지 (regular 폭 선택 메커니즘 보존).
- 트랙 E가 남긴 "왜 `DisclosureGroup`을 안 쓰는가" 주석은 유지하고, 그 아래에 "왜 행이 스스로 선택될 수 있는가(`Activation`)" 절을 추가해 이번 실측 결과(compact에서 `List(selection:)`이 편집 모드 전용으로 격하됨)를 기록했다.

## xcodegen 재생성 여부

**재생성함** (`xcodegen generate`). `project.yml`의 빌드 세팅만 바뀌었고 소스 파일 추가/삭제는 없다(`sources: - path: MarkdownViewer` 디렉토리 단위 그대로). `.xcodeproj`는 gitignore 대상이라 커밋되지 않는다.

## 검증 결과

### 빌드 (전부 통과, error 0)

```
swift build --package-path MarkdownViewerCore                                          Build complete
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build             BUILD SUCCEEDED
xcodebuild -scheme MarkdownViewer_iOS  -destination '...,name=iPhone 17' build          BUILD SUCCEEDED
xcodebuild -scheme MarkdownViewer_iOS  -destination '...,name=iPad Pro 13-inch (M5)'    BUILD SUCCEEDED
```

### iPhone 17 시뮬레이터 실기 (XCUITest 하네스, 최종 바이너리 기준 7/7 통과)

QA가 쓴 방식 그대로 스크래치패드의 별도 XCUITest 하네스(`.../scratchpad/UIDriver`)로 `XCUIApplication(bundleIdentifier:)`를 구동했다. 저장소 파일은 건드리지 않았고, 테스트 문서는 `_workspace/19_screenshots_ios/QA-Sample.md`를 재사용했다.

| 항목 | 이전(19번 리포트) | 지금 |
|------|------------------|------|
| 윈도우 프레임 | `(0,135.5,402,603)` 레터박스 | **`(0,0,402,874)` 전체 화면** |
| 문서 열었을 때 첫 화면 | 아웃라인만, 본문 도달 불가 | **본문(다크 렌더링) 즉시 표시** |
| 아웃라인 행 탭 | `hittable: false`, 무반응 | **`hittable: true` → 문서로 이동 + 해당 헤딩으로 스크롤** |
| fold chevron | `hittable: false`, 무반응 | **동작**(Chapter 1 접기 시 1.1/1.1.1/1.2만 사라짐), **화면 이동 없음**(행 탭과 분리됨) |
| 헤딩 스크롤 | 미도달 | Chapter 3 / Markdown Viewer QA 선택 시 해당 헤딩이 y≈184(내비 바 바로 아래), Chapter 4는 문서 끝 클램프 |
| 사이드바 배경 | `#FFFFFF` 96.4% (대비 1.6:1) | **다크 팔레트 복구** (아웃라인·Files 탭 둘 다) |
| 내비 바 | `["QA-Sample", "Outline"]` 2단 | **아웃라인 화면 `["QA-Sample"]` 1단** (문서 화면은 아웃라인 복귀용 back 버튼 유지) |

스크린샷: `_workspace/21_screenshots_ios/iphone17/`

### iPad Pro 13-inch (M5) 회귀 (7/7 통과)

2단 레이아웃·선택 하이라이트·fold·헤딩 스크롤·표 렌더링 모두 이전과 동일. 내비 바에서 `"Outline"` 항목이 사라져 FAIL-4가 부분 개선됐다. 사이드바 숨김/복원 왕복도 확인(`Hide Sidebar` → 행 0개 → 토글 여전히 존재/탭 가능 → 행 10개 복원).

스크린샷: `_workspace/21_screenshots_ios/ipad_pro13/`

### macOS 회귀 (트랙 E 경로 재확인, 접근성 API)

합성 마우스 클릭 대신 트랙 D/E와 같은 AX API 방식(`AXSelectedRows` 설정 + chevron `AXPress`)으로 실행 중인 앱을 직접 조작했다(드라이버: 스크래치패드 `axdrive.swift`).

```
사이드바 리스트 role/label      : AXOutline [Sidebar]        ← .listStyle(.sidebar) 유지
행 선택 'Chapter 2 — Code'      : ok, 본문 프로브 y 1585 → 796  ← scrollTo 경로 생존
chevron AXPress ('Chapter 1')   : 행 10 → 7, 선택 유지, 본문 스크롤 위치 불변
chevron 재프레스                : 행 7 → 10, 선택 유지, 스크롤 불변
Files 탭 전환                   : 최근 문서 목록 정상 표시 후 Outline 복귀 정상
```

트랙 E가 검증한 3가지(행 클릭 선택 / 독립적 fold chevron / 헤딩 클릭 시 본문 스크롤) **모두 회귀 없음**.

## 남은 이슈 / 판단 근거

1. **iPad detail 페인의 떠 있는 back 버튼(FAIL-4의 iPad 절반)은 그대로 남겼다.** 두 가지 수정을 실측했고 둘 다 기각했다.
   - `.navigationBarBackButtonHidden(true)` → 효과 없음. 이 버튼은 우리가 소유한 스택이 아니라 split view가 그리는 것이다.
   - `.toolbar(.hidden, for: .navigationBar)` → 버튼은 사라지지만 **사이드바를 접으면 "Show Sidebar" 컨트롤까지 같이 사라져 아웃라인을 되살릴 방법이 없어진다**(iPad 실측: `toggle still present: false`). 비블로킹 미관 문제를 고치려다 기능을 막는 트레이드라 되돌렸다. 이유는 `ContentView.swift` detail 클로저 하단 주석에 남겼다.
2. **compact에서 선택 하이라이트는 자체 구현**(`theme.divider` 배경)이다. iOS 리스트 기본 하이라이트가 compact에서 동작하지 않으므로 대체한 것이며, 색은 팔레트 토큰만 사용한다(새 색 도입 없음).
3. **iPad Slide Over(폭이 compact인 iPad)** 는 실측하지 못했다. 다만 분기 기준이 `horizontalSizeClass`이므로 iPhone과 동일한 compact 경로를 타게 되어 있다.
4. **실기기(디바이스) 미검증** — 시뮬레이터만 사용(19번 리포트와 동일 제약). 수동 손가락 터치 확인은 여전히 미실행.
5. `PLAN.md` 6.4 / `CLAUDE.md`의 "iPhone 결함 3건" 문구는 **QA 재검증 후** 갱신 대상이다 (이 요약에서는 손대지 않았다).
