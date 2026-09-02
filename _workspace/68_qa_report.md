# 68 — QA Report: 컴팩트 find bar + 레거시 defaults 도메인 정리

날짜: 2026-09-02
담당: swift-boundary-qa
검증 대상: `adf6ab5` (F-1 수정) / `750c2ac` (작업 A+B) / `1f4f61e` (docs) — `main` HEAD `1f4f61e`
입력: `_workspace/65_qa_report.md`, `66_app_summary.md`, `67_app_summary.md`, `62_input.md`
격리: 없음 (지시대로 메인 워킹트리에서 직접 검증)

---

## 요약

| 구분 | 개수 |
|------|------|
| **통과 (PASS)** | 46 |
| **실패 (FAIL)** | **0** |
| **미검증 (M)** | 3 (M-1 축소 / M-2 / M-3) |

**병합·릴리스 차단 사유 없음.** `65_qa_report.md`의 F-1은 해소됐고 회귀도 없다.
`66`/`67_app_summary.md`가 주장한 수치는 **전부 독립적으로 재현**됐다 — 인용이 아니라
다시 측정한 값이다.

이번 라운드의 가장 큰 소득은 검증 자체가 아니라 **환경 제약 하나가 사라진 것**이다:
세 라운드 연속 "시뮬레이터에 합성 입력이 전달되지 않는다"로 미뤄 온 M-1이,
**실제 탭이 동작하는 것을 확인**하면서 대부분 해소됐다 (5절, 7절).

---

## 1. 빌드 / 테스트

| 명령 | 결과 | 컴파일러 경고 |
|------|------|--------------|
| `swift build --package-path MarkdownViewerCore` | ✅ `Build complete!` | 0 |
| `swift test --package-path MarkdownViewerCore` | ✅ **68 tests, 0 failures** | 0 |
| `xcodegen generate` | ✅ `Created project at …/MarkdownViewer.xcodeproj` | — |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | ✅ `** BUILD SUCCEEDED **` | **0** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination '…iPhone 17' build` | ✅ `** BUILD SUCCEEDED **` | **0** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination '…iPad Pro 13-inch (M5)' build` | ✅ `** BUILD SUCCEEDED **` | **0** |

- 경고 판정 기준: `grep 'warning:' | grep -v appintentsmetadataprocessor` → 3플랫폼 모두 **0건**.
- **Core 테스트 개수 68건 — 직전 라운드(65)와 동일.** 이번 커밋들이 Core를 건드리지 않았다는
  주장과 일치한다(`git diff adf6ab5..1f4f61e -- MarkdownViewerCore/` → 빈 diff).
- 지시가 언급한 SourceKit/IDE의 "Cannot find type…" 진단은 **빌드에서 재현되지 않는다.**
  6종 빌드가 전부 통과하므로 지시의 추정대로 단독 분석 노이즈다. `xcodebuild`가 authoritative.

### 로직 하네스

| 하네스 | 결과 |
|--------|------|
| `_workspace/43_harness/` | ✅ **45/45 PASS**, `ALL PASS` (exit 0) |

`67_app_summary.md`의 "40 → 45" 주장과 일치. 실제 앱 소스
(`MarkdownViewer/Workspace/{WorkspaceScanner,WorkspaceRootAccess,WorkspaceStore,DocumentSession,DirectoryLaunch}.swift`)를
`swiftc`로 직접 컴파일하므로 통과 = 출하 코드가 통과.

> **주의 기록**: README의 픽스처 문자열을 줄여 쓰면 `Alpha's text is loaded` /
> `Guide is active` 2건이 FAIL한다(`main.swift:64,69`가 픽스처 본문을 `contains`로 검사).
> 코드 결함이 아니라 픽스처 계약이며, 실제로 한 번 겪었으므로 남겨 둔다 —
> **README의 픽스처를 글자 그대로 쓸 것.**

---

## 2. 변경 범위 (diff 실측)

`git diff --name-status adf6ab5..1f4f61e`:

```
M  MarkdownViewer/Search/DocumentSearchState.swift
M  MarkdownViewer/Views/DocumentSearchBar.swift
M  MarkdownViewer/Workspace/WorkspaceStore.swift
M  _workspace/43_harness/main.swift
M  _workspace/43_harness/README.md
A  _workspace/67_app_summary.md
```

- **`project.yml` diff 비어 있음** ✅ (`git diff adf6ab5..1f4f61e -- project.yml`)
- **신규/삭제 소스 파일 0건** ✅ — 앱 타겟 변경은 기존 3파일 내용뿐.
- 금지 대상으로 지정된 파일 전부 **무변경** ✅ (`git diff --stat` 빈 출력):
  `DocumentSearchCommands.swift`, `InlineTextBuilder.swift`, `ContentView.swift`,
  `RenderBlockView.swift`, `MarkdownTableView.swift`, `MarkdownViewerApp.swift`,
  `DirectoryLaunch.swift`, `DocumentSession.swift`.

---

## 3. 작업 A — 컴팩트 find bar : ✅ 통과

### 3.1 `DocumentSearchState.swift`가 정말 doc 주석만인가 — ✅ 확인

`git diff`의 추가/삭제 라인이 **전부 `///` 접두**다. 로직 라인 변경 0줄.

| 항목 | 판정 |
|------|------|
| `countLabel` 본문 (`""` / `"No results"` / `"n / m"`) | 불변 ✅ |
| `currentSnippet` 본문 | 불변 ✅ |
| `recompute(in:)` 시그니처·본문 | 불변 ✅ |
| `advance(by:)` 시그니처·본문 (wrap 산술, `scrollRequest += 1`) | 불변 ✅ |
| `requestScrollToCurrent()` | 불변 ✅ |
| `scrollRequest` 단조 카운터 | 불변 ✅ |
| 디바운스(`ContentView` `.task(id:)` 250ms) | 파일 자체가 무변경 ✅ |
| ⌘F/⌘G/⇧⌘G, `FocusedValues` | `DocumentSearchCommands.swift` 무변경 ✅ |
| `searchHighlightQuery` 하이라이트 경로 | `InlineTextBuilder.swift` 무변경 ✅ |

`67_app_summary.md`의 "task A stayed inside the one view" 주장은 **사실**이다.

### 3.2 단일 행 레이아웃 — ✅ 실물 확인

`body`가 `VStack(alignment:.leading, spacing:2) { controls; if let snippet … Text(snippet) }`
에서 **단일 `HStack(spacing: Self.controlSpacing)`** 으로 바뀌었고, 스니펫 `Text`와
그 `accessibilityLabel("Match context: …")`가 통째로 삭제됐다.

정보 이관처(코드 실물):

```swift
Text(search.countLabel)
    .help(matchContext ?? search.countLabel)
    .accessibilityLabel(countAccessibilityLabel)
    .accessibilityValue(matchContext ?? "")
…
private var matchContext: String? {
    guard let snippet = search.currentSnippet, let match = search.currentMatch else { return nil }
    return "line \(match.lineNumber): \(snippet)"
}
```

**macOS 실행 중인 앱의 AX 트리로 실측** (DerivedData 빌드를 `open -n -a`로 별도 기동):

```
AXStaticText [3860,750 24x14] D="Match 1 of 6"
                              V="line 3: A document with enough generate hits to step through."
                              H="line 3: A document with enough generate hits to step through."
```

- `D`(accessibilityLabel) = 카운트, `V`(accessibilityValue) = 줄번호+소스라인,
  `H`(help/툴팁) = 동일. **세 곳 이관이 화면에서 확인됨** ✅
- `Match context` 라벨 요소는 트리에서 **0건** — 스니펫 행이 실제로 사라졌다 ✅
- 줄번호 정확성: 픽스처의 해당 문단은 소스 3행 → `line 3` ✅ (`lineNumber` 신규 소비 정상)

### 3.3 쿼리가 비었을 때 카운트가 감춰지는가 — ✅ 두 플랫폼에서 실측

| 플랫폼 | 관측 |
|--------|------|
| macOS (실앱 AX) | ⌘F 직후 `Match…`/`No results` 요소가 **트리에 아예 없음**, 텍스트 필드 폭 541(전폭). 한 글자 입력 후 카운트 등장 + 필드 513으로 축소 |
| iOS (실앱 스크린샷) | Find 탭 직후 `Find in document` 플레이스홀더만, 카운트 없음. 입력 후 카운트 등장. 다시 비우면 카운트 소멸 |

Safari 방식 구현 확인 ✅. 뷰 조건은 `if !search.countLabel.isEmpty`이고 `countLabel` 로직은
불변이므로, 포맷에 어서션을 건 `64_harness`도 깨지지 않는다.

### 3.4 F-1 회귀 없음 — ✅ 프로브 재측정 + **실제 탭 성공**

`scratchpad/SearchBarProbe/`를 **재빌드해 재측정**했다. 프로브의 복사본이 HEAD와
**바이트 동일**함을 먼저 확인(`diff -q` → `DocumentSearchBar` / `DocumentSearchState` /
`MarkdownTheme` 3파일 모두 IDENTICAL). in-process `UIAccessibility` 워크
(`_AXSSetAutomationEnabled` + 3초 settle) 결과, iPhone 17 / 402pt:

| 케이스 | Previous Match | Next Match | Close Find |
|--------|---------------|-----------|-----------|
| A. 7 매치 | x=250.0 y=91.3 **44.0×44.0** | x=300.0 **44.0×44.0** | x=350.0 **44.0×44.0** |
| B. `1 / 480` | x=250.0 y=180.7 **44.0×44.0** | x=300.0 **44.0×44.0** | x=350.0 **44.0×44.0** |
| C. 결과 없음 | x=250.0 y=270.0 **44.0×44.0** | x=300.0 **44.0×44.0** | x=350.0 **44.0×44.0** |

- 9/9 정확히 44.0×44.0 ✅ / 피치 50pt, 구간 250–294 · 300–344 · 350–394 **교집합 없음** ✅
- 마지막 버튼 우변 394.0 = 402 − 8(패딩). 수납됨 ✅
- 카운트 `Match 1 of 480`(w=38, x=206..244)이 첫 버튼(250)과 6pt 여유 ✅
- **스니펫 요소 0건** (3케이스 전부) ✅
- macOS는 22×22 유지, 피치 26(=22+4) — 실앱 AX로 확인 ✅

**그리고 이번엔 크기 측정에서 멈추지 않았다.** 시뮬레이터에 실제 탭이 전달되는 것을
발견해(5절), **44pt 프레임 안이지만 옛 22pt 박스 바깥**인 좌표를 골라 눌렀다:

| 탭 지점 (device pt) | 옛 22pt 박스 기준 | 결과 |
|--------------------|------------------|------|
| Next Match (304, 96) — 좌 7pt·상 6pt 바깥 | **빗나갔을 좌표** | `2 / 7` → **`3 / 7`** ✅ |
| Previous Match (254, 96) — 동일 마진 | **빗나갔을 좌표** | `3 / 7` → **`2 / 7`** ✅ |
| Close Find (372, 113) | — | `dismiss()` 발동 확인 ✅ |

즉 **넓어진 히트 영역이 보고된 프레임 값이 아니라 실제로 먹는다**는 것이 확인됐다.
F-1은 "수치상 해소"가 아니라 **동작상 해소**다.

### 3.5 오버레이가 아니라 형제 멤버인가 — ✅ 화면에서 증명

`DocumentSearchBar`에 `safeAreaInset`/`ZStack` 없음. `overlay`는 1건이지만
`alignment: .bottom`의 **1px 구분선**용이고 기존부터 있던 것이다(콘텐츠 위 레이어링 아님).

**결정적 근거는 AX 좌표다.** macOS 실앱에서 바가 열리고 닫힐 때:

| 상태 | 디테일 `AXScrollArea` |
|------|----------------------|
| 바 닫힘 | `[3318,742 652x398]` |
| 바 열림 | `[3318,772 652x368]` |

바 요소는 y 742–772를 차지하고 스크롤 뷰는 **정확히 772에서 시작**한다 — 겹침 0.
오버레이였다면 스크롤 뷰 원점과 높이가 그대로였을 것이다. Escape로 닫으면
`[…,82 …x1358]`로 **30pt를 그대로 반환**한다. `ContentView`의 detail `VStack` 형제 ✅

### 3.6 치수 축소 — ✅ 재현

| 항목 | 실측 |
|------|------|
| macOS 바 높이 | **30pt** (742→772). `67_app_summary.md`의 30pt(이전 49pt)와 일치 |
| macOS 버튼 피치 | **26pt** (3888/3914/3940) = 22 + spacing 4 |
| iOS 바 높이 | **52pt** (케이스 간격 89.4pt로 교차 확인) = 44 + 4×2 |
| iOS 버튼 피치 | **50pt** = 44 + spacing 6 (iOS spacing 미축소 확인) |

### 3.7 실조작 시나리오 (macOS 실앱)

| # | 조작 | 결과 |
|---|------|------|
| 1 | ⌘F (`key code 3`) | 바 열림, 카운트 없음, 필드 전폭 |
| 2 | `generate` 입력 | `Match 1 of 6` — 픽스처 실제 출현수 6과 일치 |
| 3 | ⌘G ×N (`key code 5`) | 1→2→3→4→5→6 순차 전진 ✅ |
| 4 | ⌘G (6에서) | **`1 / 6`으로 wrap** ✅ |
| 5 | ⇧⌘G | 역방향 감소 ✅ |
| 6 | 매 단계 `V`/`H` | `line 3:` → `line 7:` 로 **현재 매치를 따라감** ✅ |
| 7 | Escape (`key code 53`) | 바 닫힘 + 30pt 반환 ✅ |

> **환경 함정 기록**: ⌘G가 "먹히지 않는" 것처럼 보인 구간이 있었으나, 원인은 앱이 아니라
> **다른 앱이 포커스를 도로 가져가 키가 엉뚱한 곳으로 간 것**이었다
> (`frontmost` 확인 시 `Claude`). 같은 osascript 안에서 frontmost를 세우고 **검증한 뒤에만**
> 키를 보내는 가드를 넣자 6/6 전부 전진했다. 다음 라운드도 이 가드를 쓸 것 —
> 가드 없이 보내면 오탐이 나고, 오너의 다른 앱으로 키가 새기까지 한다.

---

## 4. 작업 B — 레거시 정리 확장 : ✅ 통과

### 4.1 구현 대조

```swift
@ObservationIgnored
private static let legacyBundleDomain = "com.markdownviewer.app.MarkdownViewer"

func purgeLegacyPersistedStateIfNeeded() {
    guard !didPurgeLegacyState else { return }
    didPurgeLegacyState = true
    defaults.removeObject(forKey: Self.legacyBookmarkKey)
    UserDefaults(suiteName: Self.legacyBundleDomain)?
        .removeObject(forKey: Self.legacyBookmarkKey)
}
```

| 요구 | 판정 |
|------|------|
| 한 번의 guarded 호출에서 두 도메인 정리 | ✅ `didPurgeLegacyState` 가드 안에 두 `removeObject` |
| `suiteName` nil 가드 | ✅ `?.` 옵셔널 체이닝, `lastError`에 올리지 않음(도달 불가 = 치울 것 없음) |
| 멱등성 | ✅ 가드 그대로. 하네스 `the purge is idempotent across both domains` PASS |
| 삭제 전용(읽기 없음) | ✅ `removeObject` 2줄이 전부 |

### 4.2 읽기 경로 부재 — ✅ 재확인 (가장 중요)

`MarkdownViewer/Workspace/WorkspaceStore.swift` 전수 grep:

| 패턴 | 건수 |
|------|------|
| `data(forKey:)` / `object(forKey:)` / `bool(forKey:)` / `string(forKey:)` / `value(forKey:)` / `url(forKey:)` | **0** |
| `resolvingBookmarkData` | **0** |
| `bookmarkData` | **0** |
| `restoreIfNeeded` | **0** (리포지토리 전체 1건은 `:188` **doc 주석**) |
| `UserDefaults` 등장 7건 | 주석 4 · `defaults` 계산 프로퍼티 1 · `removeObject` 2 — **읽기 0** |

**`adopt(_:)` 호출 지점 전수** (`grep -rn "\.adopt(" MarkdownViewer/`):

| # | 위치 | 트리거 | 지속 상태 자동? |
|---|------|--------|----------------|
| 1 | `Views/WorkspaceSidebar.swift:375` | 사이드바 "Open Folder…" → 폴더 피커 | ❌ 사용자 조작 |
| 2 | `Views/WorkspaceSidebar.swift:385` | "Change Workspace Folder" | ❌ 사용자 조작 |
| 3 | `Workspace/DirectoryLaunch.swift:51` | `application(_:open:)`이 넘긴 URL이 실존 디렉터리일 때 | ❌ 인자 URL |
| (4) | `WorkspaceStore.swift:234` `WorkspaceRootAccess.adopt(url)` | 별개 타입 팩토리, `WorkspaceStore.adopt` 내부 | — |

`.onOpenURL` 수정자 **0건** (grep 1건은 `DirectoryLaunch.swift:79`의 **doc 주석**).
`MarkdownViewerApp.swift` / `ContentView.swift` / `DirectoryLaunch.swift`에 지속 상태 기반
자동 `adopt` **없음**.

> **판정: 앱 시작 시 지속 상태로부터 워크스페이스가 자동 복원되는 경로는 HEAD에 존재하지 않는다.**
> 오케스트레이터의 사전 판단(오너 버그의 원인은 `/Applications`의 8/30 구버전)과 일치한다.

### 4.3 실앱 구동 검증 (이번 라운드 신규) — ✅

하네스만이 아니라 **출하 바이너리로** 확인했다. 두 도메인에 북마크를 심고 실앱을 띄웠다:

```
심기 전:  -macOS 도메인  workspace.rootBookmark = {length = 8, bytes = 0x0102030405060708}
          un-suffixed 도메인  workspace.rootBookmark = {length = 8, …}

실앱 1회 실행 후:
  com.markdownviewer.app.MarkdownViewer-macOS / workspace.rootBookmark → does not exist
  com.markdownviewer.app.MarkdownViewer       / workspace.rootBookmark → does not exist
```

같은 실행의 사이드바 AX 트리: **아웃라인 3행 + 푸터 `Open Folder…` 뿐**,
워크스페이스 섹션/헤더 없음 → 심어 둔 북마크가 **해석되지 않고 삭제**됐다 ✅
(작업 B가 "정리"이지 "복원"이 아님을 화면에서 확인)

### 4.4 하네스 §4 보강 — ✅

추가된 어서션 5개 전부 PASS:

```
PASS  fixture: the legacy bundle-id domain is reachable
PASS  fixture: both domains now hold a bookmark
PASS  the un-suffixed bundle-id domain is swept by the same call
PASS  sweeping the legacy domain still adopts nothing
PASS  the purge is idempotent across both domains
```

기존 "역전된" 비영속 어서션(`adopt writes nothing to UserDefaults`,
`a fresh store starts with no workspace`, `a legacy bookmark is deleted, not resolved`)은
**손대지 않았다** — 영속화가 다시 들어오면 여전히 여기서 깨진다 ✅
하네스가 심었다 지우므로 종료 후 잔존 키 0건도 확인했다.

---

## 5. 경계면 정합성 : ✅ 통과

### 5.1 레이어 분리

```
grep -rn "import SwiftUI|import UIKit|import AppKit" MarkdownViewerCore/Sources/   → 0건
grep -rn "^import Markdown$"                          MarkdownViewer/              → 0건
```

### 5.2 App → Core 호출부 (양쪽 동시 읽기)

| App 호출부 | Core 실물 (`MarkdownTextSearch.swift`) | 판정 |
|-----------|--------------------------------------|------|
| `DocumentSearchState.swift:152` `MarkdownTextSearch.matches(in: text, query: query)` | `:62` `public static func matches(in:query:caseSensitive:)`, `caseSensitive` 기본값 존재 | ✅ |
| `currentMatch?.headingIndex` | `:23` `public let headingIndex: Int?` | ✅ |
| `currentSnippet` → `match.lineText` | `:32` `public let lineText: String` | ✅ |
| **`DocumentSearchBar.matchContext` → `match.lineNumber`** (**이번 신규 소비**) | `:25` `public let lineNumber: Int` | ✅ **실존·public** |
| `matchRange` | `:29` 존재하나 App에서 **참조 0건** | ✅ 좌표계 오적용 없음 (유지) |

이번 diff에서 Core 호출부의 **시그니처·인자 순서 변경 0건**. 신규 소비는 `lineNumber`
하나이고 이미 public이던 필드다 — Core 재호출 불필요.

`DocumentSearchBar`가 쓰는 `search.currentMatch`는 `DocumentSearchState:68`의 internal
프로퍼티로 동일 모듈. 3플랫폼 빌드 통과가 이를 확정한다.

### 5.3 `project.yml` ↔ 파일 트리

`project.yml` 무변경 + 신규 파일 0건이므로 동기화 문제가 발생할 여지 자체가 없다.
`xcodegen generate` 성공, 이후 3플랫폼 빌드 성공으로 교차 확인 ✅

---

## 6. 실패 (수정 필요)

**없음.** `65_qa_report.md`의 F-1은 `adf6ab5`에서 해소됐고 `750c2ac`에서도 유지된다
(3.4절 — 크기와 **실제 탭** 양쪽으로 확인).

---

## 7. 미검증 (환경 제약)

### M-1 — iOS 실조작 : **대부분 해소**, 잔여 1건

**이번 라운드에 뒤집힌 전제**: 세 라운드 동안 "시뮬레이터 창에 합성 입력이 전달되지
않는다"고 기록돼 왔으나, **이번에는 전달된다.** 확인한 것:

| 항목 | 결과 |
|------|------|
| 시뮬레이터에 합성 탭 전달 | ✅ **동작함** |
| 문서 브라우저에서 문서 열기 (실앱) | ✅ 탭으로 `QA31` 열림, 렌더 정상 |
| 툴바 돋보기 탭 → find bar 열림 (실앱) | ✅ 단일 행, 카운트 없음, ∧∨ 디밍 |
| 입력 시 카운트 등장 / 비우면 소멸 (실앱) | ✅ |
| 44pt 히트 영역이 실제로 먹는지 | ✅ 옛 22pt 박스 바깥 좌표로 전진/후퇴 성공 (3.4) |

**잔여**: 실앱 iOS에서 **임의의 ASCII 쿼리를 입력해 실제 매치를 스텝**하는 것.
막힌 이유는 앱이 아니라 입력 경로다 —

1. 시뮬레이터가 macOS의 입력 소스(한글)를 따라가 알파벳이 **자모로 들어간다**
   (`heading` → `ㅗㄷㅁ야ㅜ히`). I/O ▸ Keyboard ▸ *Use the Same Keyboard Language as macOS*를
   토글해도 iOS 자체 키보드가 한글이라 동일했다.
2. `CGEvent`의 **modifier flag가 시뮬레이터에 전달되지 않는다** — ⌘A/⌘V가 평문 `a`/`v`로
   들어가, `simctl pbcopy` + 붙여넣기 우회도 실패했다.
3. 숫자 키코드도 필드에 도달하지 않았다.

**이는 앱 결함이 아니다.** 같은 흐름(입력 → 카운트 → ⌘G 스텝 → wrap → Escape)은 macOS
실앱에서 전 구간 확인됐고(3.7), 버튼의 탭 응답성은 프로브에서 실탭으로 확인됐다(3.4).

**다음 라운드 권고**: 시뮬레이터의 iOS 키보드에서 한글을 제거하거나 English를 기본으로
두면 이 잔여도 닫힌다. `osascript`의 `click at`은 세션 중 `-25211`(보조 접근 거부)로
불안정했으나, **직접 컴파일한 `CGEvent` 클리커 바이너리는 안정적으로 동작**했다 —
다음 라운드는 처음부터 그쪽을 쓸 것.

### M-2 — iPad regular 폭 밴드의 Find 버튼 온스크린 배치

- 코드 확인은 완료(`ContentView.swift`의 `RegularDetailChrome`), 그리고 이번 커밋은
  **`ContentView.swift`를 아예 건드리지 않았다**(2절) — 회귀 여지 없음.
- 미검증 사유: iPad 시뮬레이터에서 문서를 여는 것까지는 이제 가능해 보이나,
  이번 라운드 시간은 iPhone 경로(M-1)를 뚫는 데 썼다. **다음 라운드에서는 검증 가능할
  것으로 본다** — 더 이상 "원리적으로 불가"가 아니다.

### M-3 — VoiceOver 실주행

- 코드/AX 값 확인은 완료: macOS 실앱에서 `D="Match 1 of 6"` + `V="line 3: …"`를 직접 읽었고,
  iOS 프로브에서 `Previous Match`/`Next Match`/`Close Find` 라벨을 확인했다.
  `"3 / 12"`를 분수로 읽는 문제는 `countAccessibilityLabel`이 회피한다.
- 미검증 사유: **로터 커서로 실제 발화를 듣는 것**은 별개다.
  `_workspace/48_qa_report.md`가 기록한 대로 XCUITest 스냅샷은 VoiceOver가 걷는 트리와
  다르므로 대체 판정은 오탐의 원인이 된다. 판정 수단이 없어 "미검증"으로 남긴다.

---

## 8. 통과 항목 일람 (46)

**빌드/테스트 (7)** — Core 빌드·테스트 68/68 · xcodegen · macOS/iPhone/iPad 빌드 · 3플랫폼 경고 0
**변경 범위 (3)** — `project.yml` 무변경 · 신규 파일 0 · 금지 8파일 무변경
**작업 A 로직 불변 (7)** — `countLabel` · `currentSnippet` · `recompute` · `advance` ·
`requestScrollToCurrent` · `scrollRequest` 카운터 · 디바운스/커맨드/하이라이트 경로
**작업 A 레이아웃 (11)** — 단일 행 · 스니펫 행 제거 · `.help` 이관 · `accessibilityValue` 이관 ·
줄번호 부가 · 빈 쿼리 카운트 은닉(macOS·iOS 각 1) · 오버레이 아님(AX 좌표) ·
macOS 30pt · iOS 52pt · 피치 26/50
**F-1 (5)** — `#if os(iOS)` 44 / `#else` 22 유지 · iOS 9/9 정확히 44×44 · 겹침 0 ·
402pt 수납 · **옛 22pt 박스 바깥 실탭 성공**
**작업 A 실조작 macOS (7)** — ⌘F · 카운트 정확 · ⌘G 전진 · wrap · ⇧⌘G · help가 매치 추종 · Escape 반환
**작업 B (6)** — 두 도메인 정리 · nil 가드 · 멱등성 · `UserDefaults` 읽기 0 ·
실앱 실행으로 두 도메인 삭제 확인 · 실앱 사이드바 아웃라인 전용
**작업 B 경로 부재 (3)** — `restoreIfNeeded` 0 · `adopt` 3지점 전부 사용자/인자 기반 · `.onOpenURL` 0
**경계면 (5)** — Core UI import 0 · App `import Markdown` 0 · Core API 4종 실존 대조 ·
`lineNumber` 신규 소비 public 확인 · `matchRange` 미참조 유지
**하네스 (2)** — 45/45 PASS · §4 두 도메인 커버 + 기존 역전 어서션 보존

---

## 9. 오케스트레이터 조치 권고

### 재호출 필요 여부: **없음**

- `swift-core-engineer`: **불필요.** Core diff 0줄, 테스트 68건 불변.
- `swiftui-app-engineer`: **불필요.** FAIL 0건. 두 요약이 서술한 내용이 코드·실측과
  어긋난 곳이 없었다.

### `/Applications` 교체 · prefs 정리 진행 가부: **진행 권장 (조건부)**

QA 의견으로는 **가도 된다.** 근거:

1. HEAD에 복원 경로가 없다는 것을 **정적 grep + 하네스 실행 + 출하 바이너리 실구동**
   세 겹으로 확인했다 (4.2 · 4.3 · 4.4).
2. 심어 둔 레거시 북마크가 **두 도메인 모두** 실앱 1회 실행으로 삭제되고,
   그 실행이 워크스페이스를 **복원하지 않는** 것을 화면에서 확인했다.
3. 따라서 새 빌드로 교체하면 오너가 겪은 "재실행 시 폴더가 살아남" 증상은 사라진다.

권고하는 순서:

1. **교체 전에 현재 `/Applications/MarkdownViewer.app`의 빌드 시각을 기록**해 둘 것.
   오너 신고의 원인이 8/30 구버전이었다는 진단을 사후에 확증할 수 있는 유일한 증거다.
2. 교체 후 **한 번 실행하고 종료**하면 두 도메인의 `workspace.rootBookmark`가
   자동으로 지워진다 — 수동 `defaults delete`는 **불필요**하다(4.3에서 실증).
   수동으로 지우고 싶다면 정리 대상은 아래 둘뿐이다:
   `com.markdownviewer.app.MarkdownViewer-macOS` / `com.markdownviewer.app.MarkdownViewer`.
   **`…-iOS` 도메인은 건드리지 말 것** — Mac에서 그 suite를 열면 빈 plist가 새로 생긴다
   (`WorkspaceStore.legacyBundleDomain` 주석의 근거이자 이번 설계 의도).
3. 교체 직후 **재실행 1회로 육안 확인**: 사이드바가 아웃라인 전용이고 워크스페이스
   헤더가 없으면 완료.

### 권고 — `CLAUDE.md` 갱신 (이번 라운드의 가장 큰 산출물)

`CLAUDE.md`의 "iOS 시뮬레이터 *상호작용*은 불가" 서술이 **더 이상 사실이 아니다.**
세 라운드 연속 이 문장 때문에 M-1을 미검증으로 넘겼으므로, 갱신 가치가 크다:

> **시뮬레이터 상호작용은 가능하다 (2026-09-02 확인).** 직접 컴파일한 `CGEvent` 클리커
> 바이너리로 탭이 전달되며, 실앱의 문서 열기·툴바 버튼·검색 바 조작이 모두 동작한다.
> 단 (a) `osascript`의 `click at`은 세션 중 `-25211`로 거부될 수 있으니 컴파일된
> 바이너리를 쓸 것, (b) `CGEvent`의 **modifier flag는 시뮬레이터에 전달되지 않는다**
> (⌘ 조합 불가), (c) 시뮬레이터 키보드가 macOS 입력 소스(한글)를 따라가 알파벳이
> 자모로 들어간다 — 영문 입력이 필요하면 iOS 키보드 언어부터 정리할 것.
> 좌표 매핑: `global = 창원점 + (28.6, 80.4) + 0.967 × device_pt` (iPhone 17, 445×951 창).
>
> macOS ⌘-단축키는 `keystroke … using command down`이 아니라
> `key code N using {command down}` (⌘F=3, ⌘G=5, Esc=53). **그리고 키를 보내기 전에
> 같은 스크립트 안에서 `frontmost`를 세우고 검증할 것** — 검증 없이 보내면 다른 앱이
> 포커스를 가져간 사이 키가 새어 나가 오탐이 난다.

`_workspace/43_harness/README.md`에도 한 줄 값어치가 있다: **픽스처 문자열을 줄여 쓰면
§2가 FAIL한다**(본 리포트 1절 주의 기록).

---

## 부록 — 이번 라운드 산출물 (스크래치패드, 커밋 안 함)

| 파일 | 내용 |
|------|------|
| `mac_findbar2.png` / `mac_bar_top.png` | macOS 단일 행 find bar (`1 / 6 ∧ ∨ ✕`) + 하이라이트 |
| `probe_iphone_68.png` | iPhone 402pt 3케이스 재촬영 (단일 행, 스니펫 없음) |
| `tap_row_a.png` / `tap_corner_crop.png` / `prev_corner_c.png` | **44pt 마진 실탭 증거** (1/7→2/7→3/7→2/7) |
| `ios_find_open.png` | **실앱 iOS**: 탭으로 연 find bar, 빈 쿼리 카운트 없음 |
| `ios_query.png` | 실앱 iOS: 입력 시 카운트 등장 |
| `SearchBarProbe/` | HEAD 소스와 바이트 동일한 재사용 프로브 (재빌드 검증됨) |
| `build_{mac,iphone,ipad}.log` | 3플랫폼 빌드 로그 |

환경은 원상 복구했다: 시뮬레이터 키보드 설정 토글 복원, 프로브 앱 삭제,
테스트 픽스처 삭제, 두 defaults 도메인 clean, 워킹트리 clean.
오너 설치본 `/Applications/MarkdownViewer.app`은 **실행하지도 건드리지도 않았다**
(모든 macOS 구동은 DerivedData 빌드의 `open -n -a` 별도 인스턴스).
