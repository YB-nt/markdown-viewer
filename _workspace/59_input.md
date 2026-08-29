# 59_input — 다중 창 열린-문서 상태 분리 (`activeDocumentID`/`openDocuments` per-scene)

## 판단 (Phase 1)

탭 스트립 후속 2번째 유닛. 사용자 확정 **"둘 다"** 중 나머지 절반.
QA(`_workspace/53_qa_report.md` §F-1, `55_qa_report.md`)가 "이번 범위 밖, 기존 설계"로
남긴 근본 문제:

> `WorkspaceStore`가 앱 전역 단일 인스턴스라 `openDocuments` / `activeDocumentID`가
> 모든 `DocumentGroup` 씬에서 공유된다. 창 B에서 파일을 열면 창 A의 렌더 내용과
> 탭 스트립까지 바뀐다. 브라우저 탭은 창별인데 현재는 앱 전역이다.

**App 단독**(Core 변경 없음). `swiftui-app-engineer` → `swift-boundary-qa`.
breadcrumb 정리(56~58)와는 별개 브랜치/유닛.

## 문제 정의

`MarkdownViewer/Workspace/WorkspaceStore.swift`의 한 클래스가 성격이 다른 두 상태를
같이 들고 있다:

| 앱 전역이 맞는 것 (등록된 폴더는 앱의 속성) | 창별이어야 하는 것 (이 창이 무엇을 보고 있나) |
|---|---|
| `root`, `files`, `isTruncated`, `access`, 북마크(`bookmarkKey`), `didRestore` | `openDocuments`, `activeDocumentID` |
| `restoreIfNeeded()`, `adopt()`, `closeWorkspace()`, `rescan()`, `hasWorkspace` | `open()`, `close()`, `reload()`, `closeAllDocuments()`, `activateHostDocument()`, `activeText`, `activeName`, `isOpen()` |
| `lastError` 중 **루트 등록/복원** 실패분 | `lastError` 중 **파일 open/reload** 실패분 |

`MarkdownViewerApp.swift:14`가 `@State private var workspace = WorkspaceStore()`를
만들어 모든 씬에 `.environment(workspace)`로 주입 → 두 번째 창부터 같은
`openDocuments`/`activeDocumentID`를 공유하게 된다.

## 요구사항

### 1. 상태를 두 저장소로 분리

- **`WorkspaceStore`**(계속 앱 전역, 계속 `MarkdownViewerApp`이 `@State`로 소유 +
  `.environment` 주입): 위 표의 "앱 전역" 열만 남긴다. `closeAllDocuments()` 호출
  (`closeWorkspace()` 내부 `:205`)은 아래 세션 쪽으로 옮겨야 하므로 제거하고,
  대신 "워크스페이스가 닫혔다"는 신호를 각 씬이 관측해 자기 세션을 비우게 한다
  (예: `ContentView`에서 `.onChange(of: workspace.hasWorkspace)` → `false`면
  `session.closeAllDocuments()`). 기존 동작(워크스페이스 닫으면 그로부터 연 문서
  전부 닫힘)은 **유지**한다 — 단지 창별로 각자 닫힐 뿐.
- **신규 per-scene 저장소** (`@MainActor @Observable`, 이름은 엔지니어 재량 —
  `DocumentSession` / `OpenDocumentsModel` / `WorkspaceSession` 등 중 택1, 요약에
  근거 명시): 위 표의 "창별" 열을 담는다. `ContentView`가 `@State private var
  session = DocumentSession()`로 소유하고, `WorkspaceSidebar` / `OpenDocumentTabBar`에
  **명시적으로 전달**하거나 `ContentView` 하위에만 `.environment(session)`로 주입한다
  (앱 루트가 아니라 `ContentView` 스코프여야 씬별로 별도 인스턴스가 된다 —
  이유를 doc 주석에 남길 것).
- `open()`/`reload()`가 세팅하던 `lastError`는 새 세션의 프로퍼티로. `WorkspaceStore`의
  `lastError`는 루트 등록/복원 실패 전용으로 축소. **사이드바가 두 에러를 다 보여줘야
  한다**
- 참고: `activeName`(`WorkspaceStore.swift:130-133`)은 breadcrumb 제거(58_qa_report §F-1)
  이후 현재 앱 타겟에서 dead code다(`_workspace/43_harness/` 프로브만 참조). 이 유닛에서
  세션으로 옮기면서 살아나거나, 세션이 안 쓰면 앱 전역에서 제거한다 — 어느 쪽이든
  `43_harness/main.swift`가 여전히 컴파일되는지 확인(그쪽은 별도 프로브라 앱 빌드와
  무관하지만 참조가 깨지면 명시).(`WorkspaceSidebar.swift:104`의 단일 `workspace.lastError` 표시 지점 →
  워크스페이스 에러 + 세션 에러 둘 다 표면화, 우선순위/표시 방식은 엔지니어 판단이되
  둘 중 하나가 조용히 사라지지 않게).

### 2. 소비처 갱신

- `ContentView.swift`: `renderedText`(`:256` `workspace.activeText ?? document.text`)를
  세션 기준으로. 탭 스트립·사이드바에 세션 주입. `restoreIfNeeded()`는 계속
  `workspace`(앱 전역) 호출.
- `WorkspaceSidebar.swift`: `WorkspaceFilesSection` / 하단 컨트롤이 `activeDocumentID`
  / `isOpen` / `open` / `close` / `activateHostDocument`를 세션에서, `files` /
  `root` / `isTruncated` / `rescan` / `adopt` / `closeWorkspace`는 `workspace`에서
  읽도록 파라미터 정리. `listedFiles`의 `workspaceIdentity` 호스트 필터는 그대로.
- `OpenDocumentTabBar.swift`: `let workspace: WorkspaceStore` → 세션 참조로 교체.
  `openDocuments` / `activeDocumentID` / `open` / `close` / `activateHostDocument`
  전부 세션.

### 3. F-1 잔재 재평가 (중요)

분리하고 나면 **F-1의 발생 경로 자체가 사라진다** — 창 B의 open이 창 A의 세션을
못 건드리므로. `OpenDocumentTabBar`의 `hostIdentity` 기반 중복 제거(`tabs`,
`:106-113`)와 `activeTabID` 보정(`:117-`)이 이제 필요한지 판단하라:

- **여전히 유효한 경로가 있으면**(예: 한 창에서 자기 호스트 파일을 사이드바로 여는
  경로 — 단 `listedFiles`가 이미 호스트를 거르므로 이것도 막혀 있을 가능성): 방어적
  코드로 **유지**하되 주석을 "분리 후 주 경로는 사라졌고 이건 방어"로 갱신.
- **완전히 도달 불가면**: 제거하고 `URL.workspaceIdentity`가 사이드바
  `listedFiles`에서만 쓰이게 되면 그 extension의 doc 주석도 갱신(“두 뷰가 공유” →
  현재 사용처 반영). `hostDocumentURL` 파라미터가 탭 스트립에서 불필요해지면 같이 제거.

어느 쪽이든 **판단 근거를 요약에 명시**하고, 55_qa_report의 F-1 실증 시나리오를
분리 후 코드로 다시 돌려 "창 B 조작이 창 A에 무영향"을 보여라(파일시스템 시뮬레이션
방식, 55에서 QA가 쓴 것과 동일).

### 4. 기존 불변식 유지

- 단일 창 정상 흐름(워크스페이스 유무 무관)에서 **동작·화면 변화 0**.
- iPhone: 씬이 하나뿐이라 실질 변화 없음 — 회귀만 없으면 됨.
- `close()`의 이웃 폴백, `closeAllDocuments()`, `activateHostDocument()` 시맨틱 유지.
- `restoreIfNeeded()`의 `didRestore` 창-간 가드는 `WorkspaceStore`에 그대로 (앱 전역).
- 레이어 분리: 새 세션 타입도 `MarkdownViewer/Workspace/`에 두고 Foundation/Observation만
  import (UI 금지). Core 아님.

## 범위 밖

- 탭 스트립 시각/상호작용, breadcrumb — 확정됨.
- "열린 문서를 창 간 공유"하는 대안 설계는 채택 안 함 — 브라우저 탭 = 창별이 확정 방향.
- 씬 복원(state restoration)으로 창별 열린 문서를 앱 재시작 후 되살리는 것 — 세션
  범위 유지(51_input에서 확정). 하지 않는다.

## 빌드 검증 (필수, 3종)

```
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
```
새 소스 파일 1개 추가 → `project.yml`의 `sources: [- path: MarkdownViewer]`
디렉터리 글롭이 잡는지 확인(추가 명시 불필요할 것). worktree에 `.xcodeproj` 없으면
`xcodegen generate` 먼저.

## 산출물

- 변경 소스를 worktree 브랜치에 **빌드 통과 확인 즉시 커밋**(이전 라운드 중단 사례 있음).
- `_workspace/60_app_summary.md`: 분리 설계(새 타입명·주입 방식·근거), 변경 파일별
  요약, `lastError` 이원화 처리, F-1 잔재 재평가 결론 + 분리 후 시뮬레이션 결과,
  단일 창 무변화 논증, 3종 빌드 결과(각 `** BUILD SUCCEEDED/FAILED **` 라인), 미검증 항목.
- 반환값에 worktree 브랜치명/경로.

## 참고 파일

- `MarkdownViewer/Workspace/WorkspaceStore.swift` — 분리 대상
- `MarkdownViewer/MarkdownViewerApp.swift` — `@State workspace` + `.environment` 주입
- `MarkdownViewer/Views/ContentView.swift` — `@Environment(WorkspaceStore.self)`(`:32`),
  `renderedText`(`:256`), `restoreIfNeeded()`(`:239`), 사이드바/탭 조립부
- `MarkdownViewer/Views/WorkspaceSidebar.swift` — `let workspace`(`:35`, `:332`), 소비 지점 다수
- `MarkdownViewer/Views/OpenDocumentTabBar.swift` — `let workspace`(`:53`), `tabs`/`activeTabID`
- `_workspace/55_qa_report.md` — F-1 실증 시나리오(분리 후 재실행용)
