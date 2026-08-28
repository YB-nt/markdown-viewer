# 45_app_summary — F-4 접근성(AX) 노출 방식 수정

`_workspace/44_qa_report.md` F-4 두 건을 `WorkspaceRow`(사이드바 파일 행) 한 곳에서 고쳤다.
레이아웃/히트테스트/시각은 한 줄도 건드리지 않았고, AX 트리에 무엇을 어떻게 노출하는지만 바꿨다.

## 소비한 Core API

**없음.** 이번 작업은 `MarkdownViewer/Views/WorkspaceSidebar.swift` 단독 수정이며
`MarkdownViewerCore`의 API를 새로 쓰거나 기존 사용을 바꾸지 않았다. `import MarkdownViewerCore`
호출부 변경 없음, Core 신규 요청 없음.

## 변경된 파일

- `MarkdownViewer/Views/WorkspaceSidebar.swift` — `WorkspaceRow`만 수정 (+ 그 doc comment)

### 무엇을 바꿨나

**행 전체를 AX 요소 하나로 노출한다.** 바깥 `HStack`에 다음을 붙였다:

```swift
.accessibilityElement(children: .ignore)
.accessibilityLabel(spokenLabel)          // "notes.md" / "notes.md, in docs"
.accessibilityValue(spokenValue)          // 열려 있으면 "Open", 아니면 ""
.accessibilityAddTraits(rowTraits)        // .isButton (+ isActive면 .isSelected)
.accessibilityAction(.default, activate)  // VoiceOver 더블탭 = 행 탭 = 파일 열기
.accessibilityActions {                   // 닫기는 '요소'가 아니라 '이름 있는 액션'
    if canClose, let close { Button("Close", action: close) }
}
```

**닫기 버튼(✕)은 AX에서 무조건 감춘다.** `.accessibilityHidden(true)`를 해당 버튼 체인의
**맨 마지막**에 둔다. `.opacity` / `.disabled`는 `canClose`(= `isOpen && close != nil`)로
정리만 했고 동작은 동일하다.

### 왜 이게 F-4의 원인을 없애나

1. **프레임 축소(402x52 → 346x14.3)**: 닫힌 행은 셀 안의 포커스 가능한 자식이 1개라
   리스트 셀이 이를 셀 크기로 병합해 402x52로 노출됐다. 파일을 열면 형제 ✕가 활성화되며
   자식이 2개가 되어 그 병합이 깨지고, 행 버튼은 자기 라벨 크기(346x14.3)로 노출됐다.
   **크기를 키워서 고칠 수 있는 문제가 아니라(형제의 enabled 상태에 의존하는 게 문제),
   자식 수가 상태에 따라 변하지 않게 만들어야 하는 문제**다. 이제 열림/닫힘 어느 쪽이든
   셀 안의 포커스 가능한 요소는 정확히 1개(행 자신)이므로, 닫힌 상태에서 관찰됐던
   셀 병합 경로를 두 상태가 똑같이 탄다.
2. **`close == nil` 행의 잔존 `'Close <name>'` 요소**: 기존 코드는
   `.accessibilityHidden(...)` **다음 줄에** `.accessibilityLabel("Close \(title)")`를
   붙이고 있었다 — 요소에 라벨을 붙이는 것은 그 요소가 존재하길 요청하는 것이므로 숨김이
   한 줄 뒤에서 되돌려졌다(이게 44 리포트가 "의도한 제거가 이뤄지지 않았다"고 관찰한
   이유로 보인다). 지금은 (a) 행이 자식을 무시하고, (b) ✕ 자신도 무조건 hidden이며,
   (c) 그 뒤에 라벨을 붙이지 않는다 — 3중으로 막았다.

### 유지된 것 / 바뀐 것 (QA 재검증 시 주의)

- **유지**: 행 탭 → 열기, ✕ 탭 → 닫기, 열린 행 강조(`listRowBackground`), ✕가 항상
  자리를 차지해 제목 끝 x가 고정되는 레이아웃, `opacity`/`disabled` 조건, 시각적 행 높이.
  손가락/포인터 히트테스트는 접근성 modifier의 영향을 받지 않는다.
- **바뀜(의도됨)**: `'Close <name>'`이라는 **독립 AX 요소는 이제 어떤 행에도 없다.**
  닫기는 열린 행에서 `Close`라는 **named accessibility action**으로 제공된다(리스트 행의
  swipe action과 같은 형태이며, 44 리포트가 제안한 "행을 단일 요소로 노출" 방향의
  필연적 귀결이다). 44 라운드에서 ✕를 AX 라벨로 찾아 탭한 테스트가 있다면 이제 그
  요소를 찾지 못한다 — **기능 회귀가 아니라 노출 방식 변경**이므로, 닫기 검증은
  좌표 탭(행 우측 끝 ✕ 영역)으로 하거나 열림 상태 값("Open") 소거로 확인하면 된다.
- **행 라벨 형식**: 제목이 항상 앞에 오고, 캡션이 있으면 `", in <dir>"`가 뒤에 붙는다.
  이름 접두 매칭은 그대로 동작한다.

### 남은 판단거리 (측정 필요)

44 리포트의 44pt HIG 기준은 "닫힌 행에서 관찰된 402x52"가 유지되면 함께 충족된다.
다만 셀 병합이 실제로 두 상태 모두에서 일어나는지는 **시뮬레이터 AX 덤프로 확인해야
한다** — 만약 병합 없이 `HStack` 자체 크기(높이 약 18~26pt)로 노출된다면, 프레임은
"상태와 무관하게 안정적"이라는 요구사항은 충족하지만 높이가 44pt에 못 미친다.
그 경우의 후속 수정은 레이아웃을 건드려야 하므로(행 높이/`listRowInsets` 조정, macOS
사이드바 밀도에 영향) 이번 "AX 노출만 바꾼다"는 범위 밖으로 두었다. 측정값을 보고
필요하면 별도 판단 요망.

## xcodegen 재생성 여부

**실행함** (`xcodegen generate`). 단, **소스 파일 추가/삭제는 없었고 `project.yml`도
변경하지 않았다** — 이 워크트리에 `.xcodeproj`(gitignored)가 아직 없어 빌드하려고
생성한 것뿐이다. 오케스트레이터가 병합할 때 `project.yml` diff는 0.

## 빌드 검증 (실측)

`xcode-select -p` → `/Applications/Xcode.app/Contents/Developer`, `xcodebuild -version` →
Xcode 26.6 (17F113). 추측 아님, 세 destination 모두 실제 실행:

| 명령 | 결과 |
|------|------|
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` | ** BUILD SUCCEEDED ** |
| `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` | ** BUILD SUCCEEDED ** |
| `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` | ** BUILD SUCCEEDED ** |

컴파일러 경고 0(앱 소스 기준. macOS 빌드의 `appintentsmetadataprocessor` "No
AppIntents.framework dependency found"는 이 프로젝트와 무관한 상시 메시지).

**미검증**: 시뮬레이터 AX 트리 실측(요소 개수/프레임/`Close` 요소 소거)은 하지 않았다 —
워크스페이스 폴더 등록 상태를 만들어야 하고, 44 라운드에서 그 절차를 갖춘 쪽이
`swift-boundary-qa`다. 45_input.md 요구대로 QA의 실측 재확인이 완료 조건.

## 후속

`CLAUDE.md`의 "Also open: an accessibility-only frame shrink on open sidebar rows..."
문장은 **QA 실측 통과 후** 갱신하는 것이 맞다고 보고 이번 브랜치에서는 손대지 않았다
(45_input.md의 "완료 후" 단계).
