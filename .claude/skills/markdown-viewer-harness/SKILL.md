---
name: markdown-viewer-harness
description: "markdown-viewer(Swift 크로스플랫폼 마크다운 뷰어) 프로젝트에서 기능 구현/수정 작업을 조율하는 오케스트레이터. MarkdownViewerCore(파싱/렌더러 로직)나 MarkdownViewer 앱 타겟(SwiftUI 뷰) 관련 요청 — 예: '렌더러 구현해줘', '아웃라인 기능 추가', 'ContentView에 ~ 추가', 'Core에 ~ 로직 추가' — 뿐 아니라, 이전 구현의 수정/보완/재실행/업데이트/개선 요청에도 반드시 이 스킬을 사용한다. 단순 질문(코드 설명, 파일 위치 확인, 개념 질문)에는 트리거하지 않고 직접 답한다."
---

# Markdown Viewer Harness — 오케스트레이터

## 실행 모드: 서브 에이전트

**환경 제약**: 이 세션에는 `TeamCreate`/`TaskCreate` 도구가 없다(ToolSearch로 확인됨). 에이전트 팀 모드가 기본값이지만, 이 환경에서는 도구 자체가 없어 서브 에이전트 모드로 강제된다. `Agent` 도구로 각 에이전트를 직접 호출하고, `_workspace/` 파일 + 반환값으로 결과를 전달한다. (다른 환경에서 TeamCreate를 쓸 수 있게 되면 팀 모드로 전환을 고려한다.)

## 에이전트 구성

| 에이전트 | subagent_type | 역할 | 스킬 | 출력 |
|---------|--------------|------|------|------|
| swift-core-engineer | swift-core-engineer | MarkdownViewerCore 로직 구현/수정 | swift-markdown-core | `_workspace/{n}_core_summary.md` + 실제 소스 |
| swiftui-app-engineer | swiftui-app-engineer | MarkdownViewer 앱 타겟 구현/수정 | swiftui-multiplatform-view | `_workspace/{n}_app_summary.md` + 실제 소스 |
| swift-boundary-qa | swift-boundary-qa | 경계면/빌드 검증 | swift-boundary-qa | `_workspace/{n}_qa_report.md` |

세 에이전트를 모두 항상 호출하지 않는다 — Phase 1에서 요청 범위를 판단해 필요한 에이전트만 호출한다 (예: 순수 UI 텍스트 수정이면 App만, 새 파싱 기능이면 Core→App→QA).

## 워크플로우

### Phase 0: 컨텍스트 확인 (후속 작업 지원)
1. `_workspace/` 존재 여부 확인
2. 판단:
   - 미존재 → 초기 실행, Phase 1로
   - 존재 + 사용자가 특정 부분 수정 요청 → 부분 재실행, 해당 에이전트만 재호출하며 이전 산출물 경로를 프롬프트에 포함
   - 존재 + 새로운 기능 요청 → 새 실행, 기존 `_workspace/`를 `_workspace_{YYYYMMDD_HHMMSS}/`로 이동 후 새 `_workspace/` 생성

### Phase 1: 요청 분석 및 범위 판단
1. 사용자 요청이 Core(파싱/렌더링 로직), App(SwiftUI 뷰), 또는 둘 다에 해당하는지 판단
2. 필요한 에이전트 목록 확정 (Core만 / App만 / Core→App / Core→App→QA)
3. `_workspace/00_input.md`에 원본 요청과 판단 근거 기록

### Phase 2: Core 작업 (필요한 경우)
Core 변경이 필요하면 먼저 실행한다 — App이 Core의 public API에 의존하는 파이프라인 구조이기 때문이다(Core가 상류).

```
Agent(
  subagent_type: "swift-core-engineer",
  model: "opus",
  prompt: "{사용자 요청 중 Core 관련 부분} + _workspace/00_input.md 참고 + 산출물을 _workspace/01_core_summary.md에 저장",
  run_in_background: true
)
```

결과(반환값 + `_workspace/01_core_summary.md`)를 확인한다. Core 빌드 실패가 보고되면 App 단계로 넘어가지 않고 사용자에게 보고한다.

### Phase 3: App 작업 (필요한 경우)
```
Agent(
  subagent_type: "swiftui-app-engineer",
  model: "opus",
  prompt: "{사용자 요청 중 App 관련 부분} + (Core를 거쳤다면) _workspace/01_core_summary.md의 Public API 변경 사항 포함 + 산출물을 _workspace/02_app_summary.md에 저장",
  run_in_background: true
)
```

Core 단계를 거치지 않았다면(App만 필요한 요청) 이 Phase가 사실상 첫 실행이다 — 파일 번호는 실제 실행 순서에 맞춘다.

### Phase 4: QA 검증
Core 또는 App 소스가 하나라도 변경됐으면 QA를 실행한다. 사소한 텍스트/문서 수정만 있었다면 생략 가능.

```
Agent(
  subagent_type: "swift-boundary-qa",
  model: "opus",
  prompt: "_workspace/의 core/app summary와 실제 소스 트리를 대조 검증하고 _workspace/{n}_qa_report.md에 보고서 작성",
  run_in_background: true
)
```

QA 리포트에 "실패" 항목이 있으면 해당 에이전트를 재호출해 수정한다(무한 루프 방지: 같은 항목에 대해 최대 2회 재시도, 재실패 시 사용자에게 보고하고 진행).

### Phase 5: 정리 및 보고
1. `_workspace/` 보존 (삭제하지 않음 — 감사 추적용)
2. 사용자에게 요약 보고: 무엇을 바꿨는지, QA 결과, 미검증/실패 항목이 있다면 명시
3. 소스 변경이 있었다면 `CLAUDE.md`의 "What's not built yet" 등 관련 서술이 최신 상태인지 확인하고 필요 시 갱신 제안

## 데이터 흐름

```
[오케스트레이터]
   ├─ Phase 2: Agent(swift-core-engineer) → _workspace/01_core_summary.md
   ├─ Phase 3: Agent(swiftui-app-engineer, reads 01_core_summary.md) → _workspace/02_app_summary.md
   ├─ Phase 4: Agent(swift-boundary-qa, reads 01/02) → _workspace/03_qa_report.md
   └─ Phase 5: 리포트 읽고 사용자에게 요약
```

## 에러 핸들링

| 상황 | 전략 |
|------|------|
| Core 에이전트가 빌드 실패 보고 | App 단계로 진행하지 않고 사용자에게 보고, 1회 재시도 |
| App 에이전트가 Core API 불일치 보고 | Core 에이전트를 필요한 API 스펙과 함께 재호출 |
| QA가 실패 항목 발견 | 해당 에이전트 재호출 (최대 2회), 재실패 시 미해결로 보고 |
| 에이전트 타임아웃 | 현재까지의 부분 산출물로 다음 Phase 진행, 보고서에 명시 |
| 환경 제약(Xcode 없음)으로 검증 불가 | "실패"가 아닌 "미검증"으로 사용자에게 명확히 전달 |

## 테스트 시나리오

### 정상 흐름
1. 사용자: "OutlineItem에 문서 내 링크 목록도 담아줘" (Core 변경 필요, App도 사이드바에 표시해야 함)
2. Phase 1: Core+App 모두 필요하다고 판단
3. Phase 2: swift-core-engineer가 신규 타입에 링크 추출 로직 추가, `swift build` 통과, `01_core_summary.md` 작성
4. Phase 3: swiftui-app-engineer가 `01_core_summary.md`를 읽고 `ContentView`에 링크 목록 UI 추가, `02_app_summary.md` 작성
5. Phase 4: swift-boundary-qa가 신규 타입 필드명과 App의 접근 코드를 대조, 통과 보고
6. Phase 5: 사용자에게 변경 요약 + QA 통과 보고

### 에러 흐름
1. 사용자: "코드 블록 렌더링 추가해줘"
2. Phase 2에서 swift-core-engineer가 `MarkupWalker` 기반 렌더러 초안을 만들었으나 `swift build` 실패 보고
3. 오케스트레이터가 에러 원문을 확인하고 swift-core-engineer를 1회 재호출(에러 컨텍스트 포함)
4. 재실패 시 App 단계를 진행하지 않고, 사용자에게 실패 원문과 함께 "Core 빌드 실패로 App/QA 단계 보류" 보고
