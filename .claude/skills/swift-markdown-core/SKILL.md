---
name: swift-markdown-core
description: "MarkdownViewerCore SwiftPM 패키지에 마크다운 파싱/추출/렌더링 데이터 모델 로직을 추가하거나 수정할 때 사용. apple/swift-markdown AST 순회, 새 OutlineItem류 모델 설계, XCTest 작성, 이 패키지의 '순수 로직, SwiftUI 미의존' 규칙을 따라야 할 때 반드시 이 스킬을 로드한다."
---

# MarkdownViewerCore 작업 가이드

`MarkdownViewerCore`는 markdown-viewer 앱의 유일한 외부 의존성(`apple/swift-markdown`)을 감싸는 순수 Swift 로직 패키지다. SwiftUI/UIKit/AppKit을 import하지 않는다 — "가벼운" 앱이라는 프로젝트 목표상, UI 프레임워크 의존은 App 타겟(`MarkdownViewer/`)에만 허용된다.

## swift-markdown AST 기본 구조

`Document(parsing: markdown)`으로 파싱하면 `Markup` 프로토콜을 따르는 트리가 나온다. 자주 쓰는 노드 타입:

| 타입 | 의미 | 주요 프로퍼티 |
|------|------|--------------|
| `Heading` | `#`~`######` | `.level` (1-6), `.plainText` |
| `Paragraph` | 일반 문단 | `.children` (inline 노드들) |
| `CodeBlock` | \`\`\`fenced\`\`\` | `.code`, `.language` |
| `BlockQuote` | `>` 인용 | `.children` |
| `UnorderedList`/`OrderedList` | 목록 | `.children` (ListItem) |
| `Table` | GFM 테이블 | `.head`, `.body` |
| `Link` | `[text](url)` | `.destination`, `.plainText` |
| `Strong`/`Emphasis` | 굵게/기울임 | `.children` |
| `InlineCode` | `` `code` `` | `.code` |

전체 목록은 `.build/checkouts/swift-markdown/Sources/Markdown/`에서 직접 확인한다 (이미 `MarkdownViewerCore`에서 `swift build`를 한 번이라도 실행했다면 체크아웃되어 있다).

## 순회 패턴 2가지

**단순 top-level 순회** (지금 `MarkdownOutline`이 쓰는 방식) — 문서 최상위 자식만 볼 때 충분:

```swift
let document = Document(parsing: markdown)
for child in document.children {
    guard let heading = child as? Heading else { continue }
    // ...
}
```

**전체 트리 순회** (렌더러처럼 중첩 구조 전체를 방문해야 할 때) — `MarkupWalker` 프로토콜을 채택한다:

```swift
struct RenderModelBuilder: MarkupWalker {
    private(set) var blocks: [RenderBlock] = []

    mutating func visitHeading(_ heading: Heading) {
        blocks.append(.heading(level: heading.level, text: heading.plainText))
        // descendAndReturn 호출 안 하면 자식(inline 요소)은 별도로 안 들어감 — 필요하면 명시적으로 처리
    }

    mutating func visitCodeBlock(_ codeBlock: CodeBlock) {
        blocks.append(.code(language: codeBlock.language, code: codeBlock.code))
    }
}
```

`MarkupWalker`는 방문하지 않은 노드 타입에 대해 기본적으로 자식을 계속 내려간다 — 필요한 `visit*` 메서드만 오버라이드하면 된다. 렌더러(CLAUDE.md의 "What's not built yet" 항목)를 만들 때는 이 패턴을 쓴다.

## 데이터 모델 설계 원칙

- App이 소비할 타입은 값 타입(struct)으로, `Equatable`을 채택해 테스트에서 비교 가능하게 한다.
- `Identifiable`이 필요하면 `UUID()`를 기본값으로 쓰지 않는다 — 매 파싱마다 값이 달라져 순수 함수의 테스트 가능성을 해친다. `MarkdownOutline`처럼 순서 기반 정수 `id`를 쓰거나, 내용 기반 안정적 식별자를 쓴다.
- `swift-markdown`의 타입(`Heading`, `Markup` 등)을 public API 시그니처에 그대로 노출하지 않는다 — App이 `import Markdown`을 하게 만들면 레이어 분리가 깨진다. 항상 `MarkdownViewerCore` 자체 타입으로 감싸서 반환한다.

## 테스트 작성

이 패키지는 XCTest를 쓴다 (Swift Testing의 `import Testing`이 아님 — Command Line Tools만 설치된 개발 환경에서는 `Testing` 모듈 자체가 없어 빌드가 깨진다). `swift test`는 전체 Xcode가 설치되어야 동작하므로, 로컬에서 실행이 안 되더라도 테스트 코드 자체는 작성한다 — 나중에 전체 Xcode가 설치되면 그대로 통과해야 한다.

```swift
import XCTest
@testable import MarkdownViewerCore

final class SomeFeatureTests: XCTestCase {
    func testDescriptiveName() {
        let result = SomeFeature.doThing(from: "input")
        XCTAssertEqual(result, expected)
    }
}
```

빈 입력, 헤딩 없는 문서, 중첩 구조 등 경계 케이스를 최소 1개 이상 포함한다.

## 빌드 검증

```bash
swift build --package-path MarkdownViewerCore   # 이 환경에서 항상 동작
swift test --package-path MarkdownViewerCore    # 전체 Xcode 필요 — 실패하면 "no such module 'XCTest'" 에러인지 실제 테스트 실패인지 구분해서 보고
```
