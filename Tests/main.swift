import Foundation
import PDFKit

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
    exit(1)
}

func check(_ condition: Bool, _ message: String) {
    guard condition else { fail(message) }
    print("PASS: \(message)")
}

func expectRejection(_ message: String, _ operation: () throws -> Void) throws {
    do { try operation() }
    catch is Problem { print("PASS: \(message)"); return }
    fail(message)
}

func checkExamplePDF(_ url: URL) {
    guard let pdf = PDFDocument(url: url), let text = pdf.string else {
        fail("Could not read the example PDF.")
    }
    let content = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    check(pdf.pageCount == 1 && content.contains("A staircase of squares"),
          "The example fits on one page.")
    check(content.contains("telescoping [1]") && content.contains("Concrete Mathematics")
          && !content.contains("??"), "The citation and bibliography are present.")
}

func testProject(in scratch: URL, example: Project) throws {
    let files = FileManager.default
    func emptyProject(_ name: String) throws -> Project {
        let folder = scratch.appendingPathComponent(name)
        try files.createDirectory(at: folder, withIntermediateDirectories: false)
        return Project(folder: folder)
    }

    let project = try emptyProject("New project")
    try expectRejection("An explicit open never populates an empty folder.") {
        _ = try Project.existing(at: project.folder)
    }
    try project.installExample(from: example.folder)
    for url in [project.folder, project.sources[0]] {
        let routed = try Project.existing(at: url)
        check(routed.folder.path == project.folder.path, "Opening \(url.lastPathComponent) selects its project.")
    }
    try expectRejection("An unrelated file cannot silently select the project.") {
        _ = try Project.existing(at: project.sources[1])
    }
    let original = try project.read()
    check(try original == example.read(), "A new project gets both source files.")
    let result = try project.compile(original)
    check(try result.pages == 1 && project.read() == original, "Typesetting leaves the sources intact.")
    checkExamplePDF(project.pdf)
    let goodPDF = try Data(contentsOf: project.pdf)

    var edited = original
    edited[0] = "% Edit\n" + original[0]
    try project.save(edited, replacing: original)
    try project.save(edited, replacing: edited)
    let versions = try files.contentsOfDirectory(at: project.history, includingPropertiesForKeys: nil)
    check(versions.count == 1, "Saving unchanged text does not create an extra version.")
    check(try Project(folder: versions[0]).read() == original, "A version retains both previous files.")
    try expectRejection("An example cannot overwrite an existing project.") {
        try project.installExample(from: example.folder)
    }
    try expectRejection("A stale save is rejected.") {
        try project.save([original[0], original[1] + "% Conflict\n"], replacing: original)
    }
    check(try project.read() == edited, "Both files survived the rejected writes.")
    try expectRejection("An outdated build cannot replace the PDF.") {
        _ = try project.compile(original)
    }

    for fragment in [#"\UndefinedTestCommand"#, #"\ref{missing}"#] {
        let bad = [original[0].replacingOccurrences(of: #"\begin{document}"#,
                       with: "\\begin{document}\n" + fragment), original[1]]
        try project.save(bad, replacing: project.read())
        try expectRejection("The build rejects \(fragment).") { _ = try project.compile(bad) }
        check(try Data(contentsOf: project.pdf) == goodPDF, "The last good PDF is unchanged.")
    }

    let single = try emptyProject("No bibliography")
    let text = "\\documentclass[11pt]{article}\n\\begin{document}\nHello.\n\\end{document}\n"
    try text.write(to: single.sources[0], atomically: true, encoding: .utf8)
    let pair = try single.read()
    check(pair == [text, ""], "Opening a single-file document needs no bibliography.")
    let changed = ["% Change\n" + text, ""]
    try single.save(changed, replacing: pair)
    let built = try single.compile(changed)
    check(built.pages == 1 && !files.fileExists(atPath: single.sources[1].path),
          "Editing and compiling a single-file document leave the bibliography absent.")
    try single.save([changed[0], original[1]], replacing: changed)
    check(try single.read()[1] == original[1], "Editing the bibliography creates it on disk.")
}

do {
    testTeXProse()
    let scratch = Bundle.main.executableURL!.deletingLastPathComponent()
    let example = Project(folder: scratch.appendingPathComponent("CLI project"))
    print("Checking the application’s offline --build output.")
    checkExamplePDF(example.pdf)
    try testProject(in: scratch, example: example)
    if CommandLine.arguments.contains("--gui") {
        try MainActor.assumeIsolated { try testWorkspace(example) }
    }
    print("All checks passed.")
} catch {
    fail(error.localizedDescription)
}
