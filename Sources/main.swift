import AppKit

let args = CommandLine.arguments
if args.dropFirst().first == "--build" {
    guard args.count == 3 else {
        FileHandle.standardError.write(Data("Usage: Typesetter --build FOLDER\n".utf8))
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
let application = NSApplication.shared
application.setActivationPolicy(.regular)
let controller = AppDelegate()
application.delegate = controller
application.run()
