# 30 — App 트랙 요약 (F-2 리뷰/보정 + F-3 구현)

## 소비한 Core API

없음. `MarkdownRenderer.render(_:)` / `MarkdownOutline.extract(from:)` 기존 호출부 그대로이며
`MarkdownViewerCore` 변경 없음.

## F-2 판단 — 접근을 교체했다 (그대로 두지 않음)

`cdb00f7`에 커밋되어 있던 `DarkWindowChrome`(UIViewRepresentable → `DispatchQueue.main.async` →
`view.window?.overrideUserInterfaceStyle = .dark`)의 **목표 진단은 정확했다**: 상태 바 스타일은 윈도우의
루트 뷰 컨트롤러에서 결정되고, `DocumentGroup` 아래에서 그건 SwiftUI 호스팅 컨트롤러보다 위에 있는
`UIDocumentBrowserViewController`이므로 `.preferredColorScheme(.dark)`가 닿지 않는다. 그 doc-comment는
그대로 유효한 근거다.

바꾼 이유는 **수단 쪽**이다:

1. `updateUIView`의 `DispatchQueue.main.async`는 "다음 런루프 턴이면 뷰가 윈도우에 붙어 있을 것"이라는
   타이밍 가정에 의존한다. 보통 맞지만 계약이 아니고, 실패하면 조용히 아무 일도 안 일어난다
   (`window`가 nil이면 그냥 no-op). 최소한 `didMoveToWindow` 오버라이드로 바꿔야 결정적이다.
2. 그런데 애초에 UIKit 브릿지가 필요 없다. `INFOPLIST_KEY_UIUserInterfaceStyle: Dark`(→ Info.plist의
   `UIUserInterfaceStyle`)가 **애플리케이션 전체**의 인터페이스 스타일을 고정한다 — 모든 윈도우, 모든
   컨트롤러(문서 브라우저 포함), 뷰가 로드되기 *전에*. 타이밍 문제 자체가 존재하지 않고, 뷰 계층에
   0pt짜리 유령 뷰를 심을 필요도 없다.

→ `MarkdownViewer/Views/DarkWindowChrome.swift` 삭제, `MarkdownViewerApp`에서 `.modifier(...)` 제거,
`project.yml`에 키 추가. `.preferredColorScheme(.dark)`는 **유지** — Info.plist 키는 iOS 전용이라
macOS에서는 이 modifier가 유일한 레버다. doc-comment의 근거(측정치·WCAG 수치)는 옮겨 보존했다.

**macOS 영향 없음 확인**: 원본 코드는 `#if os(iOS)`로 올바르게 분기되어 있었고(리뷰 관점 3항 확인),
교체본은 아예 Swift 코드가 아닌 빌드 세팅이라 macOS 타겟에서는 무시된다(기존
`INFOPLIST_KEY_UILaunchScreen_Generation`과 동일한 선례). macOS 빌드 성공으로 재확인.

**실행 검증 (F-2)**: iPad Pro 13-inch (M5) 시뮬레이터에 설치·실행 → 문서 브라우저와 상태 바가 모두
다크로 렌더(시계/Wi-Fi/배터리 글리프 흰색). 빌드 산출물 Info.plist에서 `"UIUserInterfaceStyle" => "Dark"`
직접 확인. 스크린샷: 이 라운드에서는 별도 보관하지 않음(QA 라운드에서 재촬영 권장).

## F-3 구현

`ContentView.swift`:

- `isRegularWidthSplit` 추가 — `#if os(iOS)`에서 `horizontalSizeClass == .regular`, macOS는 false.
  기존 `isCompactSidebar`와 동일한 패턴. macOS를 제외한 이유는 거기서 사이드바 토글이 콘텐츠 *위에*
  떠 있는 게 아니라 윈도우 툴바에 있어 인셋할 대상이 없기 때문.
- `RegularDetailTopInset` ViewModifier 추가 (`CompactSidebarChrome`/`CompactDetailChrome`와 같은
  파일 하단, 같은 `isEnabled` 패턴) — `safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 48) }`.
- detail 페인의 `ScrollView`에 `.background(theme.background)` 바로 뒤로 적용.

설계 근거:
- 버튼은 `frame=(270, 86, 44, 44)`로 **스크롤과 무관하게 고정**(22번 리포트 실측)이고, 스크롤 뷰의 콘텐츠
  정렬선과 `scrollTo(anchor: .top)`의 착지선이 그 버튼 아래를 지나간다. safe area를 48pt(버튼 높이 44pt +
  여유) 내리면 첫 블록도, 아웃라인에서 점프한 헤딩도 버튼의 130pt 하단 밖에 놓인다.
- **불투명 밴드가 아니라 `Color.clear`**를 쓴 이유: detail 컬럼은 윈도우 최상단까지 full-bleed라
  (22번 스크린샷에서 본문이 상태 바 영역에 그려짐), 불투명 띠를 넣으면 그 위에 여전히 그려지는 텍스트와
  띠 사이에 잘린 선이 생겨 오히려 깨져 보인다.
- **버튼은 건드리지 않았다** — `.navigationBarBackButtonHidden` / `.toolbar(.hidden)` 둘 다 그대로 미적용.
- 컴팩트 폭 회귀 없음: `isEnabled`가 `.regular`에서만 true라 iPhone 컴팩트 경로
  (`CompactSidebarChrome`/`CompactDetailChrome`, 24/28번 트랙의 이중 셰브런 제거 로직)는 코드 경로가
  전혀 겹치지 않는다. 큰 iPhone **가로 방향**은 size class가 regular라 이 인셋이 적용되는데, 그쪽은
  실제로 2컬럼 + 떠 있는 back 버튼이 같이 나타나는 동일 상황이므로 의도된 동작이다(주석에 명시).

호출부의 "Left as-is deliberately: it is cosmetic, and the alternatives are worse" 주석은 이제 사실과
다르므로, 두 대안이 기각된 이유는 유지하되 "버튼은 남기고 문서를 옮긴다"로 갱신했다.

## 변경된 파일

| 파일 | 변경 |
|------|------|
| `MarkdownViewer/Views/DarkWindowChrome.swift` | **삭제** (F-2) |
| `MarkdownViewer/MarkdownViewerApp.swift` | `.modifier(DarkWindowChrome())` 제거, `.preferredColorScheme(.dark)` 유지 + 주석 갱신 (F-2) |
| `project.yml` | `INFOPLIST_KEY_UIUserInterfaceStyle: Dark` 추가 (F-2) |
| `MarkdownViewer/Views/ContentView.swift` | `isRegularWidthSplit`, `RegularDetailTopInset` 추가 + detail `ScrollView`에 적용, 호출부 주석 갱신 (F-3) |

## xcodegen 재생성 여부

**필요했고, 실행했다** — `project.yml`을 수정했으므로(`INFOPLIST_KEY_UIUserInterfaceStyle`).
`DarkWindowChrome.swift` 삭제 자체는 `sources: - path: MarkdownViewer`가 디렉토리 단위라 재생성만으로
반영된다.

## 로컬 빌드 확인

세 destination 모두 `** BUILD SUCCEEDED **`, Swift 경고 0건:

```
xcodebuild -scheme MarkdownViewer_iOS   -destination 'platform=iOS Simulator,name=iPhone 17'            build
xcodebuild -scheme MarkdownViewer_iOS   -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'                                    build
```

## QA에 남기는 미검증 항목

- **F-3은 실행으로 확인하지 못했다.** iPad 시뮬레이터에 설치·실행까지는 했으나, 문서를 실제로 여는 데는
  문서 브라우저 탭 조작이 필요하고 `simctl`에는 탭 명령이 없다(22번 QA는 XCUITest로 수행). 48pt가
  충분한지, 헤딩이 실제로 버튼 아래에 놓이는지는 **XCUITest 재측정 필요** — 22번 리포트와 동일하게
  `BackButton frame`과 대상 헤딩의 frame을 나란히 찍으면 바로 판정된다.
- 큰 iPhone 가로 방향(regular 폭)에서 인셋이 적용되는 경로는 미측정.
- macOS는 `isRegularWidthSplit == false`라 시각적 변화가 없어야 한다 — 회귀 없음 확인 권장.
