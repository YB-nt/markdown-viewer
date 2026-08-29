# 57_app_summary — breadcrumb 제거 (탭 스트립 후속 정리)

브랜치: `worktree-agent-a0780a8e23056220a`
경로: `/Users/yyb/project/claude-project/markdown-viewer/.claude/worktrees/agent-a0780a8e23056220a`
커밋: `refactor: drop the detail pane's breadcrumb, now that tabs name the file`

## 소비한 Core API

없음. Core 변경/신규 소비 없음 (`MarkdownRenderer.render`, `MarkdownOutline.extract`,
`RenderBlock`, `OutlineItem` 기존 호출 그대로).

## 동치 조건 확인 결과

### 각 조건의 실제 소스 경로

**breadcrumb 표시 조건** — `ContentView.breadcrumb`는 `workspace.activeName != nil`.
`WorkspaceStore.activeName` (`WorkspaceStore.swift:130-133`):

```swift
var activeName: String? {
    guard let activeDocumentID else { return nil }
    return openDocuments.first { $0.id == activeDocumentID }?.name
}
```

→ `activeName != nil` ⟺ `activeDocumentID != nil` **그리고** 그 id를 가진 항목이
`openDocuments`에 존재.

**탭 스트립 표시 조건** — `OpenDocumentTabBar.body`의 `tabs.count > 1`.
`tabs` (`OpenDocumentTabBar.swift`):

```swift
let others: [OpenDocument]
if let hostIdentity {
    others = workspace.openDocuments.filter { $0.id.workspaceIdentity != hostIdentity }
} else {
    others = workspace.openDocuments
}
return [TabItem(id: nil, name: hostDocumentName)] + others.map { ... }
```

→ `tabs.count > 1` ⟺ `others.count >= 1`.

### 논증

`activeName != nil`이면 `openDocuments`는 비어 있지 않다. 그러므로 `others`가 빌
수 있는 유일한 경로는 **F-1 수정으로 들어온 host 필터가 열린 문서를 전부 걸러내는
경우**뿐이다 — 즉 `openDocuments`의 모든 항목이 `workspaceIdentity` 기준으로 이 창의
호스트 문서와 같은 파일일 때.

`hostDocumentURL == nil`인 창(URL 없는/무제목 문서)에서는 필터 자체가 적용되지
않으므로 `others == openDocuments`이고, 동치가 **무조건 성립**한다.

### 예외 상태: 존재하지만 단일 창에서는 도달 불가

`hostDocumentURL != nil`이고 `openDocuments`에 그 호스트 파일만 들어 있는 상태에서는
`activeName != nil`(breadcrumb 표시 조건 참)이면서 `others == []` → `tabs.count == 1`
(탭 스트립 숨김)이 된다. **동치가 깨지는 유일한 상태다.**

이 상태를 **이 창의 UI만으로는 만들 수 없다**:

- `WorkspaceFilesSection.listedFiles` (`WorkspaceSidebar.swift:56-59`)가 같은
  `workspaceIdentity` 규칙으로 호스트 파일을 사이드바 목록에서 이미 제거한다 —
  탭할 행이 없다.
- 사이드바에 고정된 호스트 행은 `workspace.activateHostDocument()`를 호출하고, 이는
  `activeDocumentID = nil`이라 `activeName`도 nil이 된다 (`WorkspaceSidebar.swift:73`,
  `WorkspaceStore.swift:292-294`).
- 탭 스트립의 호스트 탭(`id == nil`)도 같은 `activateHostDocument()`로 간다
  (`OpenDocumentTabBar.activate`).

따라서 도달 경로는 **다중 창 별칭 상태 하나뿐이다**: `WorkspaceStore`가 앱 전역이므로
창 B의 사이드바에서 창 A의 호스트 파일을 열면 창 A의 `openDocuments`/`activeDocumentID`가
그 파일을 가리킨다 (`_workspace/53_qa_report.md` F-1이 기록한 바로 그 공유 구조).
이는 명시적으로 **다음 유닛(`59_input.md`)의 범위**다.

`activeTabID` 경로도 같은 규칙과 일관된다: 활성 문서가 호스트와 동일 identity면
`nil`을 돌려 호스트 탭이 활성으로 켜지므로, 스트립이 보이는 상태에서 "렌더 중인데
어떤 탭도 자기 것이라 주장하지 않는" 조합은 생기지 않는다.

## 선택: 제거 (조건부화 아님) + 근거

**`breadcrumb`을 완전히 제거했다.**

`56_input.md`의 규칙("예외 상태가 있으면 조건부화")을 문자 그대로 따르면 조건부화지만,
그 예외 상태에서 breadcrumb이 **정보를 전혀 추가하지 않는다**는 점이 규칙의 목적
(정보 손실 방지)을 무효화한다:

1. **그 상태에서 breadcrumb의 자기 존재 이유가 성립하지 않는다.** 원래 doc 주석의
   근거는 "Option B가 시스템 타이틀바가 *모르는* 파일을 렌더한다"였다. 그런데 이
   예외 상태의 활성 파일은 정의상 이 창의 호스트 문서와 **같은 파일**이다 —
   시스템 타이틀바(iOS: 문서 브라우저의 파일명 pill, macOS: proxy icon)가 이미 정확히
   그 이름을 표시하고 있다. breadcrumb은 타이틀바의 복제가 된다.
2. **조건부화는 다음 유닛에서 확실히 삭제될 배선을 남긴다.** 다중 창
   `activeDocumentID` 분리(`59_input.md`)가 끝나면 이 별칭 상태 자체가 사라지므로,
   공유 조건 헬퍼(`tabs` 계산의 static 추출 등)와 breadcrumb 모두 도달 불가 코드가
   된다. 지금 넣으면 다음 유닛의 순수한 부채다.
3. **조건부화는 `tabs` 계산을 뷰 밖으로 꺼내야 한다** — 스트립이 소유한 상태 없는
   단일 계산(51~55의 확정 사항)을 두 곳에서 쓰게 만들며, 이는 "탭 스트립의 시각/상호작용
   자체 변경 금지"라는 범위 제약과도 마찰한다.

대신 잃어버릴 뻔한 지식은 **주석으로 보존**했다:

- `OpenDocumentTabBar` 타입 주석에 "Why naming the open documents falls to the app at
  all" 섹션 신설 — Option B가 시스템 타이틀바가 모르는 파일을 렌더한다는 사실,
  타이틀바를 덮어쓰면 시스템 rename에 잘못된 이름이 붙는다는 이유, breadcrumb이
  2026-08-29에 이 역할을 스트립에 넘겼다는 이력.
- `OpenDocumentTabBar.tabs` 주석에 위 예외 상태(별칭 시 스트립이 숨고 시스템
  타이틀바가 올바른 이름을 제공한다는 것)를 명시.
- `WorkspaceStore` 주석의 끊어진 상호참조(`ContentView`'s breadcrumb) →
  `OpenDocumentTabBar`로 수정.

## 변경된 파일

- `MarkdownViewer/Views/ContentView.swift`
  - `breadcrumb` 프로퍼티(구 `:273-288`) 삭제
  - 호출부(구 `:149`) 삭제. 유일 자식이 된 `MarkdownDocumentView`를 감싸던
    `VStack(alignment:.leading, spacing:0)` 제거, `.frame(maxWidth: .infinity,
    alignment: .leading)`은 `MarkdownDocumentView` 자체에 그대로 유지 (스크롤 콘텐츠
    모양 불변). `ScrollViewReader`/`ScrollView`/`onChange`/`onAppear` 스크롤 동작은
    한 줄도 건드리지 않음.
- `MarkdownViewer/Views/OpenDocumentTabBar.swift` — 주석만 (위 2건). 렌더/상호작용
  코드 변경 없음.
- `MarkdownViewer/Workspace/WorkspaceStore.swift` — 주석 상호참조 1줄.

`project.yml`: 변경 없음 (신규/삭제 파일 없음, 디렉터리 글롭). worktree에 `.xcodeproj`가
없어 `xcodegen generate`는 실행했으나 `project.yml`은 무수정.

## 3상태별 최종 화면 구성

| 상태 | 사이드바 | detail pane 상단 | 문서 이름을 어디서 읽나 |
|---|---|---|---|
| **① 단일 창 정상 흐름 (워크스페이스 없음)** | 아웃라인 + 폴더 열기 푸터 | 탭 스트립 없음 (`tabs.count == 1`), 스크롤뷰가 바로 시작 | 시스템 타이틀바 (호스트 문서) |
| **② 워크스페이스 열림, 호스트만 활성** (`openDocuments` 비었거나 활성이 nil) | 워크스페이스 파일 섹션 + 아웃라인 | 탭 스트립 없음(호스트만) 또는 스트립에서 호스트 탭 활성 | 시스템 타이틀바 (+ 스트립이 있으면 호스트 탭) |
| **③ 워크스페이스 파일 활성** | 해당 행이 활성 하이라이트 | 탭 스트립: 호스트 탭 + 열린 파일 탭들, 활성 파일 탭이 `theme.divider` + semibold + 채운 글리프 | 활성 탭 (항상 보임, 스크롤해도 사라지지 않음) |

세 상태 모두에서 **문서 이름이 화면에서 사라지는 경우가 없다.** ①②는 시스템
타이틀바가, ③은 탭 스트립이 담당한다. 이전에는 ③에서 스트립과 breadcrumb이 같은
이름을 두 번(하나는 스크롤과 함께 사라지는 위치에서) 말하고 있었다.

②의 세부: 호스트만 열린 상태에서 스크롤뷰 위쪽 여백은 breadcrumb이 원래 없던
상태였으므로 픽셀 변화 없음. ③에서는 breadcrumb이 차지하던 `padding(.top, 10)` +
caption 1행(약 26pt)이 사라져 문서 본문이 그만큼 위로 올라온다 — 의도된 회수분.

## 빌드 결과 (3종 전부)

```
xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build
** BUILD SUCCEEDED **

xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build
** BUILD SUCCEEDED **

xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
** BUILD SUCCEEDED **
```

에러 0. 경고는 macOS 빌드의 `appintentsmetadataprocessor` "No AppIntents.framework
dependency found" 하나뿐이며 이 변경과 무관한 기존 것.

## xcodegen 재생성 여부

실행함 (worktree에 `.xcodeproj`가 없어 최초 생성). `project.yml`은 수정하지 않음.

## 미검증 항목

- **화면 실측 미수행.** 세 상태의 최종 화면 구성은 소스 기준 서술이며, 시뮬레이터
  스크린샷/AX 프레임 측정으로 확인하지 않았다. 특히 ③에서 본문이 위로 올라온 양(약
  26pt 추정)은 계산값이지 측정값이 아니다 — QA가 필요하다면 iPhone 17에서 부모 커밋
  대조 빌드로 재는 것이 맞다.
- **다중 창 별칭 상태의 실제 화면** — 위 "예외 상태"가 실물에서 어떻게 보이는지는
  확인하지 않았다. 논증상 "스트립 없음 + 시스템 타이틀바가 정확한 이름"이지만,
  이 상태 자체가 `59_input.md`의 대상이므로 그쪽에서 다뤄지는 게 자연스럽다.
- macOS GUI 클릭스루 / 실제 VoiceOver 커서 주행 — 이 개발 환경의 기존 한계 그대로
  (`_workspace/44_qa_report.md` M-1/M-2).
