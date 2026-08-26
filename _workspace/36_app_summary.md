# 36 — App 요약: iPhone 컴팩트 문서 화면의 이중 내비게이션 바 정리

> **결과: 내비 바 1개로 축소 성공.** 차선책(시각적 병합)은 필요 없었다. 35번 입력의
> "시도해볼 만한 방향 1"(`NavigationSplitView` 바깥에 `.toolbar`를 붙여 `DocumentGroup`의
> 바에 병합되는지 확인)이 시뮬레이터 실측으로 **병합됨**을 확인했다.

## 소비한 Core API

**없음 — 이번 변경에서 새로 소비한 Core API는 0건이다.** 순수 내비게이션 크롬 작업으로,
기존 `MarkdownRenderer.render(_:)` / `MarkdownOutline.extract(from:)` / `RenderBlock` /
`OutlineItem` 호출부는 한 줄도 건드리지 않았다. `MarkdownViewerCore/`는 무변경
(`git diff --stat -- MarkdownViewerCore` → 0건), `import Markdown` 신규 유입 없음.

## 변경된 파일

`MarkdownViewer/Views/ContentView.swift` **단 1개** (`git status --short` → `M` 1건).

| 구성요소 | 변경 |
|---|---|
| `body`의 `detail:` 클로저 | `CompactDetailChrome(isEnabled:showSidebar:)` → `CompactDetailChrome(isEnabled:)`. 클로저 인자 제거 |
| `body`, `NavigationSplitView` 바깥 | `CompactDocumentBarItems` 신규 부착 (`DocumentTitleMenuSuppression` 바로 위) |
| `CompactDetailChrome` | 역할 교체: "detail 바의 back 셰브런을 `sidebar.left`로 치환" → "detail 바를 통째로 숨김". 이제 `CompactSidebarChrome`과 대칭 |
| `CompactDocumentBarItems` (신규 `private struct`) | 컴팩트에서 Outline 버튼을 `DocumentGroup`의 바에 배치 |
| `CompactSidebarChrome` doc-comment | "detail 컬럼은 바를 유지한다"는 서술이 더는 사실이 아니므로 갱신 |

새 `.swift` 파일 추가/삭제 없음 → `project.yml` 무변경.

## xcodegen 재생성 여부

**실행함** (`xcodegen generate` → `Created project at .../MarkdownViewer.xcodeproj`).
`project.yml`은 이번 변경에서 손대지 않았고 소스 파일 추가/삭제도 없으므로 재생성은
형식적 확인이었다. `.xcodeproj`는 gitignore 대상이라 추적 파일 diff는 0건.

---

## 접근: 왜 바를 숨길 수 있게 됐나

이전 패스의 제약은 **"바를 숨기면 그 안의 툴바 아이템이 전부 같이 사라진다"**였다.
Outline 버튼이 *그 바 안에* 있었기 때문에 바를 숨길 수 없었고, 할 수 있는 건 그 바의 back
셰브런을 `sidebar.left`로 바꾸는 것뿐이었다(24/28번 트랙).

이번에는 **버튼을 그 바에서 빼냈다**. `.toolbar`를 `NavigationSplitView` *바깥*에 붙이면
가장 가까운 상위 내비게이션 컨테이너 = iOS에서 `DocumentGroup`이 문서를 감싸는 컨테이너로
해석된다 (같은 자리의 `DocumentTitleMenuSuppression`이 이미 `DocumentGroup`의 바에
닿는다는 것이 선례). 버튼이 바 #1로 옮겨가면 바 #2를 숨기는 것이 더는 버튼을 잃는 일이
아니게 되고, 제약 자체가 사라진다.

## 실측: iPhone 17 (402x874pt, iOS 26.5)

드라이버: `scratchpad/QA36Driver/`(34번 QA 드라이버 재사용, 소스 경로만 이 워크트리로
변경). 프레임은 상태별 `XCUIElementSnapshot` 전체 트리에서 읽는다. 전문은
`_workspace/36_screenshots/iphone_frames.txt`.

### 문서(detail) 화면

```
before (31_qa_report.md §8 / 32_qa_report.md §3)      after (이번 측정)
navigation bars: 2                                     navigation bars: 1
  navBar[0] y= 62 h=54 id="QA31"                         navBar[0] y=62 h=54 id="QA31"
  navBar[1] y=116 h=54 id="…NavigationStackHosting"      (navBar[1] 없음)
  "Back"               x=16  y= 62 w=44 h=44             "Back"               x=16  y=62 w=44 h=44
  "QA31, Actions Menu" x=72  y= 73.7                     "Outline"            x=76  y=66 w=36 h=36
  "Outline"            x=20  y=120 w=36 h=36             "QA31, Actions Menu" x=128 y=73.7
H1 "Markdown Viewer QA" y=208                          H1 "Markdown Viewer QA" y=154
```

- 크롬 높이 108pt → **54pt**. 문서에 54pt 반환(H1 y=208 → 154).
- 컨트롤 3개는 그대로 남고 **한 바 안으로 병합**됐다. `DocumentGroup`의 back과
  Actions 메뉴는 오른쪽으로 밀렸을 뿐 사라지지 않았다.
- 스크린샷: `36_screenshots/iphone_00_document.png`.

### 아웃라인(sidebar) 화면 — 무변경 유지

```
navigation bars: 1        navBar[0] y=62 h=54 id="QA31"
controls: "Back"(x=16) · "QA31, Actions Menu"(x=72) · 세그먼티드 "Files"/"Outline"(y=122)
```

31번 §8이 승인한 상태와 동일하다. `isDetailShowing`이 false가 되면서 Outline 툴바
아이템이 회수되므로 **네 번째 컨트롤이 생기지 않는다**(이미 화면에 있는 컬럼을 다시
선택하는 버튼 + 그 옆의 세그먼티드 피커와 중복). 스크린샷: `iphone_01_outline.png`.

**대칭 달성**: 문서 화면 1개, 아웃라인 화면 1개.

### 왕복/회귀 시나리오

| 상태 | 동작 | 결과 |
|---|---|---|
| 0 | 문서 열기 | 바 1개, Outline 버튼 존재 |
| 1 | Outline 탭 | 아웃라인 화면, 바 1개 |
| 1b | +3초 대기 | **바운스 없음** — 아웃라인 그대로 유지 |
| 2 | `Chapter 4` 행 탭 | 문서로 복귀 + 스크롤 이동, Outline 버튼 복귀 |
| 3 | Outline 재탭 | 아웃라인 화면, 바 1개 (2회차 왕복 정상) |
| 4 | `Chapter 1` 행 탭 | 문서로 복귀 + 스크롤 이동 |
| 5 | `Back` 탭 | **파일 브라우저로 복귀** (`FullDocumentManagerViewControllerNavigationBar` 출현) |

`XCTAssertTrue(app.buttons["Outline"].exists)`로 "문서 화면에서 아웃라인 진입 경로가
화면상 컨트롤로 남아 있음"을 단언했고 통과했다 — 35번 입력이 경계한 "엣지 스와이프만
남는" 함정에 빠지지 않았다.

## 도중에 발견한 함정: 조건부 `.toolbar` 부착이 스택을 재생성한다

첫 구현은 `if isEnabled && isDetailShowing { content.toolbar {...} } else { content }`,
즉 **`.toolbar` 모디파이어 자체를 조건 분기** 안에 뒀다. 화면은 정상으로 보였지만
(바 1개, 버튼 위치 모두 위 수치와 동일) 그 직후 XCTest 라이브 쿼리가 **아웃라인이 위에
떠 있는데도 문서 본문의 `staticText`들을 열거**했다 — 호스팅 컨트롤러가 둘 살아 있다는
징후. 그 상태로는 아웃라인 행 탭이 실패한다(`No matches found for … 'Chapter 4 — Scroll
target'`, 입력 집합이 문서 본문이었다).

원인은 컴팩트 컬럼이 바뀔 때마다 `_ConditionalContent`의 케이스가 바뀌면서
`NavigationSplitView` 서브트리의 타입/아이덴티티가 바뀌고, collapse된 내비게이션 스택이
teardown-rebuild 되는 것. 바운스 체크(state 1b)로 "화면이 되돌아가는 것은 아니다"까지
확인한 뒤, **`.toolbar`는 무조건 부착하고 `ToolbarItem` *내부*에서만 `isDetailShowing`을
분기**하도록 고쳤다. 같은 라이브 쿼리로 아웃라인 행 탭이 통과하는 것으로 원인이
확인된다(수정 전 FAIL → 수정 후 PASS, 다른 변경 없음). 이 판단 근거는
`CompactDocumentBarItems` 본문의 주석에 남겼다.

## 회귀 확인

### iPad Pro 13-inch (M5) — 34번 QA 베이스라인과 **전 상태 수치 일치**

`36_screenshots/ipad_frames.txt` vs `QA34Driver/out_ipad/ipad_frames.txt`, 6개 상태 비교:

```
state 0 사이드바 표시 · 바 2개 · H1 (x=274 y=172) · 토글 인벤토리 own=0 system=1
state 1 점프 후 · OVERLAP 0 · H1 y=-329
state 2 collapse · 바 1개 · own=1 system=0 · H1 (x=24 y=-260)
state 3~5 토글 왕복 · 표시/숨김 교대, 토글은 항상 정확히 1개
```

- **F-3 회귀 없음**: 문서 최초 개봉 시 사이드바 기본 표시(`columnVisibility = .all`) 유지,
  중복 `sidebar.left` 토글 0건(항상 총 1개).
- `isCompactSidebar`가 iPad regular에서 false이므로 `CompactDetailChrome` /
  `CompactDocumentBarItems`는 런타임에 도달하지 않는다 — 수치가 이를 뒷받침한다.

### 지켜진 항목 (35번 입력 "반드시 지켜야 할 것")

| 항목 | 상태 | 근거 |
|---|---|---|
| 이중 셰브런 제거(24/28) | 유지 | 문서 화면 leading 2번째는 `sidebar.left`(`Outline`), 셰브런 아님. 스크린샷 확인 |
| F-2 다크 크롬 | 유지 | `project.yml` 무변경, 스크린샷상 상태 바/내비 바 흰 글리프 |
| F-3 (iPad) | 유지 | 위 iPad 표, 34번 베이스라인과 수치 동일 |
| `DocumentGroup` 브라우저 복귀 경로 | 유지 | state 5에서 파일 브라우저 도달 |
| 시스템 Rename 메뉴 비어 있음 | 유지 | `DocumentTitleMenuSuppression` 무변경, 문서 화면 버튼 목록에 `Rename` 없음 |
| macOS/iPad 미대상 | 준수 | 두 신규/변경 모디파이어 모두 `#if os(iOS)` + `isCompactSidebar` 게이트 |

### 3개 destination 빌드

```
MarkdownViewer_iOS   / iPhone 17                ** BUILD SUCCEEDED **
MarkdownViewer_iOS   / iPad Pro 13-inch (M5)    ** BUILD SUCCEEDED **
MarkdownViewer_macOS / platform=macOS           ** BUILD SUCCEEDED **
```
Swift 경고 0건.

## 남는 항목 (이번 스코프 밖)

`32_qa_report.md`의 "참고"가 지적한 **컴팩트에서 스크롤한 문서 텍스트가 내비 바 블러를
통해 비치는 문제**는 그대로다(state 2 OVERLAP 2건, state 4 OVERLAP 3건 — 이는 프레임
교집합 지표이며 사전 존재 이슈, 이번 변경의 회귀가 아니다. 베이스라인 32번 §3의
"점프 후 OVERLAP COUNT: 3"과 같은 계열). 바가 2개에서 1개로 줄면서 블러 띠가 54pt
짧아진 만큼 노출 면적은 오히려 감소했다. 근본 해결은 iPad에서 쓴 것과 같은 불투명 밴드
(`.toolbarBackground`)가 후보지만, 이번 요청의 스코프(바 개수)를 벗어나고
`DocumentGroup`의 바를 직접 칠하는 것은 별도 회귀 검증이 필요하므로 손대지 않았다.
