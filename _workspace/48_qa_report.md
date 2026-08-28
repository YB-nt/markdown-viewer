# 48_qa_report — 2차 F-4 재수정(`23fab14`) 검증

대상: `MarkdownViewer/Views/WorkspaceSidebar.swift`의 `WorkspaceRow`
입력: `_workspace/47_app_summary.md`(신뢰하지 않고 전량 재측정), `_workspace/46_qa_report.md`, `_workspace/44_qa_report.md` F-4

## 이번 라운드의 측정 방법이 지난 두 라운드와 다른 점 (먼저 읽을 것)

44/45/46 라운드는 전부 **XCUITest의 요소 스냅샷**만으로 접근성 트리를 판정했다.
이번에는 저장소의 실제 `WorkspaceSidebar.swift`를 그대로 컴파일한 프로브 앱 안에서
**앱 프로세스 내부의 진짜 `UIAccessibility` 트리**를 직접 순회하고,
`accessibilityActivate()` / `accessibilityCustomActions`를 직접 읽었다.

두 트리는 **같지 않다.** 이 차이가 이번 리포트의 가장 중요한 결과다:

| | XCUITest 스냅샷 | 실제 UIAccessibility 트리(VoiceOver가 순회하는 것) |
|---|---|---|
| 열린 행의 ✕ | Button `'Close Beta.md'` 존재, hittable | **존재하지 않음** |
| 행당 요소 | Button 1 + StaticText 1 | **Button 1개뿐** |

프로브 순회기의 신뢰성은 **대조군 3개로 검증**했다 — (a) 프로브 자신의 평범한 SwiftUI
`Button` 5개를 전부 찾았고, (b) 섹션 헤더의 `.accessibilityElement(children: .combine)`가
만든 커스텀 액션 `ACTIONS[Collapse files]`를 읽어냈고, (c) 부모 커밋(`702a259`)에서는
행의 커스텀 액션 `ACTIONS[Close]`를 읽어냈다. 즉 "못 찾았다"가 순회기의 한계가 아니다.

측정 환경: Xcode 26.6 (17F113), iPhone 17 (`E2524D52`) / iPad Pro 13-inch (M5) (`D68E64E4`).

---

## 통과

### 1. 빌드 5종 — PASS

| 명령 | 결과 |
|------|------|
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | **BUILD SUCCEEDED** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | **BUILD SUCCEEDED** |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | **BUILD SUCCEEDED** |
| `swift build --package-path MarkdownViewerCore` | Build complete |
| `swift test --package-path MarkdownViewerCore` | 46 tests, 0 failures |

### 2. 요청 항목 1 — `close == nil` 행의 phantom `'Close'` 제거 — **FIXED (실측)**

`Color.clear.frame(width: 18, height: 18)` 분기는 주장대로 동작한다. 두 기기 모두:

```
PROBE bareCloseCount=0      ← label이 정확히 "Close"인 요소 (46 F-1의 그 10개)
PROBE hostCloseCount=0      ← close == nil 인 QAHost.md 행의 Close 요소
PROBE hostCloseOpen=0       ← 다른 파일을 연 뒤에도 0
```

46 리포트 F-1이 셌던 `Button 5개 + Image 5개 = 10개`는 **0개**가 됐다.

### 3. 요청 항목 2(전반부) — 파일명 라벨 복구 — **FIXED (실측)**

```
PROBE namedClose=["Button:Close Beta.md:true"]   ← 열린 행 하나, enabled
```

XCUITest 스냅샷 기준으로 정확히 1개이고 라벨에 파일명이 있다. 대조 빌드(`702a259`)의
`'Close'` × 5 → `'Close Beta.md'` × 1. **단, 이 라벨을 읽을 수 있는 보조기술이
실제로 있는지는 F-1 참조** — 이 요소 자체가 VoiceOver 트리에 없다.

### 4. 요청 항목 3 — VoiceOver 활성화가 여전히 작동하는가 — **PASS, 추론 아닌 실측**

프롬프트가 우려한 지점(`Button` 제거로 보조기술 활성화가 조용히 깨졌는지)을
`accessibilityActivate()`를 **앱 프로세스 안에서 직접 호출**해 확인했다. 이것은
VoiceOver 더블탭이 호출하는 바로 그 메서드이며, 좌표 탭이나 `XCUIElement.tap()`이
우회하는 경로다.

```
iPhone 17 : AX activate 'Beta.md' -> true  n=1  [Beta.md|v=|BUTTON|t=1|402x52]
            STATUS  active=HOST → active=Beta.md
iPad 13"  : AX activate 'Beta.md' -> true  n=1  [Beta.md|v=|BUTTON|t=1|992x52]
            STATUS  active=HOST → active=Beta.md
```

`.contentShape(Rectangle()).onTapGesture` + `.accessibilityAction(.default, activate)`
조합으로 **행 열기는 VoiceOver 경로에서 정상 작동한다.** `Button`을 뺀 것이
행 활성화를 깨뜨리지는 않았다.

### 5. 요청 항목 5 — 행의 `.isButton` 트레이트 유지 — **PASS (실측)**

`UIAccessibilityTraits` raw value를 직접 읽었다:

```
t=1  = .button                      (일반 행)
t=9  = .button | .selected  (1|8)   (isActive 행)
```

리터럴 `Button` 뷰가 사라졌음에도 `.accessibilityAddTraits(rowTraits)`가
`.isButton`을 유지하고 있고, 선택된 행은 `.isSelected`까지 함께 붙는다.

### 6. 요청 항목 4 — iPhone + iPad 양쪽 측정 — **PASS (직접 재현)**

47 요약이 보고한 두 기기 수치를 독립적으로 재현했다. 두 List 구성
(compact `List{}` `.plain` / regular `List(selection:)` `.sidebar`) 모두:

| 항목 | iPhone 17 | iPad Pro 13" (M5) |
|---|---|---|
| 행당 Button 요소 | 1 | 1 |
| 닫힘 프레임 | 402x52 | 992x52 |
| **열림 프레임 (동일해야 함)** | **402x52** | **992x52** |
| 캡션 있는 `Nested.md` | 402x56.3 | 동일 패턴 |
| bare `'Close'` | 0 | 0 |
| host 행 Close | 0 | 0 |
| 파일명 붙은 Close | 1 | 1 |

**44 리포트 F-4의 프레임 축소(346x14.3)는 두 기기에서 재발하지 않는다.** 44pt HIG
최소 타겟을 양쪽 상태에서 넘긴다.

### 7. 요청 항목 6 — 전체 상호작용 회귀 — **PASS (전부 실조작)**

두 기기 동일 결과:

| 항목 | 결과 |
|---|---|
| 행 탭 → 열림 | PASS — `opened=0/active=HOST` → `opened=1/list=[Beta.md]/active=Beta.md` |
| 열린 행 상태 노출 | PASS — `value='Open'` + `SELECTED` 트레이트 |
| ✕ 탭 → 닫힘 | PASS — `opened=1` → `opened=0/active=HOST` |
| **이웃 폴백** | PASS — Alpha·Gamma 2개 열고 활성(Gamma) 닫기 → `active=Alpha.md` |
| **호스트 폴백** | PASS — 마지막 하나(Alpha) 닫기 → `active=HOST` |
| 호스트 행 탭 | PASS — `opened=1` 유지한 채 `active=HOST`로 전환 (닫지 않고 전환) |
| 열린 행 강조 | PASS — `listRowBackground` + `.isSelected` 트레이트 동시 확인 |

### 8. Apple 자체 접근성 감사 — 행에 hit-region 지적 없음

`XCUIApplication.performAccessibilityAudit()`(내 순회 로직에 의존하지 않는 교차 검증)은
워크스페이스 행에 대해 **hit-region / element-detection 지적을 하나도 내지 않았다** —
§6의 402x52 판정을 Apple 도구로 뒷받침한다. 감사가 낸 지적은 전부 이번 변경과 무관한
기존 항목이다(아래 "참고" 참조).

### 9. 경계면 / 레이어 규칙 — PASS

- `git diff 916df7f..23fab14 --name-only` → `WorkspaceSidebar.swift` + `_workspace/*.md` 2개뿐.
  **Core 변경 0, Core public API 호출 변경 0**, `project.yml` 변경 0.
- `MarkdownViewerCore/Sources/`에 `import SwiftUI`/`UIKit`/`AppKit` 없음.
- `MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) 없음.
- `sources: - path: MarkdownViewer` 디렉토리 통째 지정 + 파일 추가/삭제 0 → 동기화 이슈 없음.
  `xcodegen generate` 정상.
- 변경 파일이 참조하는 형제 심볼(`WorkspaceStore`/`WorkspaceFile`/`WorkspaceScanner`/
  `MarkdownTheme`/`OpenFolderButton`) 전부 실재하며 세 destination 컴파일 통과.

### 10. 작업 트리 청결 — PASS

QA 산출물(`_qa48/`, `_qa48UITests/`, `project.qa48.yml`, `MarkdownViewerQA48.xcodeproj`,
대조 워크트리 `/tmp/qa48_ctrl`) 전부 삭제하고 정품 프로젝트 재생성.
`git status`는 기존 미추적 파일 2개(`45_input.md`, `46_qa_report.md`)만 남는다.
`git worktree list`에 잔여 없음.

---

## 실패 (수정 필요)

### F-1. ✕가 VoiceOver로 **도달 불가능**해졌다 — 닫기 접근성 경로가 통째로 사라짐 (신규 회귀, 블로킹)

`MarkdownViewer/Views/WorkspaceSidebar.swift:236` (`.accessibilityElement(children: .ignore)`)
+ `23fab14`에서 삭제된 `.accessibilityActions { Button("Close", action: close) }`

**앱 프로세스 안에서 읽은 실제 UIAccessibility 트리 전체 (`23fab14`, 파일 1개 연 상태):**

```
ALLSTRICT(13)
 <AccessibilityNode:'QA48Workspace' ACTIONS[Collapse files]>
 <AccessibilityNode:'QAHost.md'>
 <AccessibilityNode:'Alpha.md'>
 <AccessibilityNode:'Beta.md'>            ← 열린 행. 커스텀 액션 없음
 <AccessibilityNode:'Gamma.md'>
 <AccessibilityNode:'Nested.md, in docs'>
 (+ 프로브 자신의 텍스트 2 / 버튼 5)
PROBE REACH-rowActions  row 'Beta.md' customActions=[] count=0
PROBE REACH-xcuitestSeesClose=true hittable=true      ← XCUITest만 본다
```

`'Close Beta.md'` 노드가 **트리에 없다.** 그리고 행 자신에게도 커스텀 액션이 **0개**다.

**부모 커밋(`702a259`) 대조 — 같은 프로브, 같은 시뮬레이터:**

```
 <AccessibilityNode:'Beta.md' ACTIONS[Close]>          ← ★ 있었다
PROBE REACH-rowActions  row 'Beta.md' customActions=["Close"] count=1
PROBE REACH-xcuitestSeesClose=false                    ← 라벨이 bare 'Close'였으므로
```

즉 **VoiceOver / Switch Control / Full Keyboard Access 사용자가 열린 파일을 닫을 방법이
이번 커밋으로 없어졌다.** 근거:

1. ✕는 자체 요소로 발행되지 않는다(`.ignore`가 실제로 자식을 억제한다 — 아래 F-2).
2. 행에 커스텀(로터) 액션도 없다 — `23fab14`가 그것을 삭제했다.
3. 터치 탐색으로도 못 짚는다: ✕의 프레임 (368,235,18x18)은 행 요소 프레임
   (0,218,402,52) **안에 완전히 포함**되므로, 그 지점을 짚으면 VoiceOver는 행에 멈춘다.

직접 터치/마우스 사용자는 영향 없다(✕ 탭은 정상 — §7). **접근성 전용 결함**이며,
44 F-4와 정확히 같은 성격이다.

**수정 방법 (권장, 최소 변경):** 삭제된 커스텀 액션을 **파일명을 붙여** 되살린다.
`702a259` 대조 실측이 이 메커니즘이 실제로 발행됨을 증명했다.

```swift
// body 끝, .accessibilityAction(.default, activate) 다음
.accessibilityActions {
    if isOpen, let close {
        Button("Close \(title)", action: close)
    }
}
```

이때 `closeControl`의 `.accessibilityLabel("Close \(title)")`은 그대로 두어도 무해하다
(트리에 발행되지 않으므로 중복 정지점이 생기지 않는다 — F-2 참조). 그 라벨은
XCUITest가 ✕를 라벨로 찾을 수 있게 해 주므로 회귀 테스트 자산으로 남길 가치가 있다.

**대안:** 행의 `.accessibilityElement(children: .ignore)`를 `.combine`으로 바꾼다.
`.combine`은 자식 `Button`을 자동으로 커스텀 액션으로 접는다 — 같은 파일의 섹션 헤더
(`:132`)가 정확히 그렇게 동작해 `ACTIONS[Collapse files]`를 만들고 있음을 실측했다.
다만 `.combine`은 라벨/프레임 합성 규칙이 달라 402x52 프레임과 `', in docs'` 라벨
형식이 유지되는지 **재측정이 필요**하므로, 위의 최소 변경을 우선 권한다.

### F-2. `47_app_summary.md`의 핵심 전제 2개가 실측과 다르다 — 문서/주석 정정 필요

`MarkdownViewer/Views/WorkspaceSidebar.swift:147-188` (타입 doc comment)

47 요약과 이번 커밋의 doc comment는 다음 두 가지를 "실측으로 확정"이라고 적었는데,
둘 다 **XCUITest 스냅샷에서만 참이고 실제 접근성 트리에서는 거짓**이다:

| doc comment의 주장 | 실측 (UIAccessibility 트리) |
|---|---|
| `:154-156` "`.ignore`는 자식을 억제하지 못하고 위에 요소를 하나 더 만든다" | **거짓.** `.ignore`는 자식을 실제로 억제한다. HEAD·`702a259` 양쪽에서 행당 노드는 **정확히 1개**였고 ✕ 노드는 어느 쪽에도 없었다 |
| `:151-153` "`List` 행 안의 `Button`은 무슨 수를 써도 AX 트리에 발행된다" | **거짓.** `.ignore` 아래에서는 발행되지 않는다. 46 F-1이 센 `'Close'` 10개는 XCUITest 스냅샷의 것이지 VoiceOver가 보는 것이 아니었다 |

파급:

- **46 리포트의 F-1(phantom Close)과 F-3(중복 정지점)은 측정 아티팩트였다.** 실제
  VoiceOver 트리에는 `702a259` 시점에도 행당 정지점이 1개뿐이었고 phantom Close도
  없었다. 내(QA) 지난 라운드 판정이 틀렸고, 이번 커밋은 **존재하지 않던 문제를 고치려다
  실재하던 닫기 액션을 지운 것**이다.
- 따라서 `Button` → `onTapGesture` 전환의 원래 동기(F-3 해소)는 근거를 잃는다. 다만
  전환 자체는 §4/§7대로 무해하므로 **되돌릴 필요는 없다** — 되돌리면 diff만 커진다.

**수정 방법:** F-1을 고칠 때 doc comment의 위 두 문단을 실측에 맞게 고쳐 쓴다. 특히
"`.ignore` adds an element above the children rather than suppressing them"과
"a `Button` is published to the accessibility tree no matter what you ask of it"는
그대로 두면 다음 라운드가 같은 잘못된 전제 위에서 판단하게 된다. 이 두 문장이
**바로 이번 회귀를 만든 원인**이므로 코드 수정과 함께 반드시 정정할 것.

### F-3. `ContentView.swift`의 주석이 오래됐다 (경미)

`MarkdownViewer/Views/ContentView.swift:324-326`

```
// The workspace rows are unaffected by either: they are `Button`s
// that never went through `List(selection:)` in the first place — see
// `WorkspaceFilesSection`.
```

행은 이제 `Button`이 아니라 `.onTapGesture`다. 결론("`List(selection:)`을 거치지 않으므로
영향 없음")은 여전히 맞지만 근거 문장이 사실과 다르다.

**수정 방법:** "they are `Button`s" → "they carry their own tap gesture" 정도로 정정.
`WorkspaceFilesSection`의 타입 doc(`:26`, "The rows are `Button`s rather than `.tag`-ed
list selections")도 같은 이유로 정정 대상이다.

---

## 미검증 (환경 제약)

**"실패"가 아니다. 다음 라운드가 여기에 수정을 시도하면 안 된다.**

### M-1. macOS GUI에서의 클릭/AX

이 머신은 macOS UI 테스트를 실행할 수 없다(`Failed to initialize for UI testing: Timed
out while enabling automation mode.`, 44 M-1 / 46 M-2와 동일). macOS 빌드는 통과했고
같은 `List(selection:)` `.sidebar` 구성인 iPad regular width에서 실제 탭으로 검증했으나,
**macOS에서 마우스로 행을 클릭해 본 것은 아니다.** 특히 `Button` → `.onTapGesture`
전환은 macOS의 `NSTableView` 기반 sidebar에서 iOS와 다르게 동작할 소지가 있는 변경이라
이 항목의 잔여 위험은 이전 라운드보다 **높다**. 프로젝트 소유자가 Mac에서 한 번
클릭해 보는 것이 가장 빠른 해소책이다.

### M-2. 실제 VoiceOver 커서 주행

`accessibilityActivate()`와 `accessibilityCustomActions`, 그리고 컨테이너 순회는
앱 프로세스 안에서 직접 읽었으므로 46 M-1/M-3보다 훨씬 강한 근거다. 다만 VoiceOver를
실제로 켜고 스와이프해 커서 정지 순서를 눈으로 본 것은 아니다. F-1의 "닫을 방법이
없다"는 결론은 (a) 트리에 노드 없음 (b) 커스텀 액션 0개 (c) 터치 탐색 프레임 포함관계,
세 가지 실측의 합성이다.

### M-3. `DocumentGroup` 하위 실제 앱 트리

프로브는 `WorkspaceFilesSection`을 `ContentView`와 동일한 두 List 구성에 직접 호스팅했다
(문서 브라우저/북마크 주입은 우회). 행의 서브트리는 동일하지만, 문서 브라우저가 얹힌
실제 앱에서 재확인하려면 46 리포트의 "재현 방법" 픽스처 경로가 필요하다.

### M-4. 감사(audit)가 낸 기존 지적 — 이번 변경과 무관

기록만 남긴다. 전부 이번 커밋이 만든 것이 아니며 이 라운드의 범위 밖이다.

- `Dynamic Type font sizes are unsupported` — 행이 `.system(size: 12)` 고정 크기를 쓴다.
  앱 전체가 그렇게 되어 있다.
- `Label not human-readable` (`Alpha.md` 등) — 감사가 확장자 붙은 파일명을 싫어하는 것.
  파일명을 읽어 주는 것이 이 UI의 목적이므로 오탐에 가깝다.

---

## 재현 방법

```bash
# 프로브 프로젝트: 저장소의 실제 소스를 그대로 컴파일하는 별도 앱 + UI 테스트 타겟
#   sources: _qa48(프로브 호스트) + MarkdownViewer/Views/WorkspaceSidebar.swift
#          + MarkdownViewer/Views/OpenFolderButton.swift + MarkdownViewer/Workspace + Theme
#   name: MarkdownViewerQA48  ← 정품 .xcodeproj를 덮어쓰지 않도록 반드시 다른 이름
xcodegen generate --spec project.qa48.yml
xcodebuild -project MarkdownViewerQA48.xcodeproj -scheme QA48ProbeUITests \
  -destination 'platform=iOS Simulator,name=iPhone 17' test

# 핵심은 XCUITest가 아니라 앱 프로세스 안의 순회다. 요지:
#   1) key window에서 시작해 view.accessibilityElements / view.subviews를 재귀
#   2) isAccessibilityElement == true 인 뷰에서는 하강을 멈춘다 (UIAccessibility 의미론)
#   3) 찾은 요소에 accessibilityActivate() 를 직접 호출  ← VoiceOver 더블탭과 같은 경로
#   4) accessibilityCustomActions 를 읽는다              ← 로터 액션 유무
#   5) 순회기 신뢰성 대조군: 프로브 자신의 평범한 SwiftUI Button 들이 잡히는지 확인

# 대조 빌드 (F-1이 회귀임을 증명한 것)
git worktree add --detach /tmp/qa48_ctrl 702a259
cp -R _qa48 _qa48UITests project.qa48.yml /tmp/qa48_ctrl/
# → xcodegen → 같은 시뮬레이터에 -derivedDataPath 분리해 설치 후 같은 테스트 실행
```

---

## 오케스트레이터를 위한 요약

- **요청된 7개 확인 항목 중 6개는 통과다.** phantom Close 제거(1), 파일명 라벨(2 전반),
  VoiceOver 더블탭 활성화 유지(3 — 실측), iPhone+iPad 양쪽(4), `.isButton` 트레이트
  유지(5), 상호작용 무회귀(6), 빌드 3종(7). 프레임은 두 기기에서 열림/닫힘 모두
  402x52 / 992x52로 안정적이다.
- **그러나 블로킹 결함이 하나 새로 생겼다(F-1): 이번 커밋이 ✕의 커스텀 액션을 삭제해
  VoiceOver로 파일을 닫을 방법이 사라졌다.** 부모 커밋 대조로 회귀임을 확정했다.
- **그 삭제의 근거였던 46 리포트 F-1/F-3은 측정 아티팩트였다(F-2).** XCUITest 스냅샷과
  실제 접근성 트리를 같은 것으로 취급한 내(QA) 지난 라운드의 오류다. 코드뿐 아니라
  `WorkspaceSidebar.swift`의 doc comment도 정정해야 다음 라운드가 같은 함정을 반복하지
  않는다.
- **머지를 되돌릴 사유는 없다.** F-1은 3줄 추가로 고쳐지고, 이번 커밋이 실제로 고친
  것들(phantom Close, 파일명 라벨)은 유지할 가치가 있다.

### 재시도 정책에 대하여 — 자동 재시도하지 말 것

이번이 하네스 에러 핸들링 정책상 **2번째이자 마지막 예정 재시도**였다. 블로킹 결함
F-1이 남았으므로, **자동으로 3차 재시도를 돌리지 말고 사용자에게 미해결로 보고할 것.**

보고할 때 함께 전달할 사실:

1. 남은 결함은 **접근성 전용**이며, 눈으로 보고 손으로 만지는 사용에는 영향이 없다
   (행 탭, ✕ 탭, 폴백, 강조 전부 두 기기 실측 PASS). 기능적으로는 출시 가능한 상태다.
2. 수정은 F-1에 적은 **3줄짜리 `.accessibilityActions` 복원**이고, 그 메커니즘은
   부모 커밋에서 실제로 발행됨이 실측 확인됐다 — 위험이 낮고 범위가 명확하다.
3. 세 라운드가 소모된 진짜 원인은 코드가 아니라 **측정 도구의 선택**이었다(F-2).
   앞으로 이 프로젝트의 접근성 판정은 XCUITest 스냅샷이 아니라 앱 프로세스 내부의
   `UIAccessibility` 순회 + `accessibilityCustomActions` 확인으로 해야 한다.
4. 사용자 판단이 필요한 지점: (a) 지금 상태로 두고 접근성 항목을 백로그로 넘길지,
   (b) 3줄 수정을 한 번 더 태울지, (c) M-1(macOS 클릭 확인)을 소유자가 직접 해 줄지.
