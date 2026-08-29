# 60_app_summary — 다중 창 열린-문서 상태 분리 (`DocumentSession`)

- 입력: `_workspace/59_input.md`
- 기반: `a0f49bf` (breadcrumb 유닛 병합 후)
- 커밋: `bcff8f2` (분리) + 이 요약/하네스 프로브 수정 커밋
- Core 변경 없음. App 단독.

> 참고: 구현 에이전트가 분리 커밋(`bcff8f2`)까지 마치고 "post-split F-1 검증 하네스"
> 단계에서 환경 문제(절전)로 중단됐다. 오케스트레이터가 3종+Core 빌드 재확인,
> 하네스 프로브(`_workspace/43_harness/`) 갱신, 이 요약 작성, 병합을 마무리했다.

---

## 분리 설계

### 새 타입: `DocumentSession` (`MarkdownViewer/Workspace/DocumentSession.swift`, 신규)

`@MainActor @Observable final class`. Foundation/Observation만 import (UI 없음, Core 아님).
`OpenDocument` struct도 `WorkspaceStore.swift`에서 이 파일로 이동(열린 문서의 모델이므로).

담는 것: `openDocuments`, `activeDocumentID`, `lastError`(파일 open/reload 실패분),
`activeText`, `activeName`, `isOpen`, `open`, `reload`, `close`, `closeAllDocuments`,
`activateHostDocument`. 전부 `WorkspaceStore`에서 **동작 변경 없이** 그대로 옮김 —
`close`의 이웃 폴백, `open`의 재활성화(중복 없음), `activateHostDocument`의
`activeDocumentID = nil` 시맨틱 유지.

### 주입: `ContentView`가 `@State`로 소유

```swift
@State private var session = DocumentSession()
```

`MarkdownViewerApp`이 `.environment`로 주입하지 **않는다.** `DocumentGroup`은
content 클로저를 열린 문서마다 한 번씩 만들므로 여기의 `@State`는 창(scene)당 1개
인스턴스가 되고, App 구조체가 만드는 값은 앱 전체가 공유한다 — 후자가 바로 되돌리려는
그 구조다. 두 소비자(`WorkspaceSidebar`, `OpenDocumentTabBar`)에 **파라미터로 명시
전달**. 근거는 `DocumentSession` 및 `ContentView`의 `session` 프로퍼티 doc 주석에 기록.

### `WorkspaceStore`: 폴더만 남김

`root`/`files`/`isTruncated`/`access`/북마크/`didRestore` + `restoreIfNeeded`/`adopt`/
`closeWorkspace`/`rescan`/`hasWorkspace`/`lastError`(폴더 등록·복원 실패분만). 클래스
doc에 "What is deliberately *not* here" 절 추가.

### `closeWorkspace()`의 `closeAllDocuments()` 호출 제거

`closeWorkspace()`는 이제 폴더만 정리한다(access 반납, 북마크 삭제, `files=[]`).
각 창은 `ContentView`에서

```swift
.onChange(of: workspace.hasWorkspace) { _, hasWorkspace in
    if !hasWorkspace { session.closeAllDocuments() }
}
```

로 워크스페이스가 닫히는 걸 관측해 **자기 세션만** 비운다. 사용자 체감 동작(워크스페이스
닫으면 그로부터 연 문서 닫힘)은 동일 — 창마다 각자 닫힐 뿐. 조건은 **새 값이 false일
때만**이라, 기존 루트 위에 `adopt`하는 "폴더 변경" 경로는 `hasWorkspace`가 false로
안 떨어져 이미 열린 문서를 안 건드린다(종전과 동일).

## `lastError` 이원화

- 폴더 등록/복원 실패 → `WorkspaceStore.lastError` (앱 전역, 창보다 오래 삶)
- 파일 open/reload 실패 → `DocumentSession.lastError` (이 창의 문제)
- `WorkspaceFilesSection`가 **둘 다 별도 행으로** 표시(폴더 에러 먼저 — 아래 목록이
  왜 틀릴 수 있는지 설명하므로 —, 그다음 파일 에러). 병합하거나 한쪽만 보여주지 않음:
  그게 이원화가 막으려던 "한 에러가 다른 에러를 조용히 가림"이다.

## 변경 파일

| 파일 | 변경 |
|---|---|
| `MarkdownViewer/Workspace/DocumentSession.swift` | 신규 184줄 — 위 참조 |
| `MarkdownViewer/Workspace/WorkspaceStore.swift` | `OpenDocument` + 열린-문서 상태/메서드 제거, `lastError` 의미 축소, doc 갱신. `URL.workspaceIdentity` extension은 유지(주석만 갱신) |
| `MarkdownViewer/Views/ContentView.swift` | `@State session` 추가, `renderedText`가 `session.activeText`, `.onChange(of: workspace.hasWorkspace)` 추가, 사이드바/탭에 `session` 전달 |
| `MarkdownViewer/Views/WorkspaceSidebar.swift` | `WorkspaceFilesSection`에 `let session` 추가. `isOpen`/`activeDocumentID`/`open`/`close`/`activateHostDocument`는 `session`, `files`/`isTruncated`/`lastError`는 `workspace`. 두 번째 에러 행 추가 |
| `MarkdownViewer/Views/OpenDocumentTabBar.swift` | `let workspace` → `let session`. 모든 호출 `session`으로. F-1 잔재 재평가(아래) |
| `_workspace/43_harness/main.swift` + `README.md` | 프로브 §2/§3/§5가 `session`을 구동하도록 갱신, swiftc에 `DocumentSession.swift` 추가 |

`project.yml`: 무변경. 새 파일 1개는 `sources: [- path: MarkdownViewer]` 디렉터리
글롭이 잡음 — 빌드 로그에 `Compiling DocumentSession.swift` (iOS/macOS 두 타깃) 확인.

## F-1 잔재 재평가 → **방어적으로 유지**

분리 후 F-1의 원 발생 경로(창 B의 open이 창 A의 공유 리스트에 항목 추가)는 사라진다.
`OpenDocumentTabBar.tabs`의 `hostIdentity` 중복 제거와 `activeTabID` 보정을 재검토:

- **살아있는 경로 1개**: `hostDocumentURL`은 `DocumentGroup`이 주고, 2026-08-26 복원된
  iOS 자체 Rename이 live 창에서 이걸 바꾼다. 사이드바로 `X.md`를 연 뒤 `X.md`가 스캔
  대상에서 삭제/이동되고(`WorkspaceStore.rescan`은 사라진 파일을 일부러 안 쫓아냄 —
  텍스트는 이미 메모리에), 이 창 문서를 `X.md`로 rename하면 호스트 identity가
  `openDocuments`에 아직 있는 항목과 같아진다. 억지스럽지만 앱을 안 벗어나고 도달
  가능하고, 필터 비용은 비교 1회.
- **부차 이유**: 유지하면 스트립과 사이드바가 `URL.workspaceIdentity` **한 규칙**으로
  내용을 도출(`_workspace/55_qa_report.md`가 승인한 속성).
- 결론: 필터와 `activeTabID` 보정 **유지**, 주석을 "분리로 주 경로는 사라졌고 이건
  방어, 남은 경로는 이것"으로 전면 갱신. `hostDocumentURL` 파라미터도 유지.

## 분리 후 검증 (파일시스템, 창 없이)

`_workspace/43_harness/main.swift`를 실제 소스로 컴파일해 실행 — **32/32 PASS**:

- `session`이 open/close/재활성화/이웃 폴백/호스트 복귀를 종전 `store`와 동일하게 수행
- **`a second window starts with nothing open`** — `DocumentSession()` 2개가 독립임을
  실증(`session.open(...)` 후에도 `other.openDocuments.isEmpty`). F-1의 근본("창 B
  조작이 창 A에 영향")이 타입 수준에서 불가능해졌음을 보임.
- `closeWorkspace()`가 폴더만 지우고(창 세션은 `ContentView`의 `.onChange`가 처리),
  각 창이 자기 세션을 비우면 종전과 같은 최종 상태

## 단일 창 동작 변화

- 한 창이 계속 떠 있는 동안: `session`도 하나 — 앱 전역 인스턴스였던 것과 관측 가능한
  차이 없음. `renderedText` = `session.activeText ?? document.text`는 종전
  `workspace.activeText ?? document.text`와 표현식 동형·값 동일. 사이드바/탭의 활성
  판정·아이콘·✕ 조건 전부 참조처만 바뀜.
- **예외 (O-1, 61_qa_report)**: iOS에서 문서 브라우저로 back 하면 `ContentView`가
  해체되며 `@State session`도 버려진다. **분리 전**에는 앱 전역 `activeText`가 살아남아,
  브라우저에서 다른 문서 Y를 열어도 `renderedText`의 첫 항이 non-nil이라 Y가 아닌 직전
  워크스페이스 파일이 렌더됐다(버그). **분리 후**엔 세션이 새로 생겨 Y가 제대로 렌더된다
  — 회귀가 아니라 조용히 고쳐진 버그이며 "각 창(여기선 브라우저 재진입)마다 자기 열린
  목록" 시맨틱과 일치. 화면 실측은 못 함(미검증).
- iPhone은 씬 1개라 그 외 실질 변화 0.

## 빌드 — 4종 전부 통과 (분리 반영 최종 소스, worktree에서 실행)

| 대상 | 결과 |
|---|---|
| `MarkdownViewer_macOS` / `platform=macOS` | `** BUILD SUCCEEDED **` |
| `MarkdownViewer_iOS` / iPhone 17 | `** BUILD SUCCEEDED **` |
| `MarkdownViewer_iOS` / iPad Pro 13-inch (M5) | `** BUILD SUCCEEDED **` |
| `swift build --package-path MarkdownViewerCore` | `Build complete! (7.56s)` |

`error:` 0건. 경고는 기존 `appintentsmetadataprocessor`(무관) 하나뿐.
`xcodegen generate`는 worktree에 `.xcodeproj`가 없어 먼저 실행.

## 미검증 (환경 제약)

- 다중 창/다중 씬 **실제 화면** — 창 서버 없이 못 띄움(`44_qa_report.md` M-1/M-2와 동일).
  타입 독립성은 프로브로 실증했으나, `.onChange(of: workspace.hasWorkspace)`가 실제
  SwiftUI 런타임에서 각 창에 도달하는지는 화면으로 확인 못 함.
- iPad 2씬에서 한 씬의 `closeWorkspace()` 후 다른 씬의 문서가 닫히는 타이밍/애니메이션.
- macOS `NSOpenPanel` 경로, 실제 VoiceOver 주행 — 기존 한계.
