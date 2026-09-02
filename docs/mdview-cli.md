# `mdview` — opening MarkdownViewer from the shell

`~/bin/mdview` is a thin wrapper around `open -a MarkdownViewer.app`. It is not
part of the app bundle and is not built by the project; it lives in the user's
own `bin` directory and is documented here so it can be recreated.

```bash
mdview                 # just launch the app
mdview ~/notes         # open a folder as the workspace   ← the normal case
mdview README.md       # open a single file as a document
mdview .               # the folder you are standing in
```

## What each argument does

| Argument | What the app does |
| --- | --- |
| *(none)* | Launches the app with no workspace and no document. |
| a **directory** | Registers it as the workspace. Its `.md` / `.markdown` files fill the sidebar; clicking one opens it. |
| a **file** | Opens it as a document window, exactly as before. |

**File arguments are fully supported, not deprecated.** Directory support was
added on 2026-09-01 alongside the existing file path, not in place of it — the
app decides per URL, so a mixed invocation (`mdview a.md b.md`) still opens each
file as its own document.

`mdview` passes a *directory argument through as the directory*: it does not
open the folder's README on your behalf, and it does not open every markdown
file it contains. The folder becomes the workspace; you pick what to read from
the sidebar. (If the launch would otherwise leave no window at all, the app
opens the folder's own `README.md` — or its first file — so the sidebar has
somewhere to live. See "Cold start" below.)

## Cold start vs. already running

Both work, and both go through the same code path
(`MarkdownViewerAppDelegate.application(_:open:)`):

- **App not running.** It launches, adopts the folder, and shows it in the
  sidebar of whatever document window comes up.
- **App already running.** The frontmost window's sidebar switches to the new
  folder. No second copy of the app is started.

Changing folders replaces the workspace; documents you already have open stay
open (this is the same "change folder" path the sidebar's folder button uses).

## Nothing is remembered between runs

Quitting the app forgets the workspace. Relaunching `MarkdownViewer.app` from
the Dock, with no argument, gives you an outline-only sidebar and an
"Open Folder…" button — not the folder you were in last time. That is
deliberate as of 2026-09-01: `mdview <dir>` is how you say which folder you
mean, and a viewer that silently reopens last week's folder is state nobody
asked it to keep.

If you want a folder back, run `mdview` on it again.

## The script

```bash
#!/bin/bash
# Opens a markdown file — or a whole folder — in MarkdownViewer.app
# Usage: mdview [<file.md> | <directory>]
set -e

# Prefer a system-wide install, fall back to the per-user one. A build may be
# copied to either; whichever is found is used.
APP=""
for candidate in "/Applications/MarkdownViewer.app" "$HOME/Applications/MarkdownViewer.app"; do
  if [ -d "$candidate" ]; then
    APP="$candidate"
    break
  fi
done

if [ -z "$APP" ]; then
  echo "mdview: MarkdownViewer.app not found in /Applications or ~/Applications" >&2
  exit 1
fi

if [ $# -eq 0 ]; then
  open -a "$APP"
  exit 0
fi

# Every argument is resolved to an absolute path before being handed over.
# `open` resolves relative paths against its own working directory, which is not
# reliably this shell's, and the app needs a real path either way: a directory
# argument becomes a security-scoped workspace root, and a relative one would
# register the wrong folder or none at all.
targets=()
for arg in "$@"; do
  if [ ! -e "$arg" ]; then
    echo "mdview: no such file or directory: $arg" >&2
    exit 1
  fi
  if [ -d "$arg" ]; then
    targets+=("$(cd "$arg" && pwd)")
  else
    targets+=("$(cd "$(dirname "$arg")" && pwd)/$(basename "$arg")")
  fi
done

open -a "$APP" "${targets[@]}"
```

The script looks for `MarkdownViewer.app` in `/Applications` first and then in
`~/Applications`, and uses whichever it finds — a build can be copied to either.
If both exist, `/Applications` wins, so keep them in sync (or delete the one you
do not use) to avoid launching a stale copy. To try a fresh build without
installing it, call `open` directly:

```bash
xcodebuild -scheme MarkdownViewer_macOS -destination 'platform=macOS' \
  -derivedDataPath build build
open -a "$(pwd)/build/Build/Products/Debug/MarkdownViewer.app" ~/notes
```

## iPhone and iPad

There is no CLI there. The equivalent is the sidebar's **Open Folder…** button,
which presents the system folder picker; everything after that — the file list,
opening several at once, the tab strip — is identical to the Mac. The directory
handling described above is macOS-only because a shell argument is.
