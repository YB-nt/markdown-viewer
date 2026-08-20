---
name: swiftui-multiplatform-view
description: "MarkdownViewer SwiftUI 앱 타겟(iOS/iPadOS/macOS 멀티플랫폼)에 뷰를 추가/수정하거나, DocumentGroup/FileDocument를 다루거나, project.yml·xcodegen을 갱신할 때 사용. 크로스플랫폼 SwiftUI 패턴과 ref/img UX 기준이 필요한 모든 앱 타겟 작업에 이 스킬을 로드한다."
---

# MarkdownViewer 앱 타겟 작업 가이드

`MarkdownViewer/`는 iPhone/iPad/Mac을 하나의 SwiftUI 코드베이스로 지원하는 앱 타겟이다. `MarkdownViewer.xcodeproj`는 `project.yml`에서 `xcodegen`으로 생성되므로 직접 수정하지 않는다.

## NavigationSplitView로 크로스플랫폼 레이아웃 얻기

`ref/img/ref3.png`의 좌측 사이드바 + 우측 콘텐츠 2단 레이아웃은 `NavigationSplitView`로 구현하면 플랫폼별 분기 없이 자동 적응한다:

- **macOS / iPad (regular width)**: 사이드바가 상시 보임, 리사이즈 가능
- **iPhone (compact width)**: 사이드바가 스택 형태로 접히고, 목록 항목 선택 시 상세 화면으로 전환

`ContentView.swift`가 이미 이 패턴을 쓴다. 새 화면을 추가할 때도 `#if os(...)`로 iPhone/iPad/Mac을 직접 분기하지 말고, 먼저 `NavigationSplitView`/`NavigationStack`의 표준 적응 동작으로 해결되는지 검토한다. `#if os(...)`는 정말 플랫폼 API가 다를 때만 쓴다 (예: macOS 메뉴 커맨드 `.commands {}` vs iOS 툴바 버튼).

## DocumentGroup / FileDocument 패턴

`MarkdownViewerApp.swift`는 `DocumentGroup(viewing: MarkdownFile.self)`를 쓴다 — "뷰어" 성격에 맞는 읽기 전용 문서 앱 초기화자다. 편집 기능을 추가하게 되면 `DocumentGroup(newDocument:editor:)`로 바꿔야 한다는 점을 기억한다.

`MarkdownFile`은 `FileDocument`를 채택한다. 새 파일 포맷을 추가로 열어야 하면:
1. `readableContentTypes`에 `UTType` 추가
2. `init(configuration:)`에서 해당 포맷 파싱 분기 추가

이 초기화 로직 자체는 UI가 아니므로, 파싱 로직이 복잡해지면 `MarkdownViewerCore`로 옮기는 것을 고려한다 (App은 얇게 유지).

## Core API 소비 규칙

이 앱 타겟은 `import MarkdownViewerCore`만 허용한다. `import Markdown`(swift-markdown 직접)은 금지 — Core가 이미 감싸서 제공해야 할 것을 App이 직접 파싱하면, 파싱 로직이 두 곳에 흩어지고 레이어 분리가 깨진다. 필요한 데이터가 Core에 없다면 Core 쪽 작업으로 요청한다.

## project.yml / xcodegen 워크플로우

새 `.swift` 파일을 추가했는데 `project.yml`의 `sources: [path: MarkdownViewer]`처럼 디렉토리 전체를 가리키고 있다면 보통 자동으로 포함된다. 하지만 다음 경우엔 `project.yml`을 직접 수정해야 한다:
- 새 타겟(예: 위젯, 공유 확장) 추가
- 리소스 번들, 엔타이틀먼트, 빌드 세팅 추가
- 배포 타겟 버전 변경

수정 후 반드시 재생성한다:

```bash
xcodegen generate
```

`MarkdownViewer.xcodeproj`는 gitignore 대상이다 — 커밋하지 않는다.

## 빌드/실행 검증의 한계

이 개발 환경은 Command Line Tools만 설치되어 있어 `xcodebuild`가 "requires Xcode" 에러로 실행 자체가 안 될 수 있다 (`xcode-select -p`로 확인). 이 경우:
1. `xcodebuild -version`으로 실제 상태를 먼저 확인한다 — 매번 추측하지 않는다
2. 안 되면 "빌드 성공"이라 주장하지 않고, 코드 정합성(Core API 시그니처와 실제 호출부 일치, import 대상 존재 여부)을 근거로 검증했다고 명시한다
3. 전체 Xcode가 설치되어 있다면 반드시 실제로 `xcodebuild build`를 실행해 확인한다

## ref/img UX 체크리스트

- 다크 테마 렌더링이 시스템 컬러 스킴(`@Environment(\\.colorScheme)` 또는 시스템 기본 동작)을 따르는가
- 헤딩 레벨별 들여쓰기/폰트 크기 차등이 아웃라인 사이드바에 반영되는가 (`ref2.png`)
- 링크, 굵게/기울임, 인용문 등 인라인 스타일이 유지되는가 (`ref1.png`)
