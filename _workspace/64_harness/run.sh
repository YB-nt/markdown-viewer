#!/bin/bash
# Runs the find-in-document harness against the app's real `DocumentSearchState`.
#
# Unlike `_workspace/43_harness/`, this one cannot be a bare `swiftc` invocation:
# `DocumentSearchState.swift` imports `MarkdownViewerCore`, which in turn pulls in
# swift-markdown and its cmark-gfm C targets. Assembling those link flags by hand
# is exactly the kind of thing SwiftPM exists to do, so the script builds a
# throwaway package instead — with the app's real source file *copied in at run
# time*, never vendored, so the harness can never drift from what ships.
#
# Usage: _workspace/64_harness/run.sh [build-dir]
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
BUILD="${1:-$(mktemp -d)}/SearchProbe"

mkdir -p "$BUILD/Sources/SearchProbe"
cp "$REPO/MarkdownViewer/Search/DocumentSearchState.swift" "$BUILD/Sources/SearchProbe/"
# Not named `main.swift` on either side: SwiftPM treats a file with that name as
# top-level code, which rejects both `@main` and the `@MainActor` globals below.
cp "$REPO/_workspace/64_harness/SearchHarness.swift" "$BUILD/Sources/SearchProbe/"

cat > "$BUILD/Package.swift" <<EOF
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SearchProbe",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "$REPO/MarkdownViewerCore")],
    targets: [
        .executableTarget(
            name: "SearchProbe",
            dependencies: [.product(name: "MarkdownViewerCore", package: "MarkdownViewerCore")]
        )
    ],
    swiftLanguageModes: [.v6]
)
EOF

swift run --package-path "$BUILD" SearchProbe
