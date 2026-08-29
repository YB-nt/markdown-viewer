# 43_harness — 워크스페이스 로직 실행 검증 하네스

`_workspace/42_input.md` 작업의 자체 검증용. 앱 타겟의 워크스페이스 모델 3개 파일을
그대로 컴파일해 스캔/열기/닫기/북마크 왕복을 실제로 실행한다. 창(window server) 없이
돌아가므로, GUI 캡처가 불가능한 환경에서도 "행을 누르면 파일이 실제로 열린다"는
핵심 요구사항을 증명할 수 있다.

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
  _workspace/43_harness/main.swift \
  -o /tmp/wsharness
/tmp/wsharness "$W"
```

`DocumentSession.swift` joined the compile on 2026-08-29 when the open-document
state moved out of `WorkspaceStore` into a per-window session
(`_workspace/59_input.md`/`60_app_summary.md`); §2/§3/§5 now drive `session`
where they used to drive `store`.

`UserDefaults.standard`를 실제로 쓰므로(§4 북마크 왕복) 실행 후
`defaults delete <harness domain> workspace.rootBookmark`가 필요할 수 있다 — 다만
§5가 마지막에 `closeWorkspace()`로 키를 지우므로 정상 종료 시에는 남지 않는다.

## 실행 결과

- 2026-08-27: 30/30 PASS — `_workspace/43_app_summary.md`의 "자체 동작 확인" 절.
- 2026-08-29: 32/32 PASS — `DocumentSession` 분리(`_workspace/60_app_summary.md`) 후
  §2에 세션 독립성 어서션 2개 추가.
