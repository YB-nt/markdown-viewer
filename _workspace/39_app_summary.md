# 39 — App 요약: Files 탭 완전 제거 + iOS 시스템 rename 복원

> **결과: 요청 범위 전부 완료.** 사이드바는 Outline 하나만 남았고, `RecentDocumentsStore.swift`는
> 삭제됐으며, iOS 시스템 Rename이 실제로 돌아왔다 — 문서 제목 메뉴에 항목 1건이 뜨는 것뿐
> 아니라 **열려 있는 문서를 연속 2회 rename해 디스크 파일명이 실제로 바뀌는 것까지**
> iPhone 17 시뮬레이터에서 실측했다. 26번 QA의 데드락(FAIL-1)은 재현되지 않았다.

## 소비한 Core API

**신규 0건.** 기존 호출부(`MarkdownRenderer.render(_:)`, `MarkdownOutline.extract(from:)`,
`RenderBlock`, `OutlineItem`)를 한 줄도 바꾸지 않았다. `git diff --stat -- MarkdownViewerCore`
→ 0건, `swift test --package-path MarkdownViewerCore` → **46/46 통과**. `import Markdown`
신규 유입 없음.

## 변경된 파일

| 파일 | 변경 |
|---|---|
| `MarkdownViewer/RecentDocumentsStore.swift` | **삭제** (`git rm`) — 308줄. 참조처는 `ContentView`뿐이었고 이번에 전부 제거 |
| `MarkdownViewer/Views/ContentView.swift` | 아래 표 참고 |
| `CLAUDE.md` | "What's built"의 Files 탭 문구 제거, "What's not built yet"을 "스텁"→"제거됨(사유 포함)"으로 갱신 + rename 복원 항목 추가, `ref3.png` 설명에 "Files 절반은 의도적 divergence" 명시, Project status 갱신 |
| `SPEC.md` | §5를 "구현 후 제거됨"으로 갱신(원문은 취소선으로 보존), §5.1 "rename — 플랫폼 기본 동작에 위임" 신설, §6 검증 매핑 행 갱신, 트랙 C 서술 갱신 |
| `PLAN.md` | Phase 5 제목/5.1 갱신, 5.3(시스템 rename 복원) 신설, 트랙 표·병합 주의사항 갱신 |

### `ContentView.swift` 세부

| 구성요소 | 변경 |
|---|---|
| `SidebarTab` enum | **삭제** |
| `sidebar` | `VStack { Picker; Divider; switch }` → `outlineList` 한 줄 + `.background`/`.foregroundStyle`. `.alert` 2개 제거 |
| `filesList` | **삭제** (50줄) |
| `recentDocuments` `@StateObject`, `sidebarTab` `@State` | **삭제** |
| rename 상태 4개 (`renameTarget`/`renameText`/`renameSubject`/`renameFailure`) | **삭제** |
| `isRenamePresented`, `beginRename(_:)`, `commitRename()` | **삭제** |
| `@Environment(\.documentConfiguration)` + `.onAppear`의 `recentDocuments.record(url)` | **삭제** — `documentConfiguration`은 recents 기록에만 쓰이던 유일한 소비처였다 |
| `DocumentTitleMenuSuppression` struct + `.modifier(...)` 호출부 | **삭제** — 이것이 시스템 rename 복원의 실체 |
| 스테일 doc-comment 4곳 | `CompactDocumentBarItems`(사라진 `DocumentTitleMenuSuppression`을 선례로 인용하던 문장 2곳), 사이드바 `.navigationTitle` 부재 사유, `CompactDocumentBarItems`의 "세그먼티드 피커 옆에 놓이게 된다" 서술 |

**손대지 않은 것(회귀 금지 대상 그대로 유지):** `CompactSidebarChrome`, `CompactDetailChrome`,
`RegularDetailChrome`, `CompactDocumentBarItems`의 **동작 코드는 한 줄도 바꾸지 않았다**(doc-comment만
갱신). `CompactSidebarChrome`이 `sidebar` 뷰 전체에 붙는 구조도 그대로다 — `sidebar`의 내부가
`VStack`에서 `outlineList`로 단순화됐을 뿐, 모디파이어가 붙는 대상은 여전히 `sidebar`다.

## xcodegen 재생성 여부

**실행함.** 소스 파일을 1개 삭제했으므로 필수였다. `project.yml`은 `sources: [path: MarkdownViewer]`로
디렉터리 전체를 가리키므로 **YAML 자체는 무변경**이고, 재생성만으로 삭제가 반영된다
(`Created project at .../MarkdownViewer.xcodeproj`). `.xcodeproj`는 gitignore 대상.

## 빌드 — 3개 destination 전부 성공

```
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS'                       → ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS  -destination '…name=iPhone 17'                       → ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS  -destination '…name=iPad Pro 13-inch (M5)'           → ** BUILD SUCCEEDED **
swift test --package-path MarkdownViewerCore                                                → 46/46
```

---

# 실측 — iPhone 17 / iPad Pro 13-inch (M5), iOS 26.5

드라이버: `scratchpad/QA39Driver/`(37번 드라이버 재사용, 소스 경로를 이 워크트리로 변경).
로그·스크린샷 전문은 `_workspace/39_screenshots/`. **4개 테스트 전부 통과.**

| 테스트 | 결과 |
|---|---|
| `testIPhoneSystemRename` | passed (76.4s) |
| `testIPhoneNoRegression` | passed (47.9s) |
| `testIPad` | passed (30.6s) |
| `testIPadSystemRename` | passed (29.8s) |

## 1. 시스템 rename이 실제로 돌아왔는가 — 예

문서 제목 메뉴(파일명 pill)를 열었을 때:

```
--- rename state 1: document title menu open ---
  RENAME-BEARING ELEMENTS: 1
    (x=128.0 y=83.7 w=250.0 h=42.0) type=9 label="Rename"
  all buttons (1): "Rename"
```

37번 QA가 같은 지점에서 `TITLE-MENU RENAME ITEMS: 0`을 **성공 조건으로** 단언하던 자리다.
`DocumentTitleMenuSuppression` 삭제만으로 메뉴가 기본 상태(항목 1건)로 복귀했다.

## 2. 그 rename이 실제로 동작하는가 — 예, 디스크까지

열려 있는 문서를 대상으로 **연속 2회** rename:

| 단계 | 내비 바 identifier | 디스크 |
|---|---|---|
| 시작 | `QA31` | `QA31.md` (1845 bytes) |
| 1회차 | `3939` | — |
| 2회차 | `4040` | `4040.md` (1845 bytes, mtime 동일) |

호스트에서 시뮬레이터 컨테이너를 직접 확인한 결과 `QA31.md`는 사라지고 `4040.md`가 같은
크기·같은 mtime으로 존재했다 — **UI 표시만 바뀐 게 아니라 파일이 실제로 옮겨졌다.**
열린 문서도 따라갔다: rename 직후에도 `Markdown Viewer QA` 본문이 그대로 렌더되고,
아웃라인(10행)과 헤딩 점프 왕복이 계속 동작했다. (검증 후 호스트에서 `QA31.md`로 원복.)

2회차를 넣은 이유는 "이미 한 번 옮긴 파일을 다시 옮기는" 형태가 예전 앱 자체 rename이
가장 취약했던 모양이기 때문이다.

## 3. 26번 QA FAIL-1(데드락)이 시스템 경로에서도 나는가 — 아니오

FAIL-1은 앱의 `NSFileCoordinator` coordinated move를 메인 액터에서 동기로 돌려
`UIDocument` 파일 프레젠터와 서로 기다리던 문제였다(타임아웃 없는 영구 정지).
시스템 rename은 `UIDocumentBrowserViewController`의 경로이며 — 아래 4절이 보여주듯
**필드 자체가 다른 프로세스에 산다** — 앱의 그 코드와 무관하다. 실측:

```
RESPONSIVENESS PROBE (immediately after committing the rename): snapshot returned in 0.10s, 106 nodes
RESPONSIVENESS PROBE (after the second rename):                 snapshot returned in 0.10s, 118 nodes
RESPONSIVENESS PROBE (iPad, with the rename field open):        snapshot returned in 0.11s, 209 nodes
```

데드락이면 AX 스냅샷이 테스트 타임아웃까지 돌아오지 않는다. 0.10s는 정상 응답이다.

## 4. 부수 발견 — 시스템 rename 필드는 XCUITest로 타이핑할 수 없다

검증 과정에서 막힌 지점이라 기록해 둔다. 필드는 앱의 접근성 트리에 없다:
`app.keyboards=0 textFields=0 keys=0`인데 화면에는 멀쩡히 떠 있고, 실제로는
**SpringBoard**의 트리에 `textField value="QA31" frame=(16, 67, 370, 34)`로 존재한다.
시도한 경로와 결과:

| 경로 | 결과 |
|---|---|
| `field.typeText` / `app.typeText` | "Neither element nor any descendant has keyboard focus" |
| `springboard.typeText` | 에러 없이 **아무 일도 안 일어남** |
| `springboard.keys[...]` | 하드웨어 키보드 연결 시 35개 키가 화면 밖(`y=959…1175`, 화면은 874pt)·`hittable=false`; `ConnectHardwareKeyboard` 해제 후엔 소프트 키보드가 화면에 뜨는 대신 키 요소가 모든 프로세스 트리에서 **사라짐** |
| **좌표 탭** | **동작함** — 최종 채택 |

그래서 드라이버는 키보드를 좌표로 두드린다(iPhone 17 402x874pt, 한글 2벌식 기준
`123` 키 `(28, 773)`, 숫자행 `y=611`, 삭제 `(372, 719)`, 확정 `(349, 773)`). 문자
평면은 언어 전환·shift가 필요해 실익이 없으므로 **숫자 이름만** 입력한다 — "디스크에
반영되는가"라는 질문에는 숫자 파일명도 단어와 똑같이 답한다. iPad는 이 좌표가 맞지
않으므로 rename **메뉴/필드 등장과 응답성까지만** 검증했다(코드 경로는 `DocumentGroup`의
것으로 동일하고, iPad 고유 변수는 "뜨느냐"뿐).

## 5. Files 탭 잔재 — 전 화면 0건

iPhone 문서/아웃라인 화면, iPad 양쪽 컬럼, 토글 왕복 전 상태에서
`FILES-TAB RESIDUE: 0` (검사 라벨: `Files`, `No recent documents`, `Remove from Recents`,
`Rename…`). 아웃라인 화면 버튼 인벤토리도 `Back`, `Actions Menu`, `Collapse section` ×10 —
세그먼티드 컨트롤 흔적 없음.

**부수 효과: 아웃라인 화면 상단 43.3pt 회수.**

```
before (37_qa_report 드라이버 로그)          after (이번 측정)
navBar[0] y=62 h=54                          navBar[0] y=62 h=54          (동일)
control[2] "Files"   y=122 h=32              (없음)
control[3] "Outline" y=122 h=32              (없음)
첫 아웃라인 chevron  y=179.3                 첫 아웃라인 chevron  y=136.0
                                             첫 셀 y=116.0 — 내비 바 바로 아래, gap 0.0pt
```

## 6. 회귀 없음

| 기존 수정 | 확인 |
|---|---|
| iPhone 단일 내비 바 (`3aaf14e`/`e3de4e9`) | 문서 화면 `navigation bars: 1` (`Back`/`Outline`/`Actions Menu` 3개 전부 그 한 바 안), 아웃라인 화면도 `1` |
| 이중 셰브런 제거 | 아웃라인 화면에 `Outline` 아이템 미유출, 문서 화면 글리프는 `sidebar.left` 유지 |
| F-2 다크 크롬 | 스크린샷 전부 다크(`INFOPLIST_KEY_UIUserInterfaceStyle: Dark`, 이번 변경과 무관) |
| F-3 iPad 기본 2단 + 중복 토글 제거 | 실행 직후 `cells=10`, 사이드바 아웃라인 8행 표시. 토글 4회 왕복 내내 `SIDEBAR-TOGGLE INVENTORY total=1` (숨김 상태 `own=1 system=0`, 표시 상태 `own=0 system=1`) |
| 아웃라인 트리/접기/헤딩 점프 | iPhone 왕복 4/4 성공, 매번 점프한 헤딩이 상단(`y=130` 부근)에 안착. iPad도 점프 정상 |

## 미확인/한계

- **macOS는 빌드까지만.** 사이드바 단순화가 macOS 레이아웃에 미치는 영향은 코드 정합성
  (동일한 `outlineList`가 `.listStyle(.sidebar)` 분기로 들어감)과 빌드 성공까지만 확인했고
  런타임 육안 확인은 안 했다. macOS rename(프록시 아이콘)은 애초에 손댄 적이 없다.
- **iPad 시스템 rename의 커밋까지는 안 몰아봤다** — 4절의 좌표 이슈. 메뉴 항목 1건 +
  편집 필드 등장 + 응답성까지 확인.
- iPhone 컴팩트에서 스크롤한 본문이 남은 내비 바 블러를 비치는 기존 이슈
  (`_workspace/32_qa_report.md` "참고")는 이번 범위 밖이며 그대로다.

## 환경 변경 1건 — 되돌릴지 판단 필요

4절 때문에 **호스트 설정을 하나 바꿨다**: `defaults write com.apple.iphonesimulator
ConnectHardwareKeyboard -bool false` (원래는 키 자체가 없는 기본 상태 = 하드웨어 키보드 연결).
이걸 꺼야 시뮬레이터에 소프트 키보드가 화면 안으로 올라오고 좌표 탭이 먹는다. 적용하려면
Simulator.app 재시작이 필요했다(재시작함, 두 기기 모두 재부팅해 정상 동작 확인).

**되돌리지 않고 남겨 뒀다** — 되돌리면 QA39 드라이버가 재현되지 않기 때문이다. 이 프로젝트
바깥의 시뮬레이터 사용에 영향을 줄 수 있으니, 불필요하면
`defaults delete com.apple.iphonesimulator ConnectHardwareKeyboard` 후 Simulator.app 재시작으로
원복하면 된다.
