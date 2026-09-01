# 64_harness — 문서 내 검색 실행 검증 하네스

`_workspace/62_input.md` 작업 3(App 부분)의 자체 검증용. 앱 타겟의
`MarkdownViewer/Search/DocumentSearchState.swift` **원본 파일을 그대로 컴파일**해
검색·이동·카운트·초기화를 실제로 실행한다. 창(window server) 없이 돌아가므로
GUI 없이도 "다음/이전이 실제로 매치를 순환하고, 각 매치가 아웃라인과 같은 heading
앵커를 들고 온다"는 것을 증명할 수 있다.

`_workspace/43_harness/`(워크스페이스 모델)와 같은 성격이지만 실행 방식이 다르다.
`DocumentSearchState`는 `MarkdownViewerCore`를 import 하고, 그건 다시 swift-markdown
과 그 cmark-gfm C 타겟을 끌어온다 — 링크 플래그를 손으로 조립하는 대신 일회용
SwiftPM 패키지를 만들어 `swift run` 에 맡긴다. 그 조립을 `run.sh` 가 한다.

이 하네스는 앱 타겟에 포함되지 않는다 — `MarkdownViewer/` 밖에 있으므로 xcodegen이
집어가지 않고, 빌드에도 영향이 없다.

## 실행

```bash
_workspace/64_harness/run.sh              # 임시 디렉터리에 빌드
_workspace/64_harness/run.sh /tmp/probe   # 빌드 위치 지정(재실행이 빠름)
```

`run.sh`는 실행할 때마다 `MarkdownViewer/Search/DocumentSearchState.swift`를
**복사해서** 넣는다. 하네스가 실제 소스와 어긋날 수 없다는 뜻이다 — 벤더링한
사본이 아니다.

`SearchHarness.swift`가 `main.swift`가 **아닌** 이유: SwiftPM은 `main.swift`라는
이름의 파일을 top-level code로 취급해서 `@main`과 `@MainActor` 전역 변수를 모두
거부한다.

## 픽스처

문서는 `SearchHarness.swift` 안에 문자열로 박아 두었다. 어서션 옆에서 라인 번호와
heading index를 눈으로 대조할 수 있어야 하기 때문. heading index는
0 = "Alpha Guide", 1 = "Installation", 2 = "Usage", 3 = "Notes"이고,
`swift` 대소문자 무시 매치는 7건(첫 heading 이전 1 + Alpha 문단 3 + 코드펜스 1 +
Usage 문단 1 + 표 1)이다. "Notes" 섹션에는 매치가 없어서, 랩어라운드가 문서의
마지막 heading이 아니라 heading 2에 착지하는 것이 정상이다.

## 커버하는 것

| 절 | 내용 |
|----|------|
| 1 | 바가 닫혀 있으면 `recompute`가 no-op이고 하이라이트 쿼리도 비어 있음 |
| 2 | 열기 → 대소문자 무시 매치 7건, `1 / 7`, 첫 매치의 `headingIndex == nil`, 스니펫이 소스 라인 |
| 3 | 매치별 앵커 `[nil, 0, 0, 0, 1, 2, 2]`, 다음/이전, 양방향 랩어라운드, `scrollRequest` 증가 |
| 4 | 코드펜스 안 `#`가 heading으로 세지지 않음 — Usage 매치가 3이 아니라 2를 앵커로 씀 |
| 5 | 표 셀·펜스 코드 라인도 검색 대상 |
| 6 | 매치 없음 → `No results`, 이동 시도해도 `scrollRequest` 불변; 빈 쿼리 → 카운트 없음 |
| 7 | Core의 `caseSensitive` 기본값이 false라는 전제 자체를 어서션 |
| 8 | 닫으면 매치·하이라이트가 사라지고 쿼리는 남음(다음 ⌘F용) |
| 9 | 창 두 개가 서로의 쿼리·현재 위치에 영향 없음 |

## 실행 결과

- 2026-09-01: 39/39 PASS — `_workspace/64_app_summary.md`의 "자체 동작 확인" 절.
