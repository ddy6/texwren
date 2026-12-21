import Foundation
import CoreGraphics

enum Problem: LocalizedError {
    case message(String)
    var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
}

struct Project {
    let folder: URL
    static let names = ["main.tex", "references.bib"]
    var sources: [URL] { Self.names.map { folder.appendingPathComponent($0) } }
    var pdf: URL { folder.appendingPathComponent("main.pdf") }
    var log: URL { folder.appendingPathComponent("Build.log") }
    var history: URL { folder.appendingPathComponent("Versions", isDirectory: true) }

    /// Resolve explicit file-open requests without creating any source files.
    static func existing(at url: URL) throws -> Project {
        var directory: ObjCBool = false
        guard url.isFileURL, FileManager.default.fileExists(atPath: url.path, isDirectory: &directory),
              directory.boolValue || url.lastPathComponent == names[0] else {
            throw Problem.message("Open main.tex or the project folder that contains it.")
        }
        let folder = directory.boolValue ? url : url.deletingLastPathComponent()
        let project = Project(folder: folder.standardizedFileURL)
        let main = project.sources[0].resolvingSymlinksInPath()
        guard (try? main.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else {
            throw Problem.message("No main.tex file was found in “\(folder.lastPathComponent)”.")
        }
        return project
    }

    func checkEmpty() throws {
        let entries = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        guard entries.allSatisfy({ $0 == ".DS_Store" }) else {
            throw Problem.message("Choose a folder with a main.tex file or an empty folder for the example.")
        }
    }

    func installExample(from example: URL) throws {
        try checkEmpty()
        let files = FileManager.default
        let originals = Project(folder: example).sources
        // Read both files first. A destination created in the meantime must never be replaced.
        let bytes = try originals.map { try Data(contentsOf: $0) }
        for i in sources.indices {
            guard !files.fileExists(atPath: sources[i].path) else {
                throw Problem.message("This folder already contains a source file.")
            }
            try bytes[i].write(to: sources[i], options: .withoutOverwriting)
        }
    }

    func read() throws -> [String] {
        let main = try String(contentsOf: sources[0], encoding: .utf8)
        let bib = FileManager.default.fileExists(atPath: sources[1].path)
            ? try String(contentsOf: sources[1], encoding: .utf8) : ""
        return [main, bib]
    }

    // Keep the exact previous pair together, including when only one file changed.
    func save(_ text: [String], replacing original: [String]) throws {
        guard original.count == 2, text.count == 2 else { throw Problem.message("Expected two source files.") }
        let current = try read()
        if current == text { return }
        guard current == original else {
            throw Problem.message("The source changed in another editor. Your edits are still open. Copy them before using File → Reload from Disk.")
        }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backup = history.appendingPathComponent(stamp + "-" + UUID().uuidString.prefix(6))
        try FileManager.default.createDirectory(at: backup, withIntermediateDirectories: true)
        for url in sources where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.copyItem(at: url, to: backup.appendingPathComponent(url.lastPathComponent))
        }
        for i in sources.indices where original[i] != text[i] {
            try text[i].write(to: sources[i], atomically: true, encoding: .utf8)
        }
    }

    struct Result {
        let pages: Int
        let warning: String?
        var pageCountDescription: String { pages == 1 ? "1 page" : "\(pages) pages" }
    }

    // Each run starts with clean auxiliaries. Preserve the last good PDF on failure.
    func compile(_ input: [String], offline: Bool = true) throws -> Result {
        guard input.count == Self.names.count else { throw Problem.message("Missing project text.") }
        let files = FileManager.default
        let work = files.temporaryDirectory.appendingPathComponent("TeXWren-" + UUID().uuidString, isDirectory: true)
        try files.createDirectory(at: work, withIntermediateDirectories: false)
        defer { try? files.removeItem(at: work) }
        for (name, content) in zip(Self.names, input) {
            try content.write(to: work.appendingPathComponent(name), atomically: true, encoding: .utf8)
        }
        let engine = Bundle.main.executableURL!.deletingLastPathComponent().appendingPathComponent("tectonic")
        let process = Process()
        process.currentDirectoryURL = work
        process.executableURL = engine
        process.arguments = (offline ? ["--only-cached"] : []) +
                            ["--untrusted", "--color", "never", "--keep-logs", "--keep-intermediates", "main.tex"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        process.standardInput = FileHandle.nullDevice
        try process.run()
        let output = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        process.waitUntilExit()
        func readLog(_ file: String) -> String {
            guard let bytes = try? Data(contentsOf: work.appendingPathComponent(file)) else { return "" }
            return String(decoding: bytes, as: UTF8.self)
        }
        let tex = readLog("main.log")
        let bib = readLog("main.blg")
        let errors = output.components(separatedBy: .newlines).filter { $0.hasPrefix("error:") }
        let summary = errors.isEmpty ? "" : errors.joined(separator: "\n") + "\n\n"
        let report = summary + output + "\n\nBibTeX\n" + bib + "\n\nTeX\n" + tex
        try report.write(to: log, atomically: true, encoding: .utf8)
        guard process.terminationStatus == 0 else {
            throw Problem.message(errors.first ?? "Tectonic could not compile the manuscript. See Build.log.")
        }
        let unresolved = ["undefined references", "undefined citations", "Citation `", "Please (re)run BibTeX", "Please (re)run Biber", "Missing character:"]
        if let issue = tex.components(separatedBy: .newlines).first(where: { line in
            unresolved.contains(where: { line.contains($0) }) || (line.contains("Warning:") && line.contains("undefined"))
        }) {
            throw Problem.message(issue.trimmingCharacters(in: .whitespaces))
        }
        let url = work.appendingPathComponent("main.pdf")
        guard let document = CGPDFDocument(url as CFURL), document.numberOfPages > 0 else {
            throw Problem.message("Tectonic returned no readable pages. Check Build.log.")
        }
        guard try read() == input else { throw Problem.message("The source changed during compilation. Typeset again to refresh the PDF.") }
        let data = try Data(contentsOf: url)
        try data.write(to: pdf, options: .atomic)
        let warning = tex.components(separatedBy: .newlines).first { $0.contains("Overfull ") || $0.contains("multiply defined") }
        return Result(pages: document.numberOfPages, warning: warning)
    }
}
