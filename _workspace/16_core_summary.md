# Core 요약: F-1/F-2 후속 정리 (2026-08-23)

`_workspace/15_input.md`의 F-1(rowspan doc comment 정정), F-2(`testTableCellSpans` 강화) 두 항목 반영. **동작 변경 없음** — public API 시그니처 무변경, 문서 주석 1건 + 테스트 단언 1건만 변경.

## Public API 변경

**없음.** `RenderTableCell`의 저장 프로퍼티/이니셜라이저 시그니처는 그대로다:

```swift
public struct RenderTableCell: Equatable, Hashable, Sendable {
    public let inlines: [RenderInline]
    public let colspan: UInt
    public let rowspan: UInt
    public init(inlines: [RenderInline], colspan: UInt = 1, rowspan: UInt = 1)
}
```

변경된 것은 `rowspan`에 붙은 doc comment의 **문구**뿐이다.

### F-1 — `Sources/MarkdownViewerCore/RenderTree.swift` (rowspan 주석, 약 101행)

```diff
-    /// Rows this cell spans. `1` is a normal cell; `0` means the cell is
-    /// covered by a cell in a row above and should not be rendered.
+    /// Rows this cell spans. `1` is a normal cell; `0` means the cell is covered
+    /// by a cell in a row above. Its content is not drawn (the covering cell owns
+    /// it), but its column position must still be reserved — renderers that assign
+    /// columns by position will shift every following cell if they drop it.
     public let rowspan: UInt
```

`colspan` 주석(약 98-99행)은 지시대로 **손대지 않았다** — colspan 0은 실제로 완전히 스킵하는 게 맞으므로 현행 서술이 정확하다.

### F-2 — `Tests/MarkdownViewerCoreTests/RenderTreeTests.swift` (`testTableCellSpans`)

```diff
-        // A spanning cell reports colspan/rowspan > 1; the cells it covers report 0.
-        let spans = rows.map { row in row.map { ($0.colspan, $0.rowspan) } }
-        XCTAssertTrue(
-            spans.flatMap { $0 }.contains { $0.0 > 1 || $0.1 > 1 },
-            "expected at least one spanning cell, got \(spans)"
-        )
+        // A spanning cell reports colspan/rowspan > 1; the cells it covers report 0.
+        // Pinned exactly (not an `||` "at least one spanner" check) so a regression in
+        // either axis fails on its own — `^` rowspan support breaking must not be masked
+        // by colspan still working. Row 0 col 0 is the `wide` cell spanning 2 columns and
+        // 2 rows; row 0 col 1 is colspan-covered; row 1 col 0 is rowspan-covered.
+        XCTAssertEqual(rows.map { row in row.map(\.colspan) }, [[2, 0, 1], [1, 1, 1]])
+        XCTAssertEqual(rows.map { row in row.map(\.rowspan) }, [[2, 1, 1], [0, 1, 1]])
```

fixture 마크다운(`wide ||` + `^`)은 그대로 유지했다.

## 변수명 확인 결과 (제안 vs 실제)

`15_input.md`가 "`spans`/`rows`가 실제로 어떻게 선언돼 있는지 확인하라"고 지시한 부분:

- **`rows`** — 실제 코드에 존재하며 QA 제안과 동일. `guard case let .table(_, _, _, rows) = MarkdownRenderer.render(markdown).first`로 구조분해된 바인딩이다. 제안 스니펫을 그대로 쓸 수 있었다.
- **`spans`** — 실제로는 `let spans = rows.map { row in row.map { ($0.colspan, $0.rowspan) } }`라는 **튜플 배열 지역 변수**였고, 오직 옛 `XCTAssertTrue`의 피연산자로만 쓰였다. 새 단언이 `rows`에서 직접 두 축을 뽑으므로 이 변수는 미사용이 되어 **삭제**했다(남겨두면 unused-variable 경고).

즉 제안 스니펫과 실제 파일 사이에 **이름 충돌은 없었고**, `spans` 지역 변수를 제거해야 한다는 점만 추가 조치였다.

## 실측 재확인 (제안값 맹신하지 않음)

지시대로 QA 제안값을 그대로 믿지 않고, 단언을 넣기 **전에** 같은 fixture로 실제 값을 프로브했다. `testTableCellSpans` 본문을 일시적으로 `XCTFail("PROBE colspan=… rowspan=…")`로 바꿔 실행:

```
RenderTreeTests.swift:149: error: -[MarkdownViewerCoreTests.RenderTreeTests testTableCellSpans] : failed -
PROBE colspan=[[2, 0, 1], [1, 1, 1]] rowspan=[[2, 1, 1], [0, 1, 1]]
```

**실측값이 `15_input.md`의 제안값과 정확히 일치**했다 (colspan `[[2, 0, 1], [1, 1, 1]]`, rowspan `[[2, 1, 1], [0, 1, 1]]`). 프로브는 확인 후 되돌리고 최종 `XCTAssertEqual` 2줄로 교체했다.

## 빌드/테스트 결과

두 명령 모두 이 머신(full Xcode 26.6)에서 **정상 실행되고 통과**했다. 환경 제약으로 인한 스킵/미실행 없음.

```
swift build --package-path MarkdownViewerCore
→ Build complete! (0.45s)

swift test --package-path MarkdownViewerCore
→ Executed 46 tests, with 0 failures (0 unexpected)
   (내역: 33 + 7 + 6 = 46, 스위트별 집계)
```

기존 46개 테스트 전부 그린이며, 강화된 `testTableCellSpans`도 그 안에 포함되어 통과한다. 테스트 개수는 46개로 **변동 없음**(새 테스트 추가가 아니라 기존 테스트의 단언을 강화한 것이므로).

## App이 알아야 할 점

- **소비 코드 수정 불필요.** public API가 바뀌지 않았으므로 `MarkdownViewer/` 쪽 재작업은 없다. `MarkdownTableView`는 `dd1bc39`에서 이미 올바른 동작(rowspan==0 자리를 빈 Grid 슬롯으로 유지)으로 고쳐졌고, 이번 변경은 그 동작을 Core 문서에 뒤늦게 반영한 것뿐이다.
- **계약 명문화**: `rowspan == 0`은 "렌더 스킵"이 아니라 **"내용은 안 그리되 컬럼 자리는 반드시 차지"**다. 앞으로 테이블 렌더러를 만지는 쪽은 이 doc comment를 기준으로 삼으면 된다. 반면 `colspan == 0`은 여전히 완전 스킵이 정답이며, 두 축이 서로 다르게 취급된다는 점이 이번 정리의 핵심이다.
- **회귀 방어**: 이제 `^` 문법(rowspan) 지원이 깨지면 `testTableCellSpans`가 rowspan 축 단독으로 실패한다. 이전 `||` 조건에서는 colspan만 살아 있어도 그린이라 rowspan 회귀가 조용히 통과했다.
