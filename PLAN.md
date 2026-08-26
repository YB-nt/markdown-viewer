# markdown-viewer 작업 계획

작성일: 2026-08-20. 현재 코드 상태(`MarkdownOutline.swift`, `ContentView.swift`, `MarkdownFile.swift`, `project.yml`)와 `CLAUDE.md`의 "What's not built yet", `ref/img/ref1~3.png` UX 기준을 대조해 도출한 작업 목록.

## 현재 상태 요약

- **Core**: `MarkdownOutline.extract`가 swift-markdown AST에서 **최상위 heading만** 평평한 리스트로 뽑아냄 (중첩 트리 아님).
- **App**: `ContentView`가 `NavigationSplitView`로 아웃라인 사이드바 + 디테일 페인을 구성하지만, 본문은 Foundation `AttributedString(markdown:)` 임시 렌더러 사용 — 표/각주/코드블록 미지원, 테마 없음.
- **App**: `MarkdownFile`는 단일 문서 `FileDocument`만 지원 (Files 탭에 해당하는 다중 문서/파일 목록 개념 없음).
- 아웃라인 항목 클릭 시 본문으로 스크롤 이동하는 기능 없음.

## Phase 1 — Core: 렌더 트리 데이터 모델 (`MarkdownViewerCore`)

- [x] 1.1 swift-markdown AST를 감싸는 렌더 트리 타입 설계 (`Block`/`Inline` enum 등), SwiftUI 비의존 유지
- [x] 1.2 기본 마크다운 매핑 구현: heading, paragraph, emphasis/strong, link, blockquote, ordered/unordered list, fenced code block, inline code
- [x] 1.3 GFM 확장 매핑: table, footnote, strikethrough, task list (`ref3.png` 요구사항)
- [x] 1.4 XCTest 작성 (`MarkdownViewerCoreTests`), `swift test --package-path MarkdownViewerCore`로 실행 확인 (RenderTreeTests 33케이스, `swift-boundary-qa` 검증 완료 — `_workspace/03_qa_report_trackA.md`)

## Phase 2 — Core: 중첩 아웃라인 트리 (**Phase 1과 병렬 진행 가능** — SPEC.md §2.3)

`MarkdownOutline`은 `RenderBlock`을 참조하지 않고 markdown 문자열을 직접 재파싱하는 독립 구현으로 설계했으므로, Phase 1과 동시에 착수 가능하다 (자세한 근거·트레이드오프는 `SPEC.md` §2.3 "헤딩 인덱스 계약").

- [x] 2.1 `OutlineItem`을 평평한 리스트 → 중첩 트리(`children: [OutlineItem]`)로 변경, 재귀 워크(top-level 아닌 전체 서브트리) 기준 heading level nesting (`ref2.png`)
- [x] 2.2 Core 유닛 테스트로 nesting 로직 검증 (예: H1 > H2 > H3 혼합 문서, blockquote 내부 중첩 heading 포함) — 7/7 통과
- [x] 2.3 **(병합 게이트, Phase 1·2 모두 완료 후 실행)** 헤딩 인덱스 패리티 테스트 — `MarkdownOutline.extract`와 `MarkdownRenderer.render`의 heading id 시퀀스가 골든 fixture에서 일치하는지 확인 (SPEC.md §2.3). `HeadingIndexParityTests`(6케이스) 통과, `b5cec27`로 닫힘 — 트랙 D/E 착수 가능. Core 전체 46/46 통과.

## Phase 3 — App: SwiftUI 렌더러로 교체

- [x] 3.1 Phase 1의 렌더 트리를 소비하는 SwiftUI 뷰 작성, `ContentView`의 `AttributedString` fallback 대체 (`RenderBlockView`/`MarkdownDocumentView`/`InlineTextBuilder`, 커밋 `87977c7`/`9de34b1`, QA 통과 — `_workspace/08_qa_report_trackD.md`)
- [x] 3.2 코드 블록 뷰 (모노스페이스, 배경 스타일 — 문법 강조는 범위 밖). QA 관찰: `language`는 파싱되나 현재 미사용(비차단)
- [x] 3.3 테이블 / 각주 렌더링 뷰 (`MarkdownTableView`). `colspan`/`rowspan == 0` 셀 스킵 확인됨. 각주는 Track A 설계대로 plain text로 통과. QA 관찰: rowspan 플레이스홀더 스킵 시 컬럼 정렬 인덱스가 밀릴 수 있음(비차단, GFM `^` 문법으로 실제 발생 가능 — Track A 핸드오프 서술의 "발생 불가" 주장은 QA가 반례로 정정함)
- [x] 3.4 다크 테마 스타일링: `ref1.png` + `ref_color_pallet.png` 기준 슬레이트 계열 단색 팔레트 1세트만 하드코딩 (라이트 테마/테마 전환 UI 없음 — 링크는 별도 강조색 없이 본문색+밑줄, blockquote는 옅은 회색 좌측 보더). 팔레트 값은 `SPEC.md` §3.2 참고. (`MarkdownTheme.dark` 정의 + 트랙 D에서 8개 토큰 전부 소비 확인됨 — QA)

## Phase 4 — App: 아웃라인 UX 개선

- [x] 4.1 사이드바 아웃라인을 접이식 트리로 변경 (`ref2.png`), `OutlineItem.children` 재귀 소비 (`OutlineTreeView.swift`, 커밋 `9cb7503`). **SPEC §4.1의 `DisclosureGroup` 스케치와 다르게 구현**: `DisclosureGroup`의 label이 탭을 흡수해 부모 헤딩 클릭 시 4.2(스크롤 이동) 대신 접기만 동작하는 문제를 macOS 앱에서 3가지 변형으로 실측 확인 후, `List(selection:)` + 평탄화된 행 + 별도 chevron 버튼 방식으로 대체 — QA가 런타임에서 접기/펼치기·선택 독립성 확인함(`_workspace/11_qa_report_trackE.md`)
- [x] 4.2 항목 클릭 시 본문 해당 섹션으로 스크롤 이동 (`ScrollViewReader` + heading id anchor, §2.3 패리티 게이트로 `OutlineItem.id == RenderBlock.heading(id:)` 보장돼 별도 매핑 없이 그대로 사용). **cmd+클릭(새 창 분리)은 SPEC §4.2가 명시적으로 범위 밖으로 보류 — 구현 안 함**(QA가 관련 코드 부재 확인). blockquote 내부 중첩 헤딩까지 스크롤 이동 런타임 검증됨.

## Phase 5 — App: 사이드바 Files/Outline 탭 → **Outline 단일 사이드바 (2026-08-26 되돌림)**

- [x] ~~5.1 `ref3.png` 기준 Files/Outline 탭 스위처 추가 (Files 탭은 최소 스텁 — 최근 연 문서 목록 등으로 시작 가능)~~ — **구현 후 제거됨(2026-08-26).** 사용자가 실사용 후 "행을 탭해도 문서가 열리지 않는 목록"의 가치가 상주 세그먼트 컨트롤 비용보다 낮다고 판단. `RecentDocumentsStore.swift` 삭제, `SidebarTab`/`Picker`/`filesList`/앱 자체 rename UI 제거. 사이드바는 이제 `outlineList` 하나만 소유한다. 사유·범위는 `_workspace/38_input.md`, 측정은 `_workspace/39_app_summary.md`, 사양 갱신은 `SPEC.md` §5 참고.
- [x] **5.3 (신규, 5.1을 대체) iOS 시스템 rename 복원** — 5.1의 Files 탭이 앱 자체 rename을 갖고 있었기 때문에 `DocumentTitleMenuSuppression`으로 iOS `DocumentGroup`의 제목 메뉴를 비워 두고 있었다(`b3e31a2`/`7cfb4f0`). 탭 제거와 함께 그 모디파이어도 삭제해 시스템 Rename을 되살렸다. iPhone 17 실측: 제목 메뉴 항목 1건("Rename"), 열린 문서 연속 2회 rename이 디스크(`QA31.md`→`3939.md`→`4040.md`)와 내비 바 타이틀에 모두 반영, 매회 AX 스냅샷 0.10s 응답으로 `_workspace/26_qa_report.md` FAIL-1 데드락 미재현. 자세한 근거는 `SPEC.md` §5.1.
- [x] 5.2 iPhone 컴팩트 폭에서 `NavigationSplitView` 스택 collapse 동작 수동 확인 (자동 지원되지만 실기기/시뮬레이터 확인 필요) — **코드 리뷰 수준만 완료, 실기기/시뮬레이터 미검증** (iOS 런타임 미설치). 리뷰 중 발견: 사이드바 `List`에 selection 바인딩이 없어 컴팩트 폭에서 detail 도달 불가 — 트랙 E(4.1)에서 함께 해소 필요. **이후 iOS 런타임 설치 후 실기 검증 완료**(6.4 참고).

## Phase 6 — 검증

- [x] 6.1 각 Phase 종료 시 `swift build --package-path MarkdownViewerCore` — 매 트랙 병합 후 확인, 최종 46/46 테스트 통과
- [x] 6.2 `xcodegen generate` 후 `xcodebuild -scheme MarkdownViewer_macOS build` (Xcode.app 설치·라이선스 동의 완료, CLAUDE.md Commands 참고) — 매 트랙 병합 후 확인, 최종 BUILD SUCCEEDED
- [x] 6.3 `swift-boundary-qa` 서브에이전트로 Core↔App 경계면 정합성 점검 — 트랙 A/B/D/E 각각 통과, 종합 마무리 점검도 통과(`_workspace/11_qa_report_trackE.md`)
- [x] 6.4 `ref1.png`/`ref2.png`/`ref3.png`와 실제 렌더링 결과 육안 비교 — macOS(트랙 D/E) + iPadOS + iPhone(compact 폭) 전부 시뮬레이터 실기 검증 완료(2026-08-23~24, `_workspace/19_qa_report_ios.md`, `_workspace/22_qa_report_ios.md`). iPhone은 최초 실기 검증에서 블로킹 결함 2건(레터박스, 아웃라인 사이드바 비반응)이 나와 `4f8eca9`로 수정 후 재검증 통과. 잔여 비블로킹 이슈 3건은 `CLAUDE.md` "What's not built yet" 참고.

## 진행 방식 — 병렬 실행 트랙

- 각 Phase는 `.swift`/`project.yml` 변경을 포함하므로 `CLAUDE.md`의 trunk-based 정책에 따라 단명 브랜치(worktree) 단위로 진행.
- 구현 자체는 `markdown-viewer-harness` 스킬(Core/App 서브에이전트 + QA)을 통해 조율하는 것을 권장 — 이 문서는 그 입력이 되는 작업 목록.
- Phase 번호 순서가 곧 착수 순서는 아니다. 실제 착수 가능 시점 기준 트랙:

| 트랙 | 내용 | 착수 조건 |
|---|---|---|
| A — Core RenderTree | 1.1 → 1.2 → 1.3 → 1.4 | 지금 바로 |
| B — Core Outline | 2.1 → 2.2 | 지금 바로, **트랙 A와 병렬** (SPEC §2.3) |
| C — App 독립 | 3.4(테마 상수) + ~~5.1(Files 탭)~~ + 5.2(iPhone 폭 확인) | 지금 바로, 트랙 A·B와 무관 |
| — 병합 게이트 | 2.3 헤딩 인덱스 패리티 테스트 | 트랙 A·B 둘 다 머지된 후 |
| D — App 렌더러 | 3.1 → 3.2, 3.3 | 트랙 A 완료 후 |
| E — 아웃라인 UX | 4.1, 4.2 | 트랙 B + 트랙 D + 병합 게이트 통과 후 |

- 트랙 A/B/C는 서로 다른 파일을 건드리므로 세 개의 워크트리/서브에이전트로 동시 진행 가능. 단 5.1과 4.1이 둘 다 `ContentView.swift` 사이드바를 건드리므로 — 로직 의존은 없지만 — 머지 순서(5.1 먼저 권장)에 유의. (2026-08-26에 5.1이 되돌려지면서 이 충돌 지점은 사라졌다 — 사이드바는 4.1의 아웃라인만 소유한다.)
