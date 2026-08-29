# 54_app_summary — QA 53 FAIL 2건 수정 (`OpenDocumentTabBar` F-1/F-2)

- 대상: `_workspace/53_qa_report.md`의 F-1(중간), F-2(낮음) — 둘 다 비차단
- 기반 커밋: `e9d54ad` (열린 문서 탭 스트립 최초 병합)
- Core 변경 없음. App 단독.

> 참고: 이 라운드의 수정 에이전트는 F-1 구현 후 F-2 작업 중 환경 문제(절전/스톨)로
> 두 번 중단됐다. 오케스트레이터가 worktree의 미커밋 변경(4파일)을 검토·검증·커밋해
> 마무리했다. 변경 내용 자체는 QA 리포트의 수정 권고와 일치한다.

---

## F-1 — 다중 창에서 호스트 탭 중복 / 사이드바와 항목 집합 불일치

### 원인 (QA 53 §F-1 재확인)
`WorkspaceStore`는 앱 전역 단일 인스턴스(`MarkdownViewerApp.swift`)라
`openDocuments` / `activeDocumentID`가 모든 창에서 공유되는데, 호스트 문서 URL은
창마다 다르다. 창 B의 사이드바에서 창 A의 호스트 파일을 열면 창 A의 탭 스트립이
같은 파일에 탭 2개(`id: nil` 호스트 + URL 항목)를 그렸고, 그 순간 창 A의 사이드바는
`WorkspaceFilesSection.listedFiles`가 호스트를 걸러내 1개만 보여줬다 →
"사이드바와 동일한 항목 집합" 요구 위반. 기존 주석의 "존재하지 않는 코드 경로"
단언이 사실과 달랐다.

### 수정

**1. 공용 정규화 함수 신설 — `MarkdownViewer/Workspace/WorkspaceStore.swift`**

```swift
extension URL {
    var workspaceIdentity: URL {
        resolvingSymlinksInPath().standardizedFileURL
    }
}
```

두 뷰가 "같은 파일인가?"를 **한 정의**로 판단하게 하려고 `URL`에 올렸다. 사이드바가
쓰던 인라인 `resolvingSymlinksInPath().standardizedFileURL` 체인과 동일한 식이다.
`/tmp` → `/private/tmp` 심링크, `.`/`..` 세그먼트 때문에 `FileManager` 워크에서 온
URL과 `DocumentGroup`에서 온 URL이 raw `==`로는 다른 파일로 취급되는 문제를 없앤다.
`WorkspaceStore`의 `open`/`close`/`isOpen` 자체는 **건드리지 않았다** — 그쪽은 행이
넘긴 정확한 URL로 키를 잡고, 열린 문서의 식별 기준을 바꾸는 건 이번 범위 밖(QA도
동일 판단).

**2. 사이드바를 공용 함수로 전환 — `MarkdownViewer/Views/WorkspaceSidebar.swift`**

`WorkspaceFilesSection.listedFiles`의 인라인 정규화 2줄을
`hostDocumentURL?.workspaceIdentity` / `$0.url.workspaceIdentity` 비교로 교체.
동작 동일, 이제 탭 바와 **문자 그대로 같은 규칙**.

**3. 탭 바가 호스트 중복을 같은 규칙으로 제거 — `MarkdownViewer/Views/OpenDocumentTabBar.swift`**

- 새 프로퍼티 `let hostDocumentURL: URL?` (host 이름과 함께 `ContentView`가 주입).
- `private var hostIdentity: URL? { hostDocumentURL?.workspaceIdentity }`.
- `tabs`: `hostIdentity`가 있으면 `openDocuments`에서 `$0.id.workspaceIdentity == hostIdentity`
  인 항목을 제외한 뒤 `[호스트] + 나머지`를 만든다. 없으면(호스트가 디스크 URL이
  없는 경우) 종전대로 전체.
- 틀린 주석("a code path that does not exist")을 다중 창 사실관계 설명으로 교체.

**4. 활성 탭 판정 보정 (한쪽만 하면 활성 탭이 사라짐) — 같은 파일**

```swift
private var activeTabID: URL? {
    guard let active = workspace.activeDocumentID else { return nil }
    guard let hostIdentity, active.workspaceIdentity == hostIdentity else { return active }
    return nil   // 활성 문서가 이 창의 호스트 → 방금 tabs에서 걸러낸 URL → 호스트 탭(id: nil)이 활성
}
```

`tab(_:)`의 `isActive`가 `workspace.activeDocumentID == item.id` → `activeTabID == item.id`로 변경.
`activeDocumentID`가 걸러낸 호스트 URL을 가리킬 때 `activeTabID`가 `nil`을 돌려주므로
`id: nil`인 호스트 탭이 활성으로 표시되고, "문서는 렌더되는데 활성 탭이 없는" 상태가
생기지 않는다.

**5. `ContentView.swift`** — 탭 바 호출에 `hostDocumentURL: documentURL` 추가
(사이드바 섹션이 이미 받던 것과 같은 값). 8줄(주석 포함).

---

## F-2 — 비활성 탭 레이블 대비 미달 / 사이드바 톤 불일치

### 원인
비활성 탭 레이블이 `theme.secondaryForeground`로 흐려져 12pt에서 대비 3.20:1
(WCAG AA 본문 4.5:1 미달). 사이드바 행은 제목을 활성/비활성 무관하게 항상
`theme.foreground`로 그리고 **굵기만** 바꾼다(`WorkspaceRow`).

### 수정 — `MarkdownViewer/Views/OpenDocumentTabBar.swift`
`HStack` 전체에 걸려 있던 `.foregroundStyle(isActive ? theme.foreground : theme.secondaryForeground)`
를 제거하고 자식별로 분리:

- 글리프(`Image`)만 `isActive ? theme.foreground : theme.secondaryForeground` —
  상태 dimming은 아이콘이 짊어진다 (`WorkspaceRow`가 아이콘을 처리하는 방식과 동일).
- 레이블(`Text`)은 `theme.foreground` 고정, 상태 구분은 `.font(... weight: isActive ? .semibold : .regular)`
  로만. 배경 fill(`theme.divider`)·글리프까지 총 3신호는 그대로.

이제 비활성 레이블도 6.53:1 이상(활성과 동일 색), 사이드바 행과 정확히 일치.

---

## 빌드 — 3종 모두 통과 (수정 반영된 최종 소스, worktree에서 실행)

| destination | 결과 라인 | exit |
|---|---|---|
| `MarkdownViewer_macOS` / `platform=macOS` | `** BUILD SUCCEEDED **` | 0 |
| `MarkdownViewer_iOS` / iPhone 17 | `** BUILD SUCCEEDED **` | 0 |
| `MarkdownViewer_iOS` / iPad Pro 13-inch (M5) | `** BUILD SUCCEEDED **` | 0 |

`xcodegen generate`는 worktree에 `.xcodeproj`가 없어 먼저 실행(성공). `project.yml`은
변경 없음 — 새 파일 없이 기존 4파일만 수정했고, 디렉터리 글롭이 이미 잡고 있다.

## 미검증 (환경 제약, QA 53 U-1~U-6과 동일)
- 화면으로 다중 창 재현(F-1 원 시나리오)을 직접 눌러보지 않았다 — 폴더 피커 시트를
  이 환경에서 몰 수 없음. F-1 수정은 코드 대조 + 빌드로만 확인.
- 레이아웃 픽셀 실측, in-process AX 트리 실측, macOS GUI 클릭스루, `.frame(maxWidth: 160)`
  실제 폭 거동 — 모두 이번 라운드 범위 밖(`51_input.md` 명시) 또는 환경 제약.
- 대비 수치(3.20:1 → 6.53:1)는 팔레트 값 기반 계산이며 화면 실측은 아니다.
