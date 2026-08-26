# 입력 35 — iPhone 컴팩트 문서 화면의 이중 내비게이션 바 정리

## 배경

`CLAUDE.md`의 "What's not built yet"에 남은 유일한 비차단 iOS 폴리시 항목:

> iPhone's document screen still stacks two nav bars remains open (the outline
> screen was fixed to one, the document screen wasn't) — both back buttons go to
> different, correct places, so it's cosmetic, not a dead end.

`ContentView.swift`의 `CompactSidebarChrome`(408-423행)이 사이드바 화면에서는 이미
`.toolbar(.hidden, for: .navigationBar)`로 내비 바 1개로 줄였다(`DocumentGroup`의 바만
남김). 반면 `CompactDetailChrome`(439-463행)은 detail(문서) 화면의 내비 바를 **숨기지
않고 유지**한 채 그 안의 back 셰브런만 `sidebar.left` 버튼으로 바꿨다 — 그 doc-comment가
설명하듯, 바를 통째로 숨기면 툴바 아이템 전체가 같이 사라져(측정 완료) 아웃라인 접근
경로가 엣지 스와이프로만 남는 부작용이 있었기 때문이다.

결과: 문서 화면은 `DocumentGroup`의 바(문서 브라우저로 돌아가는 back + Actions 메뉴) +
`NavigationSplitView`가 compact에서 collapse하며 만드는 자체 바(Outline 버튼), 이렇게
2개가 세로로 쌓여 있다(`_workspace/31_qa_report.md` §8 / `32_qa_report.md` §3 프레임
실측: `navBar[0] y=62 h=54`, `navBar[1] y=116 h=54`, 합쳐서 108pt).

## 요청

App 트랙 단독(Core 무변경). `MarkdownViewer/Views/ContentView.swift`의 compact-width
문서 화면 내비게이션을 손봐서, 가능하면 **내비 바 1개로 줄이거나**(사이드바 화면과
대칭이 되도록), 그게 SwiftUI 구조상 불가능하다면 **왜 불가능한지 실측으로 근거를 남기고**
차선책(예: 두 바를 시각적으로 하나처럼 보이게 스타일 통일, 또는 높이를 줄이는 등)을
판단해서 적용해줘.

### 참고할 이전 실험 결과

- `.toolbar(.hidden, for: .navigationBar)`을 detail 쪽에 걸면 툴바 아이템(Outline
  버튼)까지 같이 사라진다 — `CompactDetailChrome`의 doc-comment에 이미 측정 기록.
  같은 결론이 재현되는지는 재확인해도 되지만, 결론 자체는 알려진 사실이다.
- `DocumentGroup(viewing:)`이 iOS에서 콘텐츠 뷰를 자기 소유의 내비게이션 컨테이너
  안에 넣는다는 전제 위에서 두 바가 생긴다. 시도해볼 만한 방향:
  1. `NavigationSplitView`(compact 시 내부적으로 `NavigationStack`으로 collapse)가
     만드는 바를 숨기고, 대신 `ContentView.body`의 최상위(즉 `NavigationSplitView`
     바깥, `.modifier(DocumentTitleMenuSuppression())` 근처)에 `.toolbar { ToolbarItem
     (placement: .topBarLeading) { ... } }`를 붙여 그게 `DocumentGroup`의 바(바 #1)에
     병합되는지 실기기/시뮬레이터로 확인. 병합되면 이상적 — 바 1개로 Outline 버튼까지
     들어간다.
  2. 안 되면(예: `NavigationSplitView`가 compact에서 만드는 자체 스택이 여전히 별도
     바를 강제한다면) 두 바를 시각적으로 이어붙여 하나처럼 보이게 만드는 대안 검토 —
     예: 바 사이 구분선/그림자 제거, 배경색 통일, 또는 `.toolbarBackground`로 병합된
     느낌을 주는 것. 이 경우 "내비 바는 여전히 2개지만 시각적으로 이질감 없음"으로
     결론짓고 doc-comment에 왜 진짜 병합이 불가능한지 근거를 남길 것.
- 사이드바 화면(1개 바)과 대칭적인 결과가 이상적이지만, 그게 구조적으로 불가능하다는
  게 확인되면 억지로 맞추려 하지 말 것 — `CompactSidebarChrome`이 이미 "바를 숨기면
  툴바가 통째로 사라진다"는 트레이드오프를 겪었으니 같은 함정에 빠지지 않게 주의.

### 반드시 지켜야 할 것

- 기존에 고쳐진 것들 회귀 금지: 이중 셰브런 제거(24/28번 트랙), F-2(다크 크롬), F-3
  (iPad 스크롤 시 비침 해소 + 사이드바 기본 표시 + 중복 토글 제거, `ae27a28`).
- `DocumentGroup`의 "브라우저로 돌아가기" 경로와 Rename(Files 탭으로 이동됨, 시스템
  Rename 메뉴는 비어 있어야 함)은 그대로 유지.
- iPad(regular width)와 macOS는 이 변경의 대상이 아니다 — `isCompactSidebar`/컴팩트
  경로만 건드릴 것.

## 산출물

`_workspace/36_app_summary.md`에 접근·근거·측정 결과 기록. Core 변경 없으므로 QA는
App 경계 재확인 위주로.
