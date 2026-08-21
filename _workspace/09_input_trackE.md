# 09_input_trackE.md — Track E (아웃라인 UX) 작업 입력 기록

## 요청

PLAN.md Phase 4 (4.1/4.2): 사이드바 아웃라인을 접이식 트리로 바꾸고, 항목 클릭 시 본문 해당 헤딩으로 스크롤 이동.

## 착수 조건 확인

- Track B (nested `MarkdownOutline`, `OutlineItem.children`) — 완료·병합 (커밋 `3d2afd1`/`d3ba3bb`).
- §2.3 헤딩 인덱스 패리티 게이트 — 닫힘 (`HeadingIndexParityTests` 6케이스, 커밋 `b5cec27`). `OutlineItem.id == RenderBlock.heading(id:)`가 같은 문서에서 항상 일치함이 보장됨 — SPEC §4.2가 이 전제 위에서만 Phase 4 착수를 허용.
- Track D (App 렌더러) — 완료·병합·QA 통과 (커밋 `87977c7`/`9de34b1`, `_workspace/08_qa_report_trackD.md`). `MarkdownDocumentView`가 이미 모든 top-level block에 `.id(block.id)`를 부여해 뒀고(`MarkdownDocumentView.swift:27`), 주석으로 "heading id는 `MarkdownOutline`과 동일한 `0..<H` 공간이라 future `ScrollViewReader.scrollTo`가 별도 매핑 없이 바로 쓸 수 있다"고 명시해 둠 — 이번 트랙이 그 전제를 실제로 소비하는 첫 코드.

→ Track E 착수 조건 전부 충족. Core 변경 불필요 — App(swiftui-app-engineer)만 호출.

## 현재 상태 (`MarkdownViewer/Views/ContentView.swift`)

- `outlineList`(ContentView.swift:78-86)가 `List(MarkdownOutline.extract(from: document.text))`로 **평평한 리스트**만 그림 — `OutlineItem.children`을 전혀 읽지 않아 `##` 이하 헤딩이 사이드바에 안 보임 (Track D QA가 지적한 기존 갭, 이번 트랙이 해소해야 할 대상).
- detail pane(`ContentView.swift:32-37`)은 `ScrollView { MarkdownDocumentView(blocks: blocks) }` — `ScrollViewReader`로 감싸여 있지 않음, 스크롤 이동 로직 없음.
- `blocks: [RenderBlock]`은 `@State`로 문서 변경 시에만 재계산됨(`onAppear`/`onChange(of: document.text)`).

## 요구사항 (SPEC.md §4, PLAN.md Phase 4)

### 4.1 접이식 트리
SPEC §4.1 예시를 참고해 재귀 `OutlineTreeView` 구성:
```swift
struct OutlineTreeView: View {
    let items: [OutlineItem]
    @Binding var selection: Int?
    var body: some View {
        ForEach(items) { item in
            if item.children.isEmpty {
                Button(item.title) { selection = item.id }
            } else {
                DisclosureGroup(item.title) {
                    OutlineTreeView(items: item.children, selection: $selection)
                }
            }
        }
    }
}
```
그대로 베끼지 말고 이 프로젝트 관례(들여쓰기로 레벨 표시하던 기존 `outlineList` 스타일, `MarkdownTheme.dark` 팔레트, `ref2.png` 육안 기준)에 맞춰 적용할 것. `ref/img/ref2.png`가 접이식 TOC 패널의 UX 기준.

### 4.2 스크롤 이동
- `ContentView`의 detail pane을 `ScrollViewReader`로 감싸고, 아웃라인 `selection`(헤딩 id, `Int?`) 변경을 관찰해 `proxy.scrollTo(selection, anchor: .top)` 호출.
- anchor id는 이미 `MarkdownDocumentView`가 `.id(block.id)`로 부여해 둔 것을 그대로 사용 — heading id 공간(`0..<H`)과 `OutlineItem.id`가 §2.3 패리티 게이트로 일치가 보장되므로 별도 매핑 코드 불필요.
- **v1 스코프**: 일반 클릭 = 스크롤 이동으로 단순화. cmd+클릭(새 창 분리)은 SPEC §4.2가 명시적으로 범위 밖으로 보류함 — 구현하지 말 것.

## 범위 밖

- cmd+클릭 새 창 분리 (SPEC §4.2 명시적 보류)
- Files 탭 (Phase 5, 이미 완료)
- 문법 강조, rowspan Grid 한계 등 Track D QA의 비차단 관찰 항목 — 이번 트랙과 무관

## 완료 조건

- `swift build --package-path MarkdownViewerCore` (Core 무변경이면 그대로 통과 확인만)
- `xcodegen generate` 후 `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build`
- 가능하면 앱을 직접 실행해 다단계 헤딩 문서로 접기/펼치기 + 클릭 스크롤 동작을 스크린샷으로 확인 (Track D가 이 방식으로 육안 검증한 선례 있음, `_workspace/07_app_summary_trackD.md` 참고)
- 산출물 요약을 `_workspace/10_app_summary_trackE.md`에 기록
