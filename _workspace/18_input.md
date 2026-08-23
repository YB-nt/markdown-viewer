# 입력: iOS Simulator 런타임 설치 후 iOS/iPadOS 실기 검증 (2026-08-23)

## 배경

`CLAUDE.md`/`PLAN.md` 6.4에 "iOS(iPhone/iPad)는 시뮬레이터 런타임 미설치로 미검증 — macOS 한정 확인"으로 남아 있던 항목. 사용자 요청으로 iOS 26.5 Simulator 런타임을 설치했다 (`xcodebuild -downloadPlatform iOS`, 8.52GB, 설치 완료 확인됨 — `xcrun simctl list runtimes` → `iOS 26.5 (26.5 - 23F77)`).

오케스트레이터가 이미 확인한 것:
- `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPhone 17' build` → **BUILD SUCCEEDED**
- `xcodebuild -scheme MarkdownViewer_iOS -destination 'platform=iOS Simulator,name=iPad Pro 13-inch (M5)' build` → **BUILD SUCCEEDED**

**주의**: `CLAUDE.md`의 Commands 섹션이 예시로 드는 디바이스명(`iPhone 16`, `iPad Pro 13-inch (M4)`)은 이 머신의 현재 Xcode 26.6 기본 디바이스 세트에 없다 (`xcrun simctl list devices available` 확인 결과 `iPhone 17`/`iPhone 17 Pro`/`iPad Pro 13-inch (M5)` 등 M5/17세대만 있음). 검증 시 실제 존재하는 디바이스명을 써야 하고, 문서 갱신 시 이 불일치도 같이 바로잡아야 한다.

## 요청

빌드 성공을 넘어서, PLAN.md 6.4가 원래 요구한 **실기(시뮬레이터) 실행 + `ref/img/ref1~3.png`와의 육안 비교**를 iOS/iPadOS에서 수행해라.

1. `xcrun simctl boot`로 iPhone 17(컴팩트 폭 대표)과 iPad Pro 13-inch (M5, regular 폭 대표) 둘 다 부팅.
2. 위에서 빌드한 `.app`을 각 시뮬레이터에 설치(`xcrun simctl install`)하고 실행(`xcrun simctl launch`).
3. `MarkdownFile`은 `DocumentGroup(viewing: MarkdownFile.self)` 기반이라 문서를 열어야 렌더링을 볼 수 있다 — 적당한 테스트 마크다운 파일(헤딩 중첩, 표, rowspan/colspan, 코드블록, 리스트 포함 — Core 테스트 fixture나 이전 트랙 QA가 쓴 문서를 참고해도 됨)을 시뮬레이터에 넣어 열어라. 방법은 네 재량(예: `xcrun simctl openurl`로 파일 URL 열기, 또는 Files 앱 경유 등 — iOS 시뮬레이터에서 커스텀 문서를 여는 가장 안정적인 방법을 판단해서 선택).
4. `xcrun simctl io <device> screenshot`으로 스크린샷 확보.
5. 확인할 것 (PLAN.md 6.4의 원래 요구사항):
   - `ref1.png`(다크 렌더링 팔레트) 대비 실제 렌더링 색상/스타일 일치 여부
   - `ref2.png`(접이식 아웃라인) 대비 사이드바 트리 UI
   - `ref3.png`(Files/Outline 두 탭, 좌우 2단 레이아웃) 대비 — 특히 **iPhone 컴팩트 폭에서 `NavigationSplitView`가 스택으로 collapse되는지, 아웃라인 선택 시 detail로 실제로 push되는지**(트랙 E QA가 macOS에서만 이 경로를 접근성 API로 확인했고 "iPhone 컴팩트 폭 실기 미검증"이라고 명시적으로 남겨둔 부분 — `_workspace/11_qa_report_trackE.md` 참고)
   - iPad(regular 폭)에서 2단 레이아웃이 macOS와 동등하게 나오는지
6. `#if os(...)` 분기가 렌더러/아웃라인 코드에 없다는 기존 판단(CLAUDE.md)이 실제로 문제없음을 의미하는지, 아니면 iOS 전용 회귀(터치 vs 클릭 상호작용 차이, 시스템 폰트/여백 차이 등)가 있는지 실측으로 판단해라.

## 범위

- **소스 변경 없음** — 순수 실기 검증. 문제를 발견하면 코드를 고치지 말고 정확히 보고해라(오케스트레이터가 그 다음 Core/App 에이전트를 판단해서 호출한다).
- 격리 불필요(코드 변경이 없으므로) — 메인 워킹트리에서 그대로 작업.

## 산출물

`_workspace/19_qa_report_ios.md`에 저장: 부팅/설치/실행 로그, 스크린샷 저장 경로, ref1~3 대비 항목별 PASS/FAIL/관찰, 발견된 문제(있다면). 스크린샷은 `_workspace/` 아래 적절한 하위 경로에 실제 파일로 저장해서 나중에 참조 가능하게 해라.

작업 후, 문제가 없다면 `CLAUDE.md`의 "iOS/iPadOS is unverified" 문구와 `PLAN.md` 6.4 체크박스 설명, 그리고 Commands 섹션의 존재하지 않는 디바이스명(`iPhone 16`→`iPhone 17`, `iPad Pro 13-inch (M4)`→`iPad Pro 13-inch (M5)`)을 갱신할 것을 오케스트레이터에게 제안해라 (직접 고쳐도 되고, doc-only라 trunk 정책상 브랜치 없이 바로 커밋 가능 — CLAUDE.md "Git workflow" 참고).
