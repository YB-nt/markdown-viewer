# QA 리포트 17 — 커밋 `a7115ee` (F-1/F-2 Core 후속) 검증

검증 일자: 2026-08-23 · 대상: `a7115ee docs+test: correct rowspan==0 contract, pin table span assertions` · 격리 없이 메인 워킹트리에서 검증
입력: `_workspace/16_core_summary.md`, `_workspace/14_qa_report.md`(F-1/F-2 원 항목), `_workspace/15_input.md`

## 통과

- **[1] 커밋 범위와 요약서 일치**: `git show --stat a7115ee` → 변경 파일 3개(`RenderTree.swift` +4/-2, `RenderTreeTests.swift` +7/-5, `_workspace/16_core_summary.md` 신규)뿐. `MarkdownViewer/` 경로 파일 변경 수 0. 요약서의 "동작 변경 없음, 주석 1건 + 테스트 단언 1건" 서술과 정확히 일치.
- **[2] F-1 주석 실물 확인**: `MarkdownViewerCore/Sources/MarkdownViewerCore/RenderTree.swift:101-104`의 새 `rowspan` 주석이 `14_qa_report.md:120-123`의 권고 문구와 **한 글자도 다르지 않게 동일**. `colspan` 주석(`:98-99`)은 손대지 않음 — 지시대로.
- **[3] F-1 경계면 양쪽 정합**: Core 주석("content is not drawn … but its column position must still be reserved")과 App 구현이 같은 이야기를 한다.
  - `MarkdownViewer/Views/MarkdownTableView.swift:94-103` `slots(_:)` — `guard cell.colspan > 0 else { return nil }`로 colspan==0만 드롭하고, rowspan==0은 `isCoveredFromAbove: true`인 `PositionedCell`로 **유지**(슬롯 예약).
  - `MarkdownTableView.swift:13-18`의 타입 doc comment도 두 축을 정반대로 취급해야 하는 이유를 동일하게 서술. Core 주석 ↔ App 주석 ↔ App 코드 3자가 이제 한 방향.
  - `colspan == 0` 쪽도 정합: Core는 "should not be rendered", App은 완전 드롭.
- **[4] F-2 단언 값 독립 재현 검증 (에이전트 주장 미신뢰)**: 에이전트의 `XCTFail` 프로브 주장을 믿지 않고, QA가 별도 프로브 테스트(`ZZQAProbeTests.swift`, 동일 fixture)를 직접 넣어 실행함:
  ```
  QAPROBE colspan=[[2, 0, 1], [1, 1, 1]] rowspan=[[2, 1, 1], [0, 1, 1]]
          texts=[[["wide"], [], ["x"]], [[], ["y"], ["z"]]]
  ```
  커밋에 핀된 값과 **완전 일치**. 프로브 파일은 검증 후 삭제(`git status --porcelain` 최종 무출력 확인).
- **[5] F-2 값의 논리적 타당성**: fixture(`| wide ||x |` + `| ^ | y | z |`)와 대조해 값이 의미상 맞다.
  - row0: `wide`가 `||`로 2칸 → colspan 2, 아래 행 `^`가 이어받아 rowspan 2 → `(2,2)`. col1은 colspan-covered → `(0,1)`. col2 `x` → `(1,1)`.
  - row1: col0은 `^` 연속 placeholder → colspan 1 유지, rowspan 0 → `(1,0)`. `y`,`z`는 `(1,1)`.
  - 즉 `colspan=[[2,0,1],[1,1,1]]`, `rowspan=[[2,1,1],[0,1,1]]`은 원본 fixture와 논리적으로 정확히 대응하며, 텍스트 프로브(covered 칸의 `inlines`가 빈 배열)와도 부합.
  - 회귀 방어력도 실제로 개선됨: 이제 rowspan 축이 단독 `XCTAssertEqual`이라 `^` 지원이 깨지면 colspan이 살아 있어도 실패한다(옛 `||` 조건의 구멍이 닫힘).
- **[6] 구조분해 바인딩 정합**: `RenderTree.swift:41-46` 케이스 선언은 `.table(id:, alignments:, head:, rows:)`. `testTableCellSpans:146`의 `case let .table(_, _, _, rows)`는 4번째 = `rows`로 올바름(프로브에서 3번째 위치가 `head`임을 실측 확인). 인접 테스트 `testTableHeadRowsAndAlignments:124`의 `(_, alignments, head, rows)` 순서도 일치.
- **[7] 빌드/테스트 재실행**: 이 머신에서 QA가 직접 재실행.
  - `swift build --package-path MarkdownViewerCore` → `Build complete! (0.52s)`
  - `swift test --package-path MarkdownViewerCore` → `Executed 46 tests, with 0 failures (0 unexpected)` (RenderTreeTests 33 포함, `testTableCellSpans` passed). 요약서의 46/0과 일치, 테스트 개수 변동 없음.
  - 추가로 `xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build` → `** BUILD SUCCEEDED **`.
- **[8] public API 무변경 → App 소비 코드 유효**: `RenderTableCell`의 저장 프로퍼티 3개·이니셜라이저 시그니처 diff 없음(변경 라인은 전부 `///` 주석). App은 `positioned.cell.colspan/rowspan`(`MarkdownTableView.swift:96,100,118,126,131`)을 그대로 사용 — 재작업 불필요. 요약서의 "소비 코드 수정 불필요" 주장 확인됨.
- **[9] 레이어 규칙**: `MarkdownViewerCore/Sources/`에 `import SwiftUI|UIKit|AppKit` 없음. `MarkdownViewer/`에 swift-markdown 직접 `import Markdown` 없음.
- **[10] project.yml 동기화**: 이번 커밋은 소스 파일 추가/삭제가 없어 `project.yml` 갱신 불필요. macOS `xcodebuild` 성공으로 기존 프로젝트 생성물도 유효.

## 실패 (수정 필요)

**없음.** 커밋 `a7115ee`은 통과다. F-1/F-2 두 항목 모두 권고 그대로 반영됐고, 핀된 값은 독립 프로브로 실측 확인됐으며, 빌드·테스트·경계면 정합성에 결함 없음. 요약서(`16_core_summary.md`)에 과장·허위 주장 없음.

## 미검증 (환경 제약)

- **iOS / iPadOS** — iOS 26.5 시뮬레이터 런타임 미설치로 `MarkdownViewer_iOS` 빌드 불가. 다만 이번 커밋은 주석 + 테스트 단언 변경뿐이라 플랫폼 의존 리스크는 구조적으로 없음(런타임 코드 0줄 변경).
- **App 계층 자동 회귀 테스트** — 여전히 UI/스냅샷 테스트 타겟이 없어 `slots(_:)`의 동작은 자동으로 고정돼 있지 않다. 단, F-2로 Core 계약(`row1[0].rowspan == 0`, `row0[1].colspan == 0`) 쪽은 이제 테스트로 고정됐다 — `14_qa_report.md:151`이 기대한 효과가 실제로 달성됨.

## 결론: F-1/F-2 해소 여부

**F-1 — 완전 해소.** Core 공개 API 주석이 실제 요구 동작을 정확히 서술하고, App 구현/주석과 모순이 사라졌다. 원래 버그(`dd1bc39`)를 유발한 오해의 근원이 제거됨.

**F-2 — 완전 해소.** 두 축이 각각 정확한 값으로 핀됐고, 값이 실측·논리 양면에서 검증됨. rowspan 회귀가 더 이상 colspan에 가려지지 않는다.

**남은 후속 항목 (이번 트랙에서 신규 발생한 것 없음, 기존 이월분만):**

1. (기존, v1 out-of-scope) 코드블록 `language` 파싱값이 신택스 하이라이팅에 미사용.
2. (기존, v1 보류) `Grid`에 rowspan 프리미티브가 없어 세로 병합은 여전히 빈 슬롯으로 남음 — `MarkdownTableView` doc comment에 명시돼 있음.
3. (기존, 미검증) iOS/iPadOS 실기 검증 — 시뮬레이터 런타임 다운로드 필요(사용자 사전 동의 사항).
4. (경미, 하네스 위생) `_workspace/14_qa_report.md`와 `_workspace/15_input.md`가 **untracked 상태**로 남아 있다(`git status --porcelain` 확인). 이전 트랙들은 `harness: record …` 커밋으로 산출물을 감사 기록에 남겼으므로, 오케스트레이터가 이 두 파일과 본 리포트를 함께 커밋해 두는 것을 권고한다. 코드 결함은 아님.
