# 51_input — 열린 문서 탭 바 추가

## 판단 (Phase 1)

새 기능 요청. `WorkspaceStore`(Core 아님, App 타겟의 `Workspace/WorkspaceStore.swift`)가
이미 `openDocuments`/`activeDocumentID`로 "현재 열린 문서들"을 추적하고 있고
(`_workspace/42_input.md`~`50_qa_report.md`의 워크스페이스 기능), `ContentView`가
`renderedText = workspace.activeText ?? document.text`로 활성 문서를 렌더링한다.
Core(파싱/렌더러) 변경 불필요 — **App 단독 작업**. `swiftui-app-engineer` 호출 후
`swift-boundary-qa` 검증.

## 원본 요청 + 사용자 확정 사항

사용자 요청: "tab 기능을 추가해줘, 최근에 열었던 파일을 tab 형태로 제공해줘"

명확화 질문으로 확정된 범위: **현재 열려 있는 문서들을 브라우저 탭 형태로 렌더링 영역
상단에 노출.** 탭을 클릭하면 그 문서로 전환, 탭에서 직접 닫기 가능. 앱 종료 시 탭 목록은
사라진다(세션 범위) — 재시작 후에도 남는 영속적 "최근 문서" 이력이 아니다. 기존
open/close 기능(사이드바 행, `WorkspaceStore.open(_:)`/`close(_:)`)과 자연스럽게 결합되어야
한다 — 새로운 저장소나 별도 데이터 모델을 만들지 않는다.

## 요구사항

- **데이터 소스**: 새 상태 저장소를 만들지 말고 기존 `WorkspaceStore.openDocuments` /
  `activeDocumentID`를 그대로 사용한다. 호스트 문서(사이드바가 이미 고정 행으로 보여주는,
  `DocumentGroup`이 연 원본 문서)도 탭 중 하나로 포함되어야 한다 — 사이드바의 "고정 호스트
  행 + 워크스페이스로 연 파일들" 구성과 동일한 항목 집합을 탭으로도 노출한다.
- **표시 조건**: 열려 있는 문서가 2개 이상일 때만 탭 바를 보여준다. 문서가 1개(호스트만)
  뿐이면 탭 바 자체를 렌더링하지 않는다 — 탭이 무의미한 상태에서 UI 공간을 차지하지 않도록.
- **위치**: 렌더링되는 마크다운 본문(`MarkdownDocumentView`) 바로 위, 디테일 페인 안에
  가로 스트립으로 배치. 탭이 많아지면 가로 스크롤 가능해야 한다(고정 폭 강제로 잘리지
  않도록).
- **상호작용**: 탭 탭(tap)하면 그 문서로 전환(활성 문서 변경) — 사이드바 행 탭과 동일한
  효과. 활성 탭은 시각적으로 강조(`MarkdownTheme.dark` 팔레트 사용, 기존 워크스페이스
  사이드바의 강조 방식과 톤을 맞출 것). 각 탭에 닫기(✕) 컨트롤 포함 — 호스트 문서 탭은
  닫을 수 없으므로(사이드바와 동일하게) ✕가 없어야 한다.
- **사이드바와의 정합성**: 탭에서 전환/닫기를 하면 사이드바 목록의 선택/표시 상태도
  함께 갱신되어야 한다(반대 방향도 마찬가지 — 이미 `WorkspaceStore`가 단일 진실 소스이므로
  자연히 보장되어야 하지만, 두 UI가 서로 어긋나지 않는지 확인).
- **접근성**: 최근 F-4 작업(`_workspace/45_input.md`~`50_qa_report.md`)에서 확인된 교훈을
  반영한다 — SwiftUI `List` 밖의 커스텀 가로 스트립이므로 같은 함정(자식 요소 활성/비활성에
  따른 AX 프레임 변화, XCUITest 스냅샷과 실제 `UIAccessibility` 트리의 불일치)은 없을
  가능성이 높지만, 각 탭이 파일명으로 레이블되고 닫기 컨트롤이 별도로 식별 가능하도록
  신경써줄 것. 이번 라운드에서 반드시 in-process AX 트리까지 실측하라는 요구는 아니고,
  일반적인 `.accessibilityLabel`/`.accessibilityAddTraits` 수준으로 충분하다 — 과도한 검증
  비용을 들이지 않는다.
- **플랫폼**: iPhone(compact)/iPad(regular)/macOS 전부에서 동작해야 한다. compact
  iPhone에서도 탭 바가 디테일 페인 상단에 들어갈 자리가 있는지 확인 — 이미 있는
  `CompactDetailChrome`/`RegularDetailChrome` 등 기존 크롬 구조와 겹치거나 깨지지 않게
  통합할 것.
- **빌드**: `MarkdownViewer_iOS`(iPhone 17, iPad Pro 13-inch M5) + `MarkdownViewer_macOS`
  전부 빌드 통과.

## 참고 파일

- `MarkdownViewer/Workspace/WorkspaceStore.swift` — `openDocuments`/`activeDocumentID`/
  `open(_:)`/`close(_:)`
- `MarkdownViewer/Views/WorkspaceSidebar.swift` — 기존 "열린 문서 표시 + 닫기" UI 참고
  (`WorkspaceRow`), 이번 F-4 작업으로 정리된 접근성 패턴 참고
- `MarkdownViewer/Views/ContentView.swift` — `renderedText`, 디테일 페인 조립 지점,
  `CompactDetailChrome`/`RegularDetailChrome`
