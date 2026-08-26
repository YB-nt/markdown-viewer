# 입력 29 — 23번 입력 이어서 진행 (F-2 검토/커밋 + F-3 구현)

## 배경

`_workspace/23_input.md`(F-2/F-3 폴리시 수정 요청)가 미실행 상태로 남아 있었다. 그 사이:

- 24~28번 트랙(이중 셰브런 제거 + rename을 Files 탭으로 이동)이 진행·완료·QA 통과(`b3e31a2`, `28_qa_report.md` PASS).
- 별도 세션이 F-2(라이트 외형 크롬)에 대한 수정 코드를 작성해 메인 워킹트리에 `git add`로 스테이징만 해둔 채 남겨둠 — `MarkdownViewerApp.swift`에 `.preferredColorScheme(.dark)` + `.modifier(DarkWindowChrome())`, 신규 파일 `MarkdownViewer/Views/DarkWindowChrome.swift`. `28_qa_report.md`의 N-5가 이 변경의 존재를 기록했지만 그 QA 라운드의 범위 밖이라 검증하지 않음. **커밋도 QA도 안 된 상태.**
- F-3(iPad 사이드바 collapse 시 back 버튼이 문서 헤딩 텍스트를 가림)은 전혀 손대지 않음.

## 이번 요청 (오케스트레이터 판단)

1. 이미 스테이징된 F-2 코드를 우선 메인에 커밋(감사 추적 확보 — 내용은 상세 doc-comment로 이미 근거가 남아 있어 그대로 커밋 가치가 있다고 판단).
2. swiftui-app-engineer를 격리 워크트리로 호출해 (a) F-2 코드를 리뷰하고 필요시 보정, (b) F-3을 `_workspace/23_input.md`의 권장안(`horizontalSizeClass == .regular`에 한해 detail 페인 상단에 `.safeAreaInset(edge: .top)` 약 48pt)대로 구현.
3. 병합 후 swift-boundary-qa로 F-2+F-3 함께 검증(iPhone 17 컴팩트 폭 + iPad Pro 13-inch (M5) 실빌드/실행).
4. 통과 시 `CLAUDE.md`의 "What's not built yet" 갱신.

## 범위 판단

- App 트랙 단독. `MarkdownViewerCore` 변경 없음.
- 파일 번호: 28번까지 사용됨 → 이번 라운드는 29번부터.
