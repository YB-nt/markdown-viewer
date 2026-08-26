# 입력 38 — Files 탭 제거, 시스템 rename 복원

## 배경 (사용자 결정)

Files 탭의 실제 동작을 확인한 결과: 최근 연 문서 최대 20개를 영구 저장해 보여주고
rename/remove는 실제로 동작하지만, **행을 탭해도 그 문서가 열리지 않는다**(알려진 v1 갭,
`CLAUDE.md` "Files tab is a stub" 참고). 사용자가 이 상태를 확인한 뒤 **Files 탭을
완전히 제거**하기로 결정했다. Files 탭 제거로 사라지는 rename 기능은 **시스템 rename으로
복원**하기로 함께 결정 — `b3e31a2`/`7cfb4f0`에서 일부러 iOS의 시스템 Rename 메뉴를
지우고 Files 탭 안의 자체 rename UI로 몰아준 것을 되돌린다.

## 요청 범위 (App 트랙 단독, Core 무변경)

### 1. Files 탭 제거

`MarkdownViewer/Views/ContentView.swift`:
- `SidebarTab` enum과 사이드바 상단의 `Picker("Sidebar", selection: $sidebarTab)`
  세그먼티드 컨트롤 제거 — 탭이 하나(Outline)만 남으므로 피커 자체가 불필요.
  `sidebar`가 바로 `outlineList`를 보여주면 됨(현재 `VStack { Picker; Divider; switch }`
  구조를 단순화).
- `filesList` computed property, `sidebarTab` state 제거.
- rename 관련 상태/함수 제거: `renameTarget`, `renameText`, `renameSubject`,
  `renameFailure`, `isRenamePresented`, `beginRename(_:)`, `commitRename()`,
  그리고 `sidebar`에 달려 있는 두 개의 `.alert(...)` 모디파이어("Rename File",
  "Couldn't Rename"). 이 alert들은 Files 탭 전용이었으므로 시스템 rename으로
  대체되면 앱 자체에는 더 이상 필요 없음.
- `recentDocuments` `@StateObject`와 `.onAppear`의 `recentDocuments.record(url)` 호출
  제거.
- `MarkdownViewer/RecentDocumentsStore.swift` 파일 자체를 삭제(다른 곳에서 참조 없음 —
  이미 grep으로 확인함: `ContentView.swift` 두 곳뿐이고 둘 다 이번에 제거 대상).

### 2. 시스템 rename 복원 (iOS)

`DocumentTitleMenuSuppression` 모디파이어와 그 호출부(`.modifier(DocumentTitleMenuSuppression())`)
제거 — 이걸 지우면 iOS의 `DocumentGroup` 제목 메뉴("Rename" 포함하는 시스템 메뉴)가
원래 상태로 돌아온다. `DocumentTitleMenuSuppression` struct 자체도 다른 참조가 없으면
삭제.

macOS는 원래부터 건드리지 않았음(윈도우 타이틀바 프록시 아이콘 rename은 시스템
기본 동작이라 애초에 억제한 적이 없음) — 이번에도 손댈 것 없음.

### 3. 문서 갱신

이 변경은 SPEC.md §5 / PLAN.md Phase 5가 서술하는 기능("Files 탭 최소 스텁")을
**완전히 되돌리는 결정**이다. 아래를 반영해줘:

- `CLAUDE.md`:
  - "What's built" 섹션의 "plus a Files tab showing recently-opened documents
    (`RecentDocumentsStore`)" 문구 제거.
  - "What's not built yet"의 "Files tab is a stub..." 항목을, "스텁이 남아있다"가
    아니라 "**아예 제거됐다**, 이유: 탭에서 열 수 없어 목록으로서 가치가 낮다는
    사용자 판단"으로 갱신. rename은 시스템으로 복원됐다는 것도 명시.
- `SPEC.md` §5("App — Files 탭")과 §6 검증 매핑의 해당 행: 이 섹션이 기술하는 기능이
  더 이상 존재하지 않는다는 것을 명시(스펙을 지우기보다는 "구현 후 제거됨, 사유와
  일자, 이 입력 파일 참조"로 갱신 — 나중에 왜 이 결정을 했는지 추적 가능하게).
- `PLAN.md`의 Phase 5 관련 서술도 동일하게 갱신.
- 정확한 커밋 해시/날짜는 실제 작업 완료 후 채워 넣을 것(지금은 모름).

## 반드시 지켜야 할 것

- Outline 사이드바 자체(트리 뷰, 접기/펴기, 헤딩 점프)는 이번 변경과 무관 — 그대로 유지.
- 기존에 고�친 것들 회귀 금지: 이중 셰브런 제거, F-2(다크 크롬), F-3(iPad 스크롤 비침 +
  기본 2단 + 중복 토글 제거), 이번 세션에서 방금 고친 iPhone 단일 내비 바(`3aaf14e`).
  특히 `CompactSidebarChrome`/`CompactDetailChrome`/`RegularDetailChrome`/
  `CompactDocumentBarItems`는 Files 탭과 무관하므로 손대지 말 것 — 단, `sidebar`
  뷰의 구조가 단순화되면서 `CompactSidebarChrome`이 적용되는 대상(`sidebar` 전체)
  자체는 그대로 유지되는지 확인.
- iOS에서 시스템 rename 메뉴가 실제로 다시 보이는지, 그리고 그 rename이 실제
  동작하는지(디스크 파일명 변경 + 열린 문서가 따라가는지) 시뮬레이터로 확인.
  `_workspace/26_qa_report.md` FAIL-1(rename이 열린 문서를 대상으로 할 때 데드락)이
  시스템 rename 경로에서는 원래 겪지 않던 문제인지도 확인 — 그건 앱 자체의
  `NSFileCoordinator` 기반 rename 로직 얘기였으니 시스템 rename은 다른 코드 경로일
  가능성이 높지만 확인 필요.
- macOS/iPad(regular width)에서 사이드바가 여전히 정상 동작하는지(Outline 트리만
  보여도 레이아웃 깨짐 없는지) 확인.

## 산출물

`_workspace/39_app_summary.md`에 접근·근거·측정 결과 기록. 빌드는 3개 destination
(`iPhone 17`, `iPad Pro 13-inch (M5)`, `platform=macOS`) 전부 확인.
