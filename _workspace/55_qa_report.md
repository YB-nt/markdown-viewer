# 55 QA 리포트 — 53 F-1/F-2 수정 재검증

- **대상**: `main` @ `de938a1` (`fix: align the open-document tab strip with the sidebar (53 F-1/F-2)`)
- **범위**: 후속 라운드. 53 F-1/F-2 해소 여부 + 회귀 확인에 집중 (전면 재검증 아님)
- **선행 문서**: `_workspace/53_qa_report.md`, `_workspace/54_app_summary.md`

## 판정 요약

| 항목 | 판정 |
|------|------|
| F-1 (호스트 탭 중복 / 사이드바-스트립 항목 집합 불일치) | **RESOLVED** |
| F-2 (비활성 탭 레이블 대비 미달) | **RESOLVED** |
| 빌드 3종 (iPhone / iPad / macOS) | PASS |
| 회귀 (52 라운드 PASS 항목) | 없음 |
| `project.yml` 변경 필요 여부 | 불필요가 맞음 (PASS) |

---

## 통과

### 1. 빌드 3종 — 전부 실제 실행, 전부 성공

`xcodegen generate` 이후 상태에서 세 destination 모두 실행했다. 세 로그 모두
`error:` 매치 0건.

```
xcodebuild -scheme MarkdownViewer_iOS   -destination 'platform=iOS Simulator,name=iPhone 17' build
  ** BUILD SUCCEEDED **        (error: 0건)

xcodebuild -scheme MarkdownViewer_iOS   -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
  ** BUILD SUCCEEDED **        (error: 0건)

xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
  ** BUILD SUCCEEDED **        (error: 0건, warning 1건)
```

macOS 로그의 유일한 warning은 코드와 무관한 툴체인 알림이다:

```
appintentsmetadataprocessor[71722:1161801] warning: Metadata extraction skipped.
No AppIntents.framework dependency found.
```

`swift build --package-path MarkdownViewerCore` → `Build complete! (0.14s)`.
(Core 소스 변경 없음, 캐시 히트.)

### 2. F-1 — RESOLVED

53 F-1이 요구한 세 가지가 모두 반영됐고, **논리를 실제로 실행해** 확인했다.

**2-a. 호스트 필터가 들어갔다.** `OpenDocumentTabBar.swift:88-97`

```swift
private var tabs: [TabItem] {
    let others: [OpenDocument]
    if let hostIdentity {
        others = workspace.openDocuments.filter { $0.id.workspaceIdentity != hostIdentity }
    } else {
        others = workspace.openDocuments
    }
    return [TabItem(id: nil, name: hostDocumentName)]
        + others.map { TabItem(id: $0.id, name: $0.name) }
}
```

`hostDocumentURL`은 `ContentView.swift:138`에서 주입되며, 사이드바가 받는 것과
**같은 `documentURL` 프로퍼티**다 (`ContentView.swift:399`). 한 소스에서 두 뷰로
갈라지므로 두 뷰가 서로 다른 호스트를 볼 수 없다.

**2-b. 사이드바와 문자 그대로 같은 규칙이다.** 두 필터를 나란히 놓으면:

| | 호스트 정규화 | 비교식 | 호스트 nil일 때 |
|---|---|---|---|
| `WorkspaceSidebar.swift:56-59` | `hostDocumentURL?.workspaceIdentity` | `$0.url.workspaceIdentity != host` | 전체 반환 |
| `OpenDocumentTabBar.swift:66,91` | `hostDocumentURL?.workspaceIdentity` | `$0.id.workspaceIdentity != hostIdentity` | 전체 반환 |

정규화 방식·비교 연산·nil 폴백이 모두 동일하다. 프로젝트 전체에서
`workspaceIdentity` 정의는 1곳(`WorkspaceStore.swift:25`), 사용처는 위 2곳뿐이며,
`MarkdownViewer/` 내 다른 인라인 `resolvingSymlinksInPath` 잔재는
`WorkspaceScanner.swift:83,126` 두 곳뿐이다 — 둘 다 루트 경로 계산용이라 이
비교 규칙과 무관하다. 즉 53이 지적한 "두 벌의 사본이 어긋날 수 있다"는 구조가
사라졌다.

**2-c. `activeTabID` 보정이 정확하다.** `OpenDocumentTabBar.swift:106-110`

```swift
private var activeTabID: URL? {
    guard let active = workspace.activeDocumentID else { return nil }
    guard let hostIdentity, active.workspaceIdentity == hostIdentity else { return active }
    return nil
}
```

세 분기 모두 확인: `activeDocumentID == nil` → nil(호스트 탭), 호스트와 다른 파일
→ 그 URL 그대로, **호스트와 같은 파일 → nil로 접혀 호스트 탭이 켜진다**. 이것이
53이 "안 하면 활성 탭이 하나도 없이 문서만 렌더된다"고 경고한 부분이다.
`tab(_:)`의 `isActive`도 `workspace.activeDocumentID` 직접 비교(`:98`, 구버전)에서
`activeTabID == item.id`(`:139`)로 교체됐다.

**2-d. 53 F-1 재현 시나리오를 실행해 검증했다.** 코드 트레이스만으로 끝내지 않고,
위 세 함수(`tabs` / `activeTabID` / `listedFiles`)를 소스 그대로 옮긴 뒤 실제 파일
시스템 위에서 53의 4단계 시나리오를 돌렸다. `/tmp` → `/private/tmp` 심볼릭 링크와
`.` 세그먼트가 섞인, 실제로 어긋날 수 있는 URL 형태를 썼다:

```
workspaceIdentity(hostA /tmp/..././X.md) = /tmp/mvqa55/workspace/X.md
workspaceIdentity(scanX /private/tmp/.../X.md) = /tmp/mvqa55/workspace/X.md
identity match across the two URL shapes: true
raw == would have said: false          ← 정규화가 실제로 일을 하고 있다

WINDOW A after window B taps X.md      ← 53 F-1의 4단계 재현 지점
  tabs      : ["X.md(host)"]           ← 중복 탭 사라짐 (수정 전: 2개)
  sidebar   : ["X.md(pinned host)", "Y.md", "Z.md"]
  activeTabID: nil (host tab)
  a tab is lit: true                   ← 활성 탭 소실 없음
  strip visible (count>1): false       ← 열지도 않은 파일로 스트립이 생기던 부수효과도 사라짐
```

53이 나열한 증상 4개(① 같은 파일 탭 2개 ② 하이라이트가 엉뚱한 탭으로 ③ 사이드바
1개 vs 탭 2개 ④ 창 A에 불필요한 스트립 출현)가 **전부** 해소됐다. 창 B 쪽도 정상:
탭 `["Y.md(host)", "X.md"]` / 사이드바 `["Y.md(pinned)", "X.md", "Z.md"]`로 항목
집합이 일치하고 `X.md` 탭이 켜진다.

**2-e. 주석이 사실관계로 교체됐다.** `OpenDocumentTabBar.swift:71-87`. 틀렸던
문장을 지우고 덮는 대신, 다중 창에서 왜 그 경로가 존재하는지를 설명하고 이전
주장이 틀렸음을 명시한다("An earlier revision of this comment called that
'a code path that does not exist'; it exists"). 근본 원인(`activeDocumentID`의
창 간 공유)이 이번 범위 밖이라는 점도 함께 적혀 있어, 다음 사람이 같은 함정에
다시 빠지지 않는다.

**2-f. `URL.workspaceIdentity`가 기존 인라인 식과 동치다.**
`WorkspaceStore.swift:25-27` = `resolvingSymlinksInPath().standardizedFileURL`.
53이 인용한 사이드바 구버전 식(`hostDocumentURL.resolvingSymlinksInPath().standardizedFileURL`)과
호출 순서까지 동일하다. 리팩터링이 아니라 그대로 들어올린 것.

**2-g. `WorkspaceStore`의 키 로직은 건드리지 않았다.** 이 파일의 diff는 순수 추가
26줄(삭제 0줄), `func open` / `func close` / `func isOpen` 어느 것도 diff에
나타나지 않는다. 셋 다 여전히 원본 URL 그대로를 키로 쓴다
(`WorkspaceStore.swift:135-136, 237-247, 258, 273-281`). 범위 밖 유지 확인.

### 3. F-2 — RESOLVED

`OpenDocumentTabBar.swift:167-172`

```swift
Text(item.name)
    .font(.system(size: 12, weight: isActive ? .semibold : .regular))
    .foregroundStyle(theme.foreground)      // ← 상수, 더 이상 삼항 아님
```

- HStack에 걸려 있던 `.foregroundStyle(isActive ? theme.foreground : theme.secondaryForeground)`
  (구버전 `:120`)는 **삭제**됐다.
- dimming은 글리프로만 이동: `Image(systemName:)`에 `:157`
  `.foregroundStyle(isActive ? theme.foreground : theme.secondaryForeground)`.
- 활성 구분은 weight(`.semibold`/`.regular`) + 채워진 글리프(`doc.text.fill`) +
  `theme.divider` 배경(`:209-212`) + AX `.isSelected` 트레잇으로 유지된다.

**대비 실측** (`MarkdownTheme.dark`: `foreground` `#D0D0D0`,
`sidebarBackground` `#313640`, `divider` `#3D424D` — WCAG 2.x 상대휘도로 계산):

| 조합 | 대비 | 판정 |
|------|------|------|
| 비활성 탭 레이블: `#D0D0D0` on `#313640` | **7.86:1** | AA(4.5) 통과, AAA(7.0)도 통과 |
| 활성 탭 레이블: `#D0D0D0` on `#3D424D` | **6.53:1** | AA 통과 |

수정 전 3.20:1 → 7.86:1. 53 F-2의 근거였던 기준 미달이 해소됐다.

**사이드바와 일치 확인**: `WorkspaceRow.label`(`WorkspaceSidebar.swift:270-280`)이
아이콘에 `isOpen || isActive ? foreground : secondaryForeground`, 제목에는 상수
`theme.foreground` + weight 삼항을 쓴다. 탭의 새 처리와 **같은 분업**이다
(글리프=상태, 텍스트=상수 색, weight=활성).

### 4. 회귀 없음 — 52 라운드 PASS 항목 재확인

| 항목 | 확인 |
|------|------|
| 레이어 분리 (Core UI 독립) | `MarkdownViewerCore/Sources/`에 `import SwiftUI/UIKit/AppKit` grep 0건 |
| App의 swift-markdown 비직접 의존 | `MarkdownViewer/`에 `import Markdown` grep 0건. 새 `URL` extension은 `import Foundation`만 쓰는 App 타겟 파일(`MarkdownViewer/Workspace/`)에 있어 레이어 위반 아님 |
| 단일 진실 소스 | `OpenDocumentTabBar`에 `@State`/`@Binding` grep 0건. 여전히 store를 읽기만 하고, 탭 조작은 `open`/`close`/`activateHostDocument`로 나간다 (`:215-224`, `:185`) |
| 2개 이상일 때만 표시 | `body`의 `if items.count > 1` 유지(`:114`). 시뮬레이션에서 열린 문서 0개일 때 `count <= 1` → 미표시 확인 |
| 호스트 탭에 ✕ 없음 | `if let url = item.id` 분기 유지(`:183`). 호스트는 `id == nil`이라 진입 불가 |
| 가로 스크롤 | `ScrollView(.horizontal, showsIndicators: false)` + `.frame(height: stripHeight)` 유지(`:115-128`), 이번 diff 미접촉 |
| 크롬 통합 (오버레이 아닌 형제 뷰) | `VStack(spacing: 0)` 안에서 `ScrollViewReader` 위 형제로 유지(`ContentView.swift:129-146`). 주입 파라미터 1줄만 추가됨 |
| 접근성 라벨/트레잇 | `.accessibilityLabel(item.name)`(`:177`), `.accessibilityLabel("Close \(item.name)")`(`:198`) 그대로. `.isSelected` 트레잇(`:178`)은 이제 보정된 `activeTabID` 기준이라 **개선**됨 — 창 A에서 호스트 탭이 켜질 때 AX도 같이 켜진다 |
| 호스트 이름 단일 소스 | `hostDocumentName`(`ContentView.swift:258-260`) 하나가 사이드바 고정 행과 탭에 동시 공급, 폴백 `"Current Document"` 포함 |
| 다중 호출부 정합 | `hostDocumentURL` 파라미터가 유일 호출부(`ContentView.swift:138`)에서 채워짐. 빌드 3종 성공이 시그니처 정합을 보증 |

**주변 시나리오 회귀 시뮬레이션** (단일 창 정상 흐름, URL 없는 호스트):

```
SINGLE WINDOW, Y and Z opened from own sidebar
  tabs      : ["X.md(host)", "Y.md", "Z.md"]
  sidebar   : ["X.md(pinned host)", "Y.md", "Z.md"]      ← 집합 일치
  active=host -> lit tab: X.md(host)
  active=Y.md -> lit tab: Y.md
  active=Z.md -> lit tab: Z.md                            ← 모든 상태에서 정확히 1개 점등

HOST WITHOUT URL
  tabs      : ["Current Document(host)", "Y.md", "Z.md"]  ← nil 호스트 폴백 정상
  active=Y -> lit tab: Y.md
```

호스트 URL이 nil이면 필터가 통째로 비활성화되어 수정 전과 동일하게 동작한다 —
`ContentView`가 `documentURL` 없이 렌더하는 문서(무제/URL 없는 문서)에서 탭이
사라지거나 잘못 접히는 회귀는 없다.

### 5. `project.yml` — 변경 불필요가 맞음

`project.yml:14-15`의 `sources`는 파일 열거가 아니라 디렉토리 지정이다:

```yaml
    sources:
      - path: MarkdownViewer
```

이번 커밋은 신규 파일 0개(기존 4파일 수정만)이므로 어느 쪽으로도 변경이 필요
없다. 참고로 현재 `MarkdownViewer/` 아래 `.swift` 17개가 모두 이 디렉토리 규칙에
포섭되며, 빌드 3종 성공이 실질 포함을 확인해 준다.

---

## 실패 (수정 필요)

**없음.** 53 F-1/F-2 모두 RESOLVED이며 이번 diff로 인한 신규 결함은 발견되지 않았다.

---

## 관찰 (결함 아님, 기록용)

이번 수정의 결함이 아니라 워크스페이스 기능의 기존 설계에서 파생되는 잔여
현상들이다. 후속 작업이 다중 창을 손댈 때 참고할 것.

- **창 간 공유 상태 자체는 그대로다.** 창 B의 탭이 창 A가 *렌더하는 내용*을
  바꾸는 것(`renderedText = workspace.activeText ?? document.text`,
  `ContentView.swift:250-252`)은 53이 범위 밖으로 판정한 대로 남아 있다. 다만
  F-1 시나리오에서 창 A가 렌더하는 것은 store가 디스크에서 읽은 X의 사본이고
  호스트 문서도 X이므로, 표시 내용과 점등된 호스트 탭은 서로 모순되지 않는다.
  (호스트 문서에 미저장 편집이 있으면 디스크 사본이 보일 수 있다 — 기존 설계
  이슈이며 이번 커밋이 만든 것이 아니다.)
- **breadcrumb 중복.** 같은 상황에서 `workspace.activeName`이 "X.md"이므로
  breadcrumb(`ContentView.swift:264-275`)이 호스트 문서 자신의 이름을 한 번 더
  적는다. "창의 문서가 아닌 워크스페이스 파일을 읽을 때 이름을 밝힌다"는 원래
  의도에서 보면 잉여 표시지만, 틀린 정보는 아니다. 우선순위 낮음.
- **`workspaceIdentity`는 파일시스템을 건드린다.** `resolvingSymlinksInPath()`가
  경로 해석을 하므로, `listedFiles`는 사이드바 body 평가마다 스캔 파일 수만큼
  (상한 `WorkspaceScanner.maxFiles` = 2000) 호출한다. 이는 인라인 식이던 시절과
  동일한 비용이라 **이번 커밋의 회귀가 아니다**. 탭 스트립 쪽은
  `openDocuments` 개수로 한정되어 실질 무시 가능. 대량 워크스페이스에서 스크롤
  성능이 문제되면 그때 정규화 결과를 캐싱하면 된다.

---

## 미검증 (환경 제약)

이 환경은 macOS 온스크린 GUI를 구동하지 못하고(화면 캡처가 검은 프레임, 접근성이
모든 앱에 대해 창 0개 보고), iOS 시뮬레이터의 실제 다중 씬 조작도 자동화하지
못한다. 아래는 **실패가 아니라 미측정**이다.

- **다중 창/다중 씬 실제 실행 확인.** F-1의 해소는 (a) 소스 그대로 옮긴 로직을
  실제 파일시스템 위에서 실행한 시뮬레이션과 (b) 코드 대조로 검증했다. macOS에서
  창 2개를 실제로 띄우고 창 B에서 창 A의 호스트 파일을 클릭해 창 A의 스트립을
  눈으로 확인하는 절차는 수행하지 못했다. 시뮬레이션이 검증한 것은 순수 함수
  3개의 출력이며, SwiftUI가 그 출력을 화면에 그리는 단계는 포함되지 않는다.
- **탭 레이블 대비의 픽셀 실측.** 7.86:1은 `MarkdownTheme.dark`의 토큰 값에서
  계산한 수치다. 렌더된 화면을 샘플링해 확인하지 못했다(안티에일리어싱된 글자
  가장자리는 어차피 토큰 값보다 낮게 나오므로, 토큰 계산이 통상 기준이다).
- **VoiceOver 커서 실주행.** 탭 스트립의 AX 트레잇 변경(`.isSelected`가
  `activeTabID` 기준으로 바뀐 것)은 코드 대조로만 확인했다. `_workspace/50_qa_report.md`가
  확립한 in-process `UIAccessibility` 워크 방식은 이번 라운드에서 돌리지 않았다 —
  이번 diff가 AX 트리의 *구조*를 바꾸지 않고(요소 추가/삭제/`.ignore` 변경 없음)
  기존 요소의 선택 상태 값만 바꾸기 때문에, 50 라운드를 재현할 사유가 없다고
  판단했다. 구조를 건드리는 후속 수정이 오면 그때는 다시 돌려야 한다.
- **macOS `NSOpenPanel` 경로 / iOS 폴더 피커 시트.** `_workspace/44_qa_report.md`
  M-1/M-2/M-5 이래로 계속 미검증. 이번 diff와 무관.
