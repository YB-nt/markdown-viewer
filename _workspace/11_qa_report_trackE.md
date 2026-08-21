# 11_qa_report_trackE.md — Track E (아웃라인 UX) QA 리포트 + 프로젝트 종결 검증

검증 대상: `main` HEAD `9057824` (Track E 구현 커밋 `9cb7503`)
검증 방식: 소스 양쪽 동시 읽기 + Core 빌드/테스트 + macOS 앱 빌드 + **실행 앱 대상 접근성(AX) 기반 상호작용 실측**

---

## 통과

### 빌드/테스트 (직접 실행)

- `swift build --package-path MarkdownViewerCore` — 성공.
- `swift test --package-path MarkdownViewerCore` — **46/46 통과** (0 실패).
- `xcodegen generate` — 성공, 재생성 후 `git status` 클린 (`project.yml` ↔ 파일 트리 동기화 유지).
- `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` — **BUILD SUCCEEDED**, `warning:` 0건.
- `MarkdownViewer/Views/OutlineTreeView.swift`가 생성된 `project.pbxproj`에 실제로 포함됨 (6회 참조). `project.yml`의 `sources: - path: MarkdownViewer`가 디렉토리 단위라 수정 불필요했다는 요약의 주장 확인됨.

### 요구사항 커버리지 (09_input_trackE.md)

- **중첩 트리 실제 소비** — `OutlineTreeView.visibleRows`(OutlineTreeView.swift:51-65)의 `appendSubtree`가 `item.children`을 재귀 순회. 실행 검증: H1~H4 + blockquote 내 헤딩 + 리스트 내 헤딩 11개 문서에서 사이드바가 **11행 전부** 표시(AX `AXOutline rowCount=11`), depth별 들여쓰기 확인. 기존 플랫 리스트는 top-level만 보였으므로 갭 해소 확인.
- **접기/펼치기가 내비게이션을 잃지 않음** — 실행 검증: "Chapter 1" 선택 상태에서 "Chapter 2" chevron 접기 → 행 11→7로 감소, **선택 하이라이트 유지, 본문 스크롤 위치 불변**. 다시 펼치기 → 11행 복원. 선택 행이 접힌 부모의 자손인 경우(자식 "Section 2.1" 선택 → 부모 접기 → 다시 펼치기)에도 선택이 그대로 복원되고 크래시 없음.
- **클릭 → 본문 스크롤** — 실행 검증: 사이드바 행 선택 시 `ScrollViewReader.scrollTo(_, anchor: .top)`가 실제로 동작. "Chapter 2" 선택 → 해당 헤딩이 pane 최상단으로 정확히 이동. 문서 끝 근처 헤딩은 최대 오프셋에서 클램프(ScrollView 정상 동작).
- **blockquote/리스트 중첩 헤딩 앵커 해소** — 실행 검증(구별 가능한 테스트): 뷰포트 최상단이 "Chapter 2"인 상태에서 blockquote 안 "Quoted heading" 선택 → 스크롤이 하단 방향으로 실제로 이동(클램프 지점까지). 앵커가 해소되지 않았다면 화면이 전혀 움직이지 않았을 것이므로, 중첩 블록도 `ForEach`의 `RenderBlock.id` identity로 앵커 등록된다는 요약의 주장이 실측으로 확인됨.
- **cmd+클릭 / 새 창 미구현** — `ContentView.swift`/`OutlineTreeView.swift`에 `openWindow`/`WindowGroup`/modifier·`EventModifiers` 관련 코드 0건 (grep). SPEC §4.2의 명시적 보류를 정확히 지킴.

### 헤딩 id 정합성 (경계면 핵심)

- `OutlineItem.id: Int`(MarkdownOutline.swift:13) → `OutlineTreeView` `.tag(row.item.id)`(OutlineTreeView.swift:35) → `List(selection: $selectedHeading)`(ContentView.swift:130) → `proxy.scrollTo(heading, anchor: .top)`(ContentView.swift:60) → `MarkdownDocumentView`의 `.id(block.id)`(MarkdownDocumentView.swift:27) → `RenderBlock.heading(id:)`.
  **중간에 변환·매핑·별도 id 체계가 하나도 없다.** 딕셔너리/오프셋/문자열 slug 등 병렬 id 스킴 도입 없음 확인.
- 타입 정합: `OutlineItem.id`/`RenderBlock.id` 모두 `Int`, 선택 타입 `Int?` — `List` selection의 `SelectionValue`와 `.tag` 타입 일치(불일치 시 선택이 조용히 죽는 전형적 결함인데, 실행 실측으로 살아 있음을 확인).
- Core 필드명 대조: App이 쓰는 `id`/`level`/`title`/`children` 전부 `OutlineItem`의 실제 public 필드와 일치. `level`↔`id` 혼동 없음 — 들여쓰기는 트리 `depth`, 폰트 램프는 `item.level`, 앵커는 `item.id`로 **세 값을 각각 올바른 용도로** 사용 중.

### 상태 관리

- `reload(_:)`(ContentView.swift:79-84)가 `blocks`/`outline` 재계산과 함께 `selectedHeading = nil`, `collapsedHeadings = []`로 초기화. **stale id가 남을 경로 없음** — 두 상태 모두 헤딩 인덱스 키이고, 텍스트 변경 시 무조건 비워진다. 부분 초기화(예: 존재하는 id만 필터링)가 아니라 전체 초기화라 "헤딩이 삭제된 편집" 이후에도 존재하지 않는 인덱스를 참조할 수 없다.
- `selectedHeading = nil` 자체가 detail pane의 `onChange`를 트리거하지만 `guard let heading else { return }`로 방어 — 문서 변경 시 원치 않는 스크롤 점프 없음.
- 접힘 상태(`collapsedHeadings: Set<Int>`)는 selection과 **완전히 독립** — chevron `Button`(OutlineTreeView.swift:107-127)만 이 집합을 변형하고 selection은 건드리지 않으며, `List` selection도 이 집합을 읽지 않는다. 실행 실측에서도 서로 간섭 없음 확인. 반전 저장(닫힌 항목만 보관)이라 최초 표시가 전체 펼침(ref2.png 대로).

### 레이어 분리

- `MarkdownViewerCore/Sources/`에 `import SwiftUI`/`UIKit`/`AppKit` **0건**.
- `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) **0건**.
- 커밋 `9cb7503`의 변경 파일 목록에 `MarkdownViewerCore/`·`project.yml` **없음** — Core 무변경 주장 확인.

### 두 가지 SPEC 이탈 사항 판정

1. **`DisclosureGroup` 미사용 — 타당(승인 권고).** SPEC §4.1 스케치를 그대로 따르면 자식 있는 헤딩은 "제목 클릭 = 접기"가 되어 4.2(클릭 시 스크롤 이동)와 정면 충돌한다. 현재 구조(평탄화 + 행 `.tag` + 별도 chevron 버튼)는 실행 실측에서 **선택·스크롤·접기 세 동작이 모두 독립적으로 동작**함을 확인했고, 재귀를 뷰가 아닌 평탄화 함수로 옮긴 이유(`List` selection이 `ForEach` 직속 행의 `.tag`만 인식)도 결과적으로 타당하다 — 커스텀 뷰 1겹(`OutlineTreeView`)을 통한 `.tag` 전달은 정상 동작함을 실측으로 확인. 근거가 코드 주석에 남아 있어 되돌리기 가능.
2. **`.navigationSplitViewColumnWidth(min: 180, ideal: 240)` — 무해, 스코프 크립 아님.** 사이드바 컬럼 1개에만 적용되고 `max`를 지정하지 않아 사용자 리사이즈를 막지 않는다. iOS 17 / macOS 13+ API로 배포 타겟(iOS 17 / macOS 14) 충족, 컴팩트 폭에서는 무시된다. Files 탭·테마·detail pane 등 다른 요구사항과 충돌 지점 없음. 들여쓰기로 인한 제목 잘림을 실제로 유발하는 4.1 변경과 같은 커밋에 있는 것이 오히려 자연스럽다.

### 홀리스틱 패스 — 전 Phase 대조 (통과 항목)

- Phase 1 (RenderTree): `RenderBlock`/`RenderInline`/`RenderListItem`/`RenderTableCell` 전 케이스 SPEC §1.1과 일치, 46 테스트 통과.
- Phase 2 (중첩 아웃라인 + §2.3 패리티 게이트): `HeadingIndexParityTests` 포함 green, 이번 트랙이 그 계약을 실제로 소비하며 실행에서도 성립 확인.
- Phase 3 (앱 렌더러 + 테마): `MarkdownTheme.dark`의 **8개 토큰 전부** 뷰에서 소비됨(background 1 / sidebarBackground 1 / foreground 3 / secondaryForeground 5 / divider 3 / blockquoteBorder 1 / codeBackground 2 / codeForeground 1). `htmlBlock`은 SPEC §1.4대로 모노스페이스 verbatim(RenderBlockView.swift:59-61), 태스크리스트 체크박스·strikethrough·image alt·inlineHTML 전부 구현됨.
- Phase 5 (Files 탭): `RecentDocumentsStore`가 SPEC §5대로 UserDefaults + URL bookmark. **재실행 지속성 실측 확인** — 문서를 연 뒤 `com.markdownviewer.app.MarkdownViewer-macOS` 도메인에 `RecentDocumentBookmarks` 배열이 실제로 기록됨(검증 후 테스트 항목 삭제).
- Phase 6.1/6.2: 위 빌드/테스트 항목으로 이번 리포트에서 충족. 6.3 = 본 문서. 6.4는 ref1(다크 팔레트)·ref2(레벨별 중첩 TOC, 제목=점프 링크)·ref3(2단 레이아웃 + Files/Outline 세그먼트) 기준으로 스크린샷 대조 — 부합.

---

## 실패 (수정 필요)

**차단 결함 없음.** 아래는 문서 동기화 결함(코드 결함 아님)이며, 실행 전 반드시 고쳐야 하는 항목은 아니다.

- `PLAN.md:36-37` — Phase 4의 `4.1`/`4.2` 체크박스가 여전히 `[ ]`. 구현·병합이 끝났으므로 `[x]`로 갱신 필요. 다른 트랙은 완료 시 체크박스와 근거(커밋 해시·QA 리포트 경로)를 함께 적어 왔으므로 동일 형식으로: `[x] 4.1 ... (커밋 9cb7503, DisclosureGroup 대신 평탄화 트리 + chevron 버튼 — 근거는 OutlineTreeView.swift 주석 및 _workspace/11_qa_report_trackE.md)`.
- `PLAN.md:36` — 항목 문구가 "`DisclosureGroup` 기반 접이식 트리"로 API를 못박고 있는데 구현은 의도적으로 다른 API를 썼다. 체크 시 문구도 함께 정정하지 않으면 다음 독자가 미구현으로 오독한다.
- `PLAN.md:37` — "항목 클릭/**cmd+클릭** 시 …"로 되어 있으나 SPEC §4.2는 cmd+클릭을 명시적으로 보류했다. PLAN 쪽 문구에 "cmd+클릭은 SPEC §4.2에 따라 v1 보류"를 병기해 두 문서 간 불일치를 제거할 것.
- `PLAN.md:46-49` — Phase 6.1~6.4가 전부 `[ ]`. 6.1/6.2/6.3은 본 리포트로 충족, 6.4는 macOS 기준 충족(iOS 미확인)이므로 그에 맞춰 갱신.

---

## 미검증 (환경 제약)

- **iOS/iPadOS 빌드 및 컴팩트 폭 동작** — iOS 26.5 시뮬레이터 런타임 미설치(수 GB 다운로드, 기존 환경 갭). 따라서 `xcodebuild -scheme MarkdownViewer_iOS` 미실행이며, PLAN 5.2의 "컴팩트 iPhone 폭에서 detail 컬럼 push"도 **여전히 실측 불가**. 정적으로는 사이드바 `List`에 selection 바인딩이 생겨 PLAN 5.2가 지적한 전제 조건은 충족됐고, `#if os(...)` 분기가 새로 추가되지 않았으며 사용 API(`navigationSplitViewColumnWidth`, `List(selection:)`, `ScrollViewReader`)가 전부 iOS 17+라 컴파일 위험은 낮다. 런타임 설치 후 재확인 필요.
- **동일 행 재클릭 시 재스크롤** — 코드상 `onChange(of: selectedHeading)` 기반이라 값이 안 바뀌면 발동하지 않음이 자명하나(설계상 부재이지 결함 아님), 별도 실측은 하지 않았다. 필요해지면 "점프 요청 카운터"를 selection과 분리해 두는 방식이 자연스럽다.

---

## 비차단 관찰 (다음 사이클 후보)

1. **Files 탭 행이 열리지 않는다** — `ContentView.filesList`에 탭/선택/열기 동작이 없어 최근 문서 목록이 표시 전용이다. SPEC §5의 v1 스텁 범위("목록만") 안이지만, 사용자 입장에선 눌러도 아무 일이 없는 목록이라 다음 단계 1순위 후보.
2. **코드 블록 `language`가 파싱만 되고 미사용** — Track D QA에서 이미 관찰된 항목. 문법 강조는 범위 밖이지만 언어 라벨 표시 정도는 저비용.
3. **테이블 `rowspan` 플레이스홀더 스킵 시 컬럼 정렬 인덱스가 밀릴 수 있음** — Track D QA 관찰 유지, 이번 트랙과 무관.
4. **접힘 상태가 문서 재파싱 시 초기화** — 의도된 동작이며 뷰어 특성상 영향 적음. 유지 권고.
5. **각주는 plain text 통과** — SPEC 스코프 조정 1에 따른 의도된 fallback.

## 검증 방법 메모

실행 검증은 마우스 합성 클릭(`CGEvent`) 대신 **접근성 API로 행을 직접 선택**(`AXSelectedRows` 설정)하고 chevron은 `AXPress`로 눌러 수행했다. 사용자가 동시에 사용 중인 데스크톱에서 합성 클릭은 포커스/좌표 경쟁으로 신뢰할 수 없었기 때문이다. AX 선택이 SwiftUI `List` selection 바인딩을 통해 `selectedHeading`까지 전달되어 본문 스크롤이 발생한 것 자체가, `.tag` → 바인딩 → `scrollTo` 경로가 살아 있다는 증거이기도 하다. 검증용 임시 문서·UserDefaults 항목·앱 프로세스는 검증 후 모두 정리했다.
