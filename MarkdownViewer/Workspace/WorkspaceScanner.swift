import Foundation

/// One markdown file found under the workspace root.
struct WorkspaceFile: Identifiable, Hashable {
    /// The file's URL, which is also its identity everywhere in the workspace —
    /// the open-document list, the active selection, and the sidebar rows all
    /// key off this same value so none of them can drift out of step.
    let id: URL
    /// `"README.md"`.
    let name: String
    /// The file's parent directory relative to the workspace root — `""` for a
    /// file sitting directly in the root, `"docs/api"` for a nested one. Shown as
    /// a dimmed caption under the name so a recursive scan does not turn into a
    /// flat list of eight files all called `README.md`.
    let relativeDirectory: String

    var url: URL { id }
}

/// Finds the markdown files under a workspace root.
///
/// ## Why the scan recurses
///
/// A top-level-only scan was the cheaper option and was rejected: the folders
/// people actually point a markdown viewer at — a repo, a notes vault, a docs
/// tree — keep almost nothing at the top level, so a non-recursive scan would
/// show an empty or near-empty list for the common case and look broken. That is
/// the same failure shape as the Files tab removed on 2026-08-26: a list that
/// does not show you what you came for.
///
/// The cost of recursing is bounded rather than open-ended:
///
/// * `maxDepth` stops a runaway descent into deeply nested trees.
/// * `excludedDirectories` skips the build/vendor directories that hold
///   thousands of vendored `README.md`s nobody opened the app to read.
/// * `maxFiles` caps the result so an accidental pick of `~` or `/` degrades
///   into a truncated list instead of a hang.
enum WorkspaceScanner {
    /// Extensions treated as markdown. `MarkdownFile.readableContentTypes` opens
    /// `.md` by filename extension and falls back to `.plainText`, so both of
    /// these are things the renderer already handles.
    static let markdownExtensions: Set<String> = ["md", "markdown"]

    /// Directory levels below the root to descend. 6 clears every real docs tree
    /// the author could think of while still terminating on a pathological one.
    static let maxDepth = 6

    /// Result cap. Reached only by pointing the picker at something enormous;
    /// `WorkspaceStore` reports the truncation rather than pretending the list is
    /// complete.
    static let maxFiles = 2000

    /// Skipped wholesale, subtree and all. These are directories whose markdown
    /// belongs to someone else's package, not to the workspace the user picked.
    static let excludedDirectories: Set<String> = [
        ".git", ".svn", ".hg",
        "node_modules", "Pods", "Carthage", "vendor",
        ".build", "build", "DerivedData", ".swiftpm",
        ".venv", "venv", "__pycache__",
    ]

    struct Result {
        var files: [WorkspaceFile]
        /// True when `maxFiles` cut the walk short.
        var isTruncated: Bool
    }

    static func scan(root: URL) -> Result {
        let manager = FileManager.default
        guard let walker = manager.enumerator(
            at: root,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants]
        ) else {
            return Result(files: [], isTruncated: false)
        }

        // The root's own path, resolved, so that relative paths are computed
        // against the same spelling the enumerator hands back — a bookmark can
        // resolve to `/private/var/...` where the picker showed `/var/...`, and
        // a plain string prefix drop would then produce a leading `/` on every
        // caption.
        let rootPath = root.resolvingSymlinksInPath().standardizedFileURL.path
        var files: [WorkspaceFile] = []
        var isTruncated = false

        while let url = walker.nextObject() as? URL {
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory ?? false

            if isDirectory {
                if excludedDirectories.contains(url.lastPathComponent) || walker.level >= maxDepth {
                    walker.skipDescendants()
                }
                continue
            }

            guard markdownExtensions.contains(url.pathExtension.lowercased()) else { continue }

            guard files.count < maxFiles else {
                isTruncated = true
                break
            }

            files.append(
                WorkspaceFile(
                    id: url,
                    name: url.lastPathComponent,
                    relativeDirectory: relativeDirectory(of: url, underRootPath: rootPath)
                )
            )
        }

        files.sort { lhs, rhs in
            // Root-level files first (an empty directory string sorts before any
            // non-empty one), then alphabetically by folder, then by name.
            if lhs.relativeDirectory != rhs.relativeDirectory {
                return lhs.relativeDirectory.localizedStandardCompare(rhs.relativeDirectory) == .orderedAscending
            }
            return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
        }

        return Result(files: files, isTruncated: isTruncated)
    }

    private static func relativeDirectory(of url: URL, underRootPath rootPath: String) -> String {
        let parent = url.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path
        guard parent != rootPath else { return "" }
        guard parent.hasPrefix(rootPath + "/") else {
            // Outside the root, which a symlink can produce. Show the folder name
            // alone rather than an absolute path in a sidebar caption.
            return url.deletingLastPathComponent().lastPathComponent
        }
        return String(parent.dropFirst(rootPath.count + 1))
    }
}
