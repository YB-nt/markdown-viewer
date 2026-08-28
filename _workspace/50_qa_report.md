# 50_qa_report — F-4 수정 사이클 3라운드 최종 검증 (`41a719a`)

대상: `MarkdownViewer/Views/WorkspaceSidebar.swift`의 `WorkspaceRow`,
`MarkdownViewer/Views/ContentView.swift`의 주석
입력: `_workspace/49_app_summary.md`(**신뢰하지 않고 전량 재측정**), `48_qa_report.md`, `46_qa_report.md`, `44_qa_report.md` F-4

**결론: PASS. 이 수정 사이클은 여기서 닫아도 된다.** 요구된 8개 항목이 전부 동시에 성립한다.

---

## 측정 방법 — 처음부터 새로 만든 프로브

49 요약의 측정 결과를 인용하지 않았다. 48 라운드가 세운 방법론(in-process
`UIAccessibility` 순회)을 **내가 다시 구현**해서 독립적으로 측정했다.

- 프로브 앱 `MarkdownViewerQA50` — 저장소의 실제 `WorkspaceSidebar.swift` /
  `OpenFolderButton.swift` / `MarkdownViewer/Workspace/` / `MarkdownViewer/Theme/`를
  그대로 컴파일. 정품 `.xcodeproj`와 별도 이름·별도 번들 ID.
- 접근성 활성화: `/usr/lib/libAccessibility.dylib`의 `_AXSSetAutomationEnabled` +
  `_AXSApplicationAccessibilitySetEnabled`를 `dlsym`으로 직접 뒤집었다
  (`AXEnable flipped=[...]` 로그로 매 실행 확인). 맨 `simctl launch`가 아니고,
  XCUITest 스냅샷도 아니다.
- 순회: key window에서 시작, `isAccessibilityElement == true`에서 하강 중단,
  자식은 `accessibilityElements` → `accessibilityElementCount()`/`accessibilityElement(at:)`
  → `subviews` 순.
- 순회기 신뢰성 대조군: 섹션 헤더의 `ACTIONS["Collapse files"]`를 **모든 실행에서**
  읽어냈다. 즉 커스텀 액션을 읽는 경로 자체가 살아 있으므로, 행의 `actions=[]`는
  순회기 한계가 아니라 진짜 0이다.

### 이번 라운드가 새로 발견한 측정 함정 (다음 라운드가 알아야 할 것)

**상태를 바꾼 그 턴에 트리를 순회하면 이전 프레임의 요소를 읽는다.** 첫 실행에서
`accessibilityActivate()`로 Beta.md를 연 직후 곧바로 순회했더니
`ACTIONS[]` / `t=1` / `v=`(빈 값)이 나와 "액션이 없다"는 **거짓 음성**을 얻었다.
SwiftUI는 상태 변경과 동기적으로 AX 요소를 재발행하지 않는다.

해결: 프로브 자신의 상태 라벨(`open=[...] active=...`)을 **트리 안의 카나리아**로 두고,
그 라벨이 스토어 상태와 일치할 때까지 기다린 뒤에만 순회했다(`ProbeScript.settle`).
이 처리를 넣기 전/후로 결론이 정반대가 되므로, 이 프로젝트에서 in-process 순회를
다시 할 사람은 반드시 settle을 넣어야 한다.

**환경**: Xcode 26.6 (17F113), iPhone 17 (`E2524D52`), iPad Pro 13-inch (M5) (`D68E64E4`).
**구성 4종**: (iPhone, iPad) × (compact `List{}` `.plain`, regular `List(selection:)` `.sidebar`).

---

## 통과

### 요구 1 — 행 AX 프레임이 열림/닫힘에서 안정 — PASS

4개 구성 전부 `FRAME-STABILITY ... equal=true`:

| 구성 | 닫힘 | 열림 | 동일 |
|---|---|---|---|
| iPhone 17 · `.plain` | **402.0x52.0** | **402.0x52.0** | ✔ |
| iPhone 17 · `.sidebar` | 370.0x52.0 | 370.0x52.0 | ✔ |
| iPad 13" · `.plain` | 1032.0x52.0 | 1032.0x52.0 | ✔ |
| iPad 13" · `.sidebar` | **992.0x52.0** | **992.0x52.0** | ✔ |

요구된 수치(iPhone 402x52 / iPad 992x52)와 정확히 일치한다. 캡션 있는 행
(`Nested.md, in docs`)은 402x56.3 / 992x56.5로 역시 52pt 이상. 44 F-4의 축소
(346x14.3)는 어느 구성에서도 재발하지 않고, 44pt HIG 최소 타겟을 양쪽 상태에서 넘긴다.

### 요구 2 — `close == nil` 행에 `Close` 라벨 AX 요소 0개 — PASS

모든 페이즈(A 전부닫힘 / B 1개열림 / D 2개열림 / E 최종)에서 두 기기·두 구성 모두:

```
strayCloseNodes=[]        ← 라벨이 "Close"로 시작하는 독립 노드
bareCloseNodes=0          ← 라벨이 정확히 "Close"인 노드 (46 F-1의 그 10개)
B row QAHost.md actions=[]    ← 호스트 행, 다른 파일이 열려 있는 동안에도 0
D host actions=[]
```

**스냅샷 계층에서도 교차 확인**했다 (46 F-1/F-2가 나왔던 바로 그 계층):
XCUITest로 `label BEGINSWITH "Close "` 개수를 세면 아무것도 안 열렸을 때 **0**,
파일 하나 열었을 때 **정확히 1**(`Close Beta.md`), bare `"Close"` **0**.
46 F-1(10개)·F-2(라벨에 파일명 없음)는 두 계층 모두에서 해소돼 있다.

### 요구 3 — 행당 AX 요소 정확히 1개 — PASS

모든 구성·모든 페이즈에서 `stops=1`:

```
A row QAHost.md stops=1 / Alpha.md stops=1 / Beta.md stops=1 / Gamma.md stops=1 / Nested.md stops=1
B row QAHost.md stops=1 / Alpha.md stops=1 / Beta.md stops=1
D per-row stops alpha=1 gamma=1 host=1
```

트리 전체 노드 수도 7(프로브 상태 라벨 1 + 헤더 1 + 행 5)로 전 페이즈 불변 —
파일을 열어도 노드가 늘지 않는다(중복 정지점 없음).

### 요구 4 — 열린 파일의 닫기 액션: 도달 가능 + 파일명 라벨 + **실제로 발화** — PASS

도달성과 라벨 (4개 구성 전부 동일):

```
B row Beta.md stops=1 actions=["Close Beta.md"] frame=402.0x52.0 traits=9 value=Open
D alphaActions=["Close Alpha.md"] gammaActions=["Close Gamma.md"]
```

파일별로 라벨이 다르므로 VoiceOver가 여러 행을 구분할 수 있다(46 F-2 요구사항).

**발화 — 존재 확인이 아니라 상태 변화로 판정.** `UIAccessibilityCustomAction`의
`actionHandler`(VoiceOver 로터가 통과하는 바로 그 경로)를 직접 호출하고, 반환값이 아니라
`WorkspaceStore`의 실제 상태 전이를 봤다:

```
FIRE name='Close Beta.md' handler returned=true
FIRE-EFFECT before=open=[Beta.md] active=Beta.md   after=open=[] active=HOST
```

문서가 **실제로 닫혔다**(`openDocuments` 1→0) 그리고 호스트로 폴백했다.
이웃 폴백도 액션 발화로 검증:

```
FALLBACK setup -> open=[Alpha.md,Gamma.md] active=Gamma.md
FIRE-NEIGHBOUR name='Close Gamma.md' -> open=[Alpha.md] active=Alpha.md   ← 이웃 폴백
FIRE-LAST     name='Close Alpha.md' -> open=[] active=HOST                ← 호스트 폴백
```

### 요구 5 — 닫을 것이 없으면 닫기 액션 0개 — PASS

```
A row (전부 닫힘) QAHost/Alpha/Beta/Gamma/Nested actions=[]  ← 모두 0
B row QAHost.md actions=[]   B row Alpha.md actions=[]       ← 다른 파일이 열린 상태에서도 0
C row Beta.md actions=[]                                     ← 닫은 직후 다시 0
D host actions=[]
```

`if isOpen, let close` 분기가 상태를 정확히 따라간다 — 열면 생기고 닫으면 사라진다.

### 요구 6 — 트레이트 유지 + `accessibilityActivate()`가 여전히 연다 — PASS

`UIAccessibilityTraits` raw value 직접 판독:

- `t=1` = `.isButton` (일반 행)
- `t=9` = `.isButton | .isSelected` (활성 행) — 활성 행이 정확히 하나로 이동하는 것도 확인
  (A에서 `QAHost.md t=9`, B에서 `Beta.md t=9` / `QAHost.md t=1`)
- `value=Open` — 열린 행만

```
ACTIVATE Beta.md returned=true    -> open=[Beta.md] active=Beta.md
RE-ACTIVATE returned=true         -> open=[Beta.md] active=Beta.md   (닫은 뒤 다시 열림)
```

VoiceOver 더블탭이 호출하는 그 메서드로 4개 구성 모두 열림. 리터럴 `Button` 없이
`.contentShape(Rectangle()).onTapGesture` + `.accessibilityAction(.default,)` 조합이
보조기술 경로를 유지한다.

### 요구 7 — 실조작 전체 회귀 — PASS (2기기 × 2구성 × 4테스트 = 16 케이스 전부 통과)

XCUITest로 **실제 탭**을 넣어(여기서만 XCUITest를 쓴다 — AX 트리 판정에는 쓰지 않았다)
프로브의 스토어 상태 라벨로 판정:

| 항목 | 결과 |
|---|---|
| 행 탭 → 열림 | PASS — `active=HOST` → `active=Beta.md` |
| ✕ 탭 → 닫힘 + 호스트 폴백 | PASS — → `open=[] active=HOST` |
| ✕ 탭 → 이웃 폴백 | PASS — Alpha·Gamma 열고 활성(Gamma) 닫기 → `active=Alpha.md`, 이어서 Alpha 닫기 → `active=HOST` |
| 호스트 행 탭 = 전환이지 닫기가 아님 | PASS — `active=HOST`로 가되 `open=[Alpha.md]` 유지 |
| 스냅샷 `Close` 요소 개수 | PASS — 0개(닫힘) / 1개(열림) |

### 요구 8 — 빌드 — PASS

| 명령 | 결과 |
|------|------|
| `xcodebuild -scheme MarkdownViewer_iOS -destination '...iPhone 17' build` | **BUILD SUCCEEDED** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination '...iPad Pro 13-inch (M5)' build` | **BUILD SUCCEEDED** |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | **BUILD SUCCEEDED** |
| `swift build --package-path MarkdownViewerCore` | Build complete |
| `swift test --package-path MarkdownViewerCore` | **46 tests, 0 failures** |

### 대조 빌드 — 회귀와 수정을 독립적으로 재현 — PASS

`23fab14`(수정 전)를 detached worktree에 꺼내 **같은 프로브·같은 시뮬레이터**로 돌렸다:

```
[23fab14 대조]  B row Beta.md stops=1 actions=[]              frame=402.0x52.0 traits=9 value=Open
                FIRE FAILED: no Close custom action on the open Beta.md row
                D host actions=[] alphaActions=[] gammaActions=[]

[41a719a  현재]  B row Beta.md stops=1 actions=["Close Beta.md"] frame=402.0x52.0 traits=9 value=Open
                FIRE name='Close Beta.md' handler returned=true
                FIRE-EFFECT before=open=[Beta.md] after=open=[]
```

노드 수(7), `stops=1`, 프레임(402x52), 트레이트(t=1/t=9), `value=Open`,
`strayCloseNodes=[]`, `bareCloseNodes=0`이 대조군과 **완전히 동일**하다 — 바뀐 것은
커스텀 액션 하나뿐이고 다른 어떤 것도 회귀하지 않았다. 동시에 48 F-1이 실재한
회귀였음을 내가 직접 재현한 것이기도 하다. **49 요약의 대조 실험 주장은 사실이다.**

### doc comment / 주석 정정 — 실제로 반영됨 — PASS

49 요약이 "고쳤다"고 한 항목을 파일에서 직접 확인했다.

| 위치 | 반증됐던 주장 | 현재 |
|---|---|---|
| `WorkspaceSidebar.swift:156-159` | "`.ignore`는 자식을 억제하지 못하고 위에 요소를 하나 더 만든다" | `.ignore` **does** suppress its children (the row is exactly one node, and always was) — 내 실측(`stops=1`, `strayCloseNodes=[]`)과 일치 |
| 같은 곳 | "`List` 행 안의 `Button`은 무슨 수를 써도 AX 트리에 발행된다" | a `Button` inside a `List` row is therefore **not** published regardless — 일치 |
| `WorkspaceSidebar.swift:148-161` | (없었음) | "Read this before changing anything accessibility-shaped here" 절 신설 — XCUITest 스냅샷 ≠ `UIAccessibility` 트리를 명시. 이번 라운드에도 두 계층이 갈렸으므로(요구 2 참조) 정확하다 |
| `WorkspaceSidebar.swift:311-317` | "hidden-and-disabled `Button`은 그럴 수 없다" | 스냅샷 계층 한정 표현으로 정정. 내 스냅샷 테스트(닫힘 0개)와 일치 |
| `WorkspaceSidebar.swift:26-28` | "The rows are `Button`s rather than `.tag`-ed list selections" | "Each row carries its own tap gesture rather than being a `.tag`-ed list selection" |
| `ContentView.swift:324-326` | "they are `Button`s that never went through `List(selection:)`" | "they carry their own tap gesture and never went through `List(selection:)`" |

`grep -rn 'are \`Button\`s|is published to the accessibility tree no matter|\*adds\* an element above' MarkdownViewer/` → **0건**.
남아 있는 낡은 주장 없음. 새 주석 문구는 전부 이번 라운드의 독립 실측과 부합한다.

### 경계면 / 레이어 규칙 — PASS

- `git diff 916df7f..41a719a --name-only` → `WorkspaceSidebar.swift`, `ContentView.swift`,
  `_workspace/*.md` 3개. **Core 변경 0, Core public API 호출 변경 0, `project.yml` 변경 0,
  파일 추가/삭제 0.**
- `MarkdownViewerCore/Sources/`에 `import SwiftUI`/`UIKit`/`AppKit` **없음**.
- `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) **없음**.
- `project.yml`의 `sources: - path: MarkdownViewer`는 디렉토리 통째 지정이고 파일 증감이
  0이므로 동기화 이슈 없음. `xcodegen generate` 정상, 재생성 후 iOS 빌드 재확인.
- 변경 파일이 참조하는 형제 심볼(`WorkspaceStore`/`WorkspaceFile`/`WorkspaceScanner`/
  `MarkdownTheme`/`OpenFolderButton`) 전부 실재하며 3개 destination 컴파일 통과.

### 작업 트리 청결 — PASS

프로브 산출물(`_qa50/`, `_qa50UITests/`, `project.qa50.yml`, `MarkdownViewerQA50.xcodeproj`),
대조 worktree, 시뮬레이터 설치본 3종 전부 제거하고 정품 프로젝트 재생성.
`git status`는 기존 미추적 파일 3개(`45_input.md`, `46_qa_report.md`, `48_qa_report.md`)만.
`git worktree list`에 잔여 없음.

---

## 실패 (수정 필요)

**없음.** 3라운드에 걸쳐 발견된 모든 결함이 동시에 해소된 상태를 실측으로 확인했다:

| 라운드 | 결함 | 현재 상태 |
|---|---|---|
| 44 F-4 | 열린 행 AX 프레임 축소 (346x14.3) | 해소 — 4구성 전부 열림/닫힘 동일, 52pt |
| 46 F-1 | phantom `Close` 요소 10개 | 해소 — AX 트리 0개, 스냅샷 계층도 0개 |
| 46 F-2 | `Close` 라벨에 파일명 없음 | 해소 — `Close <filename>` |
| 46 F-3 | 행당 중복 정지점 | 해소(원래도 아티팩트) — 전 페이즈 `stops=1` |
| 48 F-1 | 닫기 액션이 VoiceOver에서 도달 불가 | 해소 — `customActions=["Close <file>"]`, 발화 시 실제로 닫힘 |
| 48 F-2 | doc comment의 반증된 주장 2개 | 해소 — 실측 기반으로 대체 |
| 48 F-3 | `ContentView`/`WorkspaceFilesSection`의 낡은 `Button` 표현 | 해소 — 잔여 0건 |

---

## 미검증 (환경 제약)

**"실패"가 아니다. 수정을 시도할 대상이 아니다.**

### M-1. macOS GUI에서의 클릭 / VoiceOver

이 머신은 macOS UI 테스트를 실행할 수 없다(44 M-1 / 46 M-2 / 48 M-1과 동일 —
화면 캡처는 검은 프레임, 접근성은 창 0개로 보고). macOS **빌드는 통과**했고
`.accessibilityActions`/`.accessibilityAction(.default,)`는 플랫폼 중립 수식어이며,
같은 `List(selection:)` `.sidebar` 구성인 iPad regular width에서 실조작·실측 모두
통과했으나, **macOS에서 마우스로 클릭하거나 VoiceOver를 켜 본 것은 아니다.**
소유자가 Mac에서 한 번 확인해 주는 것이 가장 빠른 해소책이다.

### M-2. 실제 VoiceOver 커서 주행

`accessibilityActivate()`, `accessibilityCustomActions`, `actionHandler` 발화, 컨테이너
순회를 앱 프로세스 안에서 직접 읽고 호출했다 — VoiceOver가 쓰는 것과 같은 API다.
다만 VoiceOver를 실제로 켜고 로터를 돌려 눈으로 본 것은 아니다.

### M-3. `DocumentGroup` 하위 실제 앱 트리

프로브는 `WorkspaceFilesSection`을 `ContentView`와 동일한 두 List 구성에 직접 호스팅했다
(문서 브라우저/북마크 주입 우회). 행의 서브트리는 동일하지만, 문서 브라우저가 얹힌
실제 앱 트리에서의 재확인은 여전히 미검증이다. 44 M-1/M-2/M-5(워크스페이스 기능 자체의
macOS `NSOpenPanel` 경로, iOS 폴더 피커 시트)도 그대로 남아 있으며 이번 변경과 무관하다.

### M-4. 감사(audit)가 낸 기존 지적 — 이번 변경과 무관

`Dynamic Type font sizes are unsupported`(행이 `.system(size: 12)` 고정 — 앱 전체가 그렇다),
`Label not human-readable`(확장자 붙은 파일명 — 이 UI의 목적이므로 오탐에 가깝다).
48 M-4와 동일, 범위 밖.

---

## 재현 방법

```bash
# 프로브: 저장소의 실제 소스를 그대로 컴파일하는 별도 앱 (+ 실조작용 UI 테스트 타겟)
#   sources: _qa50 + MarkdownViewer/Views/WorkspaceSidebar.swift
#          + MarkdownViewer/Views/OpenFolderButton.swift
#          + MarkdownViewer/Workspace + MarkdownViewer/Theme
#   name: MarkdownViewerQA50  ← 정품 .xcodeproj를 덮어쓰지 않도록 반드시 다른 이름
xcodegen generate --spec project.qa50.yml
xcodebuild -project MarkdownViewerQA50.xcodeproj -scheme QA50Probe \
  -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath /tmp/dd50 build
xcrun simctl install <dev> /tmp/dd50/Build/Products/Debug-iphonesimulator/QA50Probe.app
xcrun simctl launch <dev> com.markdownviewer.qa50.QA50Probe [-sidebar]
# 결과 로그: <app data container>/Documents/qa50_{plain,sidebar}.log

# 핵심 5가지 (하나라도 빠지면 거짓 음성이 나온다)
#  1) _AXSSetAutomationEnabled / _AXSApplicationAccessibilitySetEnabled 를 dlsym 으로 켠다
#     — 맨 simctl launch 는 트리가 비어 있다
#  2) key window 부터 재귀, isAccessibilityElement == true 에서 하강을 멈춘다
#  3) 자식은 accessibilityElements → accessibilityElementCount()/accessibilityElement(at:)
#     → subviews 순 (SwiftUI 호스팅 뷰는 인덱스 형태만 쓴다)
#  4) ★ 상태를 바꾼 뒤 반드시 settle 한다 — 같은 턴에 순회하면 이전 프레임을 읽는다
#  5) 판정은 accessibilityCustomActions 존재가 아니라 actionHandler 발화 후의 스토어 상태

# 대조 빌드 (48 F-1 회귀 재현)
git worktree add --detach /tmp/ctrl50 23fab14
cp -R _qa50 _qa50UITests project.qa50.yml /tmp/ctrl50/   # 스펙의 name/bundleIdPrefix만 바꿔서
```

---

## 오케스트레이터 / 사용자를 위한 요약

- **요구된 8개 항목이 전부 동시에 성립한다. PASS이며, 이 수정 사이클은 닫아도 된다.**
  프레임 안정성, 호스트 행 `Close` 0개, 행당 1요소, 파일명 붙은 닫기 액션의 도달·발화·
  상태 반영, 닫힌 행 액션 0개, 트레이트·활성화 유지, 실조작 전체 회귀, 빌드 5종 —
  두 기기 × 두 List 구성에서 재현했다.
- **49 요약의 주장은 독립 재측정으로 사실 확인됐다.** 대조 빌드까지 내가 다시 돌려
  `23fab14`의 `actions=[]` → `41a719a`의 `actions=["Close Beta.md"]`를 재현했고,
  그 외 모든 측정값이 대조군과 동일함(= 부작용 없음)을 확인했다.
- **doc comment 정정도 실제로 반영돼 있고, 문구가 이번 라운드의 실측과도 부합한다.**
  낡은 `Button` 표현은 `grep` 기준 잔여 0건.
- 남은 것은 전부 **미검증(환경 제약)**이지 실패가 아니다 — macOS GUI 클릭/VoiceOver,
  실제 VoiceOver 주행, `DocumentGroup` 하위 실앱 트리. 소유자가 Mac에서 한 번 클릭해
  보는 것으로 M-1은 바로 닫힌다.
- 이번 라운드가 남기는 방법론 교훈 하나: in-process 순회를 하더라도 **상태 변경 후
  settle 없이 읽으면 거짓 음성이 나온다.** 첫 실행에서 실제로 그 함정에 빠졌고,
  카나리아 노드로 프레임 착지를 기다린 뒤에야 참값이 나왔다. 위 "재현 방법" 4번 항목.
