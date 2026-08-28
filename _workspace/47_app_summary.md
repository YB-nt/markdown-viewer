# 47_app_summary — `WorkspaceRow` 접근성 재수정 (46 리포트 F-1/F-2/F-3)

입력: `_workspace/46_qa_report.md` (F-1/F-2/F-3), `_workspace/45_app_summary.md`, `_workspace/44_qa_report.md` F-4

**이번 라운드는 추론하지 않았다.** 45 라운드가 실패한 이유가 "`.ignore`가 자식을
제거할 것"이라는 검증되지 않은 전제였으므로, 이번에는 후보 구조 8종을 실제
시뮬레이터에서 측정해 고른 뒤, 최종적으로는 **이 저장소의 실제
`WorkspaceSidebar.swift`를 그대로 컴파일한 프로브 앱**으로 iPhone 17 / iPad Pro 13
양쪽에서 재측정했다. 아래 수치는 전부 실측이다.

## 소비한 Core API

없음. **Core 변경 0, Core API 호출 변경 0.** 이번 작업은 App 타겟 단독이며
`MarkdownViewerCore`의 어떤 심볼도 새로 쓰거나 바꾸지 않았다.
`MarkdownViewer/`에 `import Markdown`(swift-markdown 직접) 추가 없음.

## 변경된 파일

`MarkdownViewer/Views/WorkspaceSidebar.swift` — `WorkspaceRow` 하나만. 다른 파일 변경 없음.

### 1. F-1: `close == nil` 행의 Close 요소 — 분기로 실제 제거

닫기 컨트롤을 "항상 만들고 끄는" 방식에서 "필요할 때만 만드는" 방식으로 바꿨다.

```swift
@ViewBuilder
private var closeControl: some View {
    if isOpen, let close {
        Button(action: close) { /* xmark */ }
            .buttonStyle(.plain)
            .accessibilityLabel("Close \(title)")
    } else {
        Color.clear.frame(width: 18, height: 18)   // 레이아웃만 차지, AX에는 없음
    }
}
```

`opacity(0)` / `disabled(true)` / `accessibilityHidden(true)` 세 겹은 **전부 무효**임을
측정으로 확정했다(아래 "왜 이 구조인가" 표의 D 변형 참조). 존재 자체를 없애는 분기만
통한다.

### 2. F-2: 파일명 라벨 복구

살아남는 ✕ 하나에 `.accessibilityLabel("Close \(title)")`를 되살렸다. 이제 열린 행의
닫기 버튼만 존재하고, 그 라벨은 `'Close Alpha.md'`처럼 파일명을 포함한다.

### 3. F-3: 행당 AX 요소 2개 → 1개

행 본문을 감싸던 안쪽 `Button`을 제거하고 `.contentShape(Rectangle()) +
.onTapGesture(perform: activate)`로 바꿨다. `List` 행 안의 `Button`은 바깥 컨테이너가
`.accessibilityElement(children: .ignore)`여도 AX 트리에 계속 발행되므로, 중복 정지점을
없애는 유일한 방법이 "안쪽을 Button이 아니게 만드는 것"이었다.

행의 단일 요소 노출(`children: .ignore` + label/value/traits/`.accessibilityAction(.default)`)은
46 리포트 지적대로 **그대로 유지**했다. 402x52 프레임은 여기서 나온다.

`.accessibilityActions { Button("Close", ...) }` 커스텀 액션은 **삭제**했다. ✕가 이제
파일명 라벨을 단 정식 요소로 트리에 있으므로 중복이고, 그 액션의 라벨(`"Close"`,
파일명 없음)은 F-2가 지적한 모호함 그 자체였다. 닫기 경로는 하나로 정리된다.

## 왜 이 구조인가 — 후보 8종 실측 (iPhone 17, `E2524D52`)

레퍼런스 구조들을 같은 `List` 설정에 나란히 올리고 AX 트리를 덤프했다. 대조군 C는
현행 HEAD(`702a259`)의 구조이며, **46 리포트의 수치를 그대로 재현**했다(행 Button 2개:
402x52 + 346x14.3, bare `'Close'` 3개). 즉 프로브는 신뢰할 수 있다.

| 변형 | 구조 | 행 Button 수 | bare `'Close'` | 파일명 Close | 판정 |
|---|---|---|---|---|---|
| C | 현행 HEAD (항상 만들고 `disabled`+`hidden`) | 2 (402x52 + 346x14.3) | 3 | 0 | 현 상태 = F-1/F-2/F-3 |
| A | close 분기 + 안쪽 Button 유지 | **2** | 0 | 1 | F-1/F-2 ✓, **F-3 ✗** |
| **B** | **close 분기 + 안쪽을 tap gesture로** | **1 (402x52)** | **0** | **1** | **전부 ✓ — 채택** |
| D | A + 안쪽 Button에 `.accessibilityHidden(true)` | 2 | 0 | 1 | `accessibilityHidden` 무효 확정 |
| E | 전폭 Button + ✕를 `.overlay`로 (44 리포트 제안 b) | 2 | 0 | 1 | F-3 ✗ |
| F | `.accessibilityChildren { EmptyView() }` | 1~2 | 0 | **0** | ✕ 요소가 사라짐 — 탈락 |
| G | `.accessibilityRepresentation`로 행 전체 재기술 | 1 | 0 | 1 | **열린 행이 182x22로 축소** — F-4 재발, 탈락 |
| H | 안쪽 Button에 `.accessibilityRepresentation { EmptyView() }` | **0** | 0 | 0 | 행이 트리에서 통째로 사라짐 — 탈락 |

핵심 발견 2개:

1. **`List` 행 안의 `Button`은 무슨 수를 써도 AX 트리에 발행된다.** D가 이를 단독으로
   증명한다(A와의 차이는 `.accessibilityHidden(true)` 한 줄뿐인데 Button 수 불변).
   46 리포트가 "세 겹 모두 효과 없음"이라 한 관찰이 정확했다.
2. **`children: .ignore`는 자식을 제거하지 않고 위에 요소를 하나 더 만든다.** 그래서
   402x52 프레임은 얻어지지만 중복 정지점이 남는다. 이것도 46 리포트 진단대로다.

### `Button` → `onTapGesture` 전환의 안전성 근거

이 파일의 기존 주석이 `Button`을 고른 이유는 "`.tag` 기반 `List(selection:)`이
`NavigationSplitView` 접힘에서 무력화된다"는 것이었다 — `onTapGesture`와의 비교가
아니었다. 오히려 `OutlineTreeView.RowTapActivation`의 주석은 **"무조건적인
`.onTapGesture`는 macOS의 `List(selection:)`이 처리하던 클릭을 가져가 버린다"**고
적고 있다. 즉 이 프로젝트의 기존 관찰 자체가 "onTapGesture가 List selection보다
우선한다"는 방향이며, 워크스페이스 행은 애초에 그 selection에 참여하지 않으므로
(selection은 아웃라인 heading index에 묶여 있고 이 행들을 보지 않는다) 빼앗을 클릭도
없다. "행이 눌리지 않는" 실패 모드는 이 방향에서는 발생하지 않는다.

## 실제 소스 기반 최종 검증 (핵심)

변형 프로브는 손으로 옮겨 적은 코드였으므로, 마지막에 **이 브랜치의 실제
`MarkdownViewer/Views/WorkspaceSidebar.swift` + `Workspace/*` + `Theme/*` +
`OpenFolderButton.swift`를 그대로 컴파일**한 프로브 앱을 만들어, 진짜
`WorkspaceStore`에 픽스처 폴더(5개 `.md`, `docs/Nested.md` 포함)를 `adopt`시키고
`WorkspaceFilesSection`을 ContentView와 같은 두 `List` 설정에 올려 측정했다.
(`DocumentGroup`/문서 브라우저/북마크 주입은 우회했다 — 행의 서브트리에 영향을 주지
않는 부분이다.)

### iPhone 17 (compact, `List{}` `.listStyle(.plain)`)

| 항목 | 결과 |
|---|---|
| 행별 Button 요소 수 | **전 행 1개** (QAHost/Alpha/Beta/Gamma/Nested) |
| 행 프레임 | **402x52** (캡션 있는 `Nested.md`만 402x56.3 — 2줄이라 행 자체가 큼) |
| 열림/닫힘 프레임 동일성 | Beta.md 열기 전 402x52 → 연 뒤에도 **402x52** |
| `label == 'Close'` (파일명 없는 것) | **0** |
| 호스트 행(`close == nil`)의 Close 요소 | **0** (`closeHostCount=0`) |
| 파일명 붙은 Close | **정확히 1개**, `'Close Alpha.md'`, enabled |
| 행 탭 → 열림 | **PASS** — `opened=0/active=Alpha.md` → 탭 → `opened=1/active=Beta.md`, 행에 `value=Open` 생김 |
| ✕(라벨로 찾아) 탭 → 닫힘 | **PASS** — `active=Beta.md` → `active=Alpha.md` (이웃으로 폴백), `value=Open` 소거 |

### iPad Pro 13-inch (M5) (regular, `List(selection:)` `.listStyle(.sidebar)`)

macOS가 쓰는 것과 같은 List 구성. **동일하게 전부 통과**: 행별 Button 1개,
bare Close 0, `closeHostCount=0`, `namedClose=['Close Alpha.md']`, 행 탭으로 열림
(`active=Beta.md`), ✕로 닫히고 Alpha.md로 폴백.

남아 있는 `type=48`(StaticText, 제목 텍스트) 요소는 대조군 C에도 똑같이 있던 것으로,
이번 변경이 만든 것이 아니다.

## 빌드 검증

`xcode-select -p` → `/Applications/Xcode.app/Contents/Developer`, Xcode 26.6 (17F113).

| 명령 | 결과 |
|---|---|
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | **BUILD SUCCEEDED** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | **BUILD SUCCEEDED** |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | **BUILD SUCCEEDED** |

## xcodegen 재생성 여부

**재생성함** (`xcodegen generate`). 다만 `project.yml`은 **변경하지 않았다** — 소스
파일 추가/삭제가 없고 `sources: - path: MarkdownViewer`가 디렉토리 통째 지정이므로
동기화 이슈가 없다. 생성물 `MarkdownViewer.xcodeproj`는 gitignore 대상이라 커밋에
포함되지 않는다.

## 미검증 (환경 제약, "실패" 아님)

- **macOS GUI 클릭 통과**: 이 머신에서 macOS UI 테스트는 실행 자체가 불가능하다 —
  `Failed to initialize for UI testing: Timed out while enabling automation mode.`
  (`44_qa_report.md` M-1, `46_qa_report.md` M-2와 같은 제약). macOS 빌드는 통과했고,
  같은 List 구성인 iPad regular width에서는 실제 탭으로 검증했으며, 위의
  `OutlineTreeView` 주석 근거가 방향을 뒷받침하지만, **macOS에서 마우스로 행을 클릭해
  본 것은 아니다.** QA가 확인 가능하다면 이 지점을 우선 봐 달라.
- **실제 VoiceOver 주행**: XCUITest 요소 트리는 측정했으나 VoiceOver 커서가 실제로
  어디에 정지하는지는 확인하지 못했다(`46_qa_report.md` M-3과 동일).
- **`DocumentGroup` 하위의 실제 앱 트리**: 프로브는 `WorkspaceFilesSection`을 직접
  호스팅했다. 행의 서브트리 구성은 동일하지만, 문서 브라우저까지 얹힌 실제 앱에서의
  최종 확인은 QA 쪽 픽스처 경로(`46_qa_report.md` "재현 방법")가 더 강하다.

## `CLAUDE.md` 관련

`CLAUDE.md`의 "Also open: an accessibility-only frame shrink on open sidebar rows
(... F-4)" 문장은 이번 변경으로 F-4의 양쪽 절반이 모두 해소된 상태다. 다만
`46_qa_report.md`가 "다음 라운드 후에 한 번에 갱신하라"고 했으므로, QA 확인 후
오케스트레이터가 갱신하도록 이 커밋에서는 건드리지 않았다.
