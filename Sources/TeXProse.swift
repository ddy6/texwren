import Foundation

/// Map spelling results back to prose without changing TextKit's UTF-16 offsets.
/// This recognizes common LaTeX constructs, without expanding user macros.
struct TeXProse {
    private let length: Int
    private let excluded: IndexSet

    func contains(_ range: NSRange) -> Bool {
        guard range.location >= 0, range.location < length,
              range.length > 0, range.length <= length - range.location else { return false }
        return !excluded.intersects(integersIn: range.location..<NSMaxRange(range))
    }

    /// Manual checks can use this copy and apply the result to the original source.
    func maskedText(_ text: String) -> String {
        var units = Array(text.utf16)
        precondition(units.count == length)
        for range in excluded.rangeView {
            for i in range where units[i] != 10 && units[i] != 13 { units[i] = 32 }
        }
        return String(decoding: units, as: UTF16.self)
    }

    private static let math: Set<String> = [
        "math", "displaymath", "equation", "eqnarray", "align", "alignat", "flalign",
        "gather", "multline", "aligned", "alignedat", "gathered", "split", "cases",
        "matrix", "pmatrix", "bmatrix", "vmatrix", "array"
    ]
    private static let literal: Set<String> = [
        "verbatim", "lstlisting", "minted", "comment", "tikzpicture"
    ]
    // Hide the first argument only, so e.g. \href{url}{visible words} keeps its text.
    private static let keys: Set<String> = [
        "label", "ref", "eqref", "pageref", "autoref", "nameref", "cref", "cpageref",
        "vref", "nocite", "bibitem", "bibliography", "bibliographystyle", "addbibresource",
        "url", "href", "nolinkurl", "path", "doi", "input", "include", "includegraphics",
        "documentclass", "usepackage", "geometry", "hypersetup", "pagestyle", "thispagestyle",
        "pagenumbering", "color", "textcolor", "colorbox", "vspace", "hspace",
        "texttt", "ensuremath", "hypertarget", "hyperlink", "documentstyle", "lstset"
    ]
    private static let pairs: Set<String> = [
        "setlength", "addtolength", "newcommand", "renewcommand", "providecommand",
        "mintinline", "rule", "fontsize", "setcounter", "addtocounter"
    ]

    init(_ text: String) {
        let units = Array(text.utf16)
        length = units.count
        var hidden = IndexSet()
        var i = 0
        func char() -> Unicode.Scalar {
            guard i < units.count else { return "\0" }
            return Unicode.Scalar(units[i]) ?? "\u{FFFD}"
        }
        func string(_ start: Int, _ end: Int) -> String {
            String(decoding: units[start..<end], as: UTF16.self)
        }
        func newline() -> Bool { char() == "\r" || char() == "\n" }
        func startsURL(_ c: Unicode.Scalar) -> Bool {
            if c == "w" { return units[i...].starts(with: "ww.".utf16) }
            return c == "h" && (units[i...].starts(with: "ttp://".utf16)
                                || units[i...].starts(with: "ttps://".utf16))
        }
        // Don't let an unfinished key or formula hide the rest of a draft.
        func paragraphBreak(after c: Unicode.Scalar) -> Bool {
            guard c == "\n" || c == "\r" else { return false }
            if c == "\r" && char() == "\n" { i += 1 }
            while char() == " " || char() == "\t" { i += 1 }
            return newline()
        }
        // Balance nested groups and ignore escaped delimiters in keys and paths.
        func group(_ open: Unicode.Scalar, _ close: Unicode.Scalar) -> Range<Int>? {
            while char() == " " || char() == "\t" || newline() { i += 1 }
            guard char() == open else { return nil }
            var depth = 1
            i += 1
            let start = i
            while i < units.count {
                let c = char()
                i += 1
                if c == "\\" { i = min(i + 1, units.count) }
                if c == open { depth += 1 }
                if c == close {
                    depth -= 1
                    if depth == 0 { return start..<(i - 1) }
                }
                if paragraphBreak(after: c) { break }
            }
            return nil
        }
        func command() -> String {
            let start = i
            while ("a"..."z").contains(char()) || ("A"..."Z").contains(char()) || char() == "@" { i += 1 }
            if i == start && i < units.count {
                i += UTF16.isLeadSurrogate(units[i]) ? 2 : 1
            }
            let name = string(start, i)
            if char() == "*" { i += 1 }
            return name
        }

        var block: (start: Int, end: String, literal: Bool)?
        while i < units.count {
            let start = i
            let c = char()
            i += 1
            if c == "%" && block?.literal != true {
                while i < units.count && !newline() { i += 1 }
            } else if block == nil && startsURL(c) {
                while i < units.count && !char().properties.isWhitespace && char() != "}" && char() != "\\" { i += 1 }
            } else if c == "$" || c == "\\" {
                var token: String
                if c == "$" {
                    if char() == "$" { i += 1 }
                    token = string(start, i)
                } else {
                    token = command()
                    if token == "$" { token = "\\$" }
                }
                if token == "begin" || token == "end" {
                    if let arg = group("{", "}") {
                        let name = string(arg.lowerBound, arg.upperBound)
                        let env = name.prefix(while: { $0 != "*" }).lowercased()
                        if block == nil && token == "begin" && (Self.math.contains(env) || Self.literal.contains(env)) {
                            block = (start, "end:" + name, Self.literal.contains(env))
                        }
                        token += ":" + name
                    }
                }
                if let current = block {
                    guard token == current.end else { continue }
                    hidden.insert(integersIn: current.start..<i)
                    block = nil
                    continue
                }
                if c == "$" || token == "[" || token == "(" {
                    block = (start, c == "$" ? token : (token == "[" ? "]" : ")"), false)
                    continue
                }
                if token == "lstinline" { _ = group("[", "]") }
                if (token == "verb" || token == "lstinline") && i < units.count && !newline() {
                    let delimiter = char()
                    let end: Unicode.Scalar = delimiter == "{" && token == "lstinline" ? "}" : delimiter
                    i += 1
                    while i < units.count && !newline() && char() != end { i += 1 }
                    if i < units.count && char() == end { i += 1 }
                } else {
                    let name = token.lowercased()
                    while group("[", "]") != nil {}
                    if Self.pairs.contains(name) || Self.keys.contains(name) || name.contains("cite") {
                        if group("{", "}") != nil && Self.pairs.contains(name) {
                            while group("[", "]") != nil {}
                            _ = group("{", "}")
                        }
                    }
                }
            } else if let current = block, !current.literal && paragraphBreak(after: c) {
                hidden.insert(integersIn: current.start..<i)
                block = nil
                continue
            } else {
                continue
            }
            if block == nil { hidden.insert(integersIn: start..<i) }
        }
        if let current = block { hidden.insert(integersIn: current.start..<units.count) }
        excluded = hidden
    }
}
