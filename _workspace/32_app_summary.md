# 32 — App 트랙 요약 (F-3 재작업: FAIL-1 해소)

## 배경

`31_qa_report.md`의 FAIL-1: `RegularDetailTopInset`(48pt `Color.clear` safe-area 인셋)이 정지
상태만 고쳤을 뿐, 문서를 스크롤하면(아웃라인 점프 포함) 본문 텍스트가 여전히 뜬 back
버튼/사이드바 토글 뒤로 그려졌다. 원인: `safeAreaInset`은 콘텐츠의 *정렬선*만 옮기고
`ScrollView` 자체는 여전히 윈도우 최상단까지 full-bleed라, 스크롤된 콘텐츠가 투명 스페이서를
그대로 통과해 그려짐.

이 라운드는 이전 세션에서 중단된 워크트리(`.claude/worktrees/agent-aa0107dc481c14fe6`,
브랜치 `worktree-agent-aa0107dc481c14fe6`)를 이어받아 완료한 것이다 — 소스 변경은 이미
존재했으나(커밋 전 uncommitted 상태), `_workspace` 요약이 없었고 3-destination 빌드
재확인도 안 된 채 남아 있었다.

## 소비한 Core API

없음. `MarkdownViewerCore` 변경 없음(31번 QA가 이미 확인한 상태에서 추가 변경 없음).

## 접근 — QA의 권고안 1번(인셋 + `ignoresSafeArea` 오버레이)이 아니라, 시스템 컨트롤 자체를 대체

31번 QA는 "인셋 유지 + 불투명 오버레이 추가"를 1순위로 제안했지만, 실제 구현은 한 단계 더
간 대안을 택했다: `NavigationSplitView`가 regular width에서 detail 위에 띄우는 두 개의
반투명 시스템 컨트롤(back 버튼 `(66,86,44,44)` + collapse 시 뜨는 "Show Sidebar" 토글
`(14,90,36,36)`) 자체를 `.toolbar(.hidden, for: .navigationBar)`로 없애고, 그 자리에
직접 만든 불투명 밴드 위 `sidebar.left` 버튼 하나로 대체했다.

이유:
- 두 시스템 컨트롤은 기능이 겹친다(둘 다 결국 사이드바를 다시 부른다) — 하나로 합칠 수 있다.
- 시스템 컨트롤의 배경은 블러라 스크롤된 텍스트가 그대로 비친다 — QA가 지적한 근본 원인.
  오버레이를 얹어도 시스템 컨트롤은 여전히 블러인 채로 그 위/아래에 남는다.
- 자체 밴드는 `theme.background`를 `.ignoresSafeArea(edges: .top)`로 윈도우 최상단까지
  깔아 스크롤된 텍스트를 실제로 가린다 — `safeAreaInset` content는 인셋 대상 위에
  레이어링되므로, 스크롤이 지나가는 경로 자체를 덮는다(QA 오버레이안과 동일한 원리를 배경에
  적용한 형태).

`columnVisibility` 바인딩을 새로 추가(`.automatic` 시작, `NavigationSplitView` 생성자에 연결)
— 자체 버튼이 사이드바를 토글하려면 뭔가에 써야 하고, SwiftUI가 시스템 토글이 없어진 뒤에도
이 값을 계속 관리해준다.

## 변경된 파일

| 파일 | 변경 |
|------|------|
| `MarkdownViewer/Views/ContentView.swift` | `columnVisibility` 상태 추가, `NavigationSplitView(columnVisibility:preferredCompactColumn:)`로 변경, `toggleSidebar()` 추가, `RegularDetailTopInset` → `RegularDetailChrome`로 교체(`.toolbar(.hidden, for: .navigationBar)` + 자체 밴드+버튼), 관련 doc-comment 전면 갱신 |

Core/`project.yml`/기타 파일 변경 없음 — F-2(31번 QA 통과 항목)는 이 라운드에서 손대지 않았다.

## 로컬 빌드 확인 (이 세션에서 재실행)

세 destination 모두 `** BUILD SUCCEEDED **`:

```
xcodebuild -scheme MarkdownViewer_iOS   -destination 'platform=iOS Simulator,name=iPhone 17'            build
xcodebuild -scheme MarkdownViewer_iOS   -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'                                    build
```

## xcodegen 재생성 여부

불필요 — `project.yml` 무변경.

## QA에 남기는 미검증 항목

- **FAIL-1 재현 절차로 실제 겹침이 사라졌는지**는 실행 검증 필요 — 이 라운드는 빌드만
  확인했다. 31번 QA와 동일한 절차(아웃라인에서 `Chapter 4 — Scroll target` 탭 → detail
  상단 프레임 vs `y<220` 텍스트 프레임 교집합)로 재측정 필요.
- 새 `sidebar.left` 버튼의 탭 동작(사이드바 show/hide 토글)이 실제로 동작하는지, 그리고
  사이드바 자체의 시스템 토글(있다면)과 `columnVisibility` 상태가 어긋나지 않는지 실기기/
  시뮬레이터 확인 필요.
- 큰 iPhone 가로 방향(regular 폭)에서 동일하게 적용되는지: 31번 QA도 미측정이었던 항목,
  이번에도 미측정.
- macOS 무영향: 구조적으로는 `isRegularWidthSplit`가 `#if os(iOS)` 밖에서 `false`라 컴파일
  시점에 no-op이나(31번 QA와 동일 논리), 픽셀 확인은 이번에도 안 함(macOS 화면 캡처 권한 제약,
  31번 QA와 동일).
- iPhone 컴팩트 폭 회귀 없음: `CompactDetailChrome` 경로는 이번 diff에서 손대지 않았으므로
  회귀 가능성은 낮지만, `RegularDetailChrome`으로 이름을 바꾸며 `#if os(iOS)` 분기를 다시
  썼으므로 형식적으로라도 재확인 권장.
