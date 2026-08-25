# 입력 24 — iPhone 이중 백 셰브런 제거 + Rename을 Files 목록으로 이동

## 원본 요청 (사용자, 원문)

아이폰 환경에서 < 가 두개가 있는 부분이 미관상 보기 좋지 않아 해당 부분을 수정해줘 한페이지에 < 표시는 하나만 명시했으면 좋겠어, 그리고 rename 기능은 파일 선택하는 부분에서 하도록 수정해줘(rename 기능은 모든 환경에 적용해줘)

## 배경

- 이전 QA 라운드(`_workspace/19_qa_report_ios.md`, `_workspace/22_qa_report_ios.md`)에서 "iPhone 문서 화면이 내비 바 2개를 겹쳐 보여준다"는 F-1 항목이 논블로킹으로 기록됐고, 직전 대기 중이던 `_workspace/23_input.md`(미실행)에서는 "QA가 코드 수정 불필요/서로 다른 목적지의 서로 다른 버튼이라 결론 내렸다"며 F-1을 스킵 대상으로 분류했었음.
- 그러나 사용자가 오늘 세션에서 직접 시뮬레이터 스크린샷(iPhone 17, 컴팩트 폭)을 보고 "<"가 두 개 겹쳐 보이는 것을 확인했고, 명시적으로 재수정을 요청함 — 이번 요청이 23_input.md의 스킵 판단을 오버라이드한다.
- `ContentView.swift`의 `CompactSidebarChrome`은 이미 사이드바(Outline/Files) 컬럼에서 자체 내비 바를 숨겨 "<" 하나만 남기도록 처리되어 있음(4f8eca9). detail(문서) 컬럼에는 동일한 처리가 없어, DocumentGroup 시스템 문서 바(back-to-browser "<" + "Rename" 편집 필)와 NavigationSplitView detail 컬럼 자체 back 버튼("<", 사이드바/아웃라인 복귀용)이 겹쳐 보임.
- "Rename" 편집 필은 앱 자체 코드가 아니라 `DocumentGroup(viewing:)`이 문서를 열 때 자동으로 제공하는 시스템 문서 타이틀/rename UI로 추정됨(`MarkdownViewerApp.swift`에 `DocumentGroup(viewing: MarkdownFile.self)`만 있고, 앱 코드 어디에도 "Rename" 문자열이 없음 — grep 확인 완료). macOS에서는 이 시스템 rename이 다른 방식(윈도우 타이틀바)으로 나타나거나 아예 없을 수 있음 — 플랫폼마다 다른 시스템 동작에 의존하지 말라는 것이 사용자 요청의 핵심.

## 사용자 요청 사항 (그대로)

1. iPhone(컴팩트 폭) 환경에서 한 화면에 "<" 표시가 정확히 하나만 보이도록 수정.
   - 문서 화면에서 아웃라인/사이드바로 돌아가는 내비게이션 자체는 유지해야 함 — 다만 chevron("<") 모양이 아닌 다른 형태(예: 아이콘 버튼)로 대체하거나, 자체 back 바를 숨기고 대체 진입점을 제공하는 방식으로 구현.
2. 문서 화면 상단에 뜨는 시스템 "Rename" 기능을 제거하고, 대신 파일을 선택하는 화면(사이드바 Files 탭, `ContentView.filesList` / `RecentDocumentsStore` 기반 최근 문서 목록)에서 각 파일 항목에 대해 이름을 바꿀 수 있는 자체 rename UI를 새로 구현.
   - iOS/iPadOS/macOS 모든 플랫폼에서 동일하게 동작해야 함.
   - 실제 파일시스템 상의 파일명도 함께 변경되어야 하고, `RecentDocumentsStore`가 리네임된 경로를 계속 추적할 수 있어야 함(`RecentDocumentsStore.swift`에 이미 "working after the file is moved or renamed" 관련 언급 있음 — 관련 로직 확인 후 재사용/보강).

## 범위 판단

- 두 항목 모두 `MarkdownViewer/` 앱 타겟(`MarkdownViewerApp.swift`, `ContentView.swift`, `RecentDocumentsStore.swift`) 범위. `MarkdownViewerCore`의 public API 변경 불필요.
- **App 트랙 단독 진행** (Core 스킵).
- 완료 후 QA(swift-boundary-qa, 격리 없이 메인 트리, iPhone 17 + iPad Pro 13-inch (M5) 시뮬레이터 실빌드/실행 확인 포함)로 검증.
- 소스 변경 및 QA 통과 후 `CLAUDE.md`의 "What's not built yet" 중 F-1(이중 내비 바) 항목 및 Files 탭 설명을 최신 상태로 갱신.

## 파일 번호

기존 `_workspace/`가 23번까지 채워져 있음(23_input.md은 다른 미실행 작업 — F-2/F-3 — 이므로 이번 요청과 별개로 그대로 둠). 이번 요청은 24번부터 사용.
