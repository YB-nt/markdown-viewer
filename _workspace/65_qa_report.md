# 65 — QA Report: 워크스페이스 비영속화 + 디렉터리 실행 + 문서 내 텍스트 검색

날짜: 2026-09-02
담당: swift-boundary-qa
검증 대상: `6d64451` (Core) / `2fef01f` (App) / `491c4c5` (docs) — `main` HEAD `491c4c5`, 워킹트리 clean
입력: `_workspace/62_input.md`, `_workspace/63_core_summary.md`, `_workspace/64_app_summary.md`
기준 리포트: `_workspace/44_qa_report.md`, `_workspace/61_qa_report.md`
격리: 없음 (지시대로 메인 워킹트리에서 직접 검증)

---

## 요약

| 구분 | 개수 |
|------|------|
| **통과 (PASS)** | 34 |
| **실패 (FAIL)** | 1 (F-1, 저심각도 / 권고성) |
| **미검증 (M)** | 3 (M-1 ~ M-3) |

`64_app_summary.md`가 남긴 **미검증 6항목 중 4항목을 이번 라운드에서 실제 구동으로 해소**했다
(NSOpenPanel 폴더 피커, 콜드 스타트 entry-file 폴백, 하이라이트 대비 픽셀 측정,
그리고 iOS 검색 바의 compact 폭 레이아웃). 남은 3항목은 시뮬레이터 창에 합성 입력이
전달되지 않는 환경 제약 때문이며 "실패"가 아니다.

**병합 차단 사유 없음.** F-1은 기존 앱 관례와 일치하는 사안이라 오너/오케스트레이터의 판단
대상이지 회귀가 아니다.

---

## 1. 빌드 / 테스트

| 명령 | 결과 |
|------|------|
| `swift build --package-path MarkdownViewerCore` | ✅ 성공, 경고 0 |
| `swift test --package-path MarkdownViewerCore` | ✅ **68 tests, 0 failures** |
| `xcodegen generate` | ✅ `Created project at …/MarkdownViewer.xcodeproj` |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | ✅ `** BUILD SUCCEEDED **` |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | ✅ `** BUILD SUCCEEDED **` |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | ✅ `** BUILD SUCCEEDED **` |

3개 플랫폼 전체 빌드 로그에서 `warning:` **0건**. `64_app_summary.md`의 빌드 주장 재현 완료.

### Core 테스트 68건 내역 (파일별 실측)

| 파일 | `func test` 개수 |
|------|------|
| `HeadingIndexParityTests.swift` | 6 |
| `MarkdownOutlineTests.swift` | 7 |
| `MarkdownTextSearchTests.swift` | **22 (신규)** |
| `RenderTreeTests.swift` | 33 |
| 합계 | **68** |

`63_core_summary.md`가 주장한 "기존 46 + 신규 22 = 68"과 정확히 일치.

### 로직 하네스 (창 없이 실제 실행)

| 하네스 | 결과 |
|--------|------|
| `_workspace/43_harness/` (워크스페이스 · 비영속 · 디렉터리 라우팅) | ✅ **40/40 PASS**, `ALL PASS` |
| `_workspace/64_harness/` (검색 상태) | ✅ **39/39 PASS**, `ALL PASS` |

두 하네스 모두 **벤더링 사본이 아니라 실제 앱 소스를 컴파일**하는 것을 확인했다
(`43_harness`는 `swiftc`에 `MarkdownViewer/Workspace/*.swift`를 직접 넣고,
`64_harness/run.sh`는 실행할 때마다 `MarkdownViewer/Search/DocumentSearchState.swift`를 복사한다).
따라서 하네스가 통과했다는 것은 실제 출하 코드가 통과했다는 뜻이다.

`43_harness` §4가 실제로 **비영속 방향으로 뒤집혀 있음**을 어서션 문구로 확인:
`adopt writes nothing to UserDefaults` / `a fresh store starts with no workspace` /
`a legacy bookmark is deleted, not resolved` / `the purge is idempotent`.

---

## 2. 경계면 정합성 (Core ↔ App 양쪽 동시 읽기)

### 2.1 `MarkdownTextSearch` 시그니처 대조 — ✅ 일치

`63_core_summary.md` 명세 ↔ `MarkdownViewerCore/Sources/MarkdownViewerCore/MarkdownTextSearch.swift`
실물을 필드명·타입·기본값까지 대조했다. **차이 없음.**

| 명세 | 실물 (파일:라인) | 판정 |
|------|------------------|------|
| `public struct MarkdownSearchMatch: Equatable, Hashable, Sendable` | `MarkdownTextSearch.swift:13` — 동일 3개 프로토콜 | ✅ |
| `headingIndex: Int?` | `:23` | ✅ |
| `lineNumber: Int` | `:25` | ✅ |
| `matchRange: Range<Int>` | `:29` | ✅ |
| `lineText: String` | `:32` | ✅ |
| `public init(headingIndex:lineNumber:matchRange:lineText:)` | `:34` — 인자 순서 동일 | ✅ |
| `public enum MarkdownTextSearch` | `:47` | ✅ |
| `static func matches(in:query:caseSensitive:) -> [MarkdownSearchMatch]`, `caseSensitive` 기본값 `false` | `:62-66` | ✅ |

**`62_input.md`가 적었던 `columnRange`는 실물에 존재하지 않는다** — Core 요약이 밝힌 대로
`matchRange`로 확정됐고, App도 그 이름을 쓰지 않으므로 불일치가 아니다(2.2 참조).

### 2.2 App이 실제로 호출하는 Core API — ✅ 전부 실존, `matchRange` 미사용 확인

| App 호출부 | Core 심볼 | 판정 |
|-----------|-----------|------|
| `Search/DocumentSearchState.swift:141` `MarkdownTextSearch.matches(in: text, query: query)` | 실존, `caseSensitive` 생략 → 기본값 `false` | ✅ |
| `DocumentSearchState.swift:77` `currentMatch?.headingIndex` | 실존 `Int?` | ✅ |
| `DocumentSearchState.swift:94` `match.lineText` | 실존 `String` | ✅ |
| `DocumentSearchState.swift:84,116` `matches.count` / `currentIndex` | 배열 인덱스 산술만 | ✅ |

**`matchRange`는 App 전체에서 단 한 번도 참조되지 않는다** — `grep`으로 확인.
`64_app_summary.md`의 "의도적으로 쓰지 않았다"는 주장이 코드와 일치한다. 하이라이트는
`Views/InlineTextBuilder.swift:179 paintHighlights(_:query:)`가 **렌더된 `AttributedString`에
같은 쿼리를 `range(of:options:.caseInsensitive)`로 다시 검색**하는 방식이고, 소스 좌표를
렌더 좌표에 적용하지 않는다. `63_core_summary.md`가 경고한 좌표계 오적용이 실제로 없다.

`paintHighlights`의 종료성도 확인했다: 커서를 `found.upperBound`로 전진시키고
zero-width 매치에서 `return`하므로 무한 루프가 없다(`InlineTextBuilder.swift:183-188`).

### 2.3 레이어 분리 — ✅ 양방향 준수

```
grep -rn "import SwiftUI|import UIKit|import AppKit" MarkdownViewerCore/Sources/   → 0건
grep -rn "^import Markdown$"                          MarkdownViewer/              → 0건
```

App 타겟의 import는 `SwiftUI`(16) / `Foundation`(6) / `Observation`(3) / `AppKit`(2, `#if os(macOS)` 내부) /
`UIKit`(1) / `UniformTypeIdentifiers`(2) / `MarkdownViewerCore` 뿐. **swift-markdown 직접 의존 없음.**
`MarkdownTextSearch.swift`는 `Foundation` + `Markdown`만 import 한다.

### 2.4 heading index parity (§2.3) — ✅ 3경로 정합, 테스트로 고정

가장 중요한 경계면이다. 검색 매치의 `headingIndex`가 곧 `ScrollViewReader`의 앵커이므로,
이 번호가 `RenderBlock.heading(id:)` / `OutlineItem.id`와 어긋나면 **빌드는 통과하는데
스크롤만 엉뚱한 곳으로 가는** 전형적인 경계면 결함이 된다. 세 겹으로 확인했다.

1. **Core 테스트**: `MarkdownTextSearchTests.testHeadingIndexParityWithOutline`(:280) —
   blockquote heading + list heading + 펜스 + 테이블 + `---`가 섞인 문서에서
   `MarkdownOutline.extract`의 ids와 검색의 headingIndex 집합/최댓값+1이 일치.
   기존 `HeadingIndexParityTests` 6건이 outline↔renderer를 덮으므로 3경로가 추이적으로 묶인다.
2. **구현 방식 대조**: `MarkdownTextSearch.collectHeadings`(`:138-162`)가
   `MarkdownOutline.collectHeadings`와 같은 형태의 재귀 document-order 순회이고,
   `Heading`의 자식으로는 내려가지 않는다. 정규식이 아니라 AST를 쓰므로 펜스 안 `#`가
   인덱스를 밀지 않는다(테스트 18·20번으로 고정).
3. **id 공간 충돌 검사 (추가 확인)**: `RenderBlock`의 heading id 공간과 opaque id 공간이
   실제로 분리돼 있는지 확인했다 — `MarkdownRenderer.swift:16`이
   `RenderTreeBuilder(opaqueIDStart: Self.headingCount(in: document))`로 시작하므로
   heading은 `0..<n`, 나머지 블록은 `n...`를 쓴다. 따라서
   `ContentView`의 `proxy.scrollTo(anchor)`가 heading 아닌 블록을 잘못 맞출 수 없고,
   `headingIndex == nil` 폴백인 `blocks.first?.id`(`ContentView.swift:218-223`)도 안전하다.

### 2.5 `headingIndex == nil` 폴백 — ✅ 존재하고 실제로 동작

`ContentView.swift:214-223`:
```swift
.onChange(of: search.scrollRequest) { _, _ in
    if let anchor = search.currentAnchor { proxy.scrollTo(anchor, anchor: .top) }
    else if let first = blocks.first { proxy.scrollTo(first.id, anchor: .top) }
}
```
`63_core_summary.md`가 "반드시 하나 두어야 한다"고 요구한 최상단 폴백이 있다.
`64_harness`의 `the first match is the pre-heading one` / `a nil anchor is reported as nil` /
`matches carry the section they are in (["nil","0","0","0","1","2","2"])`가 이를 실행으로 고정한다.

### 2.6 스크롤 트리거가 앵커가 아닌 카운터 — ✅ 서술과 코드 일치

`DocumentSearchState.scrollRequest`(`:57`)는 `advance(by:)`·`recompute`·`requestScrollToCurrent`
세 곳에서 단조 증가하고, `ContentView`는 `onChange(of: search.scrollRequest)`를 watch 한다.
같은 섹션 내 연속 매치에서 "다음"이 조용해지는 문제가 구조적으로 발생하지 않는다.
**macOS 실구동으로도 확인**: 같은 섹션 안의 매치 사이를 ⌘G로 이동할 때 카운트가 계속 올라갔다(3절).

### 2.7 디바운스 — ✅ 서술과 코드 일치

`ContentView.swift:317-322`:
```swift
.task(id: SearchTrigger(query: search.query, version: documentVersion, isActive: search.isActive)) {
    guard search.isActive else { return }
    try? await Task.sleep(for: .milliseconds(250))
    guard !Task.isCancelled else { return }
    search.recompute(in: renderedText)
}
```
- 250ms, `.task(id:)` 기반 ✅
- **`Task.sleep` 이후에 `Task.isCancelled` 확인** ✅ — `try?`만 쓰면 취소된 작업이 그대로
  흘러 들어가는 문제를 실제로 막고 있다. `64_app_summary.md`의 서술과 정확히 일치.
- 문서 텍스트를 매 body마다 해싱하지 않고 `documentVersion: Int`를 키로 씀 ✅
  (`reload(_:)`에서 `documentVersion += 1`, `ContentView.swift:388`)

### 2.8 `.commands` / `FocusedValues` 경계 — ✅ 실기기에서 확인

`MarkdownViewerApp.swift:58-66`이 `#if` 없이 한 번만 선언하고,
`ContentView.swift:301`의 `.focusedSceneValue(\.documentSearch, search)`로 창별 상태에 도달한다.
**실행 중인 앱의 AX 메뉴 트리로 실측**:

```
Edit 메뉴: … Find…[enabled=true]  Find Next[enabled=true]  Find Previous[enabled=true]
AXMenuItemCmdChar: Find…=F(mods=0)  Find Next=G(mods=0)  Find Previous=G(mods=1=shift)
```

`enabled=true`는 `.disabled(search == nil)`이 풀렸다는 뜻 — 즉 `FocusedValues` 전달이
실제로 성사됐다는 직접 증거다. 키 이퀴벌런트도 ⌘F / ⌘G / ⇧⌘G로 정확히 등록돼 있다.

---

## 3. `project.yml` ↔ 실제 파일 트리 동기화 — ✅

- `git diff 6d64451~1..491c4c5 -- project.yml` → **빈 diff.** `64_app_summary.md`의
  "변경 없음" 주장이 사실이다.
- 근거: `sources: [- path: MarkdownViewer]`가 디렉터리 전체를 가져간다.
- **실제 포함 여부를 생성물에서 확인** — `xcodegen generate` 후 `project.pbxproj` 내 참조 수:

  | 신규 파일 | pbxproj 참조 |
  |-----------|-------------|
  | `MarkdownViewer/Search/DocumentSearchState.swift` | 6 |
  | `MarkdownViewer/Search/DocumentSearchCommands.swift` | 6 |
  | `MarkdownViewer/Views/DocumentSearchBar.swift` | 6 |
  | `MarkdownViewer/Workspace/DirectoryLaunch.swift` | 6 |

  (macOS/iOS 두 타겟 × 파일참조/빌드파일/그룹 = 6) — 새 `Search/` 디렉터리가 자동 편입됐다.
- `Package.swift` 무변경, 새 외부 의존성 없음. swift-markdown이 여전히 유일한 외부 의존.

---

## 4. 작업별 회귀 검증

### 4.1 작업 1 — 비영속화 ✅ (코드 + 실구동 이중 확인)

**정적 확인**
- `restoreIfNeeded()` — 리포지토리 전체에서 **0건**. 완전 제거됨.
- `purgeLegacyPersistedStateIfNeeded()` — `WorkspaceStore.swift:174`에 정의,
  `ContentView.swift:307` `.onAppear`에서 호출. 본체는
  `defaults.removeObject(forKey: Self.legacyBookmarkKey)` 한 줄 + `didPurgeLegacyState` 1회 가드.
  **읽기(resolve) 경로 없음.**
- `adopt(_:)` — `WorkspaceStore.swift:188-194`. `access` 갱신 / `root` / `lastError` / `rescan()`뿐.
  **`UserDefaults` 쓰기 없음.** `rewriteBookmark:` 인자도 사라졌다.
- `WorkspaceBookmark` — 타입 선언 **0건**. 잔존 참조도 0건이고, `WorkspaceRootAccess.swift:5`의
  삭제 사유 doc 주석에만 이름이 남아 있다(문서적 흔적이므로 정상).
- `bookmarkKey` → `legacyBookmarkKey`(삭제 전용), `didRestore` → `didPurgeLegacyState` ✅

**실구동 확인 (이번 라운드 신규)** — DerivedData 빌드를 `open -n -a`로 별도 인스턴스 기동:
1. `defaults write com.markdownviewer.app.MarkdownViewer-macOS workspace.rootBookmark -data 0102030405`
   로 **레거시 키를 일부러 심고**
2. 앱을 실행 → 창이 뜬 직후
3. `defaults read … workspace.rootBookmark` → **`does not exist`** = 해석되지 않고 삭제됨 ✅
4. 같은 실행의 사이드바는 **아웃라인 전용**, 워크스페이스 헤더도 `Outline` 라벨도 없고
   푸터는 `Open Folder…` ✅ (스크린샷: `scratchpad/relaunch2.png`)

앞선 세션에서 폴더를 열었다가 종료한 뒤의 재실행이므로, "폴더가 되살아나지 않는다"는
오너 신고 버그의 수정이 화면에서 확인됐다.

`DocumentSession.swift`는 `git diff 95bf1f5..491c4c5`에서 **변경 0** — 지시대로 손대지 않았다.

### 4.2 작업 2 — 디렉터리 실행 ✅ (콜드 스타트 실구동 포함)

**정적 확인**
- `MarkdownViewer/Workspace/DirectoryLaunch.swift` 존재.
  - `URL.isExistingDirectory`(`:15`) — `resourceValues(forKeys: [.isDirectoryKey])`가 1차,
    `hasDirectoryPath`가 폴백. 셸 인자에서 온 트레일링 슬래시 없는 URL을 올바르게 판별한다
    (`43_harness`의 `a directory URL is recognised without a trailing slash` PASS).
  - `DirectoryLaunch.route(_:)`(`:49`) — 디렉터리면 `WorkspaceStore.shared.adopt(url)` 후 `true`,
    아니면 `false`. **파일은 claim 하지 않는다.**
  - `preferredEntryFile(in:)`(`:64`) — 루트의 `README.md` 우선, 없으면 스캔 순서 첫 파일.
  - `#if os(macOS) MarkdownViewerAppDelegate`(`:111`) — `application(_:open:)`이 디렉터리와
    문서를 분리하고, **claim 하지 못한 URL은 전부 `NSDocumentController.shared`로 그대로 넘긴다**
    (`:124-126`). AppKit이 이 델리게이트를 문서 컨트롤러 *대신* 부른다는 제약을 정확히 처리했다.
- `MarkdownViewerApp.swift:11` `@NSApplicationDelegateAdaptor(MarkdownViewerAppDelegate.self)`,
  `#if os(macOS)` 안. ✅
- `~/bin/mdview` 존재(1264 B, 실행 권한 있음). 디렉터리/파일/무인자 3분기, 인자 여러 개 지원,
  상대 경로를 절대 경로로 정규화. `docs/mdview-cli.md` 존재(4339 B)이고
  디렉터리 사용법 + "재실행 사이에 아무것도 기억하지 않는다" 절까지 반영돼 있다. ✅

**실구동 확인 (이번 라운드 신규)**

| 시나리오 | 결과 |
|----------|------|
| `open -n -a <app> <dir> --args -ApplePersistenceIgnoreState YES` (콜드 스타트, 복원 없음) | 창 1개, 제목 `README.md`. 사이드바에 `QAWorkspace` 헤더 + README.md/Alpha.md/Nested.md(docs) + `Outline` 섹션. 스크린샷 `scratchpad/win_dirlaunch.png` |
| 같은 실행에서 문서 창 0개 상태의 entry-file 폴백 | **발동 확인** — 상태 복원을 끈 콜드 스타트라 `NSDocumentController.shared.documents`가 실제로 비어 있었고, `preferredEntryFile`이 고른 `README.md`가 열렸다. **M-4 해소** |
| `open -n -a <app> Alpha.md` (파일 인자) | `Alpha.md` 문서 창이 정상 오픈, 사이드바 아웃라인 전용. **기존 파일 열기 동작 보존 확인** |

### 4.3 작업 3 — 문서 내 검색 ✅ (macOS 실조작 전 구간)

`64_harness` 39/39 PASS에 더해, **실행 중인 실제 앱을 구동**해 확인했다.
(DerivedData 빌드를 `open -n`으로 별도 인스턴스 기동 — 오너의 설치본은 건드리지 않음.)

| # | 조작 | 결과 |
|---|------|------|
| 1 | Edit ▸ Find… (⌘F) | 검색 바가 탭 스트립 아래·스크롤 뷰 위 **형제 스택 멤버**로 열림. 본문이 뚫고 보이지 않음 |
| 2 | `generate` 입력 | 카운트 `1 / 7`. 픽스처의 실제 출현 수(전문 1 + 문단 1 + bold/inline 2 + 펜스 2 + 표 1 = 7)와 정확히 일치 |
| 3 | 하이라이트 | 문단·**bold**·`inline code`·**코드 블록**·표 셀 전부 앰버로 칠해짐. 인라인 코드 칩 배경을 하이라이트가 덮어씀(의도된 우선순위) |
| 4 | 스니펫 | `Preface line mentioning generate before any heading section.` = 매치의 **소스 라인** |
| 5 | ⌘G (`key code 5 using {command down}`) | `1/7` → `2/7` → `3/7`, 각 매치의 섹션으로 스크롤 |
| 6 | ⇧⌘G | `3/7` → `2/7` (역방향 확인) |
| 7 | Escape | 바 닫힘, **하이라이트 전부 사라짐** (`highlightQuery`가 `""`가 되는 경로 확인) |
| 8 | 다시 ⌘F | 바 재개, **쿼리 유지 + 텍스트 선택 상태**로 포커스 — `activate()` doc 주석의 서술과 일치 |

> 참고: `osascript`의 `keystroke "g" using command down`은 이 환경에서 전달되지 않았고,
> `key code 5 using {command down}`으로는 정상 동작했다. 앱 결함이 아니라 합성 이벤트
> 전달 방식의 문제이며, 메뉴 항목의 `AXMenuItemCmdChar`가 F/G/⇧G로 올바르게 등록돼 있음을
> 별도로 확인했다(2.8절). 다음 라운드에서 ⌘-단축키를 검증할 때는 `key code`를 쓸 것.

**하이라이트 대비 픽셀 측정 (M-6 해소)** — `win_search3.png`를 PNG 디코딩해 실측:

| 측정 대상 | 실측 RGB |
|-----------|----------|
| 하이라이트 배경 (문단·bold·inline code 3곳 모두 동일) | `(99, 75, 23)` = `#634B17` |
| 그 위 본문 텍스트 | `(202, 202, 202)` = `#CACACA` |
| 하이라이트 없는 본문 배경 | `(33, 36, 38)` |

- 실측 대비: **5.03 : 1** — WCAG AA(4.5:1) 통과. ✅
- 선언값 `#6E5518` × `#D0D0D0`의 계산치 4.58:1보다 오히려 **높다**(디스플레이 프로파일 변환분).
  `64_app_summary.md`의 계산이 보수적이었을 뿐 과장이 아니다.
- 인라인 코드 칩 영역에서도 하이라이트 배경이 동일한 `(99,75,23)`으로 측정됐고
  칩 자체 배경 `(43,47,56)`은 가장자리에만 남아 있다 — `inlineCode`가 하이라이트를
  **나중에** 적용한다는 설계가 화면에서 확인된다.

**iOS compact 폭 레이아웃 (M-1 부분 해소)** — 시뮬레이터 창에 탭이 전달되지 않아
실제 앱을 조작할 수 없으므로, **앱의 진짜 소스를 그대로 컴파일하는 프로브 앱**을 만들어
iPhone 17(402pt)에서 렌더링해 촬영했다
(`DocumentSearchBar.swift` / `DocumentSearchState.swift` / `MarkdownTheme.swift` /
`Color+Hex.swift` 원본을 복사 컴파일 — `_workspace/50_qa_report.md`가 확립한 프로브 기법과 동일).

| 케이스 | 402pt에서의 결과 |
|--------|------------------|
| A. 7 매치 / 짧은 쿼리 | 돋보기 + 필드 + `1 / 7` + ∧ ∨ ✕ 전부 **겹침 없이** 한 줄에 수납 |
| B. 3자리 카운트 `1 / 480` + 긴 스니펫 | 카운트가 밀리지 않고, 스니펫이 `…`로 **정상 말줄임** (`lineLimit(1)` + `.tail`) |
| C. 결과 없음 | `No results` 표시, ∧ ∨가 **비활성(디밍)** 되고 ✕는 제자리 유지 — `stepButton`의 "숨기지 않고 비활성" 설계가 화면에서 확인됨 |

스크린샷: `scratchpad/probe_iphone.png`. `64_app_summary.md` 미검증 1번의
"필드+카운트+3버튼이 겹치지 않는지 / 스니펫 줄의 잘림"은 **해소**됐다.

---

## 5. 실패 (수정 필요)

### F-1 — iOS에서 검색 바의 ∧ / ∨ / ✕ 탭 타깃이 22×22pt (HIG 최소 44×44pt 미달) · 저심각도

**위치**: `MarkdownViewer/Views/DocumentSearchBar.swift:133-139`

```swift
private func glyph(_ symbol: String) -> some View {
    Image(systemName: symbol)
        .font(.system(size: 10, weight: .semibold))
        .frame(width: 22, height: 22)      // ← 여기
        .contentShape(Rectangle())
}
```

`controls`의 `HStack(spacing: 6)`과 합쳐 버튼 피치가 28pt다. 프로브 스크린샷에서
버튼 중심 간격을 실측한 결과 약 27pt로, 코드값과 일치한다.

**왜 문제인가**: macOS에는 ⌘G/⇧⌘G/Escape라는 키보드 경로가 있어 이 버튼들이 유일한
수단이 아니지만, **iPhone에는 하드웨어 키보드가 없으면 이 세 버튼이 유일한 조작 수단**이다.
같은 커밋이 추가한 `RegularDetailChrome`의 Find 버튼은 `ContentView.swift:826`에서
`.frame(width: 44, height: 44)`로 "44pt는 최소 탭 타깃"이라는 주석까지 달고 지켰는데,
정작 그 버튼이 여는 바 안쪽은 22pt다 — **같은 작업 안에서 기준이 갈렸다**는 점이 근거다.

**단, 회귀는 아니다**: 22×22는 이 앱의 기존 관례이기도 하다 —
`WorkspaceSidebar.swift:415`(푸터 버튼) 22×22, `:322`/`:337` 18×18,
`OpenDocumentTabBar.swift:231`(탭 닫기) 18×18. 따라서 이 항목은 "새로 깨진 것"이 아니라
"새 코드가 기존 관례를 따랐고, 그 관례 자체가 iOS 기준에 못 미친다"에 해당한다.

**재현**: iPhone 17(402pt)에서 검색 바를 열고 ∧/∨/✕의 히트 영역을 측정.
프로브 앱(`scratchpad/SearchBarProbe/`)으로 재현 가능하며, 스크린샷은 `scratchpad/probe_iphone.png`.

**수정 제안** (택1):
1. **최소 변경** — `glyph(_:)`의 프레임을 `#if os(iOS)`에서만 44×44로 키우고 macOS는 22 유지.
   `HStack(spacing: 6)`은 그대로 두어도 iOS 폭 402pt에서 `필드 + 카운트 + 44×3 + spacing`이
   들어간다(현재 카운트 우측 여백이 넉넉함 — 프로브 A 케이스 참조).
2. **관례 정합** — 앱 전역의 아이콘 버튼 히트 영역 규칙을 한 곳(`glyph`류 헬퍼)으로 모으고
   iOS에서만 44pt로 확장. `WorkspaceSidebar`/`OpenDocumentTabBar`까지 함께 정리.
3. **명시적 수용** — 오너가 현재 밀도를 선호한다면 `glyph(_:)` doc 주석에 "44pt 규칙을
   의도적으로 벗어난 이유"를 기록하고 이 항목을 닫는다. (`RegularDetailChrome`이 44pt를
   지킨 이유를 주석에 남긴 것과 대칭이 되도록.)

권장: **1번**. 변경 범위가 한 함수이고, 레이아웃 여유가 이미 실측으로 확인됐다.

---

## 6. 미검증 (환경 제약)

### M-1 — iOS/iPadOS 검색 바의 **실제 탭 조작**

- **해소된 부분**: compact 402pt 레이아웃(겹침/말줄임/비활성 상태)은 프로브 앱으로 촬영 검증 완료(4.3절).
- **남은 부분**: 툴바 돋보기 버튼을 **실제로 탭**해 바가 열리는지, 소프트 키보드가 올라온
  상태에서의 스크롤, 필드 포커스 이동.
- **왜 못 했나**: 시뮬레이터 창에 합성 입력이 전달되지 않는다. 세 경로를 모두 시도했다.
  1. `System Events`의 `click at {x,y}` — 보조 디스플레이 좌표에서 오류 `-25204`,
     메인 디스플레이로 창을 옮긴 뒤에는 호출이 성공(`clicked`)해도 **화면이 전혀 변하지 않음**.
  2. `key code`(화살표/Return) — 마찬가지로 화면 무변화. 하드웨어 키보드 입력이 device로
     전달되지 않는다.
  3. `xcrun simctl openurl file://…` — 문서로 열리지 않고 **Files의 "Save as" 시트**가 떴다.
     (이 시트를 닫으려면 다시 탭이 필요해 그 자리에서 종료.)
- 같은 osascript 기법이 **macOS 앱에서는 정상 동작**했다(3·4절 전부 그 방식). 따라서
  이것은 시뮬레이터 창 한정 제약이다. `64_app_summary.md`와 `CLAUDE.md`의 기존 서술과 일치.
- **다음 라운드 권고**: XCUITest 타깃을 하나 두고 `xcodebuild test`로 구동하는 것이 이 환경에서
  iOS 실조작에 도달하는 유일하게 남은 경로로 보인다. 또는 `_workspace/50_qa_report.md`가 쓴
  in-process `UIAccessibility` 워크 프로브를 검색 바까지 확장.

### M-2 — iPad regular 폭 밴드에서의 Find 버튼 **실제 배치**

- **코드 확인은 완료**: `ContentView.swift:794-813` `RegularDetailChrome.band` —
  `HStack(spacing: 0)`의 leading에 조건부 `sidebar.left`, `Spacer(minLength: 0)`,
  trailing에 무조건 `magnifyingglass`. 밴드 높이 48pt, 버튼 44×44
  (`bandButton`, `:818-832`). 중복 토글 방지(`isSidebarHidden` 가드)도 유지돼 있다.
- **왜 미검증인가**: 밴드를 화면에 띄우려면 iPad 시뮬레이터에서 문서를 열어야 하고,
  그것이 M-1과 같은 이유로 막힌다. `RegularDetailChrome`은 `ContentView.swift` 내부
  타입이라 프로브 앱으로 떼어내면 "실제 코드"가 아니게 되므로 프로브도 쓰지 않았다.
- 밴드 자체는 `_workspace/32_qa_report.md`/`33_app_summary.md`에서 이미 픽셀 검증된 구조이고,
  이번 변경은 그 안에 44pt 버튼 하나를 trailing에 추가한 것뿐이다. 위험도는 낮다.

### M-3 — VoiceOver 실주행

- **코드 확인은 완료**: `DocumentSearchBar.swift`에
  `accessibilityLabel("Match context: …")`(`:48`),
  카운트를 `"Match 3 of 12"`로 풀어 읽는 `countAccessibilityLabel`(`:112-117`),
  `"Previous Match"`/`"Next Match"`(`:92-93`), `"Close Find"`(`:106`)가 모두 있다.
  `"3 / 12"`를 분수로 읽는 문제를 실제로 회피하고 있다.
- **왜 미검증인가**: 로터 커서 주행은 시뮬레이터 실조작(M-1)이 전제다.
  `_workspace/48_qa_report.md`가 기록한 대로 **XCUITest 스냅샷은 VoiceOver가 걷는
  `UIAccessibility` 트리와 다르므로**, 그 대체 수단으로 판정하는 것은 오탐의 원인이 된다.
  판정 가능한 방법이 없으므로 "미검증"으로 남긴다.

### 이전 라운드 미검증 항목의 이번 결과

`64_app_summary.md`의 미검증 6항목 대조표:

| # | 항목 | 이번 결과 |
|---|------|----------|
| 1 | iOS/iPadOS 검색 UI 실조작 | **부분 해소** — 레이아웃은 프로브로 검증, 탭은 M-1로 잔존 |
| 2 | iPad regular 폭 Find 버튼 배치 | M-2로 잔존 (코드 확인만) |
| 3 | `NSOpenPanel` 폴더 피커 | ✅ **해소** — 아래 참조 |
| 4 | 콜드 스타트 entry-file 폴백 | ✅ **해소** (4.2절) |
| 5 | VoiceOver 실주행 | M-3로 잔존 |
| 6 | 하이라이트 색 대비 픽셀 측정 | ✅ **해소** — 실측 5.03:1 (4.3절) |

**#3 `NSOpenPanel` 해소 상세** — 사이드바 푸터의 "폴더 변경" 버튼을 실제로 클릭했다:
- 패널이 `AXDialog` 서브롤 창 `Open`으로 열림.
- 구성 확인: 메시지 `Choose a folder. Its markdown files appear in the sidebar.`,
  프롬프트 버튼 `Open Workspace`, **파일은 디밍되고 폴더만 선택 가능**
  (`canChooseFiles=false` / `canChooseDirectories=true`가 화면에서 확인됨).
- ⇧⌘G로 다른 폴더(`SecondWorkspace`)로 이동 → `Open Workspace` 확정 →
  **사이드바 헤더가 `SecondWorkspace`로 바뀌고 `Delta.md`/`Gamma.md`가 나열**됐다.
  이미 열려 있던 호스트 문서(`README.md`)는 그대로 유지 — "폴더 변경은 열린 문서를 닫지
  않는다"는 `adopt` 경로의 계약까지 화면에서 확인됐다.
- 스크린샷: `scratchpad/panel_crop.png`, `scratchpad/after_panel.png`.
- 남는 미검증은 **iOS의 `UIDocumentPickerViewController` 폴더 시트**뿐이며,
  이는 M-1과 같은 제약이다(`_workspace/44_qa_report.md` M-1/M-2에서 이어짐).

> **환경 관련 정정 없음**: `CLAUDE.md`의 2026-09-01 갱신("macOS GUI 자동화는 동작한다,
> 단 시뮬레이터 *상호작용*은 불가")이 이번 라운드에서도 **그대로 재현**됐다. 그 서술을
> 바꿀 필요는 없다. 다만 "⌘-단축키는 `keystroke … using command down`이 아니라
> `key code N using {command down}`으로 보낼 것"이라는 한 줄은 추가해 둘 가치가 있다.

---

## 7. 통과 항목 일람

- 빌드 6종 전부 성공, 경고 0 (1절)
- Core 테스트 68/68, 신규 검색 테스트 22건 (1절)
- `43_harness` 40/40, `64_harness` 39/39, 둘 다 실제 앱 소스를 컴파일 (1절)
- `MarkdownSearchMatch` 4필드 + `init` 인자 순서 + `matches(in:query:caseSensitive:)` 시그니처 일치 (2.1)
- App이 `matchRange`를 쓰지 않고 렌더 문자열 재검색으로 하이라이트 (2.2)
- `paintHighlights` 종료성(zero-width 매치 방어) (2.2)
- Core에 UI 프레임워크 import 0건 / App에 `import Markdown` 0건 (2.3)
- heading index 3경로 parity + `RenderBlock` id 공간 비충돌 (2.4)
- `headingIndex == nil` 최상단 폴백 존재 및 동작 (2.5)
- 스크롤 트리거가 앵커가 아닌 단조 카운터 (2.6)
- 디바운스 250ms, `Task.sleep` **이후** 취소 확인 (2.7)
- ⌘F/⌘G/⇧⌘G가 `#if` 없이 한 번 선언되고 `FocusedValues`로 창별 상태에 도달 (2.8, AX 실측)
- `project.yml` 무변경이 맞고 신규 4파일이 생성 프로젝트에 실제 편입 (3절)
- `restoreIfNeeded` 완전 제거 / `adopt`의 `UserDefaults` 쓰기 없음 / `WorkspaceBookmark` 삭제 (4.1)
- 심어 둔 레거시 북마크가 **실행 시 삭제**됨 (4.1, 실구동)
- 재실행 시 워크스페이스 미복원, 사이드바 아웃라인 전용 (4.1, 실구동)
- `DocumentSession.swift` 무변경 (4.1)
- 디렉터리 콜드 스타트 → 워크스페이스 채택 + entry-file 폴백 (4.2, 실구동)
- 파일 인자의 기존 동작 보존 (4.2, 실구동)
- `~/bin/mdview` + `docs/mdview-cli.md` 존재 및 새 사용법 반영 (4.2)
- 검색 실조작 8시나리오 전부 정상 (4.3, macOS 실구동)
- 하이라이트 대비 5.03:1 (4.3, 픽셀 실측)
- iOS 402pt 검색 바 레이아웃 3케이스 (4.3, 프로브 촬영)
- `NSOpenPanel` 폴더 피커 구성 + 폴더 전환 왕복 (6절, 실구동)
- `docs/en/README.md` / `docs/ko/README.md`가 검색 추가·비영속화·`Search/` 트리 반영 (3절 diff)

---

## 8. 오케스트레이터 조치 권고

### 재호출 필요 여부: **선택적 — 병합/릴리스를 막는 사유는 없다**

세 작업 모두 기능적으로 완성돼 있고, 경계면 불일치는 **0건**이다.
Core 요약과 App 요약이 서술한 내용이 코드와 어긋난 곳도 없었다.

### 권고 1 (선택) — `swiftui-app-engineer` 재호출: F-1

- 범위: `DocumentSearchBar.swift`의 `glyph(_:)` 한 함수.
  `#if os(iOS)`에서 44×44, macOS는 22×22 유지 (5절 제안 1번).
- 우선순위: 낮음. 다만 같은 커밋이 `RegularDetailChrome`에서 44pt를 지켰으므로
  **일관성 차원에서 지금 정리하는 편이 싸다.**
- 오너가 현재 밀도를 선호할 가능성이 있으므로, 고치기 전에 **오너 확인을 한 번 받는 것**을 권한다.
  (수정 대신 주석으로 의도를 기록하는 5절 제안 3번도 유효한 종결이다.)

### 권고 2 (선택) — iOS 실조작 경로 확보

M-1/M-2/M-3은 모두 "시뮬레이터에 탭이 전달되지 않는다" 하나에서 파생된다.
이 제약은 이번이 세 번째 라운드째 반복되고 있으므로, 개별 QA마다 재시도하기보다
**한 번 제대로 뚫어 두는 편이 총비용이 낮다.** 후보:
- `MarkdownViewer_iOS`에 XCUITest 타깃을 추가하고 `xcodebuild test`로 구동
  (`project.yml`에 타깃 추가가 필요하므로 `swiftui-app-engineer` 담당).
- 또는 `_workspace/50_qa_report.md`의 in-process `UIAccessibility` 프로브를
  검색 바까지 확장(`_AXSSetAutomationEnabled` + state 변경 후 settle 단계 포함).

이건 이번 작업의 결함이 아니라 **하네스의 검증 능력 확장**이므로, 별도 작업 단위로
분리해 오너에게 제안할 것을 권한다.

### 권고 3 (문서, 즉시 가능) — `CLAUDE.md` 한 줄 추가

macOS GUI 자동화 절에 다음을 덧붙이면 다음 라운드의 헛수고를 줄인다:

> ⌘-단축키를 보낼 때 `keystroke "g" using command down`은 전달되지 않는다.
> `key code <N> using {command down}`을 쓸 것 (⌘F = key code 3, ⌘G = key code 5, Escape = 53).
> 메뉴 항목이 실제로 단축키를 들고 있는지는 `AXMenuItemCmdChar`/`AXMenuItemCmdModifiers`로 확인 가능.

`Core`에 요청할 것 없음 — `swift-core-engineer` 재호출 불필요.

---

## 부록 — 이번 라운드가 남긴 산출물

스크래치패드(`/private/tmp/claude-501/…/scratchpad/`)에 있으며 리포지토리에는 커밋하지 않았다:

| 파일 | 내용 |
|------|------|
| `win_dirlaunch.png` | 디렉터리 콜드 스타트 결과 (사이드바 + entry file) |
| `win_search3.png` | ⌘F + `generate`, 하이라이트 5개소 (대비 측정 원본) |
| `bar_right{,2,3,4}.png` | 카운트 `1/7` → `2/7` → `3/7` → `2/7` 이동 증거 |
| `s_escape.png` / `s_cmdf_again.png` | Escape 닫힘 / ⌘F 재개 + 쿼리 유지 |
| `panel_crop.png` / `after_panel.png` | `NSOpenPanel` 구성 / 폴더 전환 후 사이드바 |
| `relaunch2.png` | 재실행 시 아웃라인 전용 사이드바 (비영속 증거) |
| `probe_iphone.png` | iPhone 402pt 검색 바 3케이스 |
| `SearchBarProbe/` | 실제 소스를 컴파일하는 iOS 레이아웃 프로브 (project.yml 포함, 재사용 가능) |

`SearchBarProbe`는 M-1의 레이아웃 절반을 반복 검증하는 데 계속 쓸 수 있으므로,
필요하면 `_workspace/65_harness/`로 승격해 커밋하는 것을 고려할 만하다.
