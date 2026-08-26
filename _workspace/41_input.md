# 입력 41 — AppIcon 추가 (문서 모양)

## 배경

사용자 요청: "해당 파일의 아이콘을 문서모양으로 적용해줘". 확인 결과 두 가지 해석이
가능해 질문함 — (a) Files 브라우저에 보이는 `.md` 문서 타입 아이콘, (b) 앱 자체의
AppIcon(홈 화면/독). 사용자가 **(b) AppIcon**을 선택. 이 프로젝트는 `Assets.xcassets`
자체가 없어 지금까지 Xcode 기본(회색 빈 사각형) 아이콘이었음.

## 작업 (오케스트레이터가 직접 수행 — 하네스 서브에이전트 미호출)

Swift 로직 변경이 전혀 없는 순수 애셋/빌드 설정 작업이라 swiftui-app-engineer를
거치지 않고 직접 처리. `project.yml` 변경이 있어 정책대로 짧은 브랜치(`feat/app-icon`)
사용.

### 디자인

`MarkdownTheme.dark`(`MarkdownViewer/Theme/MarkdownTheme.swift`) 팔레트에서 그대로
가져온 색으로, 폴더 모서리가 접힌 종이 문서 아이콘을 코드로(Python/Pillow) 4096px
마스터에서 렌더링 후 각 사이즈로 리샘플링:

- 배경: `background`(#25282B) 근처 세로 그라디언트
- 페이지: 밝은 오프화이트(#ECECEC), 우상단 모서리 접힘(fold) 처리
- 텍스트 줄: 첫 줄(헤딩)은 `sidebarBackground`(#313640) 계열로 굵게, 나머지는
  `secondaryForeground`(#7E8488) 계열로 얇게 — 마크다운 문서의 헤딩+본문을 추상화
- 부드러운 드롭섀도우(가우시안 블러)로 입체감

40×40 등 작은 크기에서도 문서+접힌 모서리 형태가 유지되는지 확인 후 채택.

### 애셋 생성

`MarkdownViewer/Assets.xcassets/AppIcon.appiconset/` — iPhone/iPad/ios-marketing/mac
전체 idiom을 한 카탈로그에 담음(멀티플랫폼 단일 타겟이라 `sources: MarkdownViewer`
디렉터리 전체가 자동으로 잡힘). PNG 28개 + `Contents.json`, 최상위
`Assets.xcassets/Contents.json`도 추가. `ios-marketing`(1024×1024)은 알파 채널
없음(App Store 요구사항) 확인.

### project.yml

```yaml
ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon
```

`base` 설정에 한 줄 추가. `xcodegen generate` 재실행.

## 검증

- 3개 destination(`iPhone 17`, `iPad Pro 13-inch (M5)`, `platform=macOS`) 전부
  `** BUILD SUCCEEDED **`.
- iOS 빌드 산출물: `Info.plist`의 `CFBundleIcons.CFBundlePrimaryIcon.CFBundleIconName
  = AppIcon`, `Assets.car` 생성 확인. `assetutil --info`로 `AppIcon` idiom별
  엔트리(`pad`/스케일 1·2) 실제 컴파일 확인.
- macOS 빌드 산출물: `Contents/Info.plist`의 `CFBundleIconName = AppIcon`,
  `Contents/Resources/AppIcon.icns` + `Assets.car` 생성 확인.
- **iPhone 17 시뮬레이터 홈 화면에서 실제 아이콘 육안 확인** — 재설치 후 스크린샷으로
  새 문서 아이콘이 다른 앱들 사이에서 정상 렌더링됨을 확인(`_workspace/41_screenshots/`).
  macOS는 이 환경의 화면 캡처 제약(이전 QA 라운드들과 동일한 제약)으로 육안 확인은
  못했고, 번들 산출물 검증으로 대체.

## 변경된 파일

| 파일 | 변경 |
|------|------|
| `MarkdownViewer/Assets.xcassets/` | 신규 — `Contents.json` + `AppIcon.appiconset/`(PNG 28개 + `Contents.json`) |
| `project.yml` | `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon` 추가 |
