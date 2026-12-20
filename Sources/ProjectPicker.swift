import AppKit

/// A directory is the unit of access. Opening an existing project never runs TeX.
extension Project {
    static func choose() -> Project? {
        let panel = NSOpenPanel()
        panel.title = "Open a LaTeX project"
        panel.message = "Choose a folder containing main.tex. To start with an example, choose a new empty folder."
        panel.prompt = "Choose Folder"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        while panel.runModal() == .OK, let url = panel.url {
            let project = Project(folder: url.standardizedFileURL)
            do {
                if !FileManager.default.fileExists(atPath: project.sources[0].path) {
                    let ask = NSAlert()
                    ask.messageText = "Start a document in “\(url.lastPathComponent)”?"
                    ask.informativeText = "Typesetter will copy the example and its bibliography into this folder."
                    ask.addButton(withTitle: "Create Example")
                    ask.addButton(withTitle: "Choose Another Folder")
                    try project.checkEmpty()
                    guard ask.runModal() == .alertFirstButtonReturn else { continue }
                    guard let example = Bundle.main.resourceURL?.appendingPathComponent("FirstDocument") else {
                        throw Problem.message("The bundled example is missing.")
                    }
                    try project.installExample(from: example)
                }
                _ = try project.read()
                return project
            } catch { NSAlert(error: error).runModal() }
        }
        return nil
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var workspace: Workspace?

    func applicationDidFinishLaunching(_ note: Notification) {
        NSApp.activate(ignoringOtherApps: true)
        guard let project = Project.choose() else { NSApp.terminate(nil); return }
        do {
            let editor = Workspace(project)
            try editor.setUp()
            workspace = editor
            editor.window.makeKeyAndOrderFront(nil)
            editor.window.makeFirstResponder(editor.pane.textView)
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        workspace?.mayClose() == false ? .terminateCancel : .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        workspace != nil
    }
}
