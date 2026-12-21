import AppKit

let args = CommandLine.arguments
if args.dropFirst().first == "--build" {
    guard args.count == 3 else {
        FileHandle.standardError.write(Data("Usage: texwren --build FOLDER\n".utf8))
        exit(2)
    }
    do {
        let p = Project(folder: URL(fileURLWithPath: args[2], isDirectory: true))
        let result = try p.compile(p.read())
        print("\(result.pageCountDescription) — \(p.pdf.path)")
        if let warning = result.warning { print(warning) }
    } catch {
        FileHandle.standardError.write(Data((error.localizedDescription + "\n").utf8))
        exit(1)
    }
    exit(0)
}
var initialURL: URL?
if args.dropFirst().first == "--open" {
    guard args.count == 3 else {
        FileHandle.standardError.write(Data("Usage: texwren --open FOLDER_OR_MAIN_TEX\n".utf8))
        exit(2)
    }
    initialURL = URL(fileURLWithPath: args[2])
} else if args.count == 2 && !args[1].hasPrefix("-") {
    initialURL = URL(fileURLWithPath: args[1])
}
let application = NSApplication.shared
application.setActivationPolicy(.regular)
let controller = AppDelegate(initialURL: initialURL)
application.delegate = controller
application.run()
