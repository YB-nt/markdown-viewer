# 44_qa_report — 폴더 워크스페이스 열기 + .md 자유 열기/닫기

검증 대상: HEAD `df38360` (main), `_workspace/42_input.md` / `43_app_summary.md`
검증자: swift-boundary-qa (독립 재현 — 43 에이전트 산출물을 신뢰하지 않고 전부 재실행)

**총평: 병합 유지 권고.** 핵심 요구사항("행을 클릭하면 실제로 문서가 열린다")을
iPhone 17 시뮬레이터에서 XCUITest로 **실제 탭하여 렌더링까지 확인**했다. 제거된 Files
탭의 결함은 재발하지 않았다. 발견된 4건은 모두 경미하며 이번 기능의 동작을 막지 않는다.

---

## 통과

### 1. `xcodegen` ↔ 소스 트리 동기화 — PASS

`project.yml`은 이번 커밋에서 **변경되지 않았고, 변경할 필요도 없었다.**
`sources: - path: MarkdownViewer`가 디렉토리 전체를 가리키므로 신규 `Workspace/`
하위 디렉토리가 자동 포함된다. 직접 `xcodegen generate` 재실행 후 확인:

```
WorkspaceStore.swift        6 refs in project.pbxproj
WorkspaceScanner.swift      6
WorkspaceRootAccess.swift   6
WorkspaceSidebar.swift      6
OpenFolderButton.swift      6
```

(iOS/macOS 두 타겟 × 파일참조/빌드페이즈 = 6이 정상값.)

### 2. 빌드 — PASS (3개 destination 전부 직접 재실행)

| 명령 | 결과 |
|---|---|
| `swift build --package-path MarkdownViewerCore` | `Build complete! (1.40s)` |
| macOS, `CODE_SIGN_IDENTITY=- CODE_SIGN_STYLE=Manual DEVELOPMENT_TEAM=` | `** BUILD SUCCEEDED **` |
| iOS Simulator, iPhone 17 (표준 명령) | `** BUILD SUCCEEDED **` |
| iOS Simulator, iPad Pro 13-inch (M5) (표준 명령) | `** BUILD SUCCEEDED **` |

### 3. Core↔App 경계면 — PASS

- `git diff main~1 HEAD -- MarkdownViewerCore` → **0 라인.** Core 무변경 보고는 사실.
- 레이어 규칙: `MarkdownViewerCore/Sources/`에 `import SwiftUI|UIKit|AppKit` 없음.
  `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) 없음.
- 신규 `Workspace/` 3개 파일은 `Foundation`/`Observation`만 import — 앱 타겟 안에서도
  모델 레이어가 UI-독립을 유지한다(하네스가 이 3개를 그대로 컴파일할 수 있는 이유).
- 시그니처 대조 (양쪽 동시 읽기):
  - `MarkdownRenderer.render(_ markdown: String) -> [RenderBlock]`
    (`MarkdownRenderer.swift:12`) ↔ `ContentView.swift:270` `MarkdownRenderer.render(text)` ✓
  - `MarkdownOutline.extract(from markdown: String) -> [OutlineItem]`
    (`MarkdownOutline.swift:36`) ↔ `ContentView.swift:271` `MarkdownOutline.extract(from: text)` ✓
- `@Environment(WorkspaceStore.self)` 주입 누락 위험 없음 — `ContentView(`
  인스턴스화는 `MarkdownViewerApp.swift:18` 한 곳뿐이고 같은 자리에서
  `.environment(workspace)`가 붙는다. 프리뷰/테스트 인스턴스화 없음.

### 4. **클릭 → 실제 문서 열림 — PASS (코드 추적 + 실제 탭 양쪽)**

이번 검증의 핵심 항목. 두 방향으로 확인했다.

**(a) 코드 경로 추적 — no-op 구간 없음:**

```
WorkspaceSidebar.swift:84-86   WorkspaceRow(activate:) 클로저
                               → if workspace.open(file.url) { onOpen() }
WorkspaceStore.swift:198-215   open(_:) — String(contentsOf:)로 실제 디스크 읽기
                               → openDocuments.append(...) + activeDocumentID = url
WorkspaceStore.swift:99-102    activeText — activeDocumentID로 텍스트 조회
ContentView.swift:219-221      renderedText = workspace.activeText ?? document.text
ContentView.swift:212-214      .onChange(of: renderedText) { reload(newText) }
ContentView.swift:269-274      reload(_:) — blocks = MarkdownRenderer.render(text)
ContentView.swift:128          MarkdownDocumentView(blocks: blocks)
```

끊긴 곳이 없다. 제거된 Files 탭에는 이 사슬 자체가 없었다(행이 아무 함수도 호출하지
않았음). `onOpen()`은 `ContentView.swift:368`에서 `compactColumn = .detail`로,
compact iPhone에서 사이드바→문서 복귀까지 담당한다.

**(b) 실제 탭 — iPhone 17 시뮬레이터 XCUITest, 3개 테스트 전부 PASS**

QA 전용 임시 UI 테스트 타겟(`project.qa.yml` → `MarkdownViewerQA.xcodeproj`)을 만들어
구동했다. 폴더 피커를 우회하기 위해 앱 컨테이너 안에 워크스페이스 폴더를 심고
북마크를 `simctl spawn defaults write`로 주입 → `restoreIfNeeded()`가 복원하게 했다.
문서 브라우저는 별도 프로세스라 AX로 안 보이므로 좌표 탭으로, 앱 내부는 AX로 조작.

탭 **직후** detail pane의 AX 트리 (`AFTER TAP`):

```
StaticText  {{40.0, 126.0}, {53.7, 14.3}}   'Alpha.md'                    ← breadcrumb
StaticText  {{24.0, 178.3}, {143.0, 38.3}}  'Live Alpha'                  ← H1
StaticText  {{24.0, 228.7}, {202.0, 18.0}}  'rendered from the workspace' ← 본문
StaticText  {{24.0, 272.7}, {151.3, 28.7}}  'Alpha Section'               ← H2
StaticText  {{24.0, 313.3}, {34.7, 18.0}}   'body'
```

파일 본문이 실제로 파싱·렌더링됐다. 사이드바 복원 상태도 확인:

```
Button {{0,116},{402,52}}  'Workspace'      ← 섹션 헤더 = 폴더명
Button {{0,168},{402,52}}  'Demo.md'  Selected   ← 고정된 호스트 문서 행
Button {{0,220},{402,52}}  'Alpha.md'
Button {{0,272},{402,52}}  'Beta.md'
Button {{0,324},{402,56.3}} 'Nested.md, docs'    ← 재귀 스캔 + 상대폴더 캡션
StaticText                  'Outline'            ← 워크스페이스 있을 때만 라벨
Button {{322,813},{22,22}}  'Refresh Files'
Button {{346,813},{22,22}}  'Change Workspace Folder'
Button {{370,813},{22,22}}  'Close Workspace'
```

### 5. 닫기 동작 — PASS (반쪽 구현 아님)

`Close Alpha.md` 탭 후 `AFTER CLOSE` 트리에서 `'rendered from the workspace'`가
**사라지고** 호스트 문서(Demo.md)의 아웃라인/본문이 돌아왔다
(`Markdown Viewer Demo`, `Introduction`, `Lists`, `Code`, `A Subheading`).
빈 detail pane 상태는 나타나지 않았다 — 설계대로 호스트 문서로 폴백.

상태 배열에서도 실제로 제거된다: `WorkspaceStore.close(_:)`
(`WorkspaceStore.swift:234-244`)가 `openDocuments.remove(at:)`를 하고,
활성 문서였으면 이웃 → 마지막이면 `nil`로 폴백. 하네스의
`close removes the row` / `close falls back to neighbour` 항목이 이를 재현한다.
UI만 숨기는 구현이 아니다.

닫기 버튼 상태도 AX로 확인 — 열린 행만 활성:

```
Alpha 열림:  Button {{368,237},{18,18}} 'Close Alpha.md' Selected   ← 활성 Button
Beta 닫힘:   Image  {{368,289},{18,18}} 'Close' Disabled            ← 비활성 Image로 강등
```

### 6. 여러 개 동시 열기 + 전환 — PASS

`SwitchUITests`: Alpha 열기 → Beta 열기 → 둘 다 목록에 남은 상태에서 Alpha 행 재탭
→ `rendered from the workspace` 재등장, `beta body` 사라짐. 요구사항
"여러 개 동시에 열어두고 전환"이 실기기 조작으로 충족됨.

### 7. 보안 스코프 페어링 — PASS

- `WorkspaceRootAccess`가 `start...()`가 **true를 반환한 경우에만**
  `relinquish()`에서 `stop`을 호출하고 플래그를 내린다 → 불균형 `stop` 불가
  (`WorkspaceRootAccess.swift:51-55`).
- 중복 호출 안전: `relinquish()` 3회 연속 호출 테스트 통과(크래시/불균형 없음).
- 이중 `start` 방지 지점 3개 모두 확인:
  - `restoreIfNeeded()`의 `didRestore` 가드 — 창이 여러 개여도 1회
    (`WorkspaceStore.swift:122-124`)
  - `adopt()`가 새 access를 만들기 **전에** 이전 것을 `relinquish()`
    (`WorkspaceStore.swift:142-143`) → "폴더 변경"도 같은 경로
  - `closeWorkspace()`가 `relinquish()` 후 `nil` 대입 (`:165-174`)
- `deinit` 미사용은 의도된 설계이며 문서화돼 있음(Swift 6 `nonisolated deinit` 제약).
  유일한 누수 경로는 프로세스 종료 시점이고, 그건 커널이 회수한다.
- 순서 규칙 준수: `adopt()`가 **접근을 먼저 잡고** 북마크를 쓴다
  (`:147-158`) — iOS에서 스코프 미시작 URL의 북마크가 못 쓰게 되는 문제를 피하는 순서.

### 8. 재귀 스캔 상한 — PASS (별도 하네스로 실측, 43 하네스는 이 부분을 안 건드림)

43 하네스는 2단계 중첩/`node_modules` 1개만 다뤄서 상한을 전혀 검증하지 않는다.
QA가 별도 하네스를 작성해 실측했다:

| 항목 | 결과 |
|---|---|
| 제외 디렉토리 **12개 전부** (`.git`,`.svn`,`.hg`,`node_modules`,`Pods`,`Carthage`,`vendor`,`.build`,`build`,`DerivedData`,`.swiftpm`,`.venv`,`venv`,`__pycache__`) 각각에 `.md`를 묻고 스캔 | `["keep.md"]` — 전부 스킵 ✓ |
| `maxFiles` — 2025개 생성 | `files.count == 2000` 정확히 일치, `isTruncated == true` ✓ |
| 확장자 — `.md`/`.markdown` 대소문자 무관, `.mdown`/`.mkd`/`.txt` 제외 | 문서화된 대로 ✓ |
| 깊이 제한 실제 동작 | **동작하나 상수와 1 차이** → 아래 F-1 |

### 9. `43_harness` 재현 — PASS (30/30)

하네스가 스텁을 쓰지 않고 `WorkspaceScanner`/`WorkspaceRootAccess`/`WorkspaceStore`
**실제 소스 3개를 그대로 `swiftc`로 컴파일**하는 것을 소스에서 확인한 뒤 재실행했다.
독립 재현 결과 `ALL PASS`, exit 0 — 30개 항목 전부 보고대로.

### 10. 실행 시 크래시 없음 + `restoreIfNeeded()` 실제 실행 증명 — PASS

macOS 앱(ad-hoc 서명)을 실제로 실행해 확인. GUI를 못 보므로
**UserDefaults 부작용으로 코드 경로 실행을 관찰**했다:

| 조건 | `workspace.rootBookmark` 키 |
|---|---|
| 심어두고 **앱 미실행** 12초 | 남아 있음 (자연 소멸 아님을 입증하는 대조군) |
| 심어두고 **앱 실행 후 종료** | **삭제됨** |

즉 `restoreIfNeeded()` → `WorkspaceBookmark.resolve` → catch → `removeObject`가
실제 앱 프로세스의 실행 경로에서 돈다. 두 실행 모두 크래시 리포트 없음
(`~/Library/Logs/DiagnosticReports/`), RSS 50~102MB로 정상 UI 프로세스.

---

## 실패 (수정 필요)

모두 경미 — 병합을 되돌릴 사유는 없다. F-1만 1줄 수정 권고, 나머지는 판단 필요.

### F-1. `maxDepth = 6`인데 실제로는 5단계까지만 스캔된다 (off-by-one)

`MarkdownViewer/Workspace/WorkspaceScanner.swift:91`

```swift
if excludedDirectories.contains(url.lastPathComponent) || walker.level >= maxDepth {
```

**실측** (루트 아래 `L1/…/L10`을 만들고 각 단계에 `d<n>.md`를 둠):

```
depth scan -> ["d0.md", "d1.md", "d2.md", "d3.md", "d4.md", "d5.md"]
deepest level reached = 5  (maxDepth = 6)
```

`FileManager.DirectoryEnumerator.level`은 루트 직속 항목이 1이므로, `L6`(level 6)에서
`>= 6`이 참이 되어 `skipDescendants()` — `L6/d6.md`가 누락된다. 문서 주석은
"Directory levels below the root to descend. 6"라고 6단계를 약속한다.

**수정 (택1):**
- 의도대로 6단계를 원하면 `walker.level > maxDepth`로 변경
- 현 동작이 맞다면 상수를 `maxDepth = 5`로 하거나 주석을 "5 levels" 로 정정

영향: 6단계 이상 중첩된 docs 트리의 최심부 파일이 목록에 안 나온다. 흔하진 않지만
"찾으러 온 걸 안 보여주는 목록"이라는 이 기능의 실패 모드와 같은 종류다.

### F-2. macOS 평범한-북마크 폴백은 **영원히 resolve되지 않는다** (죽은 폴백)

`MarkdownViewer/Workspace/WorkspaceRootAccess.swift:78-91` vs `:108-111`

생성은 `.withSecurityScope` 실패 시 옵션 없는 북마크로 폴백하지만, 해석은 macOS에서
**항상** `.withSecurityScope`를 요구한다:

```swift
// 생성 (:85-90)  실패 시 → options: []
// 해석 (:109)    let options: URL.BookmarkResolutionOptions = [.withSecurityScope, .withoutUI]
```

스코프 없이 만든 북마크를 `.withSecurityScope`로 해석하면 throw → `restoreIfNeeded()`의
catch가 북마크를 지운다 → 폴백이 발동한 순간 **워크스페이스는 영구히 복원 불가**.
"이 코드가 나중에 샌드박스를 켜도 그대로 동작한다"는 주석의 의도와 어긋난다.

오늘은 발동하지 않는다 — 비샌드박스 프로세스에서 `.withSecurityScope` 생성이
성공함을 실측했다(848바이트 생성 성공). 즉 **잠복 결함**이다.

**수정:** 폴백으로 만든 북마크에 표식을 남기고 해석 시 같은 옵션을 쓰거나,
해석을 `.withSecurityScope` 실패 → 옵션 없이 재시도로 2단계화.

### F-3. 일시적 실패에도 북마크를 조용히 영구 삭제한다

`MarkdownViewer/Workspace/WorkspaceStore.swift:131-134`

```swift
} catch {
    // A folder that has been moved, deleted, or (on iOS) had its grant revoked.
    defaults.removeObject(forKey: Self.bookmarkKey)
}
```

주석은 **영구적** 실패만 상정하지만 `catch`는 **모든** 실패를 잡는다. 해석 옵션에
`.withoutUI`가 있어(`WorkspaceRootAccess.swift:109`) 볼륨 마운트 프롬프트가 억제되므로,
**워크스페이스가 외장/네트워크 볼륨에 있고 실행 시점에 마운트 전이면** throw →
사용자는 폴더를 영구히 잃고 다시 골라야 한다. `lastError`도 설정하지 않아 **무고지**다.

§10에서 관찰한 삭제가 정확히 이 경로다(그 케이스는 타 프로세스가 만든 스코프 북마크라
해석 실패가 정상이었지만, 삭제 동작은 동일하다).

**수정:** 삭제 전 에러 구분(`NSFileReadNoSuchFileError`류만 삭제), 또는 북마크는
남기고 `lastError`로 "이번 실행에서 워크스페이스를 열 수 없었다"를 알리기.

### F-4. 열린 행의 접근성 프레임이 402x52 → 346x14.3으로 축소 (AX 한정, 터치는 정상)

`MarkdownViewer/Views/WorkspaceSidebar.swift:196-212`

```
row band while closed: (0.0, 220.0, 402.0, 52.0)
row band while open:   (16.0, 239.0, 346.0, 14.33)
```

파일이 열리면 형제 닫기 `Button`이 활성화되면서 행 버튼의 AX 프레임이 라벨 크기로
쪼그라든다. **실제 터치 영역은 멀쩡함을 별도로 확인했다** — 축소된 프레임 밖
(`y=226`, 라벨 밴드는 239~253)을 좌표 탭했더니 정상 활성화됐다. 따라서 이건
**VoiceOver/스위치 제어에 노출되는 요소 크기만의 문제**이고 44pt HIG 최소 타겟
미달로 보고되지만 손가락 조작에는 영향이 없다.

덧붙여 `close == nil`인 고정 호스트 행에도 `'Close Demo.md'` 요소가 (Disabled 상태로)
AX 트리에 남는다 — `.accessibilityHidden(!isOpen || close == nil)`
(`WorkspaceSidebar.swift:211`)이 의도한 제거가 이뤄지지 않았다. `Disabled`라 활성화는
불가능하므로 기능 영향 없음.

**수정 (선택):** 닫기 버튼을 `.overlay`로 빼거나 행 전체에
`.accessibilityElement(children: .combine)`을 적용해 행을 단일 요소로 노출.

---

## 미검증 (환경 제약)

**"실패"가 아니다** — 아래 항목은 이 headless 세션에서 관찰 수단 자체가 없다.

### M-1. macOS GUI 전 구간 (폴더 선택 패널 → 목록 → 클릭 → 렌더링 → 닫기)

43 에이전트의 보고를 **직접 재현해서 확인**했다. 추측이 아니다:

- `screencapture -x` 결과 PNG를 픽셀 디코드 → 샘플 1050개 전부 `(0,0,0)`,
  distinct color = 1. 화면 녹화 권한 없음으로 완전 검정 프레임이 나온다.
- System Events는 `UI elements enabled` → `true`를 반환하지만, 실제 창 열거는
  MarkdownViewer/Finder 모두 **0개**. 즉 권한이 조용히 빈 값을 준다.
- macOS XCUITest는 과거 라운드에서도 `The test runner failed to initialize for UI
  testing`로 실패한 이력(`_workspace/32_qa_report.md:336`).

macOS는 코드 정합성 + 프로세스 생존/무크래시 + UserDefaults 부작용까지만 검증됨.
**iOS에서 동일 코드 경로(`WorkspaceStore`/`WorkspaceSidebar`는 플랫폼 분기가 없다)를
실제 조작으로 통과시켰으므로 위험은 낮지만, macOS 전용 분기인 `NSOpenPanel`
(`OpenFolderButton.swift:49-59`)은 어느 자동화로도 실행된 적이 없다.**

### M-2. iOS 폴더 피커 시트 (`UIDocumentPickerViewController(forOpeningContentTypes: [.folder], asCopy: false)`)

워크스페이스 등록을 북마크 주입으로 우회했기 때문에 피커 자체는 한 번도 안 떴다.
`OpenFolderButton.swift:71-104`의 `FolderPickerView`는 미실행 코드로 남아 있다.
(시뮬레이터 "On My iPhone"에 폴더를 만들어 피커로 고르는 조작은 out-of-process UI라
좌표 탭 의존도가 높아 안정적 재현이 어렵다.)

### M-3. 진짜 보안 스코프 URL의 복원 왕복 (iOS)

검증에 쓴 워크스페이스 루트는 **앱 컨테이너 내부**라 스코프가 필요 없었다
(`startAccessingSecurityScopedResource()`가 false를 반환하는 경로). 피커가 돌려주는
컨테이너 **밖** 스코프 URL이 재실행 후에도 복원되는지는 미검증.
M-2가 풀려야 검증 가능.

### M-4. 정식 팀 서명 macOS 빌드

오케스트레이터가 이미 확인한 대로 키체인 승인 팝업에서 무한 대기. 시도하지 않았다.
ad-hoc 서명은 컴파일·링크·번들 생성 경로가 동일하므로 코드 정합성 판단에는 충분하다.

### M-5. iPad regular-width에서 파일 섹션이 붙은 사이드바 레이아웃

iPad Pro 13-inch (M5) **빌드는 성공**했으나 조작 검증은 iPhone 17에서만 했다.
`RegularDetailChrome`/`columnVisibility` 회귀(31~34 라운드에서 비싸게 고친 부분)와
파일 섹션의 상호작용은 미측정.

### M-6. 하단 바 32pt와 compact iPhone 안전 영역 충돌 여부

AX 트리상 푸터 버튼은 `y=813`(높이 22, 화면 874pt)로 안전 영역 안에 들어와 보이지만,
홈 인디케이터와의 실제 겹침은 픽셀 측정을 하지 않았다.

---

## 재현 방법

```bash
# 1. 43 하네스 재현 (30/30)
#    → _workspace/43_harness/README.md 그대로

# 2. QA 추가 하네스 (깊이/개수/제외/확장자/스토어 엣지케이스)
#    scratchpad의 qa_main.swift를 WorkspaceScanner/RootAccess/Store와 함께 컴파일
swiftc -swift-version 6 -target arm64-apple-macos14.0 -parse-as-library \
  MarkdownViewer/Workspace/{WorkspaceScanner,WorkspaceRootAccess,WorkspaceStore}.swift \
  qa_main.swift -o /tmp/qaharness && /tmp/qaharness "$(mktemp -d)"

# 3. iOS 실조작 (XCUITest)
#    project.yml에 bundle.ui-testing 타겟을 덧붙인 project.qa.yml로 별도 프로젝트 생성
#    → build-for-testing → 앱 컨테이너에 워크스페이스 폴더 심기
#    → xcrun simctl spawn <UDID> defaults write <BID> workspace.rootBookmark -data <hex>
#    → test-without-building
#    문서 브라우저는 out-of-process이므로 좌표 탭(dx 0.189, dy 0.521), 앱 내부는 AX 조회
```

QA용 임시 산출물(`project.qa.yml`, `MarkdownViewerQA.xcodeproj`)은 검증 후 삭제하고
`xcodegen generate`로 정품 프로젝트를 재생성했다. **추적 파일 diff 0건** —
`git diff HEAD`가 비어 있음을 확인.
