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
}
