# 45_input — F-4 접근성(AX) 프레임 축소 수정

## 판단 (Phase 1)

`_workspace/44_qa_report.md` F-4 재작업. `MarkdownViewer/Views/WorkspaceSidebar.swift`만
건드리는 순수 App(SwiftUI 뷰) 작업 — Core 변경 없음. `swiftui-app-engineer` 단독 호출,
이어서 `swift-boundary-qa` 검증.

## 원본 요청

F-4 수정: WorkspaceSidebar.swift의 접근성(AX) 관련 두 가지 경미한 문제를 고친다.

배경 (`_workspace/44_qa_report.md` F-4 섹션, HEAD `916df7f` 기준 아직 미수정):

1. 파일이 열리면 형제 Close 버튼이 활성화되면서 행(Row) 버튼 자체의 AX 프레임이
   402x52(닫힘 상태) → 346x14.3(라벨 크기로 축소, 열림 상태)로 쪼그라든다.
   실제 터치 영역(hit-testing)은 영향 없음이 QA에서 확인됨 — VoiceOver/스위치 컨트롤
   노출 크기만의 문제이며 44pt HIG 최소 타겟 미달로 보고된다.
2. `close == nil`인 고정 호스트 문서 행에도 `'Close <name>'` 요소가 Disabled 상태로
   AX 트리에 남는다. `WorkspaceSidebar.swift:211`의
   `.accessibilityHidden(!isOpen || close == nil)`가 의도한 제거를 하지 못하고 있다.

QA가 제안한 수정 방향: Close 버튼을 `.overlay`로 빼거나, 행 전체에
`.accessibilityElement(children: .combine)`을 적용해 행을 하나의 AX 요소로 노출시킨다.

파일: `MarkdownViewer/Views/WorkspaceSidebar.swift` (196-212줄 부근, `WorkspaceRow` 정의)

## 요구사항

- 열림/닫힘 상태와 무관하게 행의 AX 프레임이 안정적으로 유지되도록 (다른 자식 요소의
  활성/비활성에 따라 쪼그라들지 않도록) 수정
- `close == nil`인 행에서 'Close' 관련 AX 요소가 실제로 트리에서 사라지도록 수정
- 기존 동작(탭하면 열림, Close 버튼 탭하면 닫힘, 열린 행 강조 표시 등)은 그대로 유지 —
  이번 수정은 접근성 트리 노출 방식만 바꾸는 것이지 상호작용 로직을 바꾸는 게 아님
- `swift-boundary-qa`로 실제 시뮬레이터 AX 트리 재확인까지 거쳐야 완료로 간주
- 완료 후 `CLAUDE.md`의 "Also open: an accessibility-only frame shrink..." 문장을 결과에
  맞게 갱신
