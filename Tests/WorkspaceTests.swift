import AppKit
import PDFKit

/// Only run when requested from a logged-in macOS desktop session.
@MainActor
func testWorkspace(_ project: Project) throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)
    app.finishLaunching()
    let editor = Workspace(project)
    editor.testing = true
    try editor.setUp()
    editor.window.layoutIfNeeded()
    editor.window.orderBack(nil)
    defer { editor.window.orderOut(nil) }
    RunLoop.main.run(until: Date().addingTimeInterval(0.3))
    check(editor.pane.bounds.width > 300 && editor.pdf.bounds.width > 300
          && editor.pdf.document?.pageCount == 1, "Both source and PDF panes are visible.")
    check(!editor.dirty && !editor.window.isDocumentEdited, "Opening the project makes no edits.")

    guard let menu = editor.sections.menu else { fail("Missing navigation menu.") }
    editor.menuNeedsUpdate(menu)
    guard let item = menu.item(withTitle: "Stacking the staircases") else { fail("Missing section.") }
    editor.jumpTo(item)
    let text = editor.pane.textView
    let tail = (text.string as NSString).substring(from: text.selectedRange().location)
    check(tail.hasPrefix(#"\section*{Stacking the staircases}"#), "Section navigation lands on the heading.")
    editor.files.selectedSegment = 1
    editor.selectFile()
    editor.menuNeedsUpdate(menu)
    check(editor.sections.itemTitles.contains("gkp"), "The bibliography tab lists citation keys.")
    editor.files.selectedSegment = 0
    editor.selectFile()

    let range = (text.string as NSString).range(of: "A counting note")
    guard range.location != NSNotFound else { fail("Missing sample heading.") }
    text.insertText("A revised note", replacementRange: range)
    text.breakUndoCoalescing()
    check(editor.dirty && editor.window.isDocumentEdited, "Typing marks the project as edited.")
    try editor.switchProject(to: Project.existing(at: project.sources[0]))
    check(editor.dirty && text.string.contains("A revised note"), "Reopening the same project preserves edits.")
    text.undoManager?.undo()
    check(!editor.dirty, "Undo restores the original text.")
    text.undoManager?.redo()
    check(editor.dirty, "Redo restores the edit.")
    editor.typeset()
    let end = Date().addingTimeInterval(60)
    while editor.busy && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    check(!editor.busy && !editor.dirty && editor.pdf.document?.string?.contains("A revised note") == true,
          "Typesetting updates the preview with the new text.")
    check(try project.read() == editor.input, "The edited source matches the saved files.")

    let folder = project.folder.deletingLastPathComponent().appendingPathComponent("Another project")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    try Project(folder: folder).installExample(from: project.folder)
    try editor.switchProject(to: Project.existing(at: folder))
    check(editor.project.folder.path == folder.path && editor.pdf.document == nil && !editor.dirty,
          "Changing projects clears the previous PDF and edit state.")
    testSpelling(editor)
}

@MainActor
private func testSpelling(_ editor: Workspace) {
    let defaults = UserDefaults.standard
    let key = ManuscriptTextView.preference
    let previous = defaults.object(forKey: key)
    defer { defaults.set(previous, forKey: key) }
    guard let text = editor.sources.first?.textView as? ManuscriptTextView,
          let spelling = NSApp.mainMenu?.item(withTitle: "Edit")?.submenu?.item(withTitle: "Spelling")?.submenu,
          let next = spelling.item(withTitle: "Check Spelling Now"),
          let toggle = spelling.item(withTitle: "Check Spelling While Typing") else {
        fail("Missing manuscript spelling controls.")
    }
    check(!editor.sources[1].textView.isContinuousSpellCheckingEnabled &&
          !text.isAutomaticSpellingCorrectionEnabled && !text.isGrammarCheckingEnabled,
          "The bibliography, auto-correction and grammar checks stay off.")
    if !text.isContinuousSpellCheckingEnabled { text.toggleContinuousSpellChecking(nil) }
    spelling.update()
    check(toggle.state == .on && next.keyEquivalent == ";" && next.target === text,
          "Edit → Spelling reflects the manuscript setting and shortcut.")

    let sample = #"🪶 \zqqqjjnwclr $qzzmmpp$ \cite{zqqqjjnwclr} \emph{lttteerrr} wrrrddd."#
    editor.pane.load(sample)
    let source = sample as NSString
    let first = source.range(of: "lttteerrr")
    let second = source.range(of: "wrrrddd")
    func marked(_ word: String) -> Bool {
        let i = source.range(of: word).location
        let state = text.layoutManager?.temporaryAttribute(.spellingState, atCharacterIndex: i,
                                                            effectiveRange: nil) as? NSNumber
        return state?.intValue == 1
    }
    text.checkText(in: NSRange(location: 0, length: source.length),
                   types: NSTextCheckingResult.CheckingType.spelling.rawValue, options: [:])
    let end = Date().addingTimeInterval(4)
    while !marked("lttteerrr") && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    check(marked("lttteerrr") && !marked("zqqqjjnwclr") && !marked("qzzmmpp"),
          "AppKit underlines a misspelling in prose and leaves markup alone.")
    text.checkSpelling(nil)
    check(text.selectedRange() == first, "Check Spelling Now skips markup and selects prose.")
    text.checkSpelling(nil)
    check(text.selectedRange() == second, "A second check advances to the next word.")
    text.toggleContinuousSpellChecking(nil)
    spelling.update()
    check(!text.isContinuousSpellCheckingEnabled && toggle.state == .off &&
          defaults.object(forKey: key) as? Bool == false && !marked("lttteerrr"),
          "Disabling checking clears the indicators and remembers the setting.")
    text.checkSpelling(nil)
    check(text.selectedRange() == first && text.string == sample && text.undoManager?.canUndo != true,
          "Manual checking wraps with continuous checking off and leaves the source and undo history intact.")
    let changed = #"\label{lttteerrr} wrrrddd"#
    editor.pane.load(changed)
    text.checkSpelling(nil)
    check(text.selectedRange() == (changed as NSString).range(of: "wrrrddd"),
          "Loading another source resets the spelling filter.")
    text.insertText(#"\emph"#, replacementRange: NSRange(location: 0, length: 6))
    text.setSelectedRange(NSRange(location: 0, length: 0))
    text.checkSpelling(nil)
    check(text.selectedRange() == (text.string as NSString).range(of: "lttteerrr"),
          "Editing a command makes newly visible prose checkable.")
    text.toggleContinuousSpellChecking(nil)
    text.insertText("typooozqqq ", replacementRange: NSRange(location: 0, length: 0))
    let deadline = Date().addingTimeInterval(4)
    func hasUnderline() -> Bool {
        text.layoutManager?.temporaryAttribute(.spellingState, atCharacterIndex: 0, effectiveRange: nil) as? Int == 1
    }
    while !hasUnderline() && Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.05)) }
    check(hasUnderline() && text.string.hasPrefix("typooozqqq "),
          "Typing triggers native underlines without silently correcting the text.")
    editor.files.selectedSegment = 1
    editor.selectFile()
    spelling.update()
    check(!next.isEnabled && !toggle.isEnabled, "Manuscript spelling actions are disabled in BibTeX.")
}
