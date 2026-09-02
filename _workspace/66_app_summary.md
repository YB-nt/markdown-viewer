# 66 — App: `65_qa_report.md` F-1 수정 (검색 바 탭 타깃 iOS 44pt)

`_workspace/65_qa_report.md` F-1 **한 항목만** 수정했다. 범위 밖 변경 없음.

---

## 소비한 Core API

**없음 — 이번 변경은 Core를 건드리지 않는다.** `DocumentSearchBar`가 이미 쓰던
`MarkdownTextSearch` 경유 API(`DocumentSearchState.matches` / `.advance(by:)` /
`.dismiss()`)만 그대로 쓰고, 시그니처도 호출부도 변하지 않았다.
`swift-core-engineer` 재호출 불필요 — 65 리포트의 판단과 일치한다.

---

## 변경된 파일

| 파일 | 변경 |
|------|------|
| `MarkdownViewer/Views/DocumentSearchBar.swift` | `glyph(_:)`의 프레임을 플랫폼별 상수로 (+16줄 / −1줄) |

**이 파일 하나뿐이다.** `project.yml`, `WorkspaceSidebar.swift`,
`OpenDocumentTabBar.swift`, `ContentView.swift`는 손대지 않았다 —
65 리포트가 "기존 관례"로 지목한 22pt/18pt 프레임들(`WorkspaceSidebar.swift:415`,
`:322`/`:337`, `OpenDocumentTabBar.swift:231`)은 이번 범위가 아니라 그대로 둔다.

### diff 요지

```diff
+    /// The tappable square behind one glyph — 44pt on iOS because that is the
+    /// HIG minimum tap target, and on iPhone these three buttons are the *only*
+    /// way to step or close the bar (⌘G/⇧⌘G/Escape need a hardware keyboard).
+    /// It matches `RegularDetailChrome.bandButton`, which is the 44pt button
+    /// that opens this bar; a bar reached by a compliant control should not
+    /// itself be harder to hit. macOS stays at 22pt: a pointer needs no such
+    /// margin, and the menu keys are always there.
+    #if os(iOS)
+    private static let glyphSide: CGFloat = 44
+    #else
+    private static let glyphSide: CGFloat = 22
+    #endif
+
     private func glyph(_ symbol: String) -> some View {
         Image(systemName: symbol)
             .font(.system(size: 10, weight: .semibold))
             .foregroundStyle(theme.secondaryForeground)
-            .frame(width: 22, height: 22)
+            // The glyph is deliberately left at 10pt — only the hit area grows,
+            // so `contentShape` is what makes the whole square tappable.
+            .frame(width: Self.glyphSide, height: Self.glyphSide)
             .contentShape(Rectangle())
     }
```

지시받은 제약 4가지를 모두 지켰다:

- **글리프 크기 불변** — `.font(.system(size: 10, weight: .semibold))` 그대로. 히트 영역만 커진다.
  스크린샷에서도 ∧/∨/✕ 아이콘 자체의 크기는 수정 전과 같고 44pt 사각형 안에 중앙 정렬된다.
- **`.contentShape(Rectangle())` 유지** — 확대된 프레임 전체가 히트 영역이 되게 하는 것이 이 한 줄이므로
  제거는커녕 그 이유를 주석으로 명시했다.
- **`HStack(spacing: 6)` 불변** — 아래 4.2절 실측대로 402pt에 그대로 수납돼 좁힐 필요가 없었다.
- **주석으로 이유 명시** — `ContentView.swift:826`의 `bandButton`("44pt square, which is the
  minimum tap target")과 대칭이 되도록, 그 버튼이 *여는* 바가 그 버튼보다 누르기 어려우면 안 된다는
  점까지 doc comment에 남겼다.

### `#if os` 추가 위치

**신규 `#if os(iOS)` 블록은 정확히 한 곳** — `DocumentSearchBar.swift`의
`stepButton(_:label:action:)`과 `glyph(_:)` 사이, `private static let glyphSide` 선언
(수정 후 파일 기준 133~144행). 이 파일에 원래 있던 `SearchFieldInputTraits`의
`#if os(iOS)`는 그대로 두었고, 다른 파일에는 `#if`를 추가하지 않았다.

`glyph(_:)` 본문 안에 `#if`를 넣지 않고 상수로 뽑은 이유: 함수 본문이 단일 표현식이라
`#if`를 본문에 끼우면 implicit return이 깨져 `@ViewBuilder`/명시적 return 같은 군더더기가
붙는다. 상수 한 개면 분기점이 선언 한 곳으로 모이고, 주석도 그 자리에 붙는다.

---

## xcodegen 재생성 여부

**실행함** (`xcodegen generate` → `Created project at …/MarkdownViewer.xcodeproj`).

다만 **`project.yml` 변경은 없고, 소스 파일 추가/삭제도 없다** — 기존 파일 1개의 내용만
바뀌었다. `git status`가 잡은 변경도 `MarkdownViewer/Views/DocumentSearchBar.swift` 한 줄뿐.
`sources: [path: MarkdownViewer]`가 디렉터리 전체를 가리키므로 원래 재생성이 필수는 아니지만,
지시대로 실행해 프로젝트가 최신임을 확인했다.

---

## 빌드 결과 — 3플랫폼

| 명령 | 결과 | 컴파일러 경고 |
|------|------|--------------|
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | ✅ `** BUILD SUCCEEDED **` | 0 |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | ✅ `** BUILD SUCCEEDED **` | 0 |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | ✅ `** BUILD SUCCEEDED **` | 0 |

destination 이름은 `xcrun simctl list devices available`로 확인 불필요 없이 그대로 동작했다
(`iPhone 17 (E2524D52-…)` 존재).

**한 가지 정확히 적어둘 것**: macOS 빌드 로그에 `warning:` 문자열이 1건 잡히는데,

```
appintentsmetadataprocessor[…] warning: Metadata extraction skipped.
No AppIntents.framework dependency found.
```

이며 **컴파일러 경고가 아니라 `appintentsmetadataprocessor` 툴의 상시 로그**다.
이 앱은 AppIntents를 쓰지 않으므로 항상 나오고, 이번 변경과 무관하다.
`grep 'warning:' | grep -v appintentsmetadataprocessor` 기준 3플랫폼 모두 **0건**.
(`65_qa_report.md`가 "warning 0건"이라 한 것과 같은 상태다 — 필터 기준만 명시해 둔다.)

---

## 레이아웃 확인 방법과 결과

### 방법 — QA 프로브 재사용 + AX 트리 실측

`65_qa_report.md` 부록의 `scratchpad/SearchBarProbe/`를 **재사용**했다. 이 프로브는
앱의 진짜 소스(`DocumentSearchBar.swift` / `DocumentSearchState.swift` /
`MarkdownTheme.swift` / `Color+Hex.swift`)를 복사 컴파일하므로, 수정본을 다시 복사해 넣고
iPhone 17(402pt)에서 재촬영했다.

거기서 한 단계 더 나갔다. 스크린샷만으로는 "아이콘이 커 보인다/작아 보인다"밖에 말할 수 없고
**히트 영역**은 픽셀에 안 찍히므로, `_workspace/50_qa_report.md`가 확립한
**in-process `UIAccessibility` 워크**를 프로브에 붙였다(`Sources/AXWalk.swift`, 신규 —
프로브 전용이며 앱 소스가 아니다):

- `libAccessibility.dylib`의 `_AXSSetAutomationEnabled(1)`로 접근성 강제 활성화
  (안 하면 `simctl launch`에서 트리가 빈다)
- 상태 변경 후 3초 settle — SwiftUI는 다음 렌더 패스에서 AX 요소를 재발행하므로
  같은 턴에 걸으면 이전 프레임을 읽는다
- 요소별 `accessibilityFrame`을 앱 컨테이너 파일로 덤프해 `simctl get_app_container`로 회수

**XCUITest 스냅샷이 아니라 VoiceOver가 실제로 걷는 트리**를 읽었다는 점이 중요하다 —
`46`/`48_qa_report.md`가 이 앱에서 둘이 실제로 어긋난 사례를 남겼다.

### 결과 — 3케이스 전부 정확히 44×44, 겹침 0

iPhone 17, 402pt 폭. 단위는 pt.

| 케이스 | Previous Match | Next Match | Close Find |
|--------|---------------|-----------|-----------|
| A. 7 매치 / 짧은 쿼리 | x=248.0 y=93.3 **44.0×44.0** | x=298.0 y=93.3 **44.0×44.0** | x=348.0 y=93.3 **44.0×44.0** |
| B. `1 / 480` + 긴 스니펫 | x=248.0 y=200.7 **44.0×44.0** | x=298.0 y=200.7 **44.0×44.0** | x=348.0 y=200.7 **44.0×44.0** |
| C. 결과 없음 (∧∨ 비활성) | x=248.0 y=308.0 **44.0×44.0** | x=298.0 y=308.0 **44.0×44.0** | x=348.0 y=308.0 **44.0×44.0** |

- **44pt 달성**: 세 버튼 × 세 케이스 = 9개 모두 정확히 `44.0 × 44.0`. F-1 해소.
- **겹침 없음**: 버튼 피치가 **50pt**(수정 전 27~28pt) — 44 + `HStack` spacing 6.
  구간이 `248–292` / `298–342` / `348–392`로 각각 6pt씩 벌어져 있고 교집합이 없다.
- **402pt에 수납**: 마지막 버튼 우변이 392.0, 바의 `.padding(.horizontal, 10)`이 만드는
  우측 한계가 정확히 392 — **넘치지 않고 딱 맞는다**. 그래서 지시대로
  **`spacing: 6`을 그대로 두었다** (4로 좁히지 않았다).
- **카운트가 밀리거나 잘리지 않음**: A는 `Match 1 of 7` w=24.0이 x=218에서 끝나 242,
  B는 3자리 `Match 1 of 480` w=38.0이 x=204에서 끝나 242 — 둘 다 첫 버튼(248)까지
  6pt 여유. 텍스트 필드가 그만큼(A: 182.7pt) 줄어 흡수했다.
- **비활성 상태 유지**(C): ∧∨가 디밍돼도 프레임은 44pt 그대로고 ✕는 제자리 —
  `stepButton`의 "숨기지 않고 비활성" 설계(버튼이 사라져 옆 것이 움직이지 않게)가 유지된다.
- **스니펫 말줄임 유지**(B): `…`로 정상 절단, `lineLimit(1)` + `.tail` 동작 불변.
- **글리프 크기 불변**: 스크린샷상 아이콘 자체는 수정 전과 같은 10pt 심볼이고,
  44pt 사각형 안에서 중앙 정렬된다. 커진 것은 히트 영역뿐.

부수 효과 하나: 바 높이가 `22+12=34pt`에서 `44+12=56pt`로 커졌다(스니펫 줄 별도).
검색 바는 detail 컬럼 `VStack`의 형제이므로 스크롤 뷰 프레임이 그만큼 짧아질 뿐,
문서 위에 겹치는 일은 없다 — `DocumentSearchBar`의 doc comment가 기록한 설계 그대로다.

### 산출물 (스크래치패드, 커밋하지 않음)

| 파일 | 내용 |
|------|------|
| `scratchpad/probe_iphone_after.png` | 수정 후 iPhone 402pt 3케이스 재촬영 |
| `scratchpad/SearchBarProbe/Sources/AXWalk.swift` | AX 트리 워크 (프로브 전용 신규) |
| `scratchpad/build_{mac,iphone,ipad}.log` | 3플랫폼 빌드 로그 |

수정 전 대비값(22×22, 피치 27~28pt)은 `65_qa_report.md` F-1이 같은 프로브로 실측해 둔 것을
대조군으로 삼았다 — 이번 라운드에서 되돌려 재측정하지는 않았다.

---

## 검증하지 못한 것

- **macOS에서 22pt가 유지되는지 화면 실측**: `#if os(iOS)`/`#else`의 `#else` 가지가
  수정 전 값과 **바이트 단위로 동일**하고 macOS 빌드가 통과한다는 근거로만 확인했다.
  실제 macOS 앱을 띄워 픽셀/AX로 재보지는 않았다.
- **실제 손가락 탭**: 시뮬레이터 창에 합성 입력이 전달되지 않는 제약
  (`65_qa_report.md` M-1)은 그대로다. 이번에 측정한 것은 **탭 타깃의 크기와 위치**이지
  탭이 실제로 먹히는지가 아니다. 다만 F-1이 제기한 문제가 정확히 "크기"였으므로
  그 항목 자체는 해소된다.
- **iPad(regular 폭) 검색 바 레이아웃**: 빌드만 확인. 44pt는 폭이 훨씬 넓은 쪽이라
  수납 문제가 생길 여지가 없다.
