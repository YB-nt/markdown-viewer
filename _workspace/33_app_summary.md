# 33 — App 트랙 요약 (32번 QA FAIL-1/FAIL-2 수정)

## 배경

`32_qa_report.md`: F-3 자체(스크롤된 본문이 뜬 컨트롤 뒤로 비침, `31_qa_report.md` FAIL-1)는
`d219fa5`로 픽셀 실측 통과했으나, 같은 커밋이 회귀 2건을 새로 만들었다.

- **FAIL-1**: `NavigationSplitView`에 `columnVisibility` 바인딩을 넘긴 것 자체가(값이
  `.automatic`이어도) iPad regular width의 두 컬럼 자동 해소를 깨서, 문서를 열면 사이드바
  없이 1단만 나옴. QA가 대조군(`5bc388d`) 실행 + 수정안(`.all`) 실행까지 검증 완료.
- **FAIL-2**: FAIL-1을 고치면 사이드바가 기본으로 보이는데, 그 상태에서 detail 밴드의
  `Toggle Sidebar` 버튼과 사이드바 컬럼 자신의 시스템 "Hide Sidebar" 토글이 8pt 간격으로
  나란히 뜬다 — 둘 다 같은 `sidebar.left` 글리프, 같은 동작.

이번 라운드는 QA가 제시한 수정안을 그대로 적용했다(별도 에이전트 호출 없이 오케스트레이터가
직접 적용 — 변경 범위가 명확하고 QA가 이미 `.all` 단독 수정을 실행 검증까지 마쳤기 때문).

## 변경 내용

`MarkdownViewer/Views/ContentView.swift`:

1. `columnVisibility` 초기값 `.automatic` → `.all`. doc-comment를 QA의 대조군 실측 근거로 갱신.
2. `toggleSidebar()`의 반증된 doc-comment("`.automatic`이 showing으로 카운트되어 첫 탭이
   hides")를 "시작값이 `.all`이라 첫 탭이 hides"로 정정.
3. `RegularDetailChrome`에 `isSidebarHidden: Bool` 파라미터 추가, 호출부에서
   `columnVisibility == .detailOnly`를 전달. `band`의 버튼을 `isSidebarHidden`일 때만 그림 —
   사이드바가 열려 있으면 밴드(불투명 배경, F-3 수정의 본체)는 유지하되 버튼은 숨겨 시스템
   토글과의 중복을 없앰.

## 로컬 빌드 확인

세 destination 모두 `** BUILD SUCCEEDED **`:

```
xcodebuild -scheme MarkdownViewer_iOS   -destination 'platform=iOS Simulator,name=iPhone 17'            build
xcodebuild -scheme MarkdownViewer_iOS   -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'                                    build
```

## Core / project.yml 변경 여부

없음. `xcodegen generate` 불필요.

## QA에 남기는 미검증 항목 (32번 QA의 지적 그대로 승계)

- **macOS에서 사이드바가 기본으로 보이는지는 이 세션에서 실행 검증 불가** — 32번 QA가 이미
  겪은 것과 같은 환경 제약(UI 자동화 권한 없음, 창이 화면 캡처에 안 잡힘). `columnVisibility`가
  `#if` 밖이라 `.all` 수정은 논리적으로 macOS에도 적용되지만, 사람이 한 번 열어서 확인하는 것을
  권장(32번 QA 권고 4).
- 큰 iPhone 가로 방향(regular 폭): 계속 미측정 — regular 폭 전반과 같은 동작일 것으로 예상.
- FAIL-2 수정 후 사이드바 collapse↔show 왕복 시 버튼이 나타났다 사라졌다 하는 전환이
  시각적으로 튀지 않는지(애니메이션과 버튼 유무 전환 타이밍)는 실행 확인 권장 — 코드 리뷰만으론
  판단 어려움.
