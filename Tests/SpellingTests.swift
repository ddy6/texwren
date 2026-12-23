import Foundation

/// Exercise the same UTF-16 ranges TextKit provides without relying on a dictionary.
func testTeXProse() {
    func verify(_ text: String, prose: [String], skipped: [String], _ message: String) {
        let mask = TeXProse(text)
        for (words, expected) in [(prose, true), (skipped, false)] {
            for word in words {
                let range = (text as NSString).range(of: word)
                guard range.location != NSNotFound else { fail("Missing test fragment \(word)") }
                guard mask.contains(range) == expected else { fail("\(message) Offending range: \(word)") }
            }
        }
        check(true, message)
    }

    verify(#"""
        \documentclass{article}
        \begin{document}
        \section*{Intrduction}
        🪶 Café \emph{mispelled} and \textbf{ordiinary} prose.
        \end{document}
        """#, prose: ["Intrduction", "Café", "mispelled", "ordiinary", "prose"],
        skipped: ["documentclass", "article", "section", "emph", "textbf"],
        "Headings and formatted prose remain checkable at Unicode offsets.")

    verify("A 50\\% increase costs \\$five. % ignore $comment\r\nResumed",
           prose: ["increase", "five", "Resumed"], skipped: ["ignore", "comment"],
           "Escaped symbols leave prose visible and comments end at the newline.")

    verify(#"""
        Before $inline$ and \(short\) between $$display$$
        \[long
        equation\] again
        \begin{align*}
            aligned &= \alpha
        \end{align*}
        After
        """#, prose: ["Before", "between", "again", "After"],
        skipped: ["inline", "short", "display", "long", "equation", "aligned", "alpha", "Before $inline"],
        "Inline and multiline math, including ranges crossing into math, are skipped.")

    verify(#"\cite{samplekey} \label{fig:diagram} \ref{fig:target} \href{https://example.org/path}{visible}."#,
           prose: ["visible"], skipped: ["samplekey", "diagram", "target", "example", "path"],
           "Citation keys, labels, references and link destinations are skipped.")

    verify(#"""
        \verb|literal|
        \begin{verbatim}
        source % $
        \end{verbatim}
        Narrative
        """#, prose: ["Narrative"], skipped: ["literal", "source"],
        "Verbatim content does not change the interpretation of following prose.")

    let text = #"\label{repeat} repeat"#
    let mask = TeXProse(text)
    let source = text as NSString
    check(!mask.contains(source.range(of: "repeat"))
          && mask.contains(source.range(of: "repeat", options: .backwards)),
          "A word used as a label is still checked in prose.")
    check(!mask.contains(NSRange(location: NSNotFound, length: 1))
          && !mask.contains(NSRange(location: source.length - 1, length: 2))
          && !TeXProse("").contains(NSRange(location: 0, length: 1)),
          "Unavailable and out-of-bounds ranges are rejected.")

    let marked = "🪶 \\cite{clë🪶}\n$Ω$ speling"
    let masked = TeXProse(marked).maskedText(marked)
    check((masked as NSString).range(of: "speling") == (marked as NSString).range(of: "speling")
          && masked.utf16.count == marked.utf16.count && !masked.contains("clë")
          && !masked.contains("Ω") && masked.contains("\n"),
          "The spelling copy preserves source offsets across Unicode and line breaks.")
}
