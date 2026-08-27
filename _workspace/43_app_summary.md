# 43_app_summary — 폴더 워크스페이스 열기 + .md 자유 열기/닫기

입력: `_workspace/42_input.md`
브랜치: `worktree-agent-a9fd1ae9629c6c57b`
워크트리: `/Users/yyb/project/claude-project/markdown-viewer/.claude/worktrees/agent-a9fd1ae9629c6c57b`
분기점: `6a498d0`

---

## 1. 채택한 설계

### 1.1 사이드바 UX — 피커 없음, 접히는 섹션 + 하단 바

2026-08-26 Files 탭 제거의 판정은 두 가지였다: **행을 눌러도 안 열린다**, 그리고
**그 죽은 창을 가느라 세그먼트 피커가 아웃라인 위에 상시 얹혀 있다**. 두 번째 판정을
반복하지 않기 위해 모드 전환 컨트롤을 아예 만들지 않았다.

| | 제거된 Files 탭 | 이번 구현 |
|---|---|---|
| 진입 | 아웃라인 위 상시 세그먼트 피커 | 사이드바 **하단 바** 버튼 1개 |
| 파일 목록 | 별도 pane (아웃라인과 배타) | 아웃라인과 **같은 List 안의 섹션** — 동시 표시 |
| 워크스페이스 없을 때 | 피커는 그대로 남음 | 파일 UI가 **전혀 렌더링되지 않음** (오늘의 사이드바 + 하단 버튼 1개) |

- **파일 섹션이 아웃라인 위**: 파일 목록은 문서 *사이*를, 아웃라인은 문서 *안*을
  이동한다 — 굵은 단위가 위. `ref3.png`의 배치와 같다.
- **파일 섹션은 접힌다**: 위에 있기 때문에 필수다. 파일 50개짜리 워크스페이스가
  아웃라인을 화면 밖으로 밀어내면 안 된다. 접기 방식은 `OutlineTreeView`가 이미 쓰는
  **명시적 셰브런 버튼**을 그대로 따랐다 — `DisclosureGroup`/`Section(isExpanded:)`은
  둘 다 행의 탭을 자기가 먹으려 든다(그 파일 doc comment의 근거와 동일).
- **하단 바**가 유일한 상시 chrome(32pt). 워크스페이스 없으면 `Open Folder…` 버튼
  하나, 있으면 폴더명 + 새로고침/폴더 변경/워크스페이스 닫기 3개 아이콘.
  목록 *아래*에 둔 이유: 아웃라인이 여전히 사이드바 맨 위에서 시작하고, 하단 가장자리의
  버튼은 "모드 전환"이 아니라 "동작"으로 읽힌다.

### 1.2 열기 방식 — **옵션 B** (앱이 직접 읽어 detail pane 교체)

옵션 A(`openDocument`로 새 씬 열기)를 쓰지 않은 이유 3가지:

1. **요구사항이 A로는 절반만 충족된다.** 42_input의 요구는 "여러 개 동시에 열어두고
   전환·닫기"다. A는 문서 1개당 씬 1개라 iPhone에서는 전환 UI가 아예 존재하지 않는다.
   Mac에서만 되는 기능이 된다.
2. **A의 실패 모드가 정확히 이번에 고쳐야 할 그 증상이다.** 이 URL들은 문서 브라우저가
   아니라 폴더 북마크에서 나온다. `openDocument`가 스코프 밖 URL로 throw하면 행은
   "눌렀는데 아무 일도 안 일어남" — 제거된 Files 탭과 구분 불가능한 결과가 된다.
3. **B는 빌드만으로 증명 가능하다.** 파일 읽기와 렌더링이 이 프로세스 안에서 끝나므로
   "행을 누르면 파일이 열린다"를 실행해서 보일 수 있다 (§5 하네스 30/30).

옵션 B의 비용은 하나: 창 제목이 여전히 `DocumentGroup`이 연 문서 이름이다.
→ **breadcrumb**로 보완했다. 워크스페이스 파일이 활성일 때만 문서 본문 맨 위에 파일명
한 줄을 렌더링한다. 스크롤과 함께 사라지므로 상시 chrome을 잡아먹지 않고, 공들여
측정해둔 iPhone/iPad 내비게이션 바(`_workspace/31~37`)를 전혀 건드리지 않는다.
제목 자체를 덮어쓰지 않은 이유: iOS의 제목은 `UIDocumentBrowserViewController`의 것이고
macOS의 제목은 프록시 아이콘 — 둘 다 시스템 rename이 걸려 있는 자리라, 다른 파일 이름을
얹으면 rename이 엉뚱한 파일을 가리키게 된다.

**닫기**는 열려 있는 행의 `✕` 버튼. 닫기 폴백 규칙:
활성 문서를 닫으면 → 열림 목록의 이웃으로, 마지막 하나를 닫으면 → `nil` = 창이 원래
열었던 `DocumentGroup` 문서. **detail pane이 비는 상태가 존재하지 않는다.**
창 자신의 문서로 (닫지 않고) 돌아가는 길은 파일 섹션 맨 위 고정 행이다.

### 1.3 재귀 스캔 — **한다** (깊이 6 / 2000개 / 제외 디렉토리)

최상위만 스캔하는 쪽이 싸지만 기각했다. 마크다운 뷰어를 실제로 겨누는 폴더(리포,
노트 볼트, docs 트리)는 최상위에 거의 아무것도 두지 않는다 — 비재귀 스캔은 흔한 경우에
빈 목록을 보여주고, 그건 "찾으러 온 걸 안 보여주는 목록"이라는 점에서 제거된 Files 탭과
같은 모양의 실패다.

비용은 열어두지 않고 막았다:
- `maxDepth = 6` — 폭주 방지
- `excludedDirectories` — `.git`, `node_modules`, `Pods`, `.build`, `DerivedData`,
  `venv` 등 서브트리째 스킵 (남의 패키지 README 수천 개를 읽으러 온 게 아니므로)
- `maxFiles = 2000` — `~`나 `/`를 실수로 고르면 hang이 아니라 "앞의 2000개만 표시" 안내

행에는 파일명 + **루트 기준 상대 폴더**를 흐린 캡션으로 같이 보여준다. 재귀 스캔이
`README.md` 8개짜리 평평한 목록이 되지 않도록. 정렬은 (상대폴더, 파일명), 루트 직속
파일이 먼저.

### 1.4 영속화 — 보안 스코프 북마크 + `UserDefaults`

`WorkspaceRootAccess`가 **접근 = 객체 수명**으로 짝을 강제한다. `start...()`가 true를
반환한 경우에만 `relinquish()`가 `stop`을 갚고, 두 번 호출은 no-op다. `deinit`에
정리를 넣지 않았다 — Swift 6에서 `@MainActor` 클래스는 `nonisolated deinit`에서 자기
격리 저장 프로퍼티를 읽을 수 없고, 조용한 best-effort 정리는 덮으려는 버그를 숨긴다.
소유자는 `WorkspaceStore` 하나뿐이고 root를 버리는 모든 경로에서 명시적으로 갚는다.

`restoreIfNeeded()`는 **앱 실행당 1회** 가드. 모든 문서 창의 `onAppear`가 부르지만
두 번째 창부터는 no-op — 같은 URL에 `startAccessing`이 두 번 걸리는 것을 막는 지점이다.

플랫폼 분기는 옵션 세트 한 군데뿐:
- macOS 생성 `.withSecurityScope` → 실패 시 평범한 북마크로 폴백. 지금 이 타겟은
  샌드박스가 아니라서(§3) 스코프 없는 북마크로도 충분하고, 나중에 샌드박스를 켜는 날
  이 파일을 고치지 않아도 진짜 스코프 북마크가 나오기 시작한다.
  (실측: 비샌드박스 프로세스에서도 `.withSecurityScope` 생성이 성공했다 — 폴백은
  아직 발동한 적 없다.)
- iOS는 생성 시 `.withSecurityScope`가 없다. 피커 URL의 북마크는 암묵적으로 스코프가
  달리고 옵션 없이 resolve된다. 단, **접근을 시작한 뒤에 북마크를 써야** 한다 —
  `adopt()`가 그 순서를 지킨다.

### 1.5 폴더 선택 UI

앱 전체에서 몇 안 되는 진짜 `#if os(...)` 자리. 크로스플랫폼 폴더 선택기가 없다.
`OpenFolderButton` 하나에 분기를 가두어 호출부는 모든 플랫폼에서 같은 코드를 쓴다.

- macOS: `NSOpenPanel` (`canChooseDirectories = true`, `canChooseFiles = false`,
  `allowsMultipleSelection = false`)
- iOS/iPadOS: `UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)`
  를 `UIViewControllerRepresentable`로 감싸 `.sheet`으로 제시.
  `asCopy: false`가 핵심 — `true`면 temp 디렉토리에 사본 스냅샷이 와서, 워크스페이스
  등록의 정반대가 된다.

### 1.6 파일 행이 List 선택을 안 쓰는 이유

행은 전부 `Button`이다. 아웃라인은 `NavigationSplitView`가 collapse되면
`List(selection:)`이 죽는다는 걸 비싸게 배워서(`19_qa_report_ios.md` FAIL-2) 지금 활성화
모드를 2개 들고 다닌다. **탭해도 아무 일 없는 파일 행**이 바로 지난 Files 탭을 죽인
결함이므로, 이 행들은 어느 플랫폼에서도 그 위험을 지지 않는다 — macOS/iPad/iPhone
모두 같은 메커니즘 하나. 선택 하이라이트도 행이 직접 그린다(감싸는 List의 selection은
아웃라인 heading index에 묶여 있어 이 행들을 애초에 못 본다).

닫기 `✕`는 행 버튼의 **형제**이지 label 안에 중첩되지 않았다. 버튼 label 안에 버튼을
넣는 것이 macOS에서 안쪽 컨트롤이 클릭을 못 받게 만드는 원인이고, "✕가 안 눌린다"는
이 기능이 고치려는 바로 그 버그의 작은 판본이다.

---

## 2. 추가/수정한 파일

### 신규
| 파일 | 역할 |
|---|---|
| `MarkdownViewer/Workspace/WorkspaceRootAccess.swift` | 보안 스코프 접근 짝 맞추기 + 북마크 생성/해석 (플랫폼 옵션 분기) |
| `MarkdownViewer/Workspace/WorkspaceScanner.swift` | `WorkspaceFile` 모델 + 재귀 `.md` 스캔 (깊이/개수/제외 상한) |
| `MarkdownViewer/Workspace/WorkspaceStore.swift` | `@MainActor @Observable` 앱 전역 스토어 — root, files, openDocuments, activeDocumentID, 영속화 |
| `MarkdownViewer/Views/OpenFolderButton.swift` | NSOpenPanel / UIDocumentPickerViewController(.folder) 래퍼 |
| `MarkdownViewer/Views/WorkspaceSidebar.swift` | `WorkspaceFilesSection`(List 행) + `WorkspaceRow` + `WorkspaceSidebarFooter`(하단 바) |

### 수정
| 파일 | 변경 |
|---|---|
| `MarkdownViewer/MarkdownViewerApp.swift` | `@State workspace = WorkspaceStore()` 생성 → `.environment(workspace)`, `ContentView`에 `documentURL: file.fileURL` 전달 |
| `MarkdownViewer/Views/ContentView.swift` | `documentURL` 프로퍼티 + `@Environment(WorkspaceStore.self)`; `sidebar`를 `VStack{ list; footer }`로; `outlineList` → `sidebarContent` + 공유 `sidebarRows(activation:)`; detail에 breadcrumb; `renderedText` 도입으로 reload 트리거 단일화 |

**Core 변경 없음.** `MarkdownViewerCore`는 손대지 않았고, 앱은 기존 public API
(`MarkdownRenderer.render(_:)`, `MarkdownOutline.extract(from:)`, `RenderBlock`,
`OutlineItem`)만 계속 소비한다. `import Markdown` 직접 사용 없음.

### 부수 산출물 (앱 타겟 밖, 빌드 무영향)
- `_workspace/43_harness/{main.swift,README.md}` — §5의 실행 검증 하네스 (재실행 가능)
- `_workspace/43_screenshots/ios_launch_no_crash.png`

---

## 3. entitlements / sandbox

**변경 없음 — 그리고 그게 의도된 결정이다.**

현재 상태 확인 결과: 리포 전체에 `*.entitlements` 파일이 없고 `project.yml`에도
`ENABLE_APP_SANDBOX`/`entitlements` 키가 없다 → **macOS 타겟은 샌드박스가 아니다.**
비샌드박스 프로세스에서는 폴더 접근에 별도 entitlement가 필요 없고,
`startAccessingSecurityScopedResource()`는 스코프 없는 URL에 대해 그냥 false를 반환한다
(에러가 아니라 정상 — `WorkspaceRootAccess`가 그 false를 "갚을 빚 없음"으로 처리한다).

지금 App Sandbox를 켜는 것은 이 요청과 무관한 동작 변경이고 기존 로컬 서명 흐름을
깨뜨릴 수 있어 하지 않았다. **나중에 켤 때 필요한 것은 두 키뿐이며, 코드 수정은 없다:**

```
com.apple.security.app-sandbox                    = true
com.apple.security.files.user-selected.read-only  = true   # 폴더 선택 결과 접근
com.apple.security.files.bookmarks.app-scope      = true   # 재실행 후 복원
```

`WorkspaceBookmark`가 이미 macOS에서 `.withSecurityScope`를 먼저 시도하도록 짜여 있어,
그날 자동으로 진짜 스코프 북마크가 만들어지기 시작한다.

`project.yml`은 손대지 않았다 — `sources: [path: MarkdownViewer]`가 디렉토리 전체를
가리키므로 새 `Workspace/` 하위 디렉토리는 자동 포함된다. **`xcodegen generate`는
실행했다** (신규 파일 5개가 프로젝트에 반영됐음을 아래 빌드 성공으로 확인).

---

## 4. 빌드 결과

| 명령 | 결과 |
|---|---|
| `swift build --package-path MarkdownViewerCore` | ✅ `Build complete!` (변경 없음, 회귀 확인용) |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM= build` | ✅ `** BUILD SUCCEEDED **` |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | ✅ `** BUILD SUCCEEDED **` (표준 명령 그대로) |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | ✅ `** BUILD SUCCEEDED **` (표준 명령 그대로) |

시뮬레이터 이름은 `xcrun simctl list devices available`로 실존 확인함 (iPhone 17,
iPad Pro 13-inch (M5) 모두 존재).

### macOS만 서명 플래그를 붙인 이유 — 환경 문제이지 코드 문제가 아니다

CLAUDE.md의 표준 macOS 명령(`xcodebuild -scheme MarkdownViewer_macOS -destination
'platform=macOS' build`)은 **이 셸에서 `codesign` 단계에 무기한 멈춘다.** 컴파일과 링크는
전부 끝난 뒤 `CodeSign` 단계에서 `Apple Development: ... (2KVB565XK3)` 아이덴티티로
서명하려다 키체인 접근에서 블록된다 (10분 타임아웃 초과, 샌드박스를 꺼도 동일).

이게 코드와 무관함을 격리 실험으로 확인했다 — **프로젝트를 전혀 거치지 않고**
`/bin/echo` 사본에 같은 아이덴티티로 서명해도 60초 넘게 멈춘다:

```
$ cp /bin/echo /tmp/signprobe
$ codesign --force --sign B255E2F747AF4A566955B43E973357A0AFAA9136 --timestamp=none /tmp/signprobe
/tmp/signprobe: replacing existing signature
STILL HUNG after 60s -> keychain-blocked
```

즉 `6a498d0`에서 들어온 `DEVELOPMENT_TEAM`/`CODE_SIGN_STYLE=Automatic` 설정 자체는
정상이고, 이 비대화형 셸에 로그인 키체인 접근 권한이 없을 뿐이다. 그래서 macOS는
ad-hoc 서명(`CODE_SIGN_IDENTITY=-`)으로 검증했다 — **컴파일·링크·번들 생성은 표준 명령과
동일한 경로**이며, 실제로 그렇게 만든 `.app`을 실행해 §5.3의 런타임 확인까지 했다.
서명 아이덴티티가 있는 환경(대화형 Xcode/터미널)에서는 표준 명령이 그대로 통과할 것으로
예상되며, 그 확인은 `swift-boundary-qa`가 해주면 좋겠다.

빌드 중 고친 것 (Swift 6 언어 모드, `SWIFT_VERSION: "6.0"`):
`WorkspaceStore`의 `defaults`를 저장 프로퍼티로 두면 `nonisolated init`에서 대입할 수
없다 — `UserDefaults`가 `Sendable`이 아니기 때문. `private var defaults: UserDefaults { .standard }`
계산 프로퍼티로 바꿨다. (주입 가능성을 잃지만 앱 타겟에는 주입할 테스트 번들이 없다.)

---

## 5. 자체 동작 확인

### 5.1 환경 제약 — macOS GUI 캡처 불가 (측정된 사실)

이 셸에서는 macOS 앱의 화면 검증이 **불가능**하다. 추측이 아니라 확인한 결과다:

- `screencapture -x`가 2560x1440 전면 **완전 검정**을 반환 (화면 녹화 권한 없음).
- System Events(AX)로 창을 세면 **모든 앱이 0**을 반환한다 — MarkdownViewer뿐 아니라
  iTerm2, Google Chrome도 0. 즉 접근성 권한이 없어서 조용히 빈 값을 주는 것이지,
  앱에 창이 없다는 뜻이 아니다.

그래서 "macOS에서 클릭해서 확인했다"고 쓰지 않는다. 대신 창 서버 없이도 증명 가능한
경로로 검증했다. 시뮬레이터/실기기의 완전한 UI 검증은 후속 `swift-boundary-qa`의 몫이다.

### 5.2 실행 하네스 — 30/30 PASS

앱 타겟의 워크스페이스 모델 3개 파일(`WorkspaceScanner` / `WorkspaceRootAccess` /
`WorkspaceStore`)을 **그대로** 컴파일해 실제로 실행했다 (`_workspace/43_harness/`,
재실행 방법은 그 README). 픽스처: 루트 `.md` 2개, 1단계 중첩 1개, 2단계 중첩 1개,
`notes/` 1개, `node_modules/` 안 1개, `.txt` 1개.

```
scan -> ["Alpha.md", "Beta.md", "docs/Index.md", "docs/api/Guide.md", "notes/Meeting.md"]
PASS  scan finds root files              PASS  scan recurses one level
PASS  scan recurses two levels           PASS  scan skips node_modules
PASS  scan ignores non-markdown          PASS  root files sort first (first = Alpha.md)
PASS  no truncation                      PASS  adopt registers root
PASS  adopt scans (5 files)              PASS  nothing open yet
PASS  open(Alpha) succeeds               PASS  Alpha is active
PASS  Alpha's text is loaded             PASS  Alpha marked open
PASS  open(Guide) succeeds               PASS  both stay open (2)
PASS  Guide is active                    PASS  re-open switches, no duplicate
PASS  close removes the row              PASS  close falls back to neighbour (Guide.md)
PASS  closing the last one falls back to the host document
PASS  host document reachable while a file stays open
PASS  opening a missing file fails loudly
PASS  failure is reported (Couldn't open does-not-exist.md.)
PASS  fresh store starts empty
PASS  restore recovers the root (/private/tmp/.../TestWorkspace)
PASS  restore rescans                    PASS  restore is idempotent
PASS  closing the workspace clears everything
PASS  closing the workspace forgets the bookmark

ALL PASS
```

핵심 요구사항 대응:
- **"클릭 시 실제로 문서가 열려 렌더링"** → `open(Alpha)`가 true를 반환하고
  `activeText`에 `Alpha.md`의 실제 본문이 들어온다. `ContentView`의
  `renderedText = workspace.activeText ?? document.text`가 그 문자열을 그대로
  `MarkdownRenderer.render(_:)`에 넘긴다. 제거된 Files 탭에는 이 경로가 아예 없었다.
- **"여러 개 동시에 열고 전환"** → 2개 동시 열림 + 재선택 시 중복 없이 전환.
- **"자유롭게 닫기"** → 이웃 폴백 / 마지막은 호스트 문서로 폴백, 빈 pane 없음.
- **"재시작해도 복원"** → 새 스토어가 `UserDefaults` 북마크만으로 같은 루트를 되찾고
  재스캔. `restoreIfNeeded`는 idempotent(창 여러 개 대비), `closeWorkspace`는 키를 지운다.

### 5.3 크래시 없음 (양 플랫폼 실제 실행)

- **macOS**: 워크스페이스 북마크를 앱 도메인(`com.markdownviewer.app.MarkdownViewer`)에
  미리 심어두고 `.md`를 열어 실행 → 20초 후에도 살아 있음 (RSS 102MB = 실제 UI 프로세스),
  `~/Library/Logs/DiagnosticReports/`에 MarkdownViewer 크래시 리포트 없음. 즉
  `restoreIfNeeded()` → 북마크 해석 → `startAccessing` → 재귀 스캔 경로가 실제 앱
  프로세스에서 크래시 없이 돈다.
- **iOS**: iPhone 17 시뮬레이터에 설치·실행 → 문서 브라우저 정상 표시, 다크 유지,
  크래시 없음 (`_workspace/43_screenshots/ios_launch_no_crash.png`).

---

## 6. 알려진 제약 / 후속 과제

1. **창 제목은 여전히 호스트 문서 이름.** 워크스페이스 파일을 읽는 동안에도 iOS
   문서 바 / macOS 타이틀바는 `DocumentGroup`이 연 파일을 가리킨다. §1.2의 breadcrumb가
   본문 상단에서 이름을 말해주지만, 시스템 rename이 그 자리에 걸려 있어 제목 자체는
   덮지 않았다. 이 제약은 옵션 B의 구조적 비용이다.
2. **워크스페이스는 1개.** 다중 워크스페이스/최근 폴더 목록 없음. "폴더 변경"은 이전
   루트의 접근을 반납하고 새 루트를 채택한다.
3. **자동 새로고침 없음.** 폴더 내용이 밖에서 바뀌어도 목록은 그대로다 — 하단 바의
   새로고침 버튼이 수동 경로. `FSEvents`/`NSFilePresenter` 감시는 v1 스코프 밖.
4. **스캔이 main actor에서 동기 실행.** 상한(깊이 6 / 2000개 / 제외 디렉토리) 안의
   `FileManager` 워크 1회라 실측 범위에서는 즉시 끝나지만, 네트워크 볼륨이나 아주 큰
   트리에서는 잠깐 멈출 수 있다. 액터를 벗어나면 스코프 접근을 다른 스레드에서 유효하게
   만들어야 해서 v1에서는 단순함을 택했다.
5. **`.md` / `.markdown`만.** `.mdown`, `.mkd` 등은 스캔에서 제외.
6. **파일 내용 변경 감지 없음.** 이미 연 문서의 텍스트는 메모리에 유지된다
   (`WorkspaceStore.reload(_:)`가 있지만 아직 UI에 노출하지 않았다 — 필요해지면
   행 컨텍스트 메뉴에 붙이면 된다).
7. **macOS GUI 자체 검증 미수행** (§5.1의 권한 제약). 폴더 선택 패널 → 목록 → 클릭 →
   렌더링 → 닫기의 **화면상** 확인은 `swift-boundary-qa`가 UI 테스트 타겟이나 권한 있는
   환경에서 수행해야 한다. 특히 확인 요청 항목:
   - macOS `NSOpenPanel`이 실제로 뜨고 선택 결과가 목록에 반영되는지
   - iOS 폴더 피커 시트가 `.folder` 모드로 뜨는지 (시뮬레이터 "On My iPhone"에 폴더 필요)
   - iPhone compact에서 파일 행 탭 → `compactColumn = .detail` 전환이 실제로 일어나는지
   - 파일 섹션이 붙은 상태에서 아웃라인 선택/스크롤 회귀가 없는지
   - 하단 바 32pt가 compact iPhone 사이드바 화면에서 안전 영역과 충돌하지 않는지
