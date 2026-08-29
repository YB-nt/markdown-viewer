# 56_input — breadcrumb 중복 정리 (탭 스트립 도입 후속)

## 판단 (Phase 1)

이전 구현(`_workspace/51_input.md`~`55_qa_report.md`, 열린 문서 탭 스트립)의 후속
정리. QA(`53`/`55_qa_report.md`)가 "결함 아님, UX 판단 필요"로 남긴 관찰:

> `ContentView.breadcrumb`(`ContentView.swift:273-288`)가 스크롤 영역 안에서 활성
> 워크스페이스 파일명(`workspace.activeName`)을 다시 표시한다. 탭 스트립이 같은
> 정보를 항상 보이는 위치에 두게 됐으므로, 탭이 떠 있는 동안 브레드크럼은 중복이다.

사용자 확정: **"둘 다"** — breadcrumb 정리 먼저, 그다음 다중 창 상태 분리(별도 작업
`59_input.md` 이후).

Core 변경 불필요. **App 단독**. `swiftui-app-engineer` → `swift-boundary-qa`.
다중 창 상태 분리와는 **별개 브랜치/유닛**(trunk-based 정책: 무관한 변경 묶지 않음).

## 요구사항

- **동치 조건 먼저 확인하라.** `breadcrumb`는 `workspace.activeName != nil`일 때만
  렌더된다. `activeName`은 `openDocuments`에서 `activeDocumentID`와 일치하는 항목의
  `name`(`WorkspaceStore.swift`)이므로, 이게 non-nil이면 `openDocuments`에 최소 그
  파일 1개가 있고 → 탭 스트립의 표시 조건(`tabs.count > 1`, 즉 호스트 + 최소 1개)도
  참이다. 즉 **breadcrumb이 나타나는 모든 상태에서 탭 스트립도 이미 그 이름을
  보여준다.** 이 논증이 소스상 실제로 성립하는지 `OpenDocumentTabBar.tabs` /
  `WorkspaceStore.activeName` / F-1 수정 후의 `activeTabID` 경로까지 짚어 확인하라.
- **성립하면**: `breadcrumb`을 완전히 제거한다 (프로퍼티 선언 + `ScrollView` 안
  `VStack`의 호출부 `ContentView.swift:149`). `MarkdownDocumentView`가 이제
  `VStack`의 유일한 자식이 되므로 불필요해진 `VStack`/패딩 래핑도 같이 정리 가능하면
  정리(단 `.frame(maxWidth: .infinity, alignment: .leading)`과 스크롤 동작은 유지).
  `breadcrumb` 프로퍼티의 doc 주석에 있던 "왜 제목 대신 본문에 이름을 적는가"
  설명 중 살아있는 정보(Option B가 시스템 타이틀바가 모르는 파일을 렌더한다는 사실)는
  `OpenDocumentTabBar` 쪽 주석이 이미 담고 있는지 확인하고, 없으면 거기로 옮긴다.
- **성립하지 않는 예외 상태가 있으면**(예: 탭 스트립은 숨겨졌는데 활성 워크스페이스
  파일명은 있는 조합): 제거 대신 **조건부화** — 탭 스트립이 보이지 않을 때만
  breadcrumb을 렌더. 그 조건을 두 뷰가 공유하도록(예: `tabs.count > 1` 판정을
  `ContentView`가 계산해 양쪽에 전달, 혹은 `OpenDocumentTabBar`에 `isVisible` 류
  정적 헬퍼) 만들어 두 UI가 어긋나지 않게 한다. 어느 쪽을 택했는지와 근거를 요약에
  명시하라.
- 단일 창 정상 흐름 / 호스트만 열린 상태 / 워크스페이스 파일 활성 상태 각각에서
  최종 화면 구성이 어떻게 되는지 요약에 적어라.

## 범위 밖 (건드리지 말 것)

- 다중 창 `activeDocumentID` 공유 분리 — 다음 유닛(`59_input.md`).
- 탭 스트립의 시각/상호작용 자체 — 51~55에서 확정됨.

## 빌드 검증 (필수, 3종 다)

```
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
```

## 산출물

- 변경된 소스 (worktree 브랜치에 커밋)
- `_workspace/57_app_summary.md`: 동치 조건 확인 결과, 제거 vs 조건부화 선택과 근거,
  변경 파일, 세 상태별 최종 화면 구성, 3종 빌드 결과, 미검증 항목
- 반환값에 worktree 브랜치명/경로 명시

## 참고 파일

- `MarkdownViewer/Views/ContentView.swift` — `breadcrumb`(`:273-288`), 호출부(`:149`),
  탭 스트립 조립부(`:129-139`)
- `MarkdownViewer/Views/OpenDocumentTabBar.swift` — `tabs`(표시 조건), `activeTabID`
- `MarkdownViewer/Workspace/WorkspaceStore.swift` — `activeName`
