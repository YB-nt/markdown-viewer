# 00_input.md

## 원본 요청

PLAN.md/SPEC.md에 반영된 "C 작업"(트랙 C — App-독립)을 진행.

- PLAN.md 진행 방식 표: 트랙 C = 3.4(테마 상수) + 5.1(Files 탭) + 5.2(iPhone 폭 확인), "지금 바로, 트랙 A·B와 무관"
- SPEC.md §3.2 "테마 — 다크 단일 고정 팔레트", §5 "App — Files 탭"이 대상

## 범위 판단

- **App만 해당** (Core 변경 없음). 대상 파일:
  - `MarkdownViewer/Theme/MarkdownTheme.swift` (신규)
  - `MarkdownViewer/RecentDocumentsStore.swift` (신규)
  - `MarkdownViewer/Views/ContentView.swift` (Picker 추가 — 사이드바 Files/Outline 세그먼트)
  - `MarkdownViewerCoreTests`/Core 관련 파일 변경 없음
- `project.yml`은 xcodegen이 소스 디렉토리를 통째로 스캔하는 구조라면 신규 파일 추가만으로 충분 — 에이전트가 `project.yml`을 확인해 명시적 파일 목록 방식이면 갱신, 아니면 `xcodegen generate` 실행으로 반영.
- 현재 `ContentView.swift`는 `NavigationSplitView` sidebar에 `List(MarkdownOutline.extract(...))`만 있고 Picker/탭 스위처 없음. `MarkdownFile.swift`는 단일 문서 `FileDocument`뿐, `RecentDocumentsStore` 없음.
- 트랙 A(Core RenderTree)/트랙 B(Core Outline)와 완전히 다른 파일이므로 병렬/독립 진행 가능. Core의 `RenderBlock`/`OutlineItem.children` 어느 것도 참조하지 않음.
- **주의**: PLAN.md/SPEC.md는 5.1과 (향후 트랙 E의) 4.1이 둘 다 `ContentView.swift` 사이드바를 건드린다고 명시 — 로직 의존은 없지만 머지 순서 유의. 이번 트랙 C가 먼저 머지되므로 향후 트랙 E 작업 시 이 사실을 알려야 함(SPEC.md §진행방식 마지막 문단 근거).

## 필요 에이전트

App만 → swiftui-app-engineer 단독 (Core 미변경이므로 경계면 QA는 생략 가능하지만, `xcodebuild` 빌드 검증은 필요 — swift-boundary-qa를 가벼운 빌드 검증 용도로 Phase 4에서 실행).

## 요구사항 요약 (SPEC.md §3.2, §5, PLAN.md 5.2)

### 3.4 — MarkdownTheme (SPEC §3.2)
1. `MarkdownTheme` struct, 필드: background, sidebarBackground, foreground, secondaryForeground, divider, blockquoteBorder, codeBackground, codeForeground (모두 `Color`).
2. `static let dark = MarkdownTheme(...)` — 값은 정확히:
   - background `#25282B`
   - sidebarBackground `#313640`
   - foreground `#D0D0D0`
   - secondaryForeground `#7E8488`
   - divider `#3D424D`
   - blockquoteBorder `#30353B`
   - codeBackground `#313640`
   - codeForeground `#D0D0D0`
3. `Color(hex:)` 이니셜라이저가 없다면 함께 추가 (SPEC 예시 코드가 이를 전제).
4. **환경 주입(`@Environment`) 없이 `MarkdownTheme.dark`를 직접 참조**하는 구조로만 정의 — 아직 이 타입을 실제로 소비하는 렌더러(트랙 D)가 없으므로 이번 트랙에서는 타입 정의 + 컴파일 확인까지만. `ContentView`에 무리하게 적용하지 말 것(스코프 아님).

### 5.1 — Files 탭 스텁 (SPEC §5)
1. `RecentDocumentsStore`: `UserDefaults` 기반, 최근 연 문서의 URL bookmark(Data) 배열 저장/로드. 디렉토리 브라우징 없음 — "최근 연 문서" 목록만.
2. `ContentView` 사이드바 상단에 `Picker`(Files/Outline 세그먼트, `.pickerStyle(.segmented)` 등) 추가.
3. Files 탭 선택 시 `List(recentDocuments)`, Outline 탭 선택 시 기존 `List(MarkdownOutline.extract(...))` 표시.
4. 파일 트리 탐색기는 범위 밖.

### 5.2 — iPhone 컴팩트 폭 확인 (PLAN 5.2)
- 시뮬레이터 실행이 불가한 환경(iOS 26.5 런타임 미설치, CLAUDE.md Environment 참고)이므로 **실행 검증 대신 코드 리뷰 수준**으로: `NavigationSplitView` 사용이 컴팩트 폭에서 자동 collapse되는 표준 동작을 그대로 따르는지, Picker/List 추가가 이 automatic behavior를 깨뜨리는 강제 `columnVisibility`/`preferredCompactColumn` 설정 등을 넣지 않았는지 확인.
- 산출물 요약에 "실기기/시뮬레이터 미검증" 사실을 명시적으로 남길 것.

## 검증
- `xcodegen generate` (신규 파일 추가 시 필요하면)
- `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build`
- 완료 후 trunk-based 정책으로 main에 ff-only 병합, 워크트리/브랜치 즉시 삭제.
