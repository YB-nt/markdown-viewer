# 61_qa_report — 다중 창 열린-문서 상태 분리 (`DocumentSession`) 검증

- 대상: `main` HEAD `9dcc05a` (`bcff8f2` 분리 + `9dcc05a` 프로브/요약)
- 입력: `_workspace/59_input.md` / 요약: `_workspace/60_app_summary.md`
- 검증자: `swift-boundary-qa`. 작업 트리 상태: `.gitignore`만 수정됨(무관), 소스 clean.

---

## 통과

### 1. 빌드 4종 — 전부 성공, `error:` 0건

실제 실행 로그(오늘, `xcodegen generate` 이후):

| 대상 | 결과 라인 | `error:` |
|---|---|---|
| `MarkdownViewer_iOS` / `iPhone 17` | `** BUILD SUCCEEDED **` | 0 |
| `MarkdownViewer_iOS` / `iPad Pro 13-inch (M5)` | `** BUILD SUCCEEDED **` | 0 |
| `MarkdownViewer_macOS` / `platform=macOS` | `** BUILD SUCCEEDED **` | 0 |
| `swift build --package-path MarkdownViewerCore` | `Build complete! (0.13s)` | 0 |

경고는 iPhone/macOS 로그의 `appintentsmetadataprocessor[…] warning: Metadata extraction
skipped. No AppIntents.framework dependency found.` 하나뿐 — 기존부터 있던 무관 경고.
iPad 로그에는 경고조차 없다: 같은 스킴·같은 `iphonesimulator` SDK·같은 arm64라
iPhone 빌드 산출물을 그대로 재사용해 컴파일 단계가 no-op였기 때문(정상). 즉 iPad
빌드는 "iPhone과 동일 산출물이 유효함" 이상을 증명하지는 않지만, 실패 신호도 없다.

`DocumentSession.swift`가 실제로 두 타깃에 들어갔는지: `project.pbxproj`에 6회 등장
(파일 참조 1 + 그룹 1 + iOS/macOS 타깃별 build file/build phase). `project.yml`은
`bcff8f2^..HEAD` 구간에서 **무변경** — `sources: [- path: MarkdownViewer]` 디렉터리
글롭이 새 파일을 그대로 잡았다.

### 2. 분리 정합성

**위치·import·격리** — `MarkdownViewer/Workspace/DocumentSession.swift`,
`import Foundation` / `import Observation` 뿐. `@MainActor @Observable final class`.
`Workspace/` 디렉터리 전체가 Foundation(+Observation)만 import한다.
레이어 규칙 재확인: `MarkdownViewerCore/Sources/`에 `import SwiftUI|UIKit|AppKit` 0건,
`MarkdownViewer/`에 `import Markdown` 0건.

**표대로의 분리 — 잔재 0**

- `WorkspaceStore.swift`에서 `openDocuments`/`activeDocumentID`/`open`/`close`/`reload`/
  `activateHostDocument`/`activeText`/`activeName`/`isOpen`/`closeAllDocuments`/`OpenDocument`
  의 **코드** 출현 0건. 매칭된 3줄(`:17`, `:22`, `:59`)은 전부 다른 타입을 가리키는
  doc 주석 텍스트.
- `DocumentSession.swift`에 `root`/`files`/`adopt`/`rescan`/`isTruncated`/`bookmark`/
  `WorkspaceScanner`/`WorkspaceRootAccess`의 **코드** 출현 0건. 매칭 4줄 전부 주석.
- 앱 전역 소비처에 `workspace.open(` / `workspace.activeText` 류 **stale 참조 0건**
  (`MarkdownViewer/` + `_workspace/43_harness/` 전수 grep).

**소유·주입 방식** — `ContentView.swift:48` `@State private var session = DocumentSession()`.
`MarkdownViewerApp.swift`에는 `session`/`DocumentSession` 언급 0 — `@State workspace`와
`.environment(workspace)`만 있다. 두 소비자에 **파라미터로** 전달:
`ContentView.swift:147` `OpenDocumentTabBar(session: session, …)`,
`ContentView.swift:403` `WorkspaceFilesSection(workspace: workspace, session: session, …)`.
`ContentView` 하위 `.environment(session)` 주입도 없어, 조상 주입에 가려질 여지가 없다.

**동작 무변경(이동만 됐는지)** — `bcff8f2^:WorkspaceStore.swift`의 해당 멤버 본문과
현재 `DocumentSession.swift`의 본문을 주석·공백 제거 후 토큰 비교한 결과 **전부 동일**:

```
func open( -> IDENTICAL          func closeAllDocuments( -> IDENTICAL
func reload( -> IDENTICAL        func activateHostDocument( -> IDENTICAL
func close( -> IDENTICAL         func isOpen( -> IDENTICAL
var activeText -> IDENTICAL      var activeName -> IDENTICAL
```

따라서 `close`의 이웃 폴백(`openDocuments[min(index, count-1)]`), `open`의 재활성화
무중복(`isOpen`이면 `activeDocumentID`만 갱신하고 return), `activateHostDocument`의
`activeDocumentID = nil` 시맨틱은 이동 과정에서 바뀌지 않았다. 프로브 실행으로도
재확인(아래 §6).

### 3. `closeWorkspace` 경로

`WorkspaceStore.closeWorkspace()`(`:197-205`)는 이제 `access.relinquish` / `access=nil` /
`root=nil` / `files=[]` / `isTruncated=false` / `lastError=nil` / 북마크 삭제만 한다 —
`closeAllDocuments()` 호출 **제거 확인**. 그 자리를 `ContentView.swift:275-277`이 대신한다:

```swift
.onChange(of: workspace.hasWorkspace) { _, hasWorkspace in
    if !hasWorkspace { session.closeAllDocuments() }
}
```

`hasWorkspace`는 `root != nil`(`WorkspaceStore.swift:123`)의 computed property이고
`root`가 `@Observable` 추적 저장소라 `onChange(of:)`가 정상 관측한다.

논리 확인 — `adopt`로 폴더를 **교체**하는 경로: `adopt(_:)`(`:166`)는 `root`를 A→B로
덮어쓸 뿐 nil을 거치지 않으므로 `hasWorkspace`는 `true → true`, 값이 변하지 않아
`onChange`가 **아예 발화하지 않는다** → 열린 문서 유지. 종전(`closeWorkspace`만
`closeAllDocuments`를 부르던 구조)과 동일. 새 폴더를 처음 여는 경로는 `false → true`라
새 값이 true이므로 조건에 걸리지 않는다. 조건이 "새 값 false"인 것이 맞다.

### 4. `lastError` 이원화

- `DocumentSession.lastError`(`:76`): `open`/`reload` 실패에서만 세팅(`:132`, `:144`),
  성공 시 nil로 클리어. 다른 곳에서 쓰지 않음.
- `WorkspaceStore.lastError`(`:93`): `restoreIfNeeded`의 transient 복원 실패(`:157`)와
  `adopt`의 북마크 기록 실패(`:181`)에서만. 파일 open/reload 경로 없음.
- `WorkspaceFilesSection`(`WorkspaceSidebar.swift:119-124`)이 **둘 다 별도 `note` 행**으로
  그린다 — `workspace.lastError` 먼저, `session.lastError` 다음. `else`도, 병합도,
  우선순위 단일화도 없어 한쪽이 다른 쪽을 가릴 수 없다. 주석(`:111-118`)도 그 이유를
  명시. 요구사항대로.

### 5. F-1 잔재 "방어적 유지" 근거 — 소스상 성립

- **`session.open`에 넘어가는 URL이 이미 걸러진다** — 앱 타깃의 `session.open(` 호출은
  두 곳뿐: `WorkspaceSidebar.swift:95`(`ForEach(listedFiles)` 안 → `:63-66`에서
  `workspaceIdentity`로 호스트 제거 완료)와 `OpenDocumentTabBar.swift:264`(`tabs`의
  `others`에서 온 항목 → `:126`에서 같은 규칙으로 호스트 제거 완료). 즉 **여는 시점에는**
  호스트가 목록에 못 들어간다 — 주석 `:100-104`의 서술과 일치.
- **살아남은 경로도 성립** — `hostDocumentURL`은 `MarkdownViewerApp.swift:18`의
  `file.fileURL`에서 오고, 2026-08-26에 복원된 iOS 자체 Rename이 live 창의 그 값을
  바꾼다. `WorkspaceStore.rescan()`(`:211-220`)은 사라진 파일을 **의도적으로 안 쫓아내므로**
  `openDocuments`에 남아 있는 항목과 rename 후 호스트 identity가 같아질 수 있다.
  억지스럽지만 앱 내부에서 도달 가능하고, 비용은 비교 1회. `activeTabID` 보정(`:147-151`)도
  같은 경로를 공유하므로 함께 유지하는 것이 일관적이다. **판단 타당.**
- **주석 갱신 확인** — `OpenDocumentTabBar`의 `tabs`(`:89-122`)와 `activeTabID`(`:134-146`)
  주석이 "주 경로는 분리로 사라졌고 이건 방어, 남은 경로는 이것"으로 전면 재작성됨.
  클래스 doc(`:18-20`), `session`/`hostDocumentURL` 프로퍼티 주석(`:57-68`),
  `URL.workspaceIdentity` doc(`WorkspaceStore.swift:20-22`)도 갱신됨. 남은 "shared list"
  표현(`:94-96`)은 **과거형 서술**("used to be app-wide… was already dropping")이라
  잔재가 아니라 이력 기록으로 읽힌다.

### 6. 하네스 프로브 — 갱신된 소스로 실제 컴파일·실행, 32/32 PASS

README의 swiftc 명령에 `MarkdownViewer/Workspace/DocumentSession.swift`가 추가돼 있고,
그 명령을 그대로 실행해 **컴파일 성공(exit 0), 실행 exit 0, `ALL PASS`**. `PASS` 라인
32개 = `main.swift`의 `check(` 호출 32개(33번째는 함수 정의). 분리 관련 어서션 발췌:

```
PASS  re-open switches, no duplicate
PASS  close falls back to neighbour (Guide.md)
PASS  closing the last one falls back to the host document
PASS  host document reachable while a file stays open
PASS  a second window starts with nothing open
PASS  failure is reported (Couldn't open does-not-exist.md.)
PASS  closing the workspace clears the folder
PASS  each window then drops what it opened out of that folder
```

즉 `close` 이웃 폴백 / `open` 무중복 재활성화 / `activateHostDocument`의 nil 시맨틱 /
`DocumentSession.lastError` 세팅 / `closeWorkspace`가 폴더만 지운다는 것이 **실행으로**
확인된다. (어서션 6의 강도에 대한 유보는 아래 F-2 참조.)

### 7. 회귀 없음 (코드 수준)

- **탭 스트립 불변식 유지** — `body`가 `items.count > 1`일 때만 그림(`:155`), 호스트 탭은
  `item.id == nil`이라 ✕ 버튼 분기(`:224`)에 안 걸림, 활성 판정은 `activeTabID == item.id`
  한 비교, `activate`가 `open`/`activateHostDocument`로만 상태를 바꿈. 전부 이전과 동일한
  구조에 참조처만 `workspace` → `session`.
- **사이드바 불변식 유지** — 호스트 핀 행은 `hostDocumentURL != nil`일 때만, 그 행의
  `close: nil`, `isActive: session.activeDocumentID == nil`. 파일 행의 아이콘/활성/닫기가
  전부 같은 프로퍼티를 세션에서 읽을 뿐. `listedFiles`의 `workspaceIdentity` 호스트 필터
  그대로. `WorkspaceSidebarFooter`는 `workspace`만 받음(세션 불필요) — 맞는 분리.
- **`renderedText`** = `session.activeText ?? document.text`(`ContentView.swift:283`) —
  종전 `workspace.activeText ?? document.text`와 표현식 동형, `activeText` 본문 동일.
- **`restoreIfNeeded()`는 계속 `workspace`**(`ContentView.swift:254`), `didRestore` 창-간
  가드도 `WorkspaceStore`에 그대로.
- **레이어/프로젝트 동기화** — Core 무변경, `project.yml` 무변경, 새 파일은 글롭이 흡수.

---

## 실패 (수정 필요)

두 건 모두 **동작 결함이 아니라 문서/주장 정합성 결함**이다. 빌드·런타임 영향 없음.
그러나 둘 다 "다음에 이 코드를 읽는 사람을 반대 방향으로 이끄는" 종류라 남긴다.

### F-1 (경미) — `MarkdownViewerApp.swift:5-13`의 주석이 이번 분리와 정면으로 모순

`@State private var workspace = WorkspaceStore()` 위 doc 주석:

```
/// A registered folder is a property of the app, not of whichever file the
/// user happened to open — so it lives here rather than in `ContentView`,
/// where each `DocumentGroup` scene would otherwise get its own copy, its own
/// security-scoped access on the same URL, and its own idea of which files
/// are open.
```

마지막 절 **"its own idea of which files are open"**을 `ContentView` 소유의 *단점*으로
열거하고 있는데, 그것이 바로 이번 유닛이 `DocumentSession`으로 **의도적으로 만든
성질**이다(`DocumentSession.swift:34-39`, `ContentView.swift:33-47`이 정반대로 설명).
`bcff8f2`가 `WorkspaceStore`/`DocumentSession`/`ContentView`/`OpenDocumentTabBar`/
`WorkspaceSidebar` 주석은 전부 갱신했는데 이 파일만 빠졌다.

**수정**: 해당 절을 폴더 고유의 근거만 남기도록 축소. 예 —
`…so it lives here rather than in ContentView, where each DocumentGroup scene would
otherwise get its own copy of the folder and its own security-scoped access on the same
URL. Which documents a window has *open* is deliberately per-scene and lives in
DocumentSession.` (`store's init is nonisolated…` 이후 문장은 그대로 유효.)

### F-2 (경미) — 프로브 §"a second window starts with nothing open"이 요약이 주장하는 만큼을 증명하지 못함

`_workspace/60_app_summary.md`는 이 어서션을 "`session.open(...)` 후에도
`other.openDocuments.isEmpty`"로 소개하지만, `43_harness/main.swift:86-88`의 실제 순서는

```swift
let other = DocumentSession()          // ← session 조작이 모두 끝난 뒤 생성
check("a second window starts with nothing open",
      other.openDocuments.isEmpty && other.activeDocumentID == nil)
```

즉 **갓 만든 인스턴스가 비어 있다**만 확인한다. 이건 `openDocuments`가 `static`으로
바뀌는 실수는 잡지만, F-1의 실제 원인(인스턴스가 앱에 하나뿐이었던 것)도, 이번 수정의
실제 보증(`ContentView`의 `@State`가 씬당 1개를 만든다)도 검사하지 못한다 — 분리 이전
코드로도 `WorkspaceStore()`를 두 개 만들면 똑같이 통과한다.

요약 본문의 "F-1의 근본이 **타입 수준에서** 불가능해졌음"이라는 표현 자체는 정확하고,
미검증 절에 SwiftUI 런타임 미확인이 명시돼 있어 은폐는 아니다. 그러나 요약의 괄호 서술은
프로브가 하지 않는 일을 한다고 읽힌다.

**수정(택1)**:
1. 프로브를 강화 — `other`를 `session.open` **이전**에 만들어 두고, `session`의
   open/close를 전부 돌린 **뒤** `other.openDocuments.isEmpty && other.activeText == nil`
   을 확인. 한 줄 이동으로 "한 세션의 조작이 다른 세션에 무영향"을 실제로 검사하게 된다.
2. 또는 `60_app_summary.md`의 괄호 서술을 실제 어서션에 맞게 정정
   ("새 세션은 다른 세션의 상태를 물려받지 않는다 — 인스턴스 단위 저장임을 확인").

부수 사항(같은 파일): `_workspace/43_harness/README.md:45`가 `## 2026-08-27 실행 결과:
30/30 PASS`로 남아 있다. `9dcc05a`가 swiftc 명령은 갱신했지만 이 결과 라인은 안 고쳤고,
현재 실제 출력은 **32/32**다. → `32/32 PASS (2026-08-29, DocumentSession 분리 반영)`으로 갱신.

---

## 관찰 (수정 불필요, 다만 요약의 "동작·화면 변화 0" 주장은 과했음)

### O-1 — iPhone에서 "문서 브라우저로 나갔다 다른 문서를 여는" 왕복의 동작이 **바뀐다** (개선 방향)

요약 §"단일 창 무변화 논증"은 "iPhone은 씬 1개라 실질 변화 0"이라고 쓰지만, iOS에서
`DocumentGroup`의 콘텐츠 뷰는 브라우저로 back 하면 해체되고 다음 문서를 열 때 새로
만들어진다. 따라서 `@State session`도 그때 버려진다.

- **분리 전**: `openDocuments`/`activeDocumentID`가 앱 전역이라 왕복 후에도 살아 있었고,
  브라우저에서 **다른** 문서 Y를 열어도 `renderedText = workspace.activeText ?? document.text`
  의 첫 항이 여전히 non-nil이라 **Y가 아니라 직전 워크스페이스 파일이 렌더**됐다.
- **분리 후**: 세션이 새로 생겨 `activeText == nil` → Y가 제대로 렌더된다.

즉 이건 **회귀가 아니라 조용히 고쳐진 버그**이고 브라우저 탭 시맨틱("창을 닫으면 탭이
사라진다")과도 일치한다. 다만 "변화 0"은 아니므로, 요약/`CLAUDE.md`에 기록한다면
"iPhone 왕복 시 열린 목록이 초기화되며, 이는 이전의 잘못된 렌더 대상 유지를 함께
없앤다"로 적는 편이 정확하다. 화면 확인은 못 했으므로 아래 미검증에도 같이 올린다.

### O-2 — `DocumentSession.reload(_:)`은 호출자 0 (분리 이전부터 dead)

앱 타깃에도 프로브에도 `.reload(` 호출이 없다. `bcff8f2^` 시점에도 `workspace.reload(`
호출은 0건이었으므로 **이번 분리가 만든 dead code가 아니다**. 사이드바 푸터의 Rescan은
`workspace.rescan()`(폴더 목록)만 갱신하고 이미 열린 문서의 텍스트는 다시 읽지 않는다 —
기존 설계 그대로. `activeName`처럼 프로브가 쓰는 것도 아니라 `activeName`보다 근거가
약하니, 다음 유닛에서 Rescan에 연결하든지 제거하든지 결정하면 된다. 이번 범위 밖.

### O-3 — `closeWorkspace()` 직후 같은 런루프에서 `adopt()`가 불리면 세션이 안 비워진다

`onChange`는 렌더 사이 값 비교라 `root`가 nil을 거쳐도 한 턴 안에서 A→nil→B면
`hasWorkspace`가 관측 가능하게 false가 되지 않는다. 현재 UI에는 그 경로가 없다
(푸터의 Close와 Change Folder는 별개 버튼이고, `adopt`는 `closeWorkspace`를 부르지 않음).
경로가 생긴다면 `closeAllDocuments()`를 명시 호출해야 한다는 점만 기록해 둔다.

---

## 미검증 (환경 제약)

- **다중 창/다중 씬 실제 화면** — 이 환경에는 창 서버가 없어(`44_qa_report.md` M-1/M-2와
  동일: 화면 캡처가 검은 프레임, AX가 0 windows) 두 창을 나란히 띄워 "창 B에서 열어도
  창 A가 그대로"를 눈으로 확인할 수 없다. 타입 수준 독립성은 프로브로, 배선(씬당 `@State`)
  은 코드 리뷰로만 확인했다.
- **`.onChange(of: workspace.hasWorkspace)`의 런타임 도달** — 워크스페이스를 닫았을 때
  각 창의 `ContentView`가 실제로 발화하는지(특히 백그라운드/최소화된 macOS 창, iPad의
  두 번째 씬)는 화면 없이는 확인 불가. 코드상 `@Observable` 추적은 성립한다.
- **O-1의 iPhone 왕복 실측** — 문서 브라우저를 실제로 왕복하며 세션이 초기화되는지는
  시뮬레이터 GUI 구동이 필요해 이번 라운드에서 돌리지 않았다. 코드 근거만 제시했다.
- **iPad 2씬에서 한 씬의 `closeWorkspace()` 후 다른 씬 문서가 닫히는 타이밍/애니메이션.**
- **macOS GUI 클릭(`NSOpenPanel` 경로 포함)과 실제 VoiceOver 주행** — 기존 한계 그대로.
- **iPad 빌드의 독립성** — 위 §1대로 iPhone 산출물 재사용으로 컴파일이 no-op였다.
  "iPad 전용 코드 경로가 새로 컴파일됐다"는 주장은 이 로그로 하지 못한다(단일 타깃·단일
  SDK라 애초에 iPad 전용 컴파일 경로는 없다).
