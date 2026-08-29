# 58_qa_report — breadcrumb 제거 (`c78ee05`) 회귀/주장 검증

대상: `main`, HEAD `c78ee05` (`refactor: drop the detail pane's breadcrumb, now that tabs name the file`)
입력: `_workspace/56_input.md`, 요약: `_workspace/57_app_summary.md`
범위: 회귀 없음 + 요약 주장 정확성 (전면 재검증 아님)

**총평: 회귀 없음. 요약의 핵심 주장(동치 논증·제거 정당성·주석 이동)은 소스 대조 결과 모두 정확.**
빌드 4종 전부 통과. 지적사항 1건 — `WorkspaceStore.activeName`이 이번 변경으로 앱 타겟에서
소비자 0인 dead code가 되었으나 요약이 이를 언급하지 않았다 (비차단).

---

## 통과

### 1. 빌드 4종 — PASS

방금 `xcodegen generate`가 완료된 상태에서 실제 실행. 4건 모두 exit 0, `error:` 라인 0건.

```
$ swift build --package-path MarkdownViewerCore
Building for debugging...
[0/1] Write swift-version--58304C5D6DBC2206.txt
Build complete! (0.12s)                                    # exit 0

$ xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
** BUILD SUCCEEDED **                                      # exit 0

$ xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
** BUILD SUCCEEDED **                                      # exit 0

$ xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
** BUILD SUCCEEDED **                                      # exit 0
```

`grep -E "error:|BUILD (SUCCEEDED|FAILED)"` 결과에 `error:` / `BUILD FAILED` 라인 없음.
요약 §"빌드 결과"의 3종 주장은 독립 재실행으로 재현됨 — 정확.

### 2. breadcrumb 제거 완전성 — PASS

`grep -rn "breadcrumb\|activeName" MarkdownViewer/` 결과 6건, 전부 의도된 것:

| 위치 | 성격 |
|---|---|
| `ContentView.swift:149,151` | 제거 이력을 설명하는 주석 (코드 아님) |
| `OpenDocumentTabBar.swift:28,31,101` | 승계된 근거 + 이력 주석 (코드 아님) |
| `WorkspaceStore.swift:130` | `activeName` 프로퍼티 **정의** — 아래 지적사항 참조 |

`ContentView`에 `breadcrumb` 프로퍼티·호출부 잔재 **없음**. 다른 파일에도 breadcrumb을 가리키는
깨진 상호참조 없음(`WorkspaceStore.swift:70`은 `OpenDocumentTabBar`로 교정 완료 — 항목 5 참조).

### 3. 스크롤/아웃라인 점프 경로 무손상 — PASS

`ContentView.swift:146-174`를 원본과 대조:

- `ScrollViewReader { proxy in ScrollView { ... } }` 구조 그대로.
- `.onChange(of: selectedHeading)` → `proxy.scrollTo(heading, anchor: .top)` (`:159-164`) 무변경.
- 컴팩트 폭 보정용 `.onAppear` → `proxy.scrollTo(heading, anchor: .top)` (`:170-173`) 무변경.
- 스크롤 타겟: `MarkdownDocumentView.swift:27`에 `.id(block.id)` 유지 — 헤딩 id ==
  `OutlineItem` 인덱스라는 §4.2 계약 그대로.
- `.frame(maxWidth: .infinity, alignment: .leading)`이 `VStack`에서 `MarkdownDocumentView`로
  이동 (`:157`). **레이아웃 동치 확인**: 제거된 `VStack(alignment: .leading, spacing: 0)`은
  자식이 1개였으므로 정렬 가이드가 형제 간 정렬에만 작용해 무효과였고, 사이징은 자식에
  투명했다. 따라서 `.frame`을 자식에 직접 붙인 것과 결과가 동일. 요약 §"변경된 파일"의
  "스크롤 콘텐츠 모양 불변" 주장 — 소스상 정확.
- detail 컬럼의 바깥 `VStack(spacing: 0)`(탭 스트립 + 스크롤뷰, `:129-175`),
  `.background(theme.background.ignoresSafeArea())`, `RegularDetailChrome`,
  `CompactDetailChrome`, `CompactDocumentBarItems` 전부 무변경 — 51~55에서 확정된
  chrome 배치에 회귀 없음.

### 4. 동치 논증 — PASS (요약 주장 정확)

요약 §"동치 조건 확인 결과"를 소스로 재검증했고, 네 단계 전부 성립한다.

1. `activeName != nil` ⟺ `activeDocumentID != nil` **그리고** 그 id가 `openDocuments`에 존재
   (`WorkspaceStore.swift:130-133`) → **`openDocuments`는 반드시 비어 있지 않다.** ✓
2. `tabs.count > 1` ⟺ `others.count >= 1` (`OpenDocumentTabBar.swift:107-116`,
   `tabs = [host] + others`). ✓
3. `hostIdentity == nil`(`:78`, `hostDocumentURL` 없음)이면 `others == openDocuments`이므로
   1+2에 의해 **동치 무조건 성립**. ✓ 요약의 이 주장 정확.
4. `hostIdentity != nil`일 때 `others`가 비려면 `openDocuments`의 **모든** 항목이
   `workspaceIdentity` 기준 호스트와 동일해야 한다 → 그 상태의 활성 파일은 정의상 이 창의
   호스트 문서이고, 시스템 타이틀바가 이미 그 이름을 표시한다. ✓

**단일 창 도달 불가 주장도 소스로 확인:**

- `WorkspaceSidebar.swift:56-59` — `listedFiles`가 동일한 `workspaceIdentity` 규칙으로 호스트를
  제거. 호스트 파일을 여는 사이드바 행이 존재하지 않음. ✓
- `WorkspaceSidebar.swift:73` 고정 호스트 행 → `activateHostDocument()`
  → `WorkspaceStore.swift:292-294` `activeDocumentID = nil` → `activeName`도 nil. ✓
- `OpenDocumentTabBar.swift:234-238` 호스트 탭(`item.id == nil`) → 동일하게
  `activateHostDocument()`. ✓
- 따라서 호스트 파일이 `openDocuments`에 들어가는 유일한 경로는 앱 전역 `WorkspaceStore`를
  공유하는 **다른 창**의 사이드바다(그 창에서는 평범한 워크스페이스 파일). ✓

**미세 보정 1건 (주장 무효화 아님, 정밀도 문제):** 커밋 메시지의 "This window's UI cannot
produce that"는 *상태의 전제*에 대해서는 맞지만 *전이*에 대해서는 느슨하다. 창 B가 이미
호스트 파일을 열어둔 뒤라면, 창 A에서 다른 탭을 닫는 것(`close(_:)`의 이웃 폴백,
`WorkspaceStore.swift:273-283`)이 A의 UI 조작만으로 그 상태로 **넘어가게** 할 수 있다.
전제(호스트가 `openDocuments`에 존재)는 여전히 다중 창에서만 만들어지므로 "단일 창 세션에서
도달 불가"라는 결론은 그대로 유효하다.

**`activeTabID` 일관성도 확인** (`:125-129`): 활성 문서 identity == 호스트면 `nil`을 반환해
호스트 탭이 켜지므로, "스트립은 보이는데 렌더 중인 문서를 어느 탭도 주장하지 않는" 조합은
생기지 않는다. 요약 §76-78의 주장 정확. `ContentView:255-256`의
`renderedText = workspace.activeText ?? document.text`와도 정합 — 별칭 상태에서 렌더되는
텍스트는 호스트 파일의 내용이고, 타이틀바 이름과 일치한다.

**"제거(조건부화 아님)" 선택 — 정당함으로 판정.** 예외 상태에서 breadcrumb의 존재 이유
("타이틀바가 *모르는* 파일을 렌더")가 정의상 무너지고(그 파일이 곧 호스트 문서), breadcrumb은
타이틀바의 중복 표기가 된다. 정보 손실이 0이므로 "예외가 있으면 조건부화" 규칙의 목적이
적용되지 않는다. 조건부화했다면 `tabs` 계산을 뷰 밖으로 빼내 공유해야 하는데, 이는 51~55가
확정한 "스트립이 소유한 상태 없는 단일 계산" 제약과 충돌한다 — 요약의 근거 3개 모두 소스로
뒷받침됨.

### 5. 주석 이동 손실 없음 — PASS

구 `ContentView.breadcrumb` doc 주석의 정보를 항목별로 대조:

| 원 주석의 정보 | 이동 결과 |
|---|---|
| Option B가 시스템 타이틀바가 모르는 파일을 렌더 | `OpenDocumentTabBar.swift:22-24` ✓ |
| iOS 타이틀 = `UIDocumentBrowserViewController`, macOS = proxy icon | `:23-25` ✓ |
| 덮어쓰면 시스템 rename에 잘못된 이름이 붙음 | `:25-27` ✓ |
| 그래서 앱이 자기 콘텐츠에 이름을 명시해야 함 | `:27-28` ✓ |
| (구) "스크롤과 함께 사라져 nav bar를 피한다" | **의도적 소멸** — 스트립은 상설 chrome이라 근거 자체가 무효. 스트립이 오버레이가 아닌 형제인 이유는 `ContentView.swift:120-128`에 이미 별도로 기록됨. 손실 아님 ✓ |
| (신규) 별칭 상태에서 스트립이 숨고 타이틀바가 올바른 이름을 준다 | `OpenDocumentTabBar.swift:100-106` ✓ |

`WorkspaceStore.swift:70`의 깨진 상호참조 교정 확인:
`` see `ContentView`'s breadcrumb `` → `` see `OpenDocumentTabBar` for how the active file is named instead `` ✓

### 6. 레이어 분리 / project.yml — PASS

- `grep -rn "import SwiftUI\|import UIKit\|import AppKit" MarkdownViewerCore/Sources/` → 0건 ✓
- `grep -rn "^import Markdown$" MarkdownViewer/` → 0건 (swift-markdown 직접 의존 없음) ✓
- Core public API 소비 변경 없음 — 요약 §"소비한 Core API"의 "없음" 정확 ✓
- 신규/삭제 `.swift` 파일 0개 → `project.yml` 무변경 확인. 커밋 stat에 `project.yml` 없고,
  `git log -- project.yml`의 최신 커밋은 `6a498d0`(DEVELOPMENT_TEAM)로 이번 작업 이전 ✓
- `project.yml`의 `sources`는 `- path: MarkdownViewer` 디렉터리 글롭이므로 파일 목록 동기화
  이슈 자체가 발생하지 않음 ✓
- 작업 트리 클린(추적 파일 기준): `M .gitignore`, `?? _workspace/56_input.md`만 —
  이번 변경과 무관 ✓

---

## 실패 (수정 필요)

### F-1 (비차단, 경미) — `WorkspaceStore.activeName`이 앱 타겟 dead code가 됨

`MarkdownViewer/Workspace/WorkspaceStore.swift:130-133`

```swift
var activeName: String? {
    guard let activeDocumentID else { return nil }
    return openDocuments.first { $0.id == activeDocumentID }?.name
}
```

`breadcrumb`이 이 프로퍼티의 **유일한 소비자**였다. 제거 후 앱 타겟(`MarkdownViewer/`) 전체에서
참조 0건 — 리포지토리 전역 grep 결과 남은 참조는 `_workspace/43_harness/main.swift:52,62,67`
(WorkspaceStore 소스를 컴파일하는 검증용 프로브 하네스)뿐이고, 이는 `project.yml`의
`sources: - path: MarkdownViewer`에 포함되지 않아 앱 빌드와 무관하다.

- 형제인 `activeText`는 살아 있다 (`ContentView.swift:255-256`
  `workspace.activeText ?? document.text`) — 혼동 주의.
- 탭 이름은 `OpenDocumentTabBar.tabs`가 `OpenDocument.name`을 직접 읽으므로
  (`:114`, `others.map { TabItem(id: $0.id, name: $0.name) }`) `activeName`을 거치지 않는다.
- 요약 `57_app_summary.md`는 이 사실을 언급하지 않았다 — 주장이 틀린 게 아니라 **누락**이다
  (요약 §"변경된 파일"이 `WorkspaceStore`를 "주석 1줄"로만 기록).

**수정 방향 (택1, 어느 쪽이든 다음 유닛에서 처리해도 무방):**

1. **보류 + 명시**가 권장. `59_input.md`(다중 창 `activeDocumentID` 분리)가 창별 활성 문서
   이름을 다시 필요로 할 가능성이 높고, `43_harness`가 아직 이 심볼로 컴파일된다. 지우려면
   그 하네스도 같이 고쳐야 한다. 지금은 `activeName`에 "현재 앱 타겟 소비자 없음 —
   `_workspace/43_harness`가 검증에 사용" 한 줄 doc 주석을 붙여 의도된 잔존임을 밝히는 편이
   비용 대비 낫다.
2. 즉시 정리하려면 `WorkspaceStore.swift:130-133` 삭제 + `_workspace/43_harness/main.swift`의
   3개 단언을 `openDocuments.first { $0.id == store.activeDocumentID }?.name` 로 치환.

빌드·동작에는 영향이 없다(미사용 `internal` 계산 프로퍼티, 경고도 발생하지 않음).

---

## 미검증 (환경 제약)

- **화면 실측 전반.** 이번 검증은 소스 대조 + 빌드 기준이다. 요약이 스스로 밝힌 "③ 상태에서
  본문이 약 26pt 위로 올라옴"은 계산값이며, 시뮬레이터 스크린샷/AX 프레임으로 재지 않았다.
  회귀 위험이 낮다고 판단해(순수 삭제 + 동치 `.frame` 이동) 부모 커밋 대조 빌드까지는 하지
  않았다 — 필요하면 `iPhone 17`에서 `c8d0796` 대조 빌드로 상단 여백 델타를 측정하는 것이 맞다.
- **다중 창 별칭 상태의 실제 화면.** 논증상 "스트립 없음 + 시스템 타이틀바가 정확한 이름"이나
  실물 확인 안 함. 이 상태 자체가 `59_input.md`의 대상이므로 그쪽에서 다루는 것이 자연스럽다.
- **macOS GUI 클릭스루 / 실제 VoiceOver 커서 주행** — 이 개발 환경의 기존 한계 그대로
  (`_workspace/44_qa_report.md` M-1/M-2). 화면 캡처가 검은 프레임을 반환하고 accessibility가
  창 0개를 보고하는 상황 변화 없음.
