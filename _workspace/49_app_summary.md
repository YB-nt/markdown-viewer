# 49_app_summary — `48_qa_report.md` F-1/F-2/F-3 수정

브랜치: `worktree-agent-ae29cbb62ca90384c` (베이스 `23fab14`)
워크트리: `/Users/yyb/project/claude-project/markdown-viewer/.claude/worktrees/agent-ae29cbb62ca90384c`

## 소비한 Core API

없음. `MarkdownViewerCore`의 public API 호출은 추가·변경·삭제 모두 0건이다.
이번 변경은 앱 타겟의 접근성 수식어와 주석에만 닿는다.

## 변경된 파일

### `MarkdownViewer/Views/WorkspaceSidebar.swift`

**1. F-1 (블로킹) — 삭제된 닫기 커스텀 액션 복구.** `WorkspaceRow.body` 끝,
`.accessibilityAction(.default, activate)` 다음에 QA가 처방한 그대로 추가했다:

```swift
.accessibilityActions {
    if isOpen, let close {
        Button("Close \(title)", action: close)
    }
}
```

`isOpen`/`let close` 분기를 유지했으므로 닫을 것이 없는 고정 호스트 행과 아직 열지
않은 행에는 액션이 발행되지 않는다 — 아래 실측에서 두 경우 모두 `count=0`.

**2. F-2 — doc comment의 반증된 주장 2개 정정.** 회귀를 만든 원인이 이 두 문장이므로
코드와 함께 고쳤다. 삭제하지 않고 **실측 결과로 대체**했다:

| 기존 주장 | 대체한 내용 |
|---|---|
| "`List` 행 안의 `Button`은 무슨 수를 써도 AX 트리에 발행된다" | `.ignore` 아래에서는 발행되지 않는다 |
| "`.ignore`는 자식을 억제하지 못하고 위에 요소를 하나 더 만든다" | `.ignore`는 실제로 자식을 억제한다 (행은 언제나 노드 1개였다) |

같은 절 앞에 "Read this before changing anything accessibility-shaped here" 문단을
새로 넣어, **XCUITest 스냅샷 ≠ `UIAccessibility` 트리**이며 이 행의 접근성 판정은
반드시 in-process `UIAccessibility` 순회 + `accessibilityCustomActions`로 해야 한다고
못 박았다. 세 라운드를 소모한 원인이 도구 선택이었다는 QA의 결론을 코드 옆에 남기는
것이 목적이다.

`closeControl`의 else 분기 인라인 주석도 같은 반증된 전제("hidden-and-disabled
`Button`은 그럴 수 없다")를 쓰고 있어 함께 정정했다. `Color.clear` 분기 자체는
그대로 둔다 — `.ignore`를 통과해 보는 스냅샷 도구(XCUITest 등)에서 호스트 행의
`Close` 요소를 없애 주는 실효가 있고, QA가 통과 판정한 항목이다.

**3. F-3 — `WorkspaceFilesSection` 타입 doc(`:26`)의 낡은 표현.**
"The rows are `Button`s rather than `.tag`-ed list selections"
→ "Each row carries its own tap gesture rather than being a `.tag`-ed list selection".
결론 문단은 그대로다.

### `MarkdownViewer/Views/ContentView.swift`

F-3의 나머지 한 곳(`:324-326`). "they are `Button`s that never went through
`List(selection:)`" → "they carry their own tap gesture and never went through
`List(selection:)`". 결론("영향 없음")은 유지.

**범위 제한:** QA가 지목한 두 곳 외에 `Button` 표현을 찾아다니지 않았다.

## xcodegen 재생성 여부

**재생성함** (`xcodegen generate`). 단, 파일 추가·삭제 0건이고 `project.yml`도
건드리지 않았으므로 프로젝트 내용상 변화는 없다 — 아래 프로브 작업 중 임시로
만든 `MarkdownViewerQA49.xcodeproj`가 정품 프로젝트와 공존했기 때문에, 정리 후
정품 상태를 확실히 하려고 다시 돌린 것이다. `.xcodeproj`는 gitignore 대상이라
커밋에는 포함되지 않는다.

## 빌드

| 명령 | 결과 |
|------|------|
| `xcodebuild -scheme MarkdownViewer_iOS -destination '...iPhone 17' build` | **BUILD SUCCEEDED** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination '...iPad Pro 13-inch (M5)' build` | **BUILD SUCCEEDED** |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | **BUILD SUCCEEDED** |

## 검증 — "컴파일됐다"가 아니라 실제로 발행되고 발화하는지

QA 48이 세운 기준(XCUITest 스냅샷 금지, 앱 프로세스 내부 `UIAccessibility` 순회)을
그대로 따랐다. 저장소의 실제 `WorkspaceSidebar.swift`를 컴파일하는 별도 프로브 앱
(`_qa49/`, 별도 스펙 `project.qa49.yml`, 프로젝트명 `MarkdownViewerQA49` — 정품
`.xcodeproj`를 덮어쓰지 않는다)에서 측정했다.

### 순회기가 트리를 못 본 문제와 그 해결 — 다음 라운드가 알아야 할 것

`simctl launch`로 그냥 띄우면 **트리가 비어 있다**(`TREE count=0`). SwiftUI는 보조기술이
프로세스에 접근성을 켠 뒤에야 AX 요소를 실체화하는데, XCUITest는 그것을 대신 켜 주지만
맨 실행은 켜 주지 않기 때문이다. 프로브는 `libAccessibility.dylib`의
`_AXSSetAutomationEnabled` / `_AXSApplicationAccessibilitySetEnabled`를 직접 뒤집어
해결했다. 이걸 모르면 "액션이 없다"는 거짓 음성을 얻는다.

순회 규칙: key window에서 시작해 `isAccessibilityElement == true`에서 하강을 멈추고,
자식은 `accessibilityElements` 배열 → **`accessibilityElementCount()`/
`accessibilityElement(at:)` 인덱스 형태** → `subviews` 순으로 따라간다. SwiftUI 호스팅
뷰는 인덱스 형태만 쓰므로 배열만 보면 역시 빈 트리가 나온다.

**순회기 신뢰성 대조군:** 섹션 헤더(`.accessibilityElement(children: .combine)`)의
`ACTIONS["Collapse files"]`를 매 실행에서 읽어냈다. 즉 커스텀 액션을 읽는 경로 자체는
살아 있고, 행의 `count=0`은 순회기의 한계가 아니라 진짜 0이다.

### 측정 결과 — iPhone 17 (`E2524D52`), compact `List{}` `.plain`

```
NODE [QA49Workspace|v=|t=1|402.0x52.0|ACTIONS["Collapse files"]]   ← 대조군
NODE [QAHost.md|v=|t=1|402.0x52.0|ACTIONS[]]
NODE [Alpha.md|v=|t=1|402.0x52.0|ACTIONS[]]
NODE [Beta.md|v=Open|t=9|402.0x52.0|ACTIONS["Close Beta.md"]]      ← ★ 복구됨
NODE [Gamma.md|v=|t=1|402.0x52.0|ACTIONS[]]
NODE [Nested.md, in docs|v=|t=1|402.0x56.3|ACTIONS[]]

REACH-open      row 'Beta.md'   customActions=["Close Beta.md"] count=1
REACH-host      row 'QAHost.md' customActions=[] count=0
REACH-closedRow row 'Alpha.md'  customActions=[] count=0
STOPS betaNodeCount=1 strayCloseNodes=[] bareClose=0
```

### 요구사항 1 — 액션이 **실제로 발화**하는가 (존재 확인이 아니라)

`UIAccessibilityCustomAction`의 `actionHandler`를 직접 호출했다 — VoiceOver 로터가
액션을 고를 때 통과하는 바로 그 경로다. 그리고 반환값이 아니라 **스토어 상태 변화**로
판정했다:

```
FIRE        name='Close Beta.md' returned=true
FIRE-EFFECT before=["Beta.md"] after=[] active=HOST
AFTER-CLOSE row 'Beta.md' customActions=[] frame=[Beta.md|v=|t=1|402.0x52.0|ACTIONS[]]
ACTIVATE    returned=true open=["Beta.md"] active=Beta.md
```

- 액션 발화 → 문서가 실제로 닫혔고(`openDocuments` 1→0) 호스트로 폴백했다.
- 닫힌 뒤 행에서 액션이 **다시 사라진다**(`count=0`) — 분기가 상태를 따라간다.
- 그 다음 `accessibilityActivate()`(VoiceOver 더블탭 경로)가 여전히 파일을 연다.

즉 **닫기와 열기 양쪽 다 보조기술 경로에서 왕복이 된다.**

### 요구사항 2 — phantom / 중복 재발 없음

`betaNodeCount=1`(행당 정확히 1 스톱), `strayCloseNodes=[]`, `bareClose=0`.
`Close`로 시작하는 **독립 노드는 어느 구성에서도 0개**이고, `Close Beta.md`는 오직
행의 커스텀 액션으로만 존재한다. 46 라운드의 phantom/중복 문제는 재발하지 않는다.

### 요구사항 3 — QA가 통과 판정한 것들 무회귀 + iPhone/iPad 양쪽

4가지 구성 전부 동일 결론:

| 구성 | 열린 행 액션 | 행당 노드 | 열림 프레임 | 닫힘 프레임 | FIRE 효과 | ACTIVATE |
|---|---|---|---|---|---|---|
| iPhone 17 · `.plain` | 1 | 1 | 402x52 | 402x52 | 닫힘→HOST | 열림 |
| iPhone 17 · `List(selection:)` `.sidebar` | 1 | 1 | 370x52 | 370x52 | 닫힘→HOST | 열림 |
| iPad 13" M5 · `.sidebar` | 1 | 1 | **992x52** | **992x52** | 닫힘→HOST | 열림 |
| iPad 13" M5 · `.plain` | 1 | 1 | 1032x52 | 1032x52 | 닫힘→HOST | 열림 |

- **프레임이 열림/닫힘에서 동일**하다 — 44 F-4의 축소(346x14.3) 재발 없음, 52pt로
  44pt HIG 최소 타겟 상회. iPhone `.plain` 402x52 / iPad `.sidebar` 992x52는 QA 48이
  보고한 수치와 정확히 일치한다(`.sidebar` 구성의 370/1032은 프로브가 split view 없이
  단독 호스팅해 폭만 다른 것이고, 높이 52는 동일).
- **트레이트 유지**: 일반 행 `t=1`(`.isButton`), 활성 행 `t=9`(`.isButton|.isSelected`).
- **라벨 유지**: `Beta.md`, 캡션 있는 행은 `Nested.md, in docs`, 값은 열림 시 `Open`.

### 대조 빌드 — 이 3줄이 원인임을 증명

같은 프로브·같은 시뮬레이터로 **수정 전 `main`(`23fab14`)** 을 빌드해 돌렸다:

```
[23fab14 대조]  NODE [Beta.md|v=Open|t=9|402.0x52.0|ACTIONS[]]
                REACH-open row 'Beta.md' customActions=[] count=0
                FAIL-FIRE no Close custom action on the open row

[이번 수정]     NODE [Beta.md|v=Open|t=9|402.0x52.0|ACTIONS["Close Beta.md"]]
                REACH-open row 'Beta.md' customActions=["Close Beta.md"] count=1
                FIRE-EFFECT before=["Beta.md"] after=[]
```

노드 수(6), 프레임, 트레이트, `strayCloseNodes=[]`, `bareClose=0`은 대조군과 완전히
동일하다 — 즉 **바뀐 것은 커스텀 액션 하나뿐**이고, 다른 어떤 것도 건드리지 않았다.
동시에 QA 48 F-1이 실재하는 회귀였음을 독립적으로 재현한 것이기도 하다.

## 남는 미검증 (환경 제약, 이번 변경으로 좁혀지지 않음)

- **macOS GUI 클릭/AX** (48 M-1): 이 머신은 macOS UI 테스트를 못 돌린다. macOS 빌드는
  통과했고 `.accessibilityActions`는 플랫폼 중립 수식어지만, 실제 클릭·VoiceOver 확인은
  소유자 몫이다.
- **실제 VoiceOver 커서 주행** (48 M-2): 로터 액션의 존재·발화·상태 반영을 in-process로
  실측했으나, VoiceOver를 켜고 로터를 돌려 눈으로 본 것은 아니다.
- **`DocumentGroup` 하위 실제 앱 트리** (48 M-3): 프로브는 `ContentView`와 동일한 두
  List 구성에 섹션을 직접 호스팅했다(문서 브라우저 우회).

## 작업 트리 정리

프로브 산출물(`_qa49/`, `project.qa49.yml`, `MarkdownViewerQA49.xcodeproj`)과 대조
워크트리 전부 삭제하고 정품 프로젝트를 재생성했다. 시뮬레이터에 설치한 프로브 앱 2종도
uninstall 했다. `git status`에는 위 소스 2개와 이 요약만 남는다.
`git worktree list`에 잔여 없음.
