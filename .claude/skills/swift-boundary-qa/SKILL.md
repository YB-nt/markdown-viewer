---
name: swift-boundary-qa
description: "markdown-viewer의 MarkdownViewerCore↔MarkdownViewer 경계면 정합성을 검증할 때 사용. Core 변경 후 App이 여전히 맞는 API를 쓰는지, project.yml과 실제 파일 트리가 동기화됐는지, 레이어 분리 규칙을 지켰는지 확인할 때 이 스킬의 체크리스트와 '양쪽 동시 읽기' 절차를 로드한다."
---

# 경계면 정합성 검증 가이드

두 컴포넌트가 각각은 "올바르게" 구현되어도, 연결 지점(경계면)에서 계약이 어긋나면 런타임에야 드러나는 결함이 된다. 이 스킬은 그 경계면을 잡아내는 절차를 정리한다.

## 왜 개별 검증만으로는 부족한가

- `swift build`가 통과해도, 그것이 확인하는 건 "타입이 맞다"이지 "의도한 필드/값을 쓰고 있다"가 아니다. 예: `OutlineItem.level`을 `OutlineItem.id`로 잘못 읽어도 타입 체커는 (둘 다 `Int`라면) 잡지 못한다.
- 존재 확인("Core에 `MarkdownOutline`이 있는가?")과 연결 확인("App이 `MarkdownOutline`을 올바른 인자로 호출하고 반환값을 올바르게 쓰는가?")은 전혀 다른 검증이다. 반드시 후자까지 한다.

## "양쪽 동시 읽기" — 검증 대상별 대조표

| 검증 대상 | 왼쪽 (생산자) | 오른쪽 (소비자) |
|----------|-------------|----------------|
| 공개 타입/함수 시그니처 | `MarkdownViewerCore/Sources/**/*.swift`의 `public` 선언 | `MarkdownViewer/**/*.swift`의 실제 호출/프로퍼티 접근 |
| 패키지 의존성 | `MarkdownViewerCore/Package.swift`의 `products`/`targets` | `project.yml`의 `packages`/`dependencies` |
| 소스 파일 목록 | `MarkdownViewer/` 실제 디렉토리 구조 | `project.yml`의 `sources` 경로 |
| 레이어 분리 규칙 | Core는 UI-독립적이어야 함 | Core 소스에 `import SwiftUI`/`UIKit`/`AppKit` 없는지 grep |
| App의 Core 소비 규칙 | Core의 public API만 사용해야 함 | App 소스에 `import Markdown`(swift-markdown 직접) 없는지 grep |

한쪽만 읽고 "존재한다"로 끝내지 않는다 — 반드시 양쪽을 열어 시그니처/필드명/인자 순서까지 대조한다.

## 검증 절차

```bash
# 1. Core의 public 심볼 전체 나열
grep -rn "^public" MarkdownViewerCore/Sources/

# 2. App이 MarkdownViewerCore를 어떻게 쓰는지 확인
grep -rln "import MarkdownViewerCore" MarkdownViewer/

# 3. 레이어 위반 여부
grep -rn "import SwiftUI\|import UIKit\|import AppKit" MarkdownViewerCore/Sources/   # 있으면 위반
grep -rn "import Markdown\b" MarkdownViewer/                                        # 있으면 위반 (MarkdownViewerCore는 예외)

# 4. project.yml과 실제 파일 트리 동기화
xcodegen generate   # 실패하면 project.yml 오류

# 5. Core 빌드
swift build --package-path MarkdownViewerCore
```

## 체크리스트

- [ ] Core에서 새/변경된 모든 `public` 심볼이 App에서 올바른 이름·타입으로 사용됨
- [ ] Core 데이터 모델의 필드명이 App의 접근 코드와 정확히 일치 (오타성 불일치 주의)
- [ ] `project.yml`의 `sources`에 최근 추가된 모든 `.swift` 파일이 실질적으로 포함됨
- [ ] `MarkdownViewer/` 소스에 `import Markdown`(swift-markdown 직접 의존) 없음
- [ ] `MarkdownViewerCore/Sources/`에 `import SwiftUI`/`UIKit`/`AppKit` 없음
- [ ] `swift build --package-path MarkdownViewerCore` 통과
- [ ] (전체 Xcode 있는 환경이면) `xcodebuild -scheme MarkdownViewer -destination 'platform=macOS' build` 통과, 없으면 "미검증"으로 명시

## 보고서 형식

`_workspace/{n}_qa_report.md`에 다음 세 섹션으로 작성한다:

```markdown
## 통과
- {검증 항목}: {근거}

## 실패 (수정 필요)
- {파일:라인} — {무엇이 어긋났는지} — {구체적 수정 방법}

## 미검증 (환경 제약)
- {항목} — {왜 이 환경에서 검증 불가능한지}
```

"실패"와 "미검증"을 섞지 않는다 — 환경 제약을 실패로 보고하면 다음 에이전트가 불필요한 수정을 시도하게 된다.
