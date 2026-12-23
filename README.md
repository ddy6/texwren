<img align="right" src="Resources/TeXWren.png" alt="A blue fairy-wren perched on an aquamarine pen stroke" width="112">

# TeXWren for Mac

TeXWren is a small native LaTeX editor for short papers, course notes and other documents that fit in one source file. Edit on the left and read the PDF on the right. Press **⌘S** to save and typeset. If the build fails, you can still read the last successful PDF while fixing the source.

[Download the latest signed Mac release](https://github.com/ddy6/texwren/releases/latest) for **Apple Silicon Macs running macOS 14 or later**. Unzip the Mac download and drag TeXWren into Applications. The editor uses Swift, AppKit and PDFKit. [Tectonic](https://tectonic-typesetting.github.io/en-US/) compiles the document locally. No MacTeX installation is needed.

## Build and try the example

Install Xcode or the Xcode Command Line Tools with a recent Swift compiler. From the repository root, run

```sh
bash Scripts/build.sh
open .build/TeXWren.app
```

To keep the app after a rebuild, copy `.build/TeXWren.app` to your Applications folder.

The build script downloads the [official Tectonic 0.17.0 release](https://github.com/tectonic-typesetting/tectonic/releases/tag/tectonic%400.17.0), verifies the archive and executable checksums, generates the icon and signs the app locally. It keeps generated files in `.build/`. To supply the pinned archive yourself, set `TECTONIC_ARCHIVE` to the path of `tectonic-0.17.0-aarch64-apple-darwin.tar.gz` when running the script.

1. Choose an empty folder in the project picker. Click **Create Example** to copy [A staircase of squares](Examples/FirstDocument/main.tex) and its bibliography into that folder.
2. On a new Mac, choose **Build → Typeset and Fetch Missing Packages**. Allow the first build to download the TeX resources it needs. Ordinary builds use the local cache. Repeat this step if a new package is missing.
3. Change the last sentence and press **⌘S**. You should see a one-page PDF with the change and a reference to *Concrete Mathematics*.

## Work on your own document

Use **Open With → TeXWren** on a project’s `main.tex` in Finder, or press **⌘O** in the editor and select a folder containing `main.tex` and, optionally, `references.bib`. Both files should be UTF-8. Opening a folder does not start typesetting. Use **Sections** to jump through the article, or switch to the bibliography to browse citation keys. The [quick guide](Resources/Guide.txt) lists the shortcuts.

| Action | Shortcut |
| --- | --- |
| Save and typeset offline | ⌘S or ⌘R |
| Save source only | ⌥⌘S |
| Switch between source and bibliography | ⌘1 or ⌘2 |
| Find or replace | ⌘F or ⌥⌘F |
| Go to a source line | ⌘L |
| Select the next misspelled word in the manuscript | ⌘; |
| Show the build log | ⇧⌘L |

The project folder holds the working files. A build updates `Build.log` and replaces `main.pdf` on success. Saving changed text first copies the previous sources to a timestamped folder under `Versions/`. If you also edited a file elsewhere, the editor checks for conflicting changes before it writes. Save explicitly before switching editors. Previous versions are kept locally until you remove them.

### Check spelling

TeXWren uses the macOS spelling dictionary in `main.tex`. Control-click an underlined word to see suggestions. Automatic correction is off. Use **Edit → Spelling → Check Spelling While Typing** to hide or restore the underlines. TeXWren remembers this choice. **⌘;** still finds the next misspelling when underlines are off.

The checker skips common LaTeX commands, citation and label keys, comments, URLs, math and verbatim blocks. It checks prose inside headings and formatting commands. Custom macros and unusual environments may still produce false positives. The bibliography tab has no automatic spelling checks.

### Current limits

- One open folder, one `main.tex` and an optional `references.bib`. Only those inputs are staged for compilation. Local images, extra source files, custom class files and multi-file projects are outside this preview.
- Use BibTeX for the bibliography. For `biblatex`, set `backend=bibtex`. Biber and shell commands are unsupported.
- Open only projects you trust. Tectonic runs with `--untrusted` in a temporary directory. This local build does not use the macOS App Sandbox.
- There is no account, telemetry or built-in sync. If you choose a folder synced by another service, that service may also copy its log, PDF and version history.

## Command line and tests

To open an existing project in the editor, pass its folder or its `main.tex` file to the installed application.

```sh
open -a "$HOME/Applications/TeXWren.app" "/path/to/project/main.tex"
```

You can also pass either path directly to `.build/TeXWren.app/Contents/MacOS/texwren --open`.

After the example has compiled once, build a project from Terminal without opening a window. The command uses cached TeX resources and writes the PDF and log beside the source.

```sh
.build/TeXWren.app/Contents/MacOS/texwren --build "/path/to/project"
```

Run the checks against temporary copies of the bundled example. The second command also exercises the editor window in a logged-in Mac desktop session.

```sh
bash Scripts/test.sh
bash Scripts/test.sh --gui
```

## License and distribution

TeXWren is available as source under the [MIT License](LICENSE). This covers the editor, documentation, scripts, tests, example and [icon artwork](Docs/Icon.md) to the extent that the contributors hold rights in them. Tectonic and its components retain their [upstream licenses](Resources/Tectonic-LICENSE.txt).

The build above signs the app locally for development. The [distribution guide](Docs/Distribution.md) describes how to prepare a Developer ID–signed, notarized Mac download.
