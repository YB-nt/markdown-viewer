# 46_qa_report — F-4 수정(`702a259`) 검증

대상: `MarkdownViewer/Views/WorkspaceSidebar.swift`의 `WorkspaceRow`
입력: `_workspace/45_input.md`, `_workspace/45_app_summary.md`, `_workspace/44_qa_report.md` F-4

`45_app_summary.md`의 주장은 신뢰하지 않고 전부 재측정했다. 특히 **부모 커밋(`916df7f`)
대조 빌드**를 별도 워크트리에서 만들어 같은 프로브를 돌렸다 — 이번 수정이 만든 변화와
원래부터 있던 상태를 분리하기 위해서다. 아래 수치는 전부 iPhone 17 시뮬레이터
(E2524D52-4CA6-42A7-B861-FB2112738683) 실측이며 추정이 아니다.

**결론: F-4의 절반(프레임 축소)은 확실히 고쳐졌다. 나머지 절반(`close == nil` 행의
Close 요소 제거)은 고쳐지지 않았고, 그 과정에서 닫기 버튼의 AX 라벨이 파일명을 잃어
대조 빌드보다 나빠졌다.** 상호작용 회귀는 없다.

---

## 통과

### 1. 빌드 3종 — PASS (SourceKit 진단은 오탐 확정)

`xcode-select -p` → `/Applications/Xcode.app/Contents/Developer`, `xcodebuild -version`
→ Xcode 26.6 (17F113). 직접 실행:

| 명령 | 결과 |
|------|------|
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | ** BUILD SUCCEEDED ** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | ** BUILD SUCCEEDED ** |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | ** BUILD SUCCEEDED ** |
| `swift build --package-path MarkdownViewerCore` | Build complete |
| `swift test --package-path MarkdownViewerCore` | 46 tests, 0 failures |

오케스트레이터 세션이 본 `WorkspaceStore`/`MarkdownTheme`/`WorkspaceFile`/
`WorkspaceScanner`/`OpenFolderButton` "Cannot find type in scope"는 **오탐이다.**
그 5개 심볼은 전부 같은 타겟의 형제 파일에 있고, 실제 컴파일러가 세 destination 전부
경고 0으로 통과했다. SourceKit 인덱스 노이즈로 결론.

### 2. F-4 (1) 열린 행의 AX 프레임 축소 — **FIXED (실측)**

Alpha.md 행 프레임, 같은 프로브·같은 시뮬레이터·같은 픽스처로 두 커밋 비교:

| | 닫힘 | 열림 |
|---|---|---|
| `916df7f` (대조) | — | **(16, 239, 346, 14.33)** ← 44 리포트 재현 |
| `702a259` (수정) | (0, 220, 402, 52) | **(0, 220, 402, 52)** |

열림/닫힘이 완전히 동일하며 44pt HIG 최소 타겟을 넘긴다. `45_app_summary.md`가
"측정 필요"로 남겨둔 열린 질문(셀 병합이 두 상태 모두에서 일어나는가 / `HStack`
자체 크기로 노출되는가)의 답은 **전자** — 병합된 402x52 밴드로 노출된다. 후속
레이아웃 수정은 필요 없다.

부수적 개선도 실측 확인:
- 행이 `value: Open`을 갖는다(열린 행만) — 대조 빌드에는 없던 상태 노출.
- `isActive` 행에 `Selected` 트레이트가 붙는다.
- `', in <dir>'` 라벨 형식 적용 확인: 외곽 요소 라벨이 `'Nested.md, in docs'`
  (대조 빌드는 `'Nested.md, docs'`).

### 3. 상호작용 무회귀 — PASS (44 라운드 기준선 대비)

전부 실조작:

| 항목 | 결과 |
|---|---|
| 행 탭 → 파일 열림 | PASS — detail에 `Live Alpha` / `rendered from the workspace` / `Alpha Section` / `body` 렌더링 |
| 외곽 402x52 요소 탭으로 열림 (`.accessibilityAction(.default)`) | PASS — 실제로 탭한 게 alpha[0](402x52)이고 열렸다 |
| 열린 행 강조 | PASS — `label: 'Alpha.md', value: Open, Selected` |
| ✕ 좌표 탭(368, 246)으로 닫기 | PASS — `value: Open` 소거, 호스트 행 `Selected` 복귀 |
| **AX 라벨로 ✕ 찾아 탭**해서 닫기 | PASS — `app.buttons` 중 label=="Close"이고 enabled인 것을 탭 → 닫힘 |
| 닫은 뒤 호스트 문서로 폴백 | PASS — `QA46Host.md` 행이 다시 `Selected` |

`45_app_summary.md`의 경고 **"44 라운드에서 ✕를 AX 라벨로 찾아 탭한 테스트가 있다면
이제 그 요소를 찾지 못한다"는 사실이 아니다.** 요소는 그대로 있고 탭도 된다 —
라벨 문자열만 `'Close Alpha.md'` → `'Close'`로 바뀌었다(§F-2 참조).

### 4. 경계면 / 레이어 규칙 — PASS

- Core 변경 0. `git diff 916df7f..702a259`는 `WorkspaceSidebar.swift`와
  `45_app_summary.md`만 건드린다. Core public API 호출부 변경 없음.
- `MarkdownViewerCore/Sources/`에 `import SwiftUI`/`UIKit`/`AppKit` 없음.
- `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) 없음.
- `project.yml` diff 0. `sources: - path: MarkdownViewer` 디렉토리 통째 지정이라
  파일 추가/삭제가 없는 이번 변경에는 동기화 이슈 자체가 없다. `xcodegen generate`
  정상.
- 변경 파일이 쓰는 형제 심볼 5개(`WorkspaceStore`/`MarkdownTheme`/`WorkspaceFile`/
  `WorkspaceScanner`/`OpenFolderButton`) 전부 같은 타겟 안에 실재하며 컴파일 통과.

### 5. 작업 트리 청결 — PASS

QA용 임시 산출물(`project.qa.yml`, `MarkdownViewerQA.xcodeproj`, `_qa_uitests/`,
대조 워크트리)은 전부 삭제하고 `xcodegen generate`로 정품 프로젝트를 재생성했다.
`git diff HEAD` 비어 있음, `git worktree list`에 잔여 워크트리 없음.

---

## 실패 (수정 필요)

### F-1. `close == nil` 호스트 행의 Close AX 요소가 **여전히 남아 있다** (44 F-4 후반부 미해결)

`MarkdownViewer/Views/WorkspaceSidebar.swift:250-263`

`702a259` 빌드, Alpha.md를 연 상태의 사이드바 AX 트리:

```
Button {{0,168},{402,52}}   'QA46Host.md'            ← close == nil 인 고정 호스트 행
  Button {{16,187},{346,14.3}} 'QA46Host.md'
  Button {{368,185},{18,18}}   'Close'  Disabled     ← ★ 사라지지 않았다
    Image {{368,185},{18,18}}  'Close'  Disabled     ← ★ 이미지도 남는다
```

프로브 실측: label이 정확히 `"Close"`인 **Button 5개 + Image 5개 = 10개**가 트리에
존재한다(행 5개 × 2). 4개는 Disabled, 열린 행 1개는 enabled·hittable.

```
PROBE closeCount=5
PROBE close[0] frame=(368.0, 185.0, 18.0, 18.0) enabled=false hittable=true   ← 호스트 행
PROBE close[1] frame=(368.0, 237.0, 18.0, 18.0) enabled=true  hittable=true   ← 열린 Alpha
PROBE close[2..4] enabled=false hittable=true
```

즉 `.accessibilityHidden(true)`(`:263`)도, `.accessibilityElement(children: .ignore)`
(`:273`)도 이 자식 요소를 트리에서 제거하지 못했다. `45_app_summary.md`가 "3중으로
막았다"고 쓴 부분은 실측과 다르다 — 세 겹 모두 이 플랫폼에서 효과가 없다.
`children: .ignore`는 자식을 **없애지 못했고**, 대신 그 위에 **감싸는 요소를 하나 더
만들었다**(그래서 §2의 402x52 프레임은 얻어졌다).

`44_qa_report.md`가 제안했던 나머지 한 방향(**닫기 버튼을 `.overlay`로 빼기**)은
시도되지 않았다. 요소 자체를 뷰 계층에서 형제로 두는 한 이 플랫폼에서는 계속 발행되는
것으로 보이므로, 실제 제거를 원한다면 그 방향이 필요하다.

**수정 방법 (택1):**
- (a) `close == nil`일 때 `Button`을 아예 만들지 않고 같은 크기의 자리표시자만 둔다 —
  레이아웃(제목 끝 x 고정)은 `Color.clear.frame(width: 18, height: 18)`로 유지된다.
  ```swift
  if let close, isOpen {
      Button(action: close) { /* xmark */ }.buttonStyle(.plain)
  } else {
      Color.clear.frame(width: 18, height: 18)
  }
  ```
  `disabled`/`opacity`로 "존재하되 죽은" 요소를 만드는 대신 **분기로 존재 자체를
  없애는** 것이 이 플랫폼에서 확실히 통하는 유일한 방법이다.
- (b) 44 리포트의 원래 제안대로 ✕를 `.overlay(alignment: .trailing)`로 빼서 `HStack`
  형제 관계를 끊는다.

### F-2. 닫기 버튼이 파일명을 잃어 5개가 전부 `'Close'`로 동일 — 대조 빌드보다 나빠짐 (신규 회귀)

`MarkdownViewer/Views/WorkspaceSidebar.swift:263` (삭제된 `.accessibilityLabel("Close \(title)")`)

부모 커밋 대조 실측:

| | 호스트 행 ✕ | 열린 Alpha 행 ✕ | 닫힌 Beta 행 ✕ |
|---|---|---|---|
| `916df7f` | `'Close QA46Host.md'` Disabled | `'Close Alpha.md'` | `'Close Beta.md'` Disabled |
| `702a259` | `'Close'` Disabled | `'Close'` | `'Close'` Disabled |

`.accessibilityLabel("Close \(title)")`를 지운 것은 "요소가 사라질 것"이라는 전제
위에서였는데, F-1대로 **요소는 사라지지 않았다.** 그 결과 남은 요소가 SF Symbol의
기본 설명(`'Close'`)으로 되돌아가, VoiceOver 사용자가 5개의 동일 라벨 버튼 중
어느 것이 어느 파일의 닫기인지 구분할 수 없게 됐다. 파일명이 있던 대조 빌드보다
명백히 후퇴다.

**수정 방법:** F-1을 (a)/(b)로 실제 해결하면 살아남는 ✕는 열린 행 것뿐이므로,
그때 `.accessibilityLabel("Close \(title)")`를 **되살려야** 한다. F-1을 고치지 않고
이 라벨만 복구하면 44 라운드 상태로 되돌아갈 뿐이다 — 두 건은 함께 고쳐야 한다.

### F-3. 행마다 같은 라벨의 AX 요소가 2개로 늘었다 (신규, 경미)

`MarkdownViewer/Views/WorkspaceSidebar.swift:273`

Alpha.md를 연 상태에서 label이 `Alpha.md`로 시작하는 요소 개수:

```
916df7f : PROBE alphaLabelledCount=1
          alpha[0] frame=(16, 239, 346, 14.33)

702a259 : PROBE alphaLabelledCount=2
          alpha[0] frame=(0, 220, 402, 52)      value=Open   hittable=true  ← 수정이 추가한 외곽 요소
          alpha[1] frame=(16, 239, 346, 14.33)  value=""     hittable=true  ← 기존 내부 버튼, 그대로 남음
```

`children: .ignore`가 자식을 제거하는 대신 위에 요소를 하나 덧씌운 결과다. VoiceOver
스와이프 이동 시 같은 파일에서 정지점이 2번 생긴다(두 번째는 value가 비어 있어
"열림" 상태도 못 읽는다). F-1을 (b) `.overlay` 방향으로 고치면 이것도 함께 정리될
가능성이 높으므로 별도 대응보다 F-1과 묶어 판단하는 편이 낫다.

기능 영향은 없다 — 둘 다 탭하면 파일이 열린다(실측).

---

## 미검증 (환경 제약)

**"실패"가 아니다.**

### M-1. 행의 명명된 접근성 액션(`Close`)이 실제로 발행·발화되는지

`.accessibilityActions { Button("Close", action: close) }`(`:278-282`)가 만드는
custom action은 **XCUITest가 열거할 수 있는 대상이 아니다** — `XCUIElement`에
custom accessibility action을 읽거나 수행하는 API가 없고, `debugDescription`에도
나오지 않는다. 실기기 VoiceOver를 켜고 로터로 확인해야 하는데 이 환경에는 수단이
없다. 따라서 "닫기가 named action으로 제공된다"는 `45_app_summary.md`의 주장은
**참/거짓 어느 쪽으로도 확인되지 않았다.**

다만 닫기 경로 자체는 살아 있다 — ✕ 요소가 여전히 enabled 상태로 트리에 있고
AX 탭으로 닫힌다(§3). 즉 이 항목이 거짓이더라도 닫기 접근성이 끊기지는 않는다.

### M-2. iPad regular-width / macOS에서의 AX 트리

측정은 iPhone 17에서만 했다. 세 destination 빌드는 전부 통과했고
`WorkspaceRow`에는 플랫폼 분기가 한 줄도 없지만, 접근성 트리 구성은 `List` 스타일과
컨테이너에 의존하므로 iPad/macOS에서 같은 402x52 병합이 일어난다는 보장은 없다.
`44_qa_report.md` M-1/M-5(맥 GUI 구동 불가, iPad 조작 미측정)가 그대로 유효하다.

### M-3. 실제 VoiceOver 주행

요소 트리는 측정했지만 VoiceOver가 실제로 어느 요소에 정지하는지(XCUITest 트리와
VoiceOver 커서 순회는 완전히 같지 않다)는 확인하지 못했다. F-3의 "정지점 2개"는
트리 기준 추론이다.

---

## 재현 방법

```bash
# 1. QA UI 테스트 타겟 (project.yml + bundle.ui-testing 타겟 → 별도 프로젝트명)
#    project.qa.yml 은 name: MarkdownViewerQA 로 두어야 정품 .xcodeproj를 덮어쓰지 않는다
xcodegen generate --spec project.qa.yml
xcodebuild -project MarkdownViewerQA.xcodeproj -scheme MarkdownViewerQAUITests \
  -destination 'platform=iOS Simulator,name=iPhone 17' build-for-testing

# 2. 픽스처는 문서 브라우저가 실제로 읽는 위치에 심는다 — 앱 Data 컨테이너의
#    Documents가 아니라 공유 AppGroup의 "File Provider Storage" 다 (44 라운드 대비 정정)
FPS="~/Library/Developer/CoreSimulator/Devices/<UDID>/data/Containers/Shared/AppGroup/<GUID>/File Provider Storage"
#    $FPS/QA46Host.md (호스트 문서) + $FPS/QA46Workspace/{Alpha,Beta,docs/Nested}.md

# 3. 북마크 주입 (폴더 피커 우회) — 호스트 macOS에서 options: [] 북마크를 만들어
#    hex로 넣으면 시뮬레이터가 같은 호스트 경로로 해석한다
xcrun simctl spawn <UDID> defaults write <BID> workspace.rootBookmark -data <hex>

# 4. 문서 브라우저는 in-process라 AX로 보인다 — 셀 identifier 'QA46Host, md' 의
#    프레임을 갱신된 스냅샷에서 읽어 그 좌표를 탭한다(요소 참조를 애니메이션 너머로
#    들고 가면 "No matches found"로 실패한다)

# 5. 대조 빌드
git worktree add --detach /tmp/mv_control_916df7f 916df7f
#    project.qa.yml + _qa_uitests 복사 → xcodegen → -derivedDataPath /tmp/dd_control 로
#    같은 시뮬레이터에 설치해 같은 프로브 실행
```

---

## 오케스트레이터를 위한 요약

- **머지를 되돌릴 사유는 없다.** F-4의 주된 증상(열린 행 프레임 402x52 → 346x14.3)은
  실측으로 해결됐고, 상호작용 회귀도 없다.
- **다만 "완료"는 아니다.** `45_input.md`의 요구사항 2번(`close == nil` 행에서 Close
  요소가 트리에서 사라질 것)이 실측상 충족되지 않았고(F-1), 그 전제 위에서 지운
  라벨 때문에 대조 빌드보다 나빠진 지점이 하나 생겼다(F-2). 두 건은 한 번에 고쳐야
  한다 — 한쪽만 고치면 원위치다.
- **`CLAUDE.md`의 "Also open: an accessibility-only frame shrink..." 문장은 아직
  갱신하면 안 된다.** 프레임 축소는 해소됐지만 같은 F-4 항목의 나머지 절반이 남아
  있으므로, F-1/F-2를 처리하는 다음 라운드 후에 한 번에 갱신하는 것이 맞다.
- 다음 라운드 담당: `swiftui-app-engineer` (App 단독, Core 무관).
