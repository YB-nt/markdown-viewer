# 67 — App: 검색 바 컴팩트 리파인 + 레거시 지속 상태 정리 확장

날짜: 2026-09-02
담당: swiftui-app-engineer
입력: 오케스트레이터 지시 (작업 A / 작업 B), `_workspace/62_input.md`, `64_app_summary.md`, `65_qa_report.md`, `66_app_summary.md`
브랜치: `agent-a7b50c2a2e9e54f56` (격리 워크트리), base `adf6ab5`
커밋: `750c2ac` — `refactor(app): compact the find bar to one row; sweep the legacy defaults domain`

---

## 소비한 Core API

**없음 — 이번 변경은 Core를 건드리지 않는다.** 기존 소비 API 그대로:

| API | 어디서 | 변화 |
|-----|--------|------|
| `MarkdownTextSearch.matches(in:query:caseSensitive:)` | `DocumentSearchState.recompute(in:)` | 없음 |
| `MarkdownSearchMatch.headingIndex` | `currentAnchor` → `proxy.scrollTo` | 없음 |
| `MarkdownSearchMatch.lineText` | `currentSnippet` | **소비처만 이동** — 두 번째 줄 `Text` → 카운트의 `.help` + `accessibilityValue` |
| `MarkdownSearchMatch.lineNumber` | `DocumentSearchBar.matchContext` | **신규 소비** (기존 public 필드, 시그니처 변경 없음) |

`import MarkdownViewerCore`만 유지. `import Markdown` 없음. `swift-core-engineer` 재호출 불필요.

---

## 변경된 파일

| 파일 | 변경 | 성격 |
|------|------|------|
| `MarkdownViewer/Views/DocumentSearchBar.swift` | 2줄 `VStack` → 단일 `HStack`, 레이아웃 상수화, 카운트 조건부 렌더 + `.help`/`accessibilityValue`, doc 재작성 | 작업 A (뷰 레이어) |
| `MarkdownViewer/Search/DocumentSearchState.swift` | `currentSnippet` / `countLabel` doc 주석만 갱신 (**로직 0줄 변경**) | 작업 A |
| `MarkdownViewer/Workspace/WorkspaceStore.swift` | `legacyBundleDomain` 상수 신규, `purgeLegacyPersistedStateIfNeeded()`가 두 도메인 정리, doc 갱신 | 작업 B |
| `_workspace/43_harness/main.swift` | §4에 두 도메인 커버 어서션 5개 추가 (40 → 45) | 작업 B |
| `_workspace/43_harness/README.md` | §4 확장 사유 기록 | 작업 B |

`project.yml` **변경 없음** — 소스 파일 추가/삭제가 없다 (기존 5개 파일 내용만 수정).
`xcodegen generate`는 지시대로 실행해 프로젝트가 최신임을 확인했다.
`InlineTextBuilder.swift`는 손대지 않았다 — 그 파일의 `searchHighlightQuery` doc은
"카운트와 하이라이트는 서로 다른 두 검색"이라는 사실만 설명하고 스니펫 **줄**을 언급하지
않아서, 이번 이동으로 틀려지는 문장이 없었다.

---

## 작업 A — 검색 바 컴팩트 리파인

### 선택한 안: (a) 스니펫 줄 제거 + 카운트로 이관

지시가 제시한 (a)/(b) 중 **(a)** 를 골랐다. 근거:

- macOS의 find bar(Safari / TextEdit / Xcode)는 **어느 것도 소스 라인 줄을 갖지 않는다.**
  "맥의 디자인 기준"을 참고하라는 지침의 직접적 귀결이다.
- (b)의 disclosure chevron은 **컨트롤을 하나 더 늘린다.** "최대한 가릴 것은 가리고"가
  목표인데, 가리기 위해 새 버튼을 한 줄에 추가하면 순증이다. 이 바는 탭 스트립과 본문
  사이에 상주하므로 차지한 1pt마다 문서 1pt가 화면에서 사라진다.
- macOS에는 **비용 0의 progressive disclosure가 이미 있다** — 툴팁. `.help()`는 레이아웃을
  전혀 쓰지 않으면서 "자세히는 여기"를 맥 관례대로 제공한다.

### 스니펫을 어디로 옮겼나 (삭제가 아니라 이동)

`64_app_summary.md`가 스니펫을 둔 이유 — 하이라이트는 **렌더된** 문자열을 재검색하므로
마크업 안의 매치(`##` 검색 등)를 칠할 수 없고, 그때 "카운트는 4인데 화면엔 아무것도
없다"는 상태를 설명할 수단이 필요하다 — 는 그대로 살아 있고, 세 곳으로 옮겼다:

| 이동처 | 내용 | 실측 확인 |
|--------|------|-----------|
| `.help(matchContext)` — 카운트에 호버 | `line 3: A document with enough **generate** hits …` | macOS AX `AXHelp` |
| `.accessibilityValue(matchContext)` — VoiceOver | 같은 문자열 | macOS AX `AXValue` |
| `DocumentSearchBar` 타입 doc 주석 | "One row, and why the snippet is no longer one of them" 절 전체 | 소스 |

`DocumentSearchState.currentSnippet` / `countLabel`의 doc 주석도 새 소비처를 가리키도록
갱신했다. **접근성은 오히려 늘었다**: 예전 스니펫 줄은 `"Match context: <line>"`이었고
줄 번호가 없었는데, 지금은 `line 3: <line>`으로 줄 번호까지 읽힌다.

### 단일 행 레이아웃 — 최종 형태

```
🔍  [TextField……………]  3 / 7  ∧  ∨  ✕
```

- 카운트는 **쿼리가 비어 있으면 아예 렌더하지 않는다** (Safari 방식). 0건일 때만
  `No results`. 이건 `countLabel`이 이미 `""`/`"No results"`/`"n / m"`을 내주고 있어서
  **뷰에서 `if !countLabel.isEmpty`로 감싼 것뿐이고, `countLabel` 로직은 한 줄도 안 바꿨다**
  (`_workspace/64_harness`가 `"1 / 7"` 문자열에 어서션을 걸고 있어 포맷 변경은 금지).
- 상수화한 값 (`#if os(iOS)` **블록을 새로 만들지 않고** 기존 `glyphSide` 블록 안에 합쳤다):

| 상수 | macOS | iOS | 이전 |
|------|-------|-----|------|
| `glyphSide` | 22 | **44 (F-1, 불변)** | 동일 |
| `controlSpacing` | **4** | **6 (불변)** | 6 / 6 |
| `barHorizontalPadding` | 8 | 8 | 10 |
| `barVerticalPadding` | 4 | 4 | 6 |

- **`.buttonStyle(.plain)` 유지** (지시의 `.borderless` 제안을 검토 후 기각). macOS에서
  `.borderless`는 레이블에 **accent 컬러 틴트**를 입히는데, 이 pane의 모든 색은
  `MarkdownTheme.dark`에서 의도적으로 온다. 테두리는 어느 쪽이든 없으므로 시각적으로
  동일하고, `.plain`만이 글리프의 `foregroundStyle`을 건드리지 않는다. 사유는 코드 주석에
  남겼다.
- SF Symbol은 이미 `chevron.up`/`chevron.down`/`xmark`로 통일돼 있어 변경 없음.

### 지시받은 금지사항 준수

| 금지 | 준수 |
|------|------|
| 오버레이/`safeAreaInset`/`ZStack` 금지 | `ContentView`의 detail `VStack` 형제 그대로. `ContentView.swift` **미수정** |
| iOS 44pt 분기 되돌리기 금지 | `#else` 가지(22)와 `#if os(iOS)` 가지(44) 모두 유지, iOS spacing 6도 유지 |
| 하이라이트 경로 / ⌘F·⌘G·⇧⌘G / `FocusedValues` / 디바운스 / `scrollRequest` 미변경 | `DocumentSearchCommands.swift`, `InlineTextBuilder.swift`, `RenderBlockView.swift`, `MarkdownTableView.swift`, `ContentView.swift` **모두 미수정** |
| 열기/닫기·포커스 동작 유지 | `onAppear`/`onChange(of: focusRequest)`/`.keyboardShortcut(.cancelAction)` 원문 그대로 |

---

## 작업 A — 전후 비교 (macOS 실측)

**방법**: 워크트리 HEAD 빌드와 `adf6ab5` 대조군 빌드를 각각 `open -n -a`로 **별도
인스턴스** 기동(오너 설치본 `/Applications/MarkdownViewer.app`은 실행조차 하지 않았다 —
`ps`로 확인). 같은 픽스처 폴더(`/tmp/SearchBarFixture`, `generate` 7회 등장), 같은 창 크기
900×450, 같은 쿼리 `generate`. 치수는 스크린샷 눈대중이 아니라 **AX 트리의
`AXPosition`/`AXSize`** 를 Swift `AXUIElement` 워커로 읽었다.

### 치수

| 항목 | 이전 (`adf6ab5`) | 이후 (`750c2ac`) | 차이 |
|------|-----------------|-----------------|------|
| **바 전체 높이 (macOS)** | 742 → 791 = **49pt** | 742 → 772 = **30pt** | **−19pt** |
| 스니펫 줄 | `AXStaticText [3328,772 483x13] "Match context: Run \`xcodegen generate\`…"` | **없음** | 제거 |
| 버튼 3개 x좌표 | 3882 / 3910 / 3938 (피치 28) | 3888 / 3914 / 3940 (피치 26) | spacing 6→4 |
| 버튼 크기 | 22×22 | 22×22 | 불변 |
| 우측 여백 | 3960 → 창 우변 3970 = **10pt** | 3962 → 3970 = **8pt** | −2pt |
| 텍스트 필드 폭 | 499 | **513** | **+14pt** |
| 카운트 AX | `Value="Match 2 of 7"` (label만) | `Description="Match 1 of 7"` + `Value`/`Help`=`"line 3: …"` | 스니펫 이관 |
| 스크롤 뷰 높이 | 349 | **368** | **+19pt 본문** |

### 스크린샷 (스크래치패드, 커밋 안 함)

| 파일 | 내용 |
|------|------|
| `scratchpad/B_before_open.png` | `adf6ab5` — 2줄 바. 검색 필드 아래에 `Run \`xcodegen generate\` after editing project.yml…` 스니펫 줄이 보인다 |
| `scratchpad/A_after_final.png` | `750c2ac` — 동일 조건, **1줄**. 같은 `2 / 7` 상태에서 `1. Setup` 헤딩이 19pt 위로 올라와 표의 `regen | generate` 행까지 화면에 들어온다 |
| `scratchpad/A_open.png` | `1 / 7` 초기 상태, 하이라이트 7곳(문단·인라인코드·코드블록) 정상 |
| `scratchpad/A_noresults.png` | `zzzznope` → `No results` |
| `scratchpad/probe_iphone_after.png` | iPhone 402pt 3케이스 |

### 실제 구동으로 확인한 동작 (macOS)

`open -n -a` 인스턴스에 `key code 3`(⌘F) / `key code 5`(⌘G) / `key code 53`(Esc)를 보내고
매 단계마다 AX 트리를 다시 읽었다. `keystroke … using command down`이 전달되지 않는
제약은 지시대로 `key code`로 회피했다. 한 가지 새 제약: 오너가 같은 세션에서 Safari/Brave를
쓰고 있어 포커스가 수시로 빼앗긴다 — `open -a`로 활성화를 **최대 12회 재시도**하는 루프를
쓰고, 매번 frontmost를 검사해 아니면 키를 아예 보내지 않도록 했다(다른 앱에 키가 새는 것을
막기 위해).

| # | 동작 | 결과 |
|---|------|------|
| 1 | ⌘F (쿼리 비어 있음) | 바 열림, **카운트 요소가 AX 트리에 아예 없음**, 필드 폭 541(전폭). 바 높이 30pt |
| 2 | `zzzznope` 입력 | `AXStaticText Description="No results" Help="No results"` — 매치가 없어 `matchContext`가 nil이므로 help가 카운트 문자열로 폴백 |
| 3 | `generate` 입력 | `Description="Match 1 of 7"`, `Value`/`Help`=`"line 3: A document with enough **generate** hits…"`. 화면에 7곳 하이라이트 |
| 4 | ⌘G | `Match 2 of 7`, `Value`/`Help`=`"line 7: Run \`xcodegen generate\` after editing project.yml…"` — **툴팁/AX 값이 현재 매치를 따라간다** |
| 5 | Esc | 바 사라짐(스크롤 뷰가 742부터 398 높이로 복귀), 하이라이트 소멸 |

3번의 `Value`가 소스 라인(`**generate**` 마크업 포함)이라는 점이 이 이관이 의미를 잃지
않았다는 증거다 — 화면에는 `generate`만 칠해지지만 툴팁은 마크업까지 보여준다.

### iOS 402pt 재검증 (F-1 회귀 없음)

`scratchpad/SearchBarProbe/`(65/66이 만든 프로브 — 앱의 **진짜** `DocumentSearchBar.swift` /
`DocumentSearchState.swift` / `MarkdownTheme.swift`를 복사 컴파일)를 재사용해 수정본으로
다시 빌드하고, in-process `UIAccessibility` 워크(`_AXSSetAutomationEnabled` + 3초 settle)로
프레임을 읽었다. XCUITest 스냅샷이 아니다.

| 케이스 | Previous Match | Next Match | Close Find | 스니펫 요소 |
|--------|---------------|-----------|-----------|------------|
| A. 7 매치 | x=250 y=91.3 **44.0×44.0** | x=300 **44.0×44.0** | x=350 **44.0×44.0** | **없음** |
| B. `1 / 480` | x=250 y=180.7 **44.0×44.0** | x=300 **44.0×44.0** | x=350 **44.0×44.0** | **없음** |
| C. 결과 없음 | x=250 y=270.0 **44.0×44.0** | x=300 **44.0×44.0** | x=350 **44.0×44.0** | **없음** |

- **44pt 유지**: 9개 전부 정확히 `44.0 × 44.0`. F-1 회귀 없음.
- **겹침 0**: 구간 250–294 / 300–344 / 350–394, 피치 50 (44 + spacing 6). iOS spacing을
  줄이지 않은 이유가 이것이다.
- **402pt 수납**: 마지막 버튼 우변 394.0 = 402 − 8(패딩). 정확히 맞는다. 패딩을 10→8로
  줄였으므로 이전(392)보다 여유가 늘었지 줄지 않았다.
- **카운트 폭 흡수**: `Match 1 of 480`(w=38)이어도 필드가 172.7pt로 줄며 흡수, 잘림 없음.
- **바 높이**: 87.3–139.3 = **52pt** (44 + 4×2). 이전 71pt(56 + 스니펫 15) 대비 **−19pt**.
- 케이스 A/B/C 바 간격이 이전 107.4pt → 89.4pt로 18pt 줄어든 것도 같은 값의 재확인이다.

---

## 작업 B — 레거시 지속 상태 정리 범위 확장

### 정리 대상 도메인 목록과 근거

| # | 도메인 | 정리? | 근거 |
|---|--------|-------|------|
| 1 | `UserDefaults.standard` (= 현행 번들 ID `com.markdownviewer.app.MarkdownViewer-macOS` / `-iOS`) | ✅ 유지 | 기존 동작 |
| 2 | `com.markdownviewer.app.MarkdownViewer` (접미사 없음) | ✅ **신규** | xcodegen이 `platform: [iOS, macOS]` 멀티플랫폼 타깃에 접미사를 붙이기 전 빌드가 쓴 도메인. **실측**: `~/Library/Preferences/com.markdownviewer.app.MarkdownViewer.plist`에 `workspace.rootBookmark` 848바이트 잔존 |
| 3 | `com.markdownviewer.app.MarkdownViewer-iOS` | ❌ **하지 않음** | iOS의 defaults 도메인은 **앱 컨테이너 단위**다. macOS 프로세스가 그 suite를 열면 이 머신에서 한 번도 돈 적 없는 앱 이름의 **빈 plist를 새로 만든다** — 치우려던 쓰레기를 만들어내는 셈이다. iOS 빌드는 자기 `.standard`를 정리하며, iOS 북마크가 있을 수 있는 곳은 거기뿐이다 |

3번 판단 근거는 `WorkspaceStore.legacyBundleDomain`의 doc 주석에도 박아 두었다.

### 구현

```swift
func purgeLegacyPersistedStateIfNeeded() {
    guard !didPurgeLegacyState else { return }
    didPurgeLegacyState = true
    defaults.removeObject(forKey: Self.legacyBookmarkKey)
    UserDefaults(suiteName: Self.legacyBundleDomain)?
        .removeObject(forKey: Self.legacyBookmarkKey)
}
```

- **멱등성 유지**: `didPurgeLegacyState` 가드는 그대로고, **한 번의 호출에서 두 도메인을
  모두** 처리한다.
- **옵셔널 처리**: `init(suiteName:)`은 failable이다(현재 앱 자신의 도메인 이름이거나 열 수
  없는 이름이면 nil). 도달 불가 = 치울 것이 없다는 뜻이므로 `?.`로 조용히 건너뛰고
  `lastError`에 올리지 않는다. 접미사 없는 빌드로 회귀해 두 도메인이 같아지면 두 번째
  제거는 no-op이다.
- **복원 코드 없음.** `restoreIfNeeded` 부활 없음, 값을 **읽는** 코드조차 없다. `removeObject`
  두 줄이 전부다. 그 금지를 메서드 doc에 명시했다.
- `legacyBookmarkKey` 주석도 갱신했고, 타입 doc의 "Lifetime" 절에 "두 도메인 중 어느
  쪽이든"을 추가했다.

### 실측: 정리 전후

```
정리 전:  com.markdownviewer.app.MarkdownViewer  →  workspace.rootBookmark = 848 bytes
정리 후:  Domain com.markdownviewer.app.MarkdownViewer does not exist
```

(하네스 §4가 실제로 `purgeLegacyPersistedStateIfNeeded()`를 돌려 지웠다. plist는 키가
비면서 사라졌다.)

---

## HEAD에 자동 복원 경로가 없음 — 재확인

`grep -rn "adopt" MarkdownViewer --include="*.swift"` 로 전수 조사한 **호출 지점 3개**
(정의부·주석 제외):

| # | 호출 지점 | 트리거 | 지속 상태에서 자동? |
|---|----------|--------|-------------------|
| 1 | `Views/WorkspaceSidebar.swift:375` — `OpenFolderButton(onPick: { workspace.adopt($0) })` | 사용자가 사이드바 "Open Folder…" 클릭 → 폴더 피커에서 선택 | ❌ 사용자 명시 조작 |
| 2 | `Views/WorkspaceSidebar.swift:385` — 동일 (Change Workspace Folder) | 사용자가 폴더 변경 클릭 | ❌ 사용자 명시 조작 |
| 3 | `Workspace/DirectoryLaunch.swift:51` — `WorkspaceStore.shared.adopt(url)` in `DirectoryLaunch.route(_:)` | `MarkdownViewerAppDelegate.application(_:open:)`이 넘긴 URL이 **실존 디렉터리일 때만** | ❌ 인자로 받은 URL. `open -a … <dir>` / `mdview <dir>` |

(`WorkspaceRootAccess.adopt`는 이름만 같은 별개 타입의 팩토리로, `WorkspaceStore.adopt`
안에서만 불린다.)

앱 시작 경로도 함께 훑었다:

- `MarkdownViewerApp.swift` — `workspace`는 `WorkspaceStore.shared` 참조뿐, `adopt` 호출 없음.
  `@NSApplicationDelegateAdaptor`가 붙지만 delegate의 진입점은 3번뿐이다.
- `ContentView.swift:307` `.onAppear` — 호출하는 것은 `purgeLegacyPersistedStateIfNeeded()`
  **하나**이고, 그 메서드는 이제 `removeObject` 두 줄이 전부다.
- `WorkspaceStore.swift` — `restoreIfNeeded` 없음, `bookmarkData`/`resolvingBookmarkData` 없음,
  `UserDefaults` **읽기** 호출 없음(`data(forKey:)`/`object(forKey:)` 0건).

**결론: 앱 시작 시 지속 상태로부터 워크스페이스가 자동 복원되는 경로는 HEAD에 존재하지
않는다.** 조사 결과가 오케스트레이터의 사전 판단과 일치한다. 이 결론은 코드 읽기만이 아니라
`_workspace/43_harness/` §4가 실행으로도 지킨다("a fresh store starts with no workspace",
"the purge does not adopt anything", "a legacy bookmark is deleted, not resolved").

---

## 하네스 결과

`_workspace/43_harness/` — **45/45 PASS, `ALL PASS`** (이전 40/40에서 5개 추가).

```
swiftc -swift-version 6 -target arm64-apple-macos14.0 -parse-as-library \
  MarkdownViewer/Workspace/{WorkspaceScanner,WorkspaceRootAccess,WorkspaceStore,DocumentSession,DirectoryLaunch}.swift \
  _workspace/43_harness/main.swift -o /tmp/wsharness
/tmp/wsharness "$W"
```

§4에 추가한 어서션 5개 (전부 PASS):

| 어서션 | 목적 |
|--------|------|
| `fixture: the legacy bundle-id domain is reachable` | `UserDefaults(suiteName:)`가 nil이 아님을 먼저 확인 (아니면 뒤 검증이 공허해진다) |
| `fixture: both domains now hold a bookmark` | 두 도메인에 심는 데 성공했는지 |
| `the un-suffixed bundle-id domain is swept by the same call` | **핵심** — 호출 한 번으로 옛 도메인도 지워진다 |
| `sweeping the legacy domain still adopts nothing` | 넓힌 정리가 복원으로 변질되지 않았는지 (`root`/`files`/`lastError` 전부 비어야) |
| `the purge is idempotent across both domains` | 두 번째 호출이 어느 도메인도 되살리지 않음 |

§4의 기존 "역전된" 어서션(비영속 검증)은 하나도 건드리지 않았다 — 영속화가 다시 들어오면
여전히 여기서 깨진다. README에도 확장 사유를 기록했다.

`_workspace/64_harness/`(검색 상태)는 **재실행하지 않았다**: 이번 작업 A는 순수 뷰 레이어라
`DocumentSearchState`의 로직이 한 줄도 바뀌지 않았고(doc 주석만), 그 하네스가 어서션을 거는
`countLabel` 포맷 `"1 / 7"`도 그대로다. 대신 그 하네스가 검증하던 것을 macOS 실제 구동
(위 5단계)과 iOS 프로브로 다시 확인했다.

---

## 빌드 결과 — 3플랫폼

| 명령 | 결과 | 컴파일러 경고 |
|------|------|--------------|
| `xcodegen generate` | ✅ `Created project at …/MarkdownViewer.xcodeproj` | — |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | ✅ `** BUILD SUCCEEDED **` | **0** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | ✅ `** BUILD SUCCEEDED **` | **0** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | ✅ `** BUILD SUCCEEDED **` | **0** |

`grep 'warning:' | grep -v appintentsmetadataprocessor` 기준 3플랫폼 모두 0건.
macOS 로그에 남는 두 줄은 컴파일러 경고가 아니다:
`appintentsmetadataprocessor … No AppIntents.framework dependency found`(이 앱은 AppIntents
미사용, 상시 로그)와 `xcodebuild: WARNING: Using the first of multiple matching destinations`
(arm64/x86_64 중 arm64 선택 — destination 해석 메시지).

---

## xcodegen 재생성 여부

**실행함.** 다만 `project.yml` 변경 없음, 소스 파일 추가/삭제 없음 — `sources: [path: MarkdownViewer]`가
디렉터리 전체를 가리키므로 원래 필수는 아니지만 지시대로 실행해 최신임을 확인했다.

---

## 검증하지 못한 것

- **iPad(regular 폭) 검색 바 온스크린**: 빌드만 확인. 폭이 훨씬 넓은 쪽이라 수납 문제가
  생길 여지가 없고, macOS와 같은 22pt/4pt 상수를 쓰는 것도 아니어서(iPad는 iOS 가지 →
  44pt/6pt) iPhone 402pt 실측이 더 빡빡한 조건이다.
- **실제 손가락 탭 / 실제 VoiceOver 커서 주행**: 시뮬레이터 창에 합성 입력이 전달되지 않는
  기존 제약(`65_qa_report.md` M-1) 그대로. 측정한 것은 탭 타깃의 **크기와 위치**, 그리고
  AX 요소의 **레이블/값/헬프**이지 실제 탭·발화가 아니다.
- **`.help` 툴팁이 화면에 실제로 뜨는 모습**: `AXHelp` 속성이 붙어 있음을 AX 트리로
  확인했으나, 포인터를 올려 툴팁 창이 그려지는 것을 촬영하지는 못했다(호버를 유지한 채
  스크린샷을 찍으려면 포인터 위치를 고정해야 하는데, 이 세션은 오너가 같은 화면을
  쓰고 있어 포인터를 오래 점유하지 않기로 했다).
- **⌘F 재호출 시 쿼리 전체 선택**: 기존 doc 주석은 "field is focused *and* the text
  selected"라고 적고 있으나, 실제 구동에서 재호출 시 텍스트가 **선택되지 않고 뒤에 이어
  입력**되는 것을 관찰했다. **이번 변경과 무관한 선행 동작**이며(포커스 관련 코드는 한 줄도
  건드리지 않았다) 지시가 "기존 동작 유지"였으므로 그대로 두었다. 별도 이슈로 다룰 가치가
  있어 여기 기록해 둔다.
- **오너 설치본**: `/Applications/MarkdownViewer.app`은 실행하지도, 건드리지도 않았다
  (`ps`로 확인 — 테스트 중 떠 있던 프로세스는 DerivedData 빌드와 `/tmp/mvcontrol_dd`
  대조군뿐이었고, 둘 다 종료·삭제했다). 시스템 prefs, `CLAUDE.md`, `docs/`도 미변경.
