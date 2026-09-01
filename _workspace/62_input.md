# 62 — Input: 워크스페이스 비영속화 + 디렉토리 실행 + 문서 내 텍스트 검색

날짜: 2026-09-01
요청자: 프로젝트 오너

## 원본 요청 (3건)

1. **버그 수정 — 워크스페이스/열린 파일이 재실행 후에도 남는다.**
   앱을 종료한 뒤 다시 실행하면 이전에 등록한 워크스페이스 폴더와 열었던 파일이
   그대로 복원된다. 재실행 시 아무것도 복원되지 않은 **깨끗한 상태**로 시작해야 한다.

2. **파일 단일 지정 → 디렉토리 지정 실행.**
   지금은 `open -a MarkdownViewer.app <file.md>` 처럼 파일 하나를 지정해 여는 방식이다.
   대신 **디렉토리를 지정**해 앱을 실행하면 그 폴더가 워크스페이스로 열리도록 바꾼다.
   `mdview` CLI(`~/bin/mdview`, `docs/mdview-cli.md`)와 문서도 여기에 맞춘다.

3. **마크다운 문서 내 텍스트 검색 기능 추가.** ("테스트" = "텍스트" 오타로 판단)
   렌더된 문서 안에서 문자열을 검색하고, 일치 위치로 이동/하이라이트할 수 있어야 한다.

작업 후: 커밋 → 푸시 → 문서 갱신 → 빌드까지 모두 진행.

## 범위 판단

| 작업 | Core | App | 문서 | 근거 |
|------|------|-----|------|------|
| 1. 비영속화 | — | ✅ | ✅ | `WorkspaceStore.restoreIfNeeded()` / `WorkspaceBookmark` 영속화 경로 제거. `DocumentSession`은 이미 비영속(세션 스코프)이라 손댈 필요 없음 — 파일 탭이 살아남는 게 아니라 폴더 복원이 사이드바 파일 목록을 되살리는 것이 증상. |
| 2. 디렉토리 실행 | — | ✅ | ✅ | 진입 URL이 디렉토리면 `WorkspaceStore.adopt(url)` 로 라우팅. macOS `application(_:openURLs:)` / `.onOpenURL`. iOS는 기존 폴더 피커가 이미 담당. `mdview` 스크립트/문서 수정. |
| 3. 문서 내 검색 | ✅ | ✅ | ✅ | Core: 순수 검색 로직(문서 텍스트 + 쿼리 → 정렬된 매치, 각 매치에 **가장 가까운 앞선 heading index**를 실어 스크롤 앵커로 쓰게 함 + 스니펫 + 라인). XCTest. App: 검색 바 UI(⌘F / 툴바), 다음/이전 이동, `ScrollViewReader`로 heading 앵커 스크롤, 매치 하이라이트. |

실행 순서: Core(작업 3) → 병합 → App(작업 1·2·3) → 병합 → QA.

## 작업별 상세 요구

### 작업 1 — 비영속화
- `WorkspaceStore.adopt(_:)` 가 더 이상 `UserDefaults` 에 북마크를 쓰지 않는다.
- `restoreIfNeeded()` 는 **복원하지 않는다.** 대신 이전 버전이 남겼을 수 있는
  레거시 키(`workspace.rootBookmark`)를 앱 시작 시 1회 제거하는 정리 동작만 남기거나,
  메서드/호출부를 삭제하고 별도 1회 정리를 둔다.
- `closeWorkspace()` 의 `defaults.removeObject` 는 유지(무해)하거나 정리 로직과 통합.
- `WorkspaceBookmark` 는 더 참조되지 않으면 삭제, 작업 2에서 필요하면 유지.
- `MarkdownViewerApp.swift` / `WorkspaceStore.swift` / `ContentView.swift` 의
  "restore across launches" 를 설명하는 doc 주석을 실제 동작(비영속)에 맞게 갱신.
- 결과: 앱을 껐다 켜면 워크스페이스 미등록 상태, 사이드바는 아웃라인 전용, 탭 없음.

### 작업 2 — 디렉토리 실행
- 앱이 열도록 요청받은 URL이 디렉토리면 문서로 열지 않고 `workspace.adopt(url)`.
  - macOS: `NSApplicationDelegateAdaptor` + `application(_:open urls:)`, 또는 Scene `.onOpenURL`. 디렉토리 판별은 `url.hasDirectoryPath` / `resourceValues(.isDirectoryKey)`.
  - 이미 실행 중이든 콜드 스타트든 동일하게 처리.
  - 창: `DocumentGroup` 기반이라 디렉토리만으로는 문서 창이 없을 수 있음 — 최소한
    사이드바에 워크스페이스가 뜨고 상세 pane은 호스트 문서 플레이스홀더가 되도록.
    (설계 옵션 B와 일관: 호스트 문서가 창 제목을 유지, 워크스페이스 파일이 상세를 교체.)
  - 파일 URL을 받은 경우의 기존 동작(문서로 열기)은 그대로.
- `~/bin/mdview` 스크립트를 디렉토리 인자용으로 수정 (파일 인자도 하위호환 유지 권장:
  파일이면 그 파일의 부모 폴더를 워크스페이스로 열고 파일을 여는 식, 또는 명확히 디렉토리만 받도록).
- `docs/mdview-cli.md` 를 새 사용법으로 갱신.

### 작업 3 — 문서 내 텍스트 검색
- **Core** (`MarkdownViewerCore`):
  - 새 파일, 예: `Sources/MarkdownViewerCore/MarkdownTextSearch.swift`.
  - `public struct MarkdownSearchMatch: Equatable, Sendable`
    - `headingIndex: Int?` — 매치를 포함하는 섹션의 heading index(문서 앞부분이면 nil).
      heading index 세는 방식은 `RenderBlock.heading(id:)` / `OutlineItem.id` 와 동일(§2.3 parity).
    - `lineNumber: Int` (1-base), `columnRange: Range<Int>` (라인 내 UTF-16 or Character offset — App이 하이라이트에 쓸 수 있게), `lineText: String` (스니펫).
    - 매치 순서는 문서 등장 순서.
  - `public enum MarkdownTextSearch { public static func matches(in text: String, query: String, caseSensitive: Bool = false) -> [MarkdownSearchMatch] }`
  - 빈 쿼리 → 빈 배열. 코드펜스(``` ``` ```) 내부의 `#` 를 heading 으로 세지 않도록 주의(파서와 일관).
  - XCTest: 기본 매치, 대소문자, 여러 매치 순서, heading index 연결, 코드펜스 내 `#` 무시, 빈 쿼리.
- **App** (`MarkdownViewer`):
  - 검색 바: macOS ⌘F 메뉴 커맨드 + iOS 툴바 버튼으로 토글되는 인라인 검색 필드.
    쿼리 입력, "n/m", 다음/이전 버튼, 닫기(Esc).
  - `ContentView` 가 활성 문서 텍스트에 대해 `MarkdownTextSearch.matches` 를 호출(디바운스),
    현재 매치의 `headingIndex` 로 기존 `ScrollViewReader` 스크롤(이미 heading index 앵커 사용 중).
  - 매치 하이라이트: 최소 요건은 해당 섹션으로 스크롤 + 검색 바에 스니펫/카운트 표시.
    가능하면 `InlineTextBuilder`/`RenderBlockView` 에서 현재 쿼리와 일치하는 텍스트 span 에
    배경색(`theme` 파생) 적용, 현재 매치는 더 강한 강조.
  - 문서 전환/편집 시 검색 상태 초기화(`reload` 경로와 일관).
  - 크로스플랫폼: `#if os(...)` 는 메뉴 커맨드 vs 툴바 버튼 정도로 최소화.

## 검증 메모 (환경 제약)
- 이 개발 환경은 헤드리스 — macOS GUI 클릭/`application(_:openURLs:)` 실제 구동, 실제 창 표시는
  검증 불가(문서화된 제약, `_workspace/44_qa_report.md` M-1/M-2 참조). "실패"가 아니라 "미검증"으로 보고.
- iOS 시뮬레이터(iPhone 17)에서 플랫폼 공용 store/session/sidebar/검색 로직은 실제 구동 검증 가능.
- Core 는 `swift test` 로 완전 검증.
