# 입력 23 — F-2/F-3 잔여 폴리시 수정

## 원본 요청

`_workspace/22_qa_report_ios.md`에서 확인된 비블로킹 잔여 이슈 중 2건 수정:

1. **F-2**: iOS 시스템 크롬(상태 바 시계, 내비 바 타이틀, 세그먼티드 컨트롤)이 라이트 외형으로 렌더링되어 대비 2.22:1 (WCAG AA 4.5:1, 대형 텍스트 3:1 모두 미달). SPEC §3.2 "시스템 colorScheme과 무관하게 다크" 요구사항 위반. 원인: 앱 어디에도 `.preferredColorScheme(.dark)`가 걸려 있지 않음.
2. **F-3**: iPad에서 사이드바 collapse 시 detail 페인에 뜨는 back 버튼이 문서 헤딩 텍스트를 가림(스크롤 여부와 무관하게 고정 위치, frame=(270, 86, 44, 44) 불변). QA가 대안(`.navigationBarBackButtonHidden`, `.toolbar(.hidden)`)은 사이드바 복귀 수단 자체를 없애 더 나쁘다는 것을 직접 재현 확인함(FAIL-4 10항). 권장 완화책: `horizontalSizeClass == .regular`에 한해 detail 페인 스크롤 콘텐츠 상단에 `.safeAreaInset(edge: .top)` 약 48pt(또는 `.contentMargins(.top, 48, for: .scrollContent)`)를 추가 — 버튼 자체는 제거하지 않음.

**스킵**: F-1(iPhone 문서 화면 2단 내비 바)은 QA가 "코드 수정 불필요, 서로 다른 목적지로 가는 서로 다른 버튼"이라고 결론 내렸으므로 이번 라운드에서 제외.

## 범위 판단

- 두 항목 모두 `MarkdownViewer/` 앱 타겟(`MarkdownViewerApp.swift` 또는 `ContentView.swift`) 수정으로 해결 가능. `MarkdownViewerCore`의 public API 변경 불필요.
- **App 트랙 단독 진행** (Core 스킵).
- 완료 후 QA(swift-boundary-qa, 격리 없이 메인 트리)로 검증.
- 소스 변경 완료 및 QA 통과 후 `CLAUDE.md`의 "What's not built yet"에서 F-2/F-3 항목 갱신(해결됨으로 반영 또는 문구 수정).

## 파일 번호 계속

기존 `_workspace/`가 22번까지 채워져 있음 — 새 워크트리로 옮기지 않고 이어서 23번부터 사용(부분 재실행, Phase 0 판단).
