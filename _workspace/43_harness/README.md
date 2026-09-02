# 43_harness — 워크스페이스 로직 실행 검증 하네스

`_workspace/42_input.md` 작업의 자체 검증용. 앱 타겟의 워크스페이스 모델 파일들을
그대로 컴파일해 스캔/열기/닫기/비영속성/디렉터리 라우팅을 실제로 실행한다.
창(window server) 없이 돌아가므로, GUI 캡처가 불가능한 환경에서도 "행을 누르면 파일이
실제로 열린다"는 핵심 요구사항을 증명할 수 있다.

이 하네스는 앱 타겟에 포함되지 않는다 — `MarkdownViewer/` 밖에 있으므로 xcodegen이
집어가지 않고, 빌드에도 영향이 없다.

## 실행

```bash
# 임시 워크스페이스 픽스처 (Alpha.md, Beta.md, docs/Index.md,
# docs/api/Guide.md, notes/Meeting.md, node_modules/pkg/README.md, plain.txt)
W=$(mktemp -d)/TestWorkspace
mkdir -p "$W/docs/api" "$W/notes" "$W/node_modules/pkg"
printf '# Alpha\n\nFirst file in the workspace root.\n\n## Section A\n\ntext\n' > "$W/Alpha.md"
printf '# Beta\n\nSecond root file.\n' > "$W/Beta.md"
printf '# API Guide\n\nNested two levels deep.\n' > "$W/docs/api/Guide.md"
printf '# Docs Index\n\nNested one level.\n' > "$W/docs/Index.md"
printf '# Meeting Notes\n' > "$W/notes/Meeting.md"
printf '# Should be skipped\n' > "$W/node_modules/pkg/README.md"
printf 'not markdown\n' > "$W/plain.txt"

swiftc -swift-version 6 -target arm64-apple-macos14.0 -parse-as-library \
  MarkdownViewer/Workspace/WorkspaceScanner.swift \
  MarkdownViewer/Workspace/WorkspaceRootAccess.swift \
  MarkdownViewer/Workspace/WorkspaceStore.swift \
  MarkdownViewer/Workspace/DocumentSession.swift \
  MarkdownViewer/Workspace/DirectoryLaunch.swift \
  _workspace/43_harness/main.swift \
  -o /tmp/wsharness
/tmp/wsharness "$W"
```

`DocumentSession.swift` joined the compile on 2026-08-29 when the open-document
state moved out of `WorkspaceStore` into a per-window session
(`_workspace/59_input.md`/`60_app_summary.md`); §2/§3/§5 now drive `session`
where they used to drive `store`. `DirectoryLaunch.swift` joined on 2026-09-01
for the new §6.

**§4는 2026-09-01에 의미가 뒤집혔다** (`_workspace/62_input.md`). 예전에는
"`adopt`가 북마크를 쓰고 새 스토어가 그 폴더를 복원한다"를 검증했는데, 그게 바로
오너가 버그로 신고한 동작이다. 지금은 반대 — `adopt`가 `UserDefaults`에 **아무것도
쓰지 않고**, 새 스토어는 워크스페이스 없이 시작하며, 구버전이 남긴
`workspace.rootBookmark` 키는 해석되지 않고 삭제된다 — 를 검증한다. 어서션을
지우지 않고 뒤집은 이유는, 영속화가 다시 들어오면 조용히 넘어가는 게 아니라 여기서
깨지게 하기 위해서다.

**§4는 2026-09-02에 도메인 2개로 넓어졌다** (`_workspace/67_app_summary.md`).
`UserDefaults.standard`(현재 번들 ID `…MarkdownViewer-macOS`) 외에, xcodegen이
`-macOS`/`-iOS` 접미사를 붙이기 전 옛 빌드가 쓰던 접미사 없는 도메인
`com.markdownviewer.app.MarkdownViewer`에도 실제로 848바이트짜리
`workspace.rootBookmark`가 남아 있었다. §4는 이제 두 도메인 모두에 키를 심고
`purgeLegacyPersistedStateIfNeeded()` **한 번**으로 둘 다 지워지는지, 그리고 그
과정에서 아무것도 adopt 하지 않는지를 검증한다. `-iOS` 도메인은 일부러 쓸지 않는다 —
근거는 `WorkspaceStore.legacyBundleDomain` 주석.

§4가 두 도메인에 레거시 키를 일부러 심었다가 지우므로, 정상 종료 시 남는 키는 없다.
(접미사 없는 도메인의 plist 파일 자체는 남을 수 있으나 키는 비어 있다.)

## 실행 결과

- 2026-08-27: 30/30 PASS — `_workspace/43_app_summary.md`의 "자체 동작 확인" 절.
- 2026-08-29: 32/32 PASS — `DocumentSession` 분리(`_workspace/60_app_summary.md`) 후
  §2에 세션 독립성 어서션 2개 추가.
- 2026-09-01: 40/40 PASS — §4를 비영속 검증으로 뒤집고 §6(디렉터리 라우팅) 추가
  (`_workspace/64_app_summary.md`).
