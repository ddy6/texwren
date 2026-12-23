import AppKit

/// A plain-text editor. TextKit 1 lets us color the display without
/// changing the underlying text, the pasteboard contents or the undo stack.
final class SourcePane: NSView, NSTextViewDelegate, NSTextStorageDelegate {
    let textView: NSTextView
    var onChange: (() -> Void)?

    private var loading = false
    private var changedRange: NSRange?
    private let scroll = NSScrollView()

    init(frame: NSRect, manuscript: Bool = false) {
        textView = manuscript ? ManuscriptTextView(usingTextLayoutManager: false)
                              : NSTextView(usingTextLayoutManager: false)
        super.init(frame: frame)

        scroll.frame = bounds
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.hasHorizontalScroller = false
        scroll.borderType = .noBorder
        addSubview(scroll)

        textView.frame = NSRect(origin: .zero, size: scroll.contentSize)
        textView.minSize = .zero
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude,
                                  height: CGFloat.greatestFiniteMagnitude)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainerInset = NSSize(width: 15, height: 16)
        textView.isRichText = false
        textView.importsGraphics = false
        textView.usesFontPanel = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.smartInsertDeleteEnabled = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticTextCompletionEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isAutomaticLinkDetectionEnabled = false
        textView.isAutomaticDataDetectionEnabled = false
        textView.isContinuousSpellCheckingEnabled = manuscript &&
            (UserDefaults.standard.object(forKey: ManuscriptTextView.preference) as? Bool ?? true)
        textView.isGrammarCheckingEnabled = false
        if #available(macOS 14, *) { textView.inlinePredictionType = .no }
        if #available(macOS 15, *) { textView.mathExpressionCompletionType = .no }

        let style = NSMutableParagraphStyle()
        style.lineSpacing = 3
        style.lineBreakMode = .byWordWrapping
        textView.defaultParagraphStyle = style
        textView.font = .monospacedSystemFont(ofSize: 14, weight: .regular)
        textView.textColor = .textColor
        textView.backgroundColor = .textBackgroundColor
        textView.setAccessibilityLabel("LaTeX source")
        scroll.documentView = textView
        textView.delegate = self
        textView.textStorage?.delegate = self
    }

    required init?(coder: NSCoder) { fatalError("Use init(frame:)") }

    func load(_ text: String) {
        loading = true
        defer { loading = false }
        textView.breakUndoCoalescing()
        textView.string = text
        textView.undoManager?.removeAllActions()
        changedRange = nil
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        highlight(nil)
        textView.scrollToBeginningOfDocument(nil)
    }

    /// Tectonic reports physical source lines, independent of soft wrapping.
    func goToLine(_ number: Int) {
        let source = textView.string as NSString
        var offset = 0
        var line = 1
        while line < number && offset < source.length {
            offset = NSMaxRange(source.lineRange(for: NSRange(location: offset, length: 0)))
            line += 1
        }
        let caret = NSRange(location: offset, length: 0)
        window?.makeFirstResponder(textView)
        textView.setSelectedRange(caret)
        textView.scrollRangeToVisible(caret)
    }

    // Track edits here, but apply temporary attributes only after TextKit
    // finishes processing them. A multi-range replace gets a full repaint.
    func textStorage(_ storage: NSTextStorage, didProcessEditing mask: NSTextStorageEditActions,
                     range: NSRange, changeInLength delta: Int) {
        guard mask.contains(.editedCharacters) else { return }
        (textView as? ManuscriptTextView)?.invalidateProse()
        guard !loading else { return }
        changedRange = changedRange == nil ? range : NSRange(location: 0, length: storage.length)
    }

    func textDidChange(_ notification: Notification) {
        guard !loading else { return }
        highlight(changedRange)
        changedRange = nil
        onChange?()
    }

    // Consume escaped symbols (including \%) before testing for the next
    // comment. All patterns are line-local so normal typing is inexpensive.
    private static let tokens = try! NSRegularExpression(
        pattern: #"%[^\r\n]*|\\(?:[A-Za-z@]+\*?|[^\r\n])|@[A-Za-z]+(?=[ \t]*\{)|\${1,2}"#)

    private func highlight(_ edited: NSRange?) {
        guard let layout = textView.layoutManager else { return }
        let text = textView.string
        let source = text as NSString
        guard source.length > 0 else { return }
        let range: NSRange
        if let edited, NSMaxRange(edited) <= source.length {
            // Return in the middle of a comment also changes the meaning
            // of the text immediately after the inserted newline.
            let tail = NSRange(location: NSMaxRange(edited), length: 0)
            range = NSUnionRange(source.lineRange(for: edited), source.lineRange(for: tail))
        } else {
            range = NSRange(location: 0, length: source.length)
        }
        layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
        for match in Self.tokens.matches(in: text, range: range) {
            let color: NSColor
            switch source.substring(with: match.range) {
            case let token where token.hasPrefix("%"):
                color = .secondaryLabelColor
            case "$", "$$", "\\[", "\\]", "\\(", "\\)", "\\section", "\\section*",
                 "\\subsection", "\\subsection*", "\\begin", "\\end":
                color = .systemPurple
            default:
                color = .linkColor
            }
            layout.addTemporaryAttribute(.foregroundColor, value: color, forCharacterRange: match.range)
        }
    }
}
