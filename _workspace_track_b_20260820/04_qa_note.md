# 04_qa_note.md — Track B 사후 검증

Core만 변경된 트랙이라 별도 swift-boundary-qa 에이전트 대신 오케스트레이터가 직접 확인.

## 확인한 것
1. `swift build --package-path MarkdownViewerCore` — 통과
2. `swift test --package-path MarkdownViewerCore` — 7개 테스트(기존 2개 + 신규 5개) 전부 통과
3. `xcodegen generate` 재실행 후 `xcodebuild -scheme MarkdownViewer_macOS build` — 통과 (App이 바뀐 `OutlineItem`/`extract` API로도 컴파일됨. `.xcodeproj`는 gitignore 대상이라 로컬에 없었을 뿐, 소스 자체는 이상 없음)

## 알려진 동작 변화 (버그 아님, SPEC.md §2.1에 명시된 대로 Phase 4/트랙 E로 이연)
`MarkdownOutline.extract(from:)`의 반환 의미가 "전체 헤딩 flat list" → "루트 헤딩만, 나머지는 `children`에 중첩"으로 바뀌었다. `ContentView.swift`는 여전히 `List(MarkdownOutline.extract(...))`를 그대로 쓰고 있어 컴파일은 되지만, 중첩된 하위 헤딩이 사이드바에서 안 보이게 된다(자식이 `children`에만 있고 top-level 배열엔 없으므로). 이건 SPEC.md §2.1이 명시적으로 "호출부도 Phase 4에서 같이 갱신" 예정이라고 규정한 그대로이며, PLAN.md 트랙 E(4.1: `DisclosureGroup`/`List(items, children: \.children)`)에서 해결된다. 이번 트랙 B 범위에서 App을 임의로 손대지 않았다.

## 결론
Track B 병합 완료, 빌드/테스트 이상 없음. 다음 단계(트랙 E)에서 `ContentView`가 `children`을 소비하도록 갱신 필요.
