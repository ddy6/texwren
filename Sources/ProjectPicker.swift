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
                    ask.informativeText = "TeXWren will copy the example and its bibliography into this folder."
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
    private var pendingURLs: [URL]
    private var launched = false

    init(initialURL: URL? = nil) {
        pendingURLs = initialURL.map { [$0] } ?? []
        super.init()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        // Finder may deliver the first open event before didFinishLaunching.
        guard launched else { pendingURLs += urls; return }
        present(urls)
    }

    func applicationDidFinishLaunching(_ note: Notification) {
        DispatchQueue.main.async { [self] in
            launched = true
            let urls = pendingURLs
            pendingURLs.removeAll()
            present(urls)
        }
    }

    private func present(_ urls: [URL]) {
        NSApp.activate(ignoringOtherApps: true)
        do {
            let project: Project
            if urls.isEmpty {
                guard let chosen = Project.choose() else {
                    if workspace == nil { NSApp.terminate(nil) }
                    return
                }
                project = chosen
            } else {
                guard urls.count == 1 else { throw Problem.message("Open one project at a time.") }
                project = try Project.existing(at: urls[0])
            }
            if let workspace {
                workspace.window.makeKeyAndOrderFront(nil)
                try workspace.switchProject(to: project)
            } else {
                let editor = Workspace(project)
                try editor.setUp()
                workspace = editor
                editor.window.makeKeyAndOrderFront(nil)
                editor.window.makeFirstResponder(editor.pane.textView)
            }
        } catch {
            NSAlert(error: error).runModal()
            if workspace == nil { NSApp.terminate(nil) }
        }
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        workspace?.mayClose() == false ? .terminateCancel : .terminateNow
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        workspace != nil
    }
}
