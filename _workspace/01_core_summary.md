# 01_core_summary.md — 트랙 B (Core Outline, SPEC §2)

## 워크트리 / 브랜치

- 워크트리 경로: `/Users/yyb/project/claude-project/markdown-viewer/.claude/worktrees/agent-ad5fe3dab7b4a8e69`
- 브랜치명: `worktree-agent-ad5fe3dab7b4a8e69`
- 오케스트레이터는 이 브랜치를 `main`에 `--ff-only`로 병합 후 브랜치/워크트리를 삭제하면 된다.

## 변경한 파일

- `MarkdownViewerCore/Sources/MarkdownViewerCore/MarkdownOutline.swift` (수정)
- `MarkdownViewerCore/Tests/MarkdownViewerCoreTests/MarkdownOutlineTests.swift` (수정 — 기존 2개 조정 + 신규 5개)

App 타겟(`MarkdownViewer/`) 및 `project.yml`은 건드리지 않았다.

## Public API 변경

### `OutlineItem` — breaking change (`children` 추가)

```diff
 public struct OutlineItem: Equatable, Identifiable, Sendable {
     public let id: Int
     public let level: Int
     public let title: String
+    public var children: [OutlineItem]

-    public init(id: Int, level: Int, title: String)
+    public init(id: Int, level: Int, title: String, children: [OutlineItem] = [])
 }
```

- `children`은 SPEC §2.1대로 `var` (트리 조립에 필요, App 쪽 소비도 자유).
- `init`의 `children`은 기본값 `[]` — 기존 3-인자 호출부는 소스 호환 유지.
- `Equatable`/`Identifiable`/`Sendable` 준수 유지 (`children`이 `OutlineItem` 배열이라 모두 자동 합성/전파됨).

### `MarkdownOutline.extract` — 시그니처 불변, 반환 의미 변경

```swift
public static func extract(from markdown: String) -> [OutlineItem]   // 시그니처 그대로
```

- **반환값 의미가 flat 리스트 → 루트 아이템 트리로 바뀜.** 반환 배열에는 이제 **최상위(부모 없는) 헤딩만** 들어 있고, 나머지는 `children`에 중첩되어 있다.

## nesting 알고리즘 구현 방식

1. **재귀 워크** (`collectHeadings(in:into:)`): `Markup.children`을 직접 재귀 순회하는 private 함수. `MarkupWalker`는 쓰지 않았다 — `visitHeading`에서 `descendInto` 호출 여부에 따른 순회 단절 리스크가 있고, 순수 재귀가 document order 보장이 더 명확하기 때문. `Heading` 노드를 만나면 수집하고 그 자식(inline 노드뿐 — 중첩 heading 불가)은 내려가지 않는다. blockquote / list item 등 컨테이너는 그대로 하강하므로 서브트리 내부 heading이 전부 잡힌다.
   - 참고: 설치된 swift-markdown에는 `descendants` 프로퍼티가 없어(`.build/checkouts/swift-markdown` 직접 확인) `children` 재귀로 구현했다.
2. **id 채번**: 위 워크에서 `Heading`을 만난 순서대로 `items.count`로 0부터 부여 → SPEC §2.3 "헤딩 인덱스 계약"의 독립 구현. `RenderBlock` 등 다른 Core 타입은 import/참조하지 않는다 (`import Markdown`만).
3. **열린 헤딩 스택** (`nest(_:)`): 평평한 시퀀스를 document order로 스캔. 각 헤딩 진입 전에 `closeHeadings(downTo: level)`로 스택 상단의 레벨 >= L 항목을 pop하며 부모(`stack.last`)의 `children`에 붙이거나, 스택이 비면 루트로 승격. 마지막에 `closeHeadings(downTo: 0)`으로 잔여 스택을 전부 닫는다.
   - `### Deep` 처럼 더 얕은 조상이 없는 헤딩은 루트가 된다 (전용 테스트 있음).

## 추가/조정한 테스트

기존 2개 (조정):
- `testExtractsHeadingsInOrderWithLevels` — 테스트 파일에 DFS `flatten(_:)` 헬퍼를 추가해 트리를 평탄화한 뒤, 기존과 동일한 title/level 시퀀스 비교를 유지. "문서 순서 + 레벨" 시맨틱 그대로.
- `testReturnsEmptyOutlineForHeadinglessDocument` — 변경 없음.

신규 5개:
- `testNestsHeadingsUnderTheNearestShallowerHeading` — `# A / ## B / ### C / ## D` → A.children == [B, D], B.children == [C], D.children == []. (flatten이 아닌 실제 부모-자식 관계 검증)
- `testAssignsHeadingIndicesInDocumentOrderStartingAtZero` — id가 문서 순서대로 0,1,2,3인지 (§2.3 계약).
- `testCapturesHeadingsNestedInsideBlockQuote` — `> ## Quoted Heading`이 재귀 워크로 잡히고 id 순서(0,1,2)도 document order인지. **기존 top-level 전용 구현이 놓치던 회귀 케이스.**
- `testCapturesHeadingsNestedInsideListItem` — list item 내부 heading 캡처.
- `testPromotesHeadingsWithNoShallowerAncestorToRoots` — `### / ## / #` 순서에서 셋 다 루트.

## 빌드/테스트 결과

```
swift build --package-path MarkdownViewerCore   # Build complete! (0.44s)
swift test  --package-path MarkdownViewerCore   # Executed 7 tests, with 0 failures
```

`swift test`도 이 환경(전체 Xcode 26.6 설치됨)에서 정상 실행 — XCTest 모듈 부재 문제 없음. 환경 제약으로 인한 미검증 항목 없음.

## App이 알아야 할 점 (Phase 4 소비 시)

- `MarkdownOutline.extract(from:)`의 반환 배열은 이제 **루트 헤딩만** 담는다. `ContentView.swift`의 `List(MarkdownOutline.extract(...))`는 그대로 두면 최상위 헤딩만 표시된다 — SwiftUI `List(_:children:)` 또는 `OutlineGroup(_:children:)`으로 바꿔야 `ref2.png`의 접히는 TOC가 된다.
  - 예: `List(outline, children: \.children) { item in ... }`
- `OutlineItem.id`는 여전히 문서 전체 기준 0-based 정수이며 `Identifiable`로 쓸 수 있다. 중첩되어도 id는 문서 전역에서 유일하다.
- `level`은 들여쓰기 계산에 여전히 쓸 수 있지만, 트리 구조가 생겼으므로 들여쓰기는 `OutlineGroup`에 맡기는 편이 낫다.
- `children`이 `var`이므로 App 쪽에서 필터링/변형 시 값 복사 후 수정 가능.
- 미구현/범위 밖: SPEC §2.3의 패리티 테스트(트랙 A `MarkdownRenderer`의 heading id와 대조)는 트랙 A·B 둘 다 머지된 뒤 별도 진행.
