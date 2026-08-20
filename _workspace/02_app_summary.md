# 02_app_summary.md — 트랙 C (App-독립)

담당: swiftui-app-engineer / 범위: SPEC §3.2(테마 상수), §5(Files 탭 스텁), PLAN 5.2(iPhone 컴팩트 폭 확인)

## 소비한 Core API

- `MarkdownOutline.extract(from:)` → `[OutlineItem]`, `OutlineItem.title` / `.level` — **기존 호출부 그대로 유지**. 시그니처 변경 없음.
- Core 소스는 한 줄도 건드리지 않았고, 새 Core API를 요구하지도 않는다. 트랙 A(`RenderBlock`)·트랙 B(`OutlineItem.children`) 어느 것도 참조하지 않으므로 두 트랙과 파일 충돌이 없다.
- `import Markdown`(swift-markdown 직접) 사용 없음 — 레이어 분리 유지.

## 변경된 파일

| 파일 | 상태 | 내용 |
|---|---|---|
| `MarkdownViewer/Theme/MarkdownTheme.swift` | 신규 | `MarkdownTheme` struct(8개 `Color` 필드) + `static let dark` 단일 상수 |
| `MarkdownViewer/Theme/Color+Hex.swift` | 신규 | `Color.init(hex: UInt32)` — `0xRRGGBB` → 불투명 sRGB |
| `MarkdownViewer/RecentDocumentsStore.swift` | 신규 | `RecentDocument` 모델 + `RecentDocumentsStore`(UserDefaults에 URL bookmark `[Data]` 저장) |
| `MarkdownViewer/Views/ContentView.swift` | 수정 | 사이드바에 `SidebarTab` Picker(segmented) 추가, Files/Outline 분기 |

### 3.4 — MarkdownTheme

- 필드 8개(`background`, `sidebarBackground`, `foreground`, `secondaryForeground`, `divider`, `blockquoteBorder`, `codeBackground`, `codeForeground`)에 SPEC §3.2 표의 hex 값을 **그대로** 넣었다: `#25282B` / `#313640` / `#D0D0D0` / `#7E8488` / `#3D424D` / `#30353B` / `#313640` / `#D0D0D0`.
- **환경 주입 없음**: `EnvironmentKey`도 `@Environment` 확장도 만들지 않았다. 소비자는 `MarkdownTheme.dark`를 직접 참조한다 — 스위칭 지점 자체를 만들지 않기 위한 SPEC의 의도적 결정이라 주석으로 근거를 남겼다.
- **`ContentView`에 적용하지 않았다** (지시대로). 아직 소비자가 없으므로 이번 트랙은 타입 정의 + 컴파일 확인까지다. 실제 소비는 트랙 D(렌더러)가 담당.
- `blockquoteBorder`가 배경보다 RGB 11 정도만 밝은 "거의 안 보이는 구분선"이라는 점을 doc comment에 명시해, 나중에 accent color로 잘못 바뀌는 것을 막았다.

### 5.1 — Files 탭 스텁

- `RecentDocumentsStore`는 `@MainActor final class ... ObservableObject`, `static let shared`로 문서 창들이 같은 목록을 본다. `record(_:)` / `remove(_:)` / `clear()` / `reload()` 제공, 최대 20개.
- 저장 형식은 `UserDefaults`의 `[Data]`(URL bookmark 배열), 키 `RecentDocumentBookmarks`. `reload()`가 resolve 실패 항목은 버리고 stale 북마크는 갱신 후 재저장한다.
- 북마크 생성/해석은 macOS에서 `.withSecurityScope`를 먼저 시도하고 실패 시 plain으로 폴백한다 — 현재 이 타겟에 엔타이틀먼트가 없어(비샌드박스) plain 경로가 실제로 쓰인다. **여기가 이번 변경에서 유일한 `#if os(...)`이고, 보안 스코프 북마크가 macOS 전용 API라는 진짜 플랫폼 분기라 정당하다.**
- `ContentView`는 `@Environment(\.documentConfiguration)?.fileURL`(iOS 17 / macOS 14+)로 현재 연 문서 URL을 얻어 `.onAppear`에서 recents에 기록한다 — 덕분에 스텁이 죽은 목록이 아니라 실제로 채워진다.
- 사이드바 상단 `Picker` + `.pickerStyle(.segmented)` + `.labelsHidden()`, 아래 `Divider()`, 그 아래 탭별 콘텐츠. 기본 선택은 `.outline`(기존 동작 보존).
- 목록이 비면 "No recent documents" 빈 상태를 보여준다.
- **디렉토리 브라우징/파일 트리는 구현하지 않았다** — 범위 밖 명시.

## xcodegen 재생성 여부

- `project.yml`은 `sources: - path: MarkdownViewer`로 **디렉토리 전체를 스캔**하는 방식이라 신규 파일 3개를 위해 `project.yml`을 수정할 필요가 없었다. `project.yml` 변경 없음.
- `xcodegen generate` 실행함 — 신규 `MarkdownViewer/Theme/` 그룹 포함해 재생성 완료.

## 빌드 검증

```
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' build
→ ** BUILD SUCCEEDED **  (exit 0)
```

- Xcode 26.6 / macOS SDK 26.5, `SWIFT_VERSION 6.0` 설정 하에서 통과.
- 신규·수정 파일에 대한 warning 0건 (특히 Swift 6 동시성 관련 경고 없음).

## 5.2 — iPhone 컴팩트 폭: **미검증 (코드 리뷰 수준)**

**실기기/시뮬레이터로 확인하지 않았다.** 이 환경에 iOS 26.5 시뮬레이터 런타임이 설치돼 있지 않아 `MarkdownViewer_iOS` 스킴 빌드/실행 자체가 불가능하다(CLAUDE.md Environment). 따라서 아래는 전부 **코드 리뷰 근거**이지 실행 검증 결과가 아니다.

자동 collapse를 깨뜨릴 수 있는 설정이 들어가지 않았음을 확인:

- `NavigationSplitView`는 2-column(sidebar + detail) 기본 형태 그대로. `columnVisibility:` 바인딩 없음, `preferredCompactColumn:` 없음, `.navigationSplitViewStyle(...)` 없음, `.navigationSplitViewColumnWidth(...)` 없음 → 컴팩트 폭에서 표준 스택 collapse 동작을 그대로 받는다.
- 추가한 `Picker`/`VStack`/`Divider`는 사이드바 **내부** 콘텐츠이고 split view의 컬럼 구성에 관여하지 않는다.
- `#if os(macOS)`는 `RecentDocumentsStore`의 북마크 옵션에만 있고 뷰 계층에는 없다 — 레이아웃이 플랫폼별로 갈리지 않는다.

**단, 리뷰 중 발견한 기존 문제 1건 (이번 트랙에서 고치지 않음):**

사이드바의 두 `List` 어디에도 selection 바인딩이나 `NavigationLink`가 없다. 컴팩트 폭(iPhone)에서 `NavigationSplitView`는 사이드바 컬럼을 스택 루트로 보여주고 **selection이 발생해야** detail을 push하므로, 현재 코드 그대로면 iPhone에서 렌더링된 문서(detail pane)에 도달할 수 없다. 이건 이번 변경이 만든 회귀가 아니라 기존 `ContentView`부터 있던 구멍이고, 아웃라인 선택/점프는 **트랙 E(4.1 아웃라인 UX)의 스코프**라 손대지 않았다. 트랙 E에서 selection 바인딩을 넣을 때 이 문제가 함께 해소되어야 한다.

## 머지 순서 유의사항 (→ 오케스트레이터)

- 이 브랜치는 `MarkdownViewer/Views/ContentView.swift`를 수정한다. **트랙 E(4.1 아웃라인 UX)도 같은 파일의 같은 사이드바 영역을 건드릴 예정**(PLAN/SPEC 명시)이므로, 트랙 C가 먼저 머지된 뒤 트랙 E가 시작되도록 순서를 잡아야 텍스트 충돌을 피한다.
- 트랙 E 담당자에게 전달할 사항: (1) 아웃라인 `List`는 이제 `ContentView.outlineList` 계산 프로퍼티로 분리돼 있고 `sidebarTab == .outline`일 때만 렌더된다, (2) 위에 적은 "compact 폭에서 detail 도달 불가" 문제를 selection 바인딩으로 함께 해결해야 한다.
- 트랙 A/B(Core)와는 파일이 전혀 겹치지 않으므로 머지 순서 제약 없음.
