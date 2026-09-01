# 64 — App Summary: 워크스페이스 비영속화 + 디렉터리 실행 + 문서 내 검색

날짜: 2026-09-01
담당: swiftui-app-engineer
입력: `_workspace/62_input.md` (작업 1·2·3), `_workspace/63_core_summary.md` (Core 검색 API)
브랜치: 격리 워크트리, base `6d64451` (Core `MarkdownTextSearch` 병합 커밋)

## 소비한 Core API

| API | 어디서 |
|-----|--------|
| `MarkdownTextSearch.matches(in:query:caseSensitive:)` | `DocumentSearchState.recompute(in:)` — `caseSensitive`는 넘기지 않고 기본값(false) 사용 |
| `MarkdownSearchMatch.headingIndex` | `DocumentSearchState.currentAnchor` → `ContentView`의 `proxy.scrollTo(anchor, anchor: .top)` |
| `MarkdownSearchMatch.lineText` | 검색 바 스니펫 (`currentSnippet`) |
| `MarkdownSearchMatch` 배열 길이/인덱스 | 카운트(`"3 / 12"`)와 다음/이전 순환 |
| (기존) `MarkdownRenderer.render`, `MarkdownOutline.extract`, `RenderBlock`, `OutlineItem` | 변경 없음 |

`matchRange`는 **의도적으로 쓰지 않았다.** `63_core_summary.md`가 경고한 대로 소스
좌표라 렌더 트리 문자열에 그대로 적용하면 마크업이 있는 줄에서 엉뚱한 위치를 칠한다.
하이라이트는 렌더된 문자열에 대해 같은 쿼리를 대소문자 무시로 다시 substring 검색해서
칠하고, 카운트·이동·스크롤의 진실 원천은 항상 Core 배열이다. 이 둘이 갈라질 수 있다는
사실(예: `**bold**` 검색)은 `EnvironmentValues.searchHighlightQuery`와
`DocumentSearchState` doc 주석에 명시했고, 검색 바가 매치의 **소스 라인**을 보여주는
이유이기도 하다 — 화면에 칠할 수 없는 매치도 설명 가능해진다.

App 타겟은 여전히 `import MarkdownViewerCore`만 한다. `import Markdown` 없음.

## 변경된 파일

### 작업 1 — 비영속화

| 파일 | 변경 |
|------|------|
| `MarkdownViewer/Workspace/WorkspaceStore.swift` | `restoreIfNeeded()` → `purgeLegacyPersistedStateIfNeeded()`(레거시 키 1회 삭제, 복원 없음). `adopt(_:rewriteBookmark:)` → `adopt(_:)`, `UserDefaults` 쓰기 제거. `closeWorkspace()`의 `removeObject` 제거(정리는 purge 담당). `bookmarkKey` → `legacyBookmarkKey`(삭제 전용). `didRestore` → `didPurgeLegacyState`. **`static let shared` 추가** — 이유는 작업 2 참조. 클래스 doc의 "Lifetime"을 "세션 스코프, 비영속"으로 재작성 |
| `MarkdownViewer/Workspace/WorkspaceRootAccess.swift` | `WorkspaceBookmark` enum **삭제**(호출자 없음). `WorkspaceRootAccess` 클래스는 그대로. 파일 doc에 삭제 사유 기록 |
| `MarkdownViewer/Views/ContentView.swift` | `.onAppear`의 `workspace.restoreIfNeeded()` → `workspace.purgeLegacyPersistedStateIfNeeded()`, 주석 갱신 |
| `MarkdownViewer/MarkdownViewerApp.swift` | `@State private var workspace` → `private var workspace: WorkspaceStore { .shared }`, doc 주석 갱신("not touched until restoreIfNeeded" 서술 제거) |

`DocumentSession`은 지시대로 **손대지 않았다**.

### 작업 2 — 디렉터리로 앱 실행

| 파일 | 변경 |
|------|------|
| `MarkdownViewer/Workspace/DirectoryLaunch.swift` | **신규.** `URL.isExistingDirectory`, `DirectoryLaunch.route(_:)`/`preferredEntryFile(in:)`, `#if os(macOS) MarkdownViewerAppDelegate` |
| `MarkdownViewer/MarkdownViewerApp.swift` | `#if os(macOS) @NSApplicationDelegateAdaptor(MarkdownViewerAppDelegate.self)` |
| `~/bin/mdview` | 디렉터리 인자 지원, 인자 여러 개 지원, 파일 인자 하위호환 유지 |
| `docs/mdview-cli.md` | **신규**(기존에 존재하지 않았음) |

### 작업 3 — 문서 내 텍스트 검색

| 파일 | 변경 |
|------|------|
| `MarkdownViewer/Search/DocumentSearchState.swift` | **신규.** `@MainActor @Observable`, 창 하나의 검색 상태 |
| `MarkdownViewer/Search/DocumentSearchCommands.swift` | **신규.** `FocusedValues.documentSearch` 키 + ⌘F/⌘G/⇧⌘G 메뉴 아이템 |
| `MarkdownViewer/Views/DocumentSearchBar.swift` | **신규.** 검색 바 뷰 + `SearchFieldInputTraits`(iOS 입력 특성) |
| `MarkdownViewer/Views/ContentView.swift` | `search`/`documentVersion` `@State` 추가, 상세 VStack에 바 삽입, `scrollRequest` `onChange`, `.environment(\.searchHighlightQuery,…)`, 디바운스 `.task(id:)`, `.focusedSceneValue`, `reload`에서 `documentVersion += 1`, `SearchTrigger` 타입, `CompactDocumentBarItems`/`RegularDetailChrome`에 Find 버튼 |
| `MarkdownViewer/Views/InlineTextBuilder.swift` | `EnvironmentValues.searchHighlightQuery` 정의, `InlineStyle.highlight`, `plain`/`monospaced`/`inlineCode`가 하이라이트 적용, `paintHighlights(_:query:)` 공용 헬퍼 |
| `MarkdownViewer/Views/RenderBlockView.swift` | 환경값 읽어 `style`에 주입, 코드 블록 하이라이트(`codeText`) |
| `MarkdownViewer/Views/MarkdownTableView.swift` | 환경값 읽어 `cellStyle`에 주입 |
| `MarkdownViewer/Theme/MarkdownTheme.swift` | `searchHighlight: Color` 추가 (`#6E5518`) |

### 문서 / 하네스

| 파일 | 변경 |
|------|------|
| `CLAUDE.md` | "What's built"에 비영속화·디렉터리 실행·검색 3개 항목 추가, 워크스페이스 항목의 "persisted" 서술 수정, "What's not built yet"의 macOS GUI 미검증 서술을 **검증됨**으로 정정 |
| `docs/en/README.md`, `docs/ko/README.md` | 워크스페이스 "재실행 후에도 기억된다" 삭제, 검색 항목 추가, 폴더 열기 예시, 소스 트리에 `Search/`·`DirectoryLaunch` 반영 |
| `_workspace/43_harness/{main.swift,README.md}` | §4를 북마크 왕복 → **비영속 검증**으로 뒤집고 §6(디렉터리 라우팅) 추가 |
| `_workspace/64_harness/{SearchHarness.swift,run.sh,README.md}` | **신규.** 검색 상태 실행 하네스 |

## 새 검색 UI 구조

```
ContentView.detail (VStack, spacing 0)
├── OpenDocumentTabBar          (문서 ≥2일 때만)
├── DocumentSearchBar           (search.isActive일 때만)   ← 신규
│   ├── 🔍  TextField  "3 / 12"  ⌃ ⌄ ✕
│   └── 현재 매치의 소스 라인 스니펫 (10pt monospaced, 1줄)
└── ScrollViewReader { ScrollView { MarkdownDocumentView } }
        .environment(\.searchHighlightQuery, search.highlightQuery)
        .onChange(of: search.scrollRequest) { proxy.scrollTo(anchor ?? 첫 블록) }
```

- **오버레이/`safeAreaInset`이 아니라 형제 스택 멤버**다. 탭 스트립이 같은 이유로
  형제인 것과 동일 — `RegularDetailChrome` doc이 기록한 "스크롤된 본문이 떠 있는
  크롬을 뚫고 보이는" 실패를 반복하지 않기 위해.
- **상태 소유**: `ContentView`의 `@State private var search`. 창 단위다
  (`DocumentSession`과 같은 이유·같은 배치). 앱 전역으로 올리면
  `_workspace/53_qa_report.md` F-1과 같은 종류의 공유 버그가 재발한다.
- **디바운스 250ms**: `.task(id: SearchTrigger(query:version:isActive:))`. 문서 텍스트를
  매 body마다 해싱하지 않으려고 `documentVersion` Int를 키로 쓴다(`reload`에서 증가).
  `Task.sleep` **후에** `Task.isCancelled`를 확인한다 — 취소된 sleep은 throw 하므로
  `try?`만으로는 취소된 작업이 그대로 흘러 들어간다.
- **스크롤 트리거는 앵커가 아니라 카운터**(`scrollRequest`). 연속된 매치는 대개 같은
  섹션에 있어서, 앵커를 watch 하면 그 구간에서 "다음" 버튼이 조용해진다.
- **`headingIndex == nil` 폴백**: 첫 heading 이전 매치, 또는 heading 없는 문서 →
  `blocks.first?.id`로 최상단 스크롤. `63_core_summary.md`가 요구한 폴백.
- **하이라이트 경로**: `EnvironmentValues.searchHighlightQuery`(빈 문자열 = 없음)를
  `MarkdownDocumentView`에 주입 → `RenderBlockView`/`MarkdownTableView`가 읽어
  `InlineStyle.highlight`에 담아 `InlineTextBuilder`로 전달. 문단·heading·표 셀·
  인라인 코드·**코드 블록**까지 칠한다. 바를 닫으면 `highlightQuery`가 `""`가 되어
  하이라이트가 사라진다.
- **"현재 매치만 더 강조"는 하지 않았다.** 소스 좌표와 렌더 좌표가 대응하지 않아
  "이 렌더 span이 n번째 매치"를 정직하게 판정할 수 없다. 대신 전체를 균일하게 칠하고,
  현재 매치는 스크롤 위치 + 바의 스니펫/카운트로 식별한다. 판정 불가능한 것을
  그럴듯하게 찍는 것보다 낫다고 판단했다.

## delegate / URL 라우팅 방식

```
macOS:  open -a MarkdownViewer.app <urls>
          → NSApp → MarkdownViewerAppDelegate.application(_:open:)
              ├─ 디렉터리 → DirectoryLaunch.route → WorkspaceStore.shared.adopt
              └─ 그 외    → NSDocumentController.shared.openDocument(withContentsOf:)
          (디렉터리만 왔고 문서 창이 하나도 없으면
           → 다음 main 큐 턴에 preferredEntryFile(README.md 우선)를 문서로 오픈)
iOS:    변경 없음 — 폴더 피커(OpenFolderButton)가 계속 담당. `.onOpenURL` 미추가.
```

세 가지 설계 결정:

1. **`application(_:open:)`을 구현하면 파일도 직접 넘겨야 한다.** AppKit은 이 델리게이트
   메서드가 있으면 `NSDocumentController` **대신** 델리게이트를 부른다(추가가 아니라 대체).
   그래서 디렉터리가 아닌 URL은 그 자리에서 `NSDocumentController.shared`로 넘긴다.
   필터링 없이 통째로 넘기므로 기존 파일 열기 동작이 재구현되지 않고 그대로 보존된다.
2. **`WorkspaceStore.shared`.** 델리게이트는 `NSApplicationDelegateAdaptor`가 직접
   만들어서 주입할 seam이 없고, 콜드 스타트에서는 `application(_:open:)`이 어떤
   `DocumentGroup` scene보다 먼저 온다. 62_input이 제안한 "큐잉 후 flush"보다 공유
   참조 하나가 부품이 적다고 판단했다 — 애초에 앱 전역 단일 인스턴스로 설계된 상태다.
   **창 단위 상태는 절대 따라가면 안 된다**(`DocumentSession`, `DocumentSearchState`는
   `ContentView`의 `@State` 유지). 이 경고는 `shared` doc 주석에 박아 두었다.
3. **디렉터리 판별은 파일 시스템에 묻는다.** `hasDirectoryPath`는 경로 문자열이
   슬래시로 끝나는지만 보는데, 셸 인자에서 온 URL은 보통 그렇지 않다.
   `resourceValues(forKeys: [.isDirectoryKey])`가 1차, `hasDirectoryPath`는 폴백.

## `#if os` 사용처

이번 작업에서 새로 추가한 것은 **4곳**, 전부 "플랫폼 API가 진짜 다른" 경우다:

| 위치 | 이유 |
|------|------|
| `DirectoryLaunch.swift` — `import AppKit` + `MarkdownViewerAppDelegate` 전체 | `NSApplicationDelegate`/`NSDocumentController`가 macOS 전용. iOS엔 셸 인자 개념 자체가 없음 |
| `MarkdownViewerApp.swift` — `@NSApplicationDelegateAdaptor` | 위와 짝 |
| `ContentView.CompactDocumentBarItems` / `RegularDetailChrome` — Find 버튼 | 메뉴 바가 없는 iOS의 가시적 어포던스. 기존 `#if` 블록 **안에** 추가했고 새 블록을 만들지 않았다 |
| `DocumentSearchBar.SearchFieldInputTraits` | `textInputAutocapitalization`/`submitLabel`이 iOS 전용 |

`.commands`(⌘F/⌘G/⇧⌘G)는 **`#if`로 감싸지 않았다** — iPadOS에서도 하드웨어 키보드
단축키로 살아나므로, 한 선언이 두 플랫폼을 덮는다. `FocusedValues`도 양 플랫폼 공통.

## 빌드 결과 (3개 플랫폼 전부 성공)

```
xcodegen generate                                              → Created project
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
                                                               → ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
                                                               → ** BUILD SUCCEEDED **
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
                                                               → ** BUILD SUCCEEDED **
```

경고 없음(`appintentsmetadataprocessor`의 "No AppIntents.framework dependency" 정보성
메시지 제외 — 기존과 동일).

## 자체 동작 확인

### 로직 하네스 (창 없이 실제 실행)

- `_workspace/43_harness/` — **40/40 PASS.** §4가 비영속 검증으로 뒤집혔다:
  `adopt`가 `UserDefaults`에 아무것도 쓰지 않음 / 새 스토어가 워크스페이스 없이 시작 /
  일부러 심어 둔 레거시 북마크가 **해석되지 않고 삭제**됨 / purge 멱등. §6 신규:
  디렉터리는 claim, 파일·없는 경로는 claim 안 함, 트레일링 슬래시 없는 디렉터리 URL 인식,
  entry file 선택.
- `_workspace/64_harness/` — **39/39 PASS.** 실제 `DocumentSearchState.swift`를 컴파일해
  대소문자 무시 매치 7건, `1 / 7` 카운트, 앵커 `[nil,0,0,0,1,2,2]`, 양방향 랩어라운드,
  코드펜스 안 `#`가 heading을 밀지 않음, 표·펜스 검색, `No results`, 닫으면 하이라이트
  중단, 창 두 개 독립.

### macOS 실제 GUI 구동 — **성공** (이전 기록과 달리 이 환경에서 가능했다)

DerivedData 빌드를 `open -n -a`로 **별도 인스턴스**로 띄워(오너가 쓰고 있던 설치본은
건드리지 않음) AppleScript/System Events로 AX 트리를 읽고 `screencapture -R`로 찍었다.

| # | 시나리오 | 결과 |
|---|----------|------|
| 1 | `open -n -a App <dir>` (콜드 스타트) | 사이드바에 `TestWorkspace` 헤더 + 호스트 문서 행 + 스캔된 5개 파일(`Alpha.md`/`Beta.md`/`Index.md`(docs)/`Guide.md`(docs/api)/`Meeting.md`(notes)) + `Outline` 헤더. 푸터에 폴더명 + 새로고침/변경/닫기 |
| 2 | `open -a App <dir>` (이미 실행 중) | 새 프로세스 없이 기존 창의 사이드바가 그 폴더로 전환 |
| 3 | `open -a App Beta.md` (파일 인자) | `Beta.md` 문서 창이 새로 뜸 — **기존 동작 보존 확인** |
| 4 | 사이드바 `Alpha.md` 클릭 | 열림. 탭 스트립에 `ROADMAP.md` + `Alpha.md`(✕), 아웃라인 갱신 |
| 5 | ⌘F → `generate` 입력 | 검색 바 열림, `1 / 2`, 스니펫 = 소스 라인(``### 0-5. `generate()` …``), 해당 섹션으로 스크롤, 렌더된 heading에서 `generate`가 앰버로 하이라이트 |
| 6 | ⌘G | `2 / 2`로 이동, `0-6. 커밋` 섹션으로 스크롤, **코드 블록 안** `generate` 하이라이트 |
| 7 | Escape | 바 닫힘, 하이라이트 사라짐, 본문이 다시 위로 |
| 8 | 종료 후 재실행(인자 없음) | 사이드바가 **아웃라인 전용** — `TestWorkspace` 헤더도 `Outline` 라벨도 없고 푸터는 `Open Folder…`. **작업 1 검증 완료** |

### iOS 시뮬레이터

iPhone 17(E2524D52)에 설치·실행 → 정상 기동, 크래시 없음, 다크 문서 브라우저 스크린샷
확보. 다만 **화면 상호작용은 못 했다** — 시뮬레이터 창이 같은 좌표에 있는 다른 앱 창
위로 올라오지 않아 클릭을 시뮬레이터에 전달할 수 없었다. iOS에서의 검색 바 조작·툴바
버튼 탭은 미검증.

## 미검증 항목

1. **iOS/iPadOS에서의 검색 UI 실제 조작** — 툴바 돋보기 버튼 탭, compact 폭에서의 바
   레이아웃(402pt에서 필드+카운트+3버튼이 겹치지 않는지), 스니펫 줄의 잘림, 소프트
   키보드가 올라온 상태에서의 스크롤. 빌드는 통과했고 로직은 하네스로 검증됐지만 화면은
   못 봤다. **QA 최우선 항목.**
2. **iPad regular 폭의 Find 버튼** — `RegularDetailChrome` 밴드 trailing에 추가했다.
   기존 sidebar 버튼과 44pt 규칙은 맞췄으나 실제 밴드에서의 배치는 미확인.
3. **`NSOpenPanel` 폴더 피커** — 이번에도 안 눌렀다. 다만 `adopt` 이후 경로 전체는
   디렉터리 실행 경로로 화면에서 검증됐으므로, 미검증 범위는 패널 자체로 좁아졌다.
4. **콜드 스타트에서 문서 창이 0개일 때의 entry-file 폴백** — 이 머신에서는 항상 직전
   문서(`ROADMAP.md`)가 복원돼 `NSDocumentController.shared.documents.isEmpty`가 false라
   폴백이 발동하지 않았다. 로직은 하네스(`preferredEntryFile`)로만 검증. 마크다운이 없는
   폴더로 실행하면 창 없이 남는 것은 알려진 한계.
5. **VoiceOver 실주행** — 검색 바에 `accessibilityLabel`(카운트는 "Match 3 of 12"로
   풀어 읽게), 이전/다음/닫기 라벨을 붙였지만 실제 로터 주행은 안 했다.
6. **하이라이트 색 대비의 픽셀 측정** — `#6E5518` × `#D0D0D0` = 계산상 4.58:1(AA 통과)
   이지만 렌더 결과를 측정하진 않았다.

## `project.yml` 변경 여부

**변경 없음.** `sources: [path: MarkdownViewer]`가 디렉터리 전체를 가져가므로 새
`MarkdownViewer/Search/` 디렉터리와 4개 신규 파일이 자동 포함된다. 델리게이트 등록은
`@NSApplicationDelegateAdaptor`로 코드에서 하므로 Info.plist 키도 불필요.

다만 xcodegen은 생성 시점에 디렉터리를 개별 파일 참조로 펼치므로 **`xcodegen generate`는
실행했다**(신규 파일 4개가 프로젝트에 들어가야 함). `MarkdownViewer.xcodeproj`는
gitignore 대상이라 커밋하지 않았다.

## 오케스트레이터가 알아야 할 것

- **`CLAUDE.md`의 "macOS GUI는 이 환경에서 검증 불가" 서술을 정정했다.** 이번 세션에서
  `screencapture -R`, `simctl io screenshot`, System Events 접근성 모두 동작했다. 이후
  라운드에서 "환경상 불가"로 넘기기 전에 다시 시도할 것. 단, GUI를 건드리는 것은 오너의
  라이브 세션을 건드리는 것이므로 설치본이 아니라 DerivedData 빌드를 `open -n`으로 띄울 것.
- `WorkspaceStore`가 `static let shared`가 됐다. 앞으로 어떤 창 단위 상태도 여기로
  올라가면 안 된다 — doc 주석에 경고를 넣어 뒀지만 리뷰에서도 봐 주면 좋겠다.
- Core에 요청할 것 없음. `MarkdownTextSearch`는 필요한 것을 그대로 제공했고 시그니처
  불일치도 없었다.
