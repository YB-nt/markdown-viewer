# 입력: iPhone compact 폭 결함 4건 수정 (2026-08-23)

`_workspace/19_qa_report_ios.md`가 iOS 26.5 시뮬레이터 실기 검증에서 발견한 결함. iPadOS(regular 폭)는 ref1~3 기준을 전부 통과했고 macOS도 트랙 D/E에서 이미 검증됨 — 이번 수정 대상은 **iPhone(compact 폭)** 전용 3건 + 양쪽 공통 비블로킹 1건.

## FAIL-1 (블로킹, iPhone 전용) — 런치스크린 키 누락으로 레거시 레터박스 실행

`project.yml`의 `targets.MarkdownViewer.settings.base`에 `GENERATE_INFOPLIST_FILE: YES`만 있고 런치스크린 생성 키가 없어서, iOS가 앱을 구형(2:3 종횡비 호환) 모드로 스케일링한다. QA가 커맨드라인 오버라이드(`INFOPLIST_KEY_UILaunchScreen_Generation=YES`)로 증명 완료 — 이 키를 추가하면 창이 `402×603pt` → `402×874pt`(전체 화면)로 복구됨.

**수정**: `project.yml`에 `INFOPLIST_KEY_UILaunchScreen_Generation: YES` 추가 (정확한 라인 위치는 QA 리포트 §FAIL-1 참고, `project.yml:19` 근방) 후 `xcodegen generate`.

## FAIL-2 (블로킹, iPhone 전용) — compact 폭에서 아웃라인 사이드바 완전 비반응

`ContentView.swift`의 `outlineList`(`List(selection: $selectedHeading) { OutlineTreeView(...) }`)가 iPhone compact 폭(즉 `NavigationSplitView`가 스택으로 collapse된 상태)에서 행 탭도 chevron 탭도 전혀 반응하지 않는다. QA가 XCUITest로 세 가지 탭 방식(`.tap()`, 요소 좌표, 절대 좌표) 모두 실패 확인, 같은 화면의 세그먼티드 컨트롤은 정상 동작이라 좌표 변환 문제가 아님을 배제했고, 같은 바이너리가 iPad에서는 전부 정상임도 확인함. `app.scrollViews.count == 0` — detail의 `ScrollView`가 아예 인스턴스화되지 않는다.

**추정 원인**: `NavigationSplitView`가 compact로 collapse되면 사이드바 컬럼이 "사이드바"로서의 의미를 잃어 (a) `List(selection:)`이 iOS 기본(편집 모드 전용) 선택 의미로 되돌아가고 (b) `.listStyle(.sidebar)`가 격하되는 것으로 보인다(FAIL-3과 연관).

**QA가 검토한 수정 방향 3가지** (택1, 또는 더 나은 방법이 있으면 재량):
1. 행을 `NavigationLink(value: row.item.id)`로 감싸고 detail 컬럼에 `.navigationDestination(for:)`을 두는 방식 — collapse 시 푸시가 SwiftUI 기본 동작으로 보장됨.
2. `OutlineRow`에 명시적 `.onTapGesture { selection = item.id }` 추가. 단 `OutlineTreeView.swift:10-19`의 문서 주석이 "탭 핸들러를 안 쓰는 이유"(DisclosureGroup이 탭을 흡수해서 List selection 방식을 택했다는 트랙 E의 실측 결론)를 길게 설명하므로, 이 방향을 택하면 그 주석도 현재 상황(선택 방식 자체가 compact에서 깨진다는 새 사실)에 맞게 갱신할 것.
3. `NavigationSplitView(preferredCompactColumn:)`로 compact에서 detail을 루트로 두고 아웃라인을 별도 진입점으로 제공.

**필수**: 어느 방향이든 **macOS에서 트랙 E가 검증한 경로(행 클릭 선택 + 독립적인 fold chevron + 스크롤 이동)가 회귀하지 않는지 반드시 재확인**해라. macOS와 iPhone이 같은 코드 경로를 쓰는 부분이라 한쪽을 고치다 다른 쪽을 깨기 쉽다.

## FAIL-3 (iPhone 전용, FAIL-2와 연관) — 사이드바 리스트가 흰 배경으로 렌더링

아웃라인/Files 리스트 영역이 다크 테마를 벗어나 `#FFFFFF` 배경으로 그려지고 `theme.foreground`(`#D0D0D0`) 텍스트와 명도 대비 1.6:1(WCAG 최소 4.5:1)이라 사실상 판독 불가. `.scrollContentBackground(.hidden)`는 스크롤 뷰 배경만 감추고, collapse된 컬럼에서 iOS가 적용하는 inset-grouped 행(row) 배경은 안 감춰진다.

**수정 방법**: `ContentView.swift`의 `outlineList`(약 130-134번째 줄)와 `filesList`(약 150-160번째 줄) 둘 다 — `List` 행에 `.listRowBackground(Color.clear)`를 추가하거나 iOS에서 `.listStyle(.plain)`을 쓰는 등, 두 리스트 모두 동일하게 처리할 것 (한쪽만 고치면 안 됨 — 같은 증상이 필즈 탭에도 있음).

## FAIL-4 (양쪽 플랫폼, 비블로킹) — 내비게이션 바 이중 표시

`DocumentGroup`이 이미 제공하는 내비게이션 바("문서명") 위에 `ContentView.swift:41`의 `.navigationTitle(sidebarTab.rawValue)`("Outline"/"Files")가 또 하나의 바를 쌓는다. iPhone에서는 874pt 화면 중 ~230pt(26%)를 이 이중 바가 잡아먹고, iPad에서는 detail 페인 좌상단에 원형 back 버튼이 본문 헤딩 위에 겹쳐 뜬다. `ref3.png`에도 사이드바 위 별도 타이틀 바는 없다.

**수정 방법**: `.navigationTitle`을 `.navigationBarTitleDisplayMode(.inline)`과 함께 쓰거나, 사이드바 탭 이름은 이미 세그먼티드 컨트롤이 보여주므로 이 타이틀 자체를 제거하는 것을 검토해라 (macOS는 `navigationTitle`이 윈도우 타이틀 표시에 쓰일 수 있으니 macOS에서 필요한 동작이 없어지지 않는지 확인).

## 범위

- `MarkdownViewer/` 앱 타겟 + `project.yml`만. `MarkdownViewerCore/`는 건드리지 않는다 (iPad에서 이미 ref1~3 기준 전부 통과, Core 변경 불필요 — QA 결론).
- 수정 후 **필수 검증**:
  1. `xcodegen generate` + `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` (macOS 회귀 없는지)
  2. `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build`
  3. `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build`
  4. 가능하면 iPhone 17 시뮬레이터를 실제로 부팅해서 레터박스 해소 + 아웃라인 탭 반응 + 사이드바 배경색을 육안/스크린샷으로 직접 확인해라 (QA가 쓴 방법: `_workspace/19_qa_report_ios.md` "UI 조작 방법" 섹션 참고 — 호스트 GUI 자동화가 TCC로 막혀 XCUITest 하네스를 스크래치패드에 별도로 만들어 썼다는 내용). 테스트 문서는 `_workspace/19_screenshots_ios/QA-Sample.md`를 재사용해도 된다.
  5. macOS는 트랙 D/E QA가 썼던 접근성 API 기반 검증(합성 마우스 클릭이 데스크톱 포커스와 경쟁하므로)을 참고해서, 최소한 앱을 띄워 outline 선택/스크롤이 여전히 되는지 확인.

## 산출물

`_workspace/21_app_summary.md`에 저장.
