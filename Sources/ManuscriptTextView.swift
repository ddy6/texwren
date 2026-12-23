import AppKit

/// Use the system dictionary and correction menu. Only the manuscript uses
/// this view; the bibliography is a separate plain text editor.
final class ManuscriptTextView: NSTextView {
    static let preference = "CheckManuscriptSpelling"
    private var cachedProse: TeXProse?

    private var prose: TeXProse {
        if let cachedProse { return cachedProse }
        let result = TeXProse(string)
        cachedProse = result
        return result
    }

    func invalidateProse() {
        cachedProse = nil
    }

    // TextKit uses temporary attributes for spelling. Always let it clear
    // old indicators, including ones on text that has become markup.
    override func setSpellingState(_ value: Int, range: NSRange) {
        super.setSpellingState(value == 0 || prose.contains(range) ? value : 0, range: range)
    }

    override func toggleContinuousSpellChecking(_ sender: Any?) {
        isContinuousSpellCheckingEnabled.toggle()
        UserDefaults.standard.set(isContinuousSpellCheckingEnabled, forKey: Self.preference)
    }

    // The native Check Document Now command selects its first match before
    // asking about underlines. Mask markup *before* searching, preserving
    // UTF-16 offsets so we can select the original word without editing it.
    override func checkSpelling(_ sender: Any?) {
        let checker = NSSpellChecker.shared
        let text = string
        let match = checker.checkSpelling(of: prose.maskedText(text), startingAt: NSMaxRange(selectedRange()),
                                          language: nil, wrap: true, inSpellDocumentWithTag: spellCheckerDocumentTag,
                                          wordCount: nil)
        guard match.location != NSNotFound, prose.contains(match) else {
            NSSound.beep()
            return
        }
        window?.makeFirstResponder(self)
        setSelectedRange(match)
        scrollRangeToVisible(match)
        checker.updateSpellingPanel(withMisspelledWord: (text as NSString).substring(with: match))
    }

    override func validateMenuItem(_ menuItem: NSMenuItem) -> Bool {
        switch menuItem.action {
        case #selector(toggleContinuousSpellChecking(_:)):
            menuItem.state = isContinuousSpellCheckingEnabled ? .on : .off
            return !isHiddenOrHasHiddenAncestor
        case #selector(checkSpelling(_:)):
            return !isHiddenOrHasHiddenAncestor && !string.isEmpty
        default:
            return super.validateMenuItem(menuItem)
        }
    }
}
