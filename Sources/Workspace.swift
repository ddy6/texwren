import AppKit
import PDFKit

final class Workspace: NSObject, NSWindowDelegate {
    private(set) var project: Project
    let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1240, height: 820),
                          styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
    let sources = [SourcePane(frame: .zero, manuscript: true), SourcePane(frame: .zero)]
    let files = NSSegmentedControl(labels: Project.names, trackingMode: .selectOne, target: nil, action: nil)
    let sections = NSPopUpButton(frame: .zero, pullsDown: true)
    let pdf = PDFView()
    let pages = NSTextField(labelWithString: "")
    let position = NSTextField(labelWithString: "")
    let status = NSTextField(labelWithString: "")
    let spinner = NSProgressIndicator()
    let run = NSButton(title: "Typeset", target: nil, action: nil)
    let split = NSSplitViewController()
    var saved = [String]()
    var current: Int { max(0, files.selectedSegment) }
    var pane: SourcePane { sources[current] }
    var input: [String] { sources.map { $0.textView.string } }
    var dirty: Bool { input != saved }
    var busy = false
    var queued: Bool? = nil
    var active = false
    var testing = false

    init(_ project: Project) { self.project = project; super.init() }

    func setUp() throws {
        saved = try project.read()
        menus()
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.minSize = NSSize(width: 910, height: 510)
        if let screen = NSScreen.main {
            let r = screen.visibleFrame
            window.setContentSize(NSSize(width: min(1510, r.width * 0.94), height: min(1050, r.height * 0.86)))
        }
        window.center()
        let content = window.contentView!
        split.splitView.isVertical = true
        split.splitView.dividerStyle = .thin
        split.view.frame = content.bounds
        split.view.autoresizingMask = [.width, .height]
        content.addSubview(split.view)

        let editor = NSView()
        for (i, source) in sources.enumerated() {
            source.frame = NSRect(x: 0, y: 0, width: 550, height: 620)
            source.autoresizingMask = [.width, .height]
            editor.addSubview(source)
            source.isHidden = i != 0
            source.onChange = { [weak self] in self?.changed() }
            NotificationCenter.default.addObserver(self, selector: #selector(location), name: NSTextView.didChangeSelectionNotification, object: source.textView)
        }
        files.selectedSegment = 0
        files.target = self
        files.action = #selector(selectFile)
        files.segmentStyle = .rounded
        files.setAccessibilityLabel("Source file")
        sections.toolTip = "Jump to a section"
        sections.setAccessibilityLabel("Jump to a section")
        sections.autoenablesItems = false
        sections.addItem(withTitle: "Sections")
        sections.menu?.delegate = self
        sections.widthAnchor.constraint(equalToConstant: 106).isActive = true

        let find = icon("magnifyingglass", "Find in source  ⌘F", #selector(findText))
        run.target = self
        run.action = #selector(typeset)
        run.bezelStyle = .rounded
        run.bezelColor = .controlAccentColor
        run.image = NSImage(systemSymbolName: "play.fill", accessibilityDescription: nil)
        run.imagePosition = .imageLeading
        run.imageHugsTitle = true
        run.toolTip = "Save and typeset  ⌘R"
        let editorHeader = bar([files, sections, spacer(), find, run])
        position.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        position.textColor = .secondaryLabelColor
        let folder = icon("folder", "Show manuscript in Finder", #selector(reveal))
        let saveHint = NSTextField(labelWithString: "⌘S  Save and typeset")
        saveHint.font = .systemFont(ofSize: 11)
        saveHint.textColor = .secondaryLabelColor
        let editorFooter = bar([folder, position, spacer(), saveHint])
        addPanel(editor, top: editorHeader, bottom: editorFooter, min: 445)
        editor.layoutSubtreeIfNeeded()
        for source in sources { source.frame = editor.bounds }
        pdf.displayMode = .singlePageContinuous
        pdf.displayDirection = .vertical
        pdf.displaysPageBreaks = true
        pdf.autoScales = true
        pdf.backgroundColor = .underPageBackgroundColor
        NotificationCenter.default.addObserver(self, selector: #selector(pageChanged), name: .PDFViewPageChanged, object: pdf)
        pages.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        pages.alignment = .center
        pages.widthAnchor.constraint(greaterThanOrEqualToConstant: 54).isActive = true
        let rightHeader = bar([icon("chevron.up","Previous page",#selector(previousPage)), pages,
            icon("chevron.down","Next page",#selector(nextPage)),spacer(),
            icon("minus.magnifyingglass","Zoom out",#selector(zoomOut)),
            icon("arrow.up.left.and.down.right.and.arrow.up.right.and.down.left","Fit width",#selector(fit)),
            icon("plus.magnifyingglass","Zoom in",#selector(zoomIn)),spacer(),
            icon("arrow.up.forward.app","Open PDF in the default viewer",#selector(openPDF))])
        status.font = .systemFont(ofSize: 12)
        status.lineBreakMode = .byTruncatingTail
        status.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        spinner.style = .spinning
        spinner.controlSize = .small
        spinner.isDisplayedWhenStopped = false
        spinner.sizeToFit()
        let log = icon("text.alignleft","Open build log  ⇧⌘L",#selector(showLog))
        addPanel(pdf, top: rightHeader, bottom: bar([spinner, status, spacer(),log]), min: 360)

        content.layoutSubtreeIfNeeded()
        split.splitView.setPosition(content.bounds.width * 0.50, ofDividerAt: 0)
        content.layoutSubtreeIfNeeded()
        presentProject()
    }

    private func presentProject() {
        window.title = project.folder.lastPathComponent
        window.subtitle = "TeXWren"
        window.representedURL = project.sources[0]
        window.isDocumentEdited = false
        active = false
        for i in sources.indices { sources[i].load(saved[i]) }
        files.selectedSegment = 0
        selectFile()
        active = true
        pdf.document = nil
        loadPDF()
        pageChanged()
        let last = stamp(project.pdf)
        if pdf.document == nil {
            message("Ready  ·  ⌘R to typeset")
        } else if project.sources.contains(where: { stamp($0) > last }) {
            message("Source is newer than PDF. Typeset to refresh.", .systemOrange)
        } else { message("PDF ready  ·  Tectonic 0.17.0") }
        if let line = saved[0].components(separatedBy: "\n").firstIndex(where: { $0.hasPrefix("\\section*{Abstract}") }) {
            sources[0].goToLine(line + 1)
            let text = sources[0].textView
            if let layout = text.layoutManager {
                let index = layout.glyphIndexForCharacter(at: text.selectedRange.location)
                let lineBox = layout.lineFragmentRect(forGlyphAt: index, effectiveRange: nil)
                text.scroll(NSPoint(x: 0, y: max(0, lineBox.minY - 2 * lineBox.height)))
            }
        }
        location()
    }

    private func stamp(_ url: URL) -> Date {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }

    private func spacer() -> NSView {
        let blank = NSView()
        blank.setContentHuggingPriority(.init(1), for: .horizontal)
        return blank
    }

    private func icon(_ symbol: String, _ label: String, _ action: Selector) -> NSButton {
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: label) ??
                    NSImage(systemSymbolName: "arrow.left.and.right", accessibilityDescription: label)!
        let button = NSButton(image: image, target: self, action: action)
        button.toolTip = label
        button.bezelStyle = .accessoryBarAction
        button.isBordered = false
        button.widthAnchor.constraint(equalToConstant: 26).isActive = true
        return button
    }

    private func bar(_ controls: [NSView]) -> NSStackView {
        let stack = NSStackView(views: controls)
        stack.orientation = .horizontal
        stack.alignment = .centerY
        stack.distribution = .fill
        stack.spacing = 8
        stack.edgeInsets = NSEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
        stack.detachesHiddenViews = true
        return stack
    }

    private func addPanel(_ body: NSView, top: NSView, bottom: NSView, min: CGFloat) {
        let vc = NSViewController()
        vc.view = NSView(frame: NSRect(x: 0, y: 0, width: 600, height: 740))
        let root = vc.view
        let lines = [NSBox(), NSBox()]
        for line in lines { line.boxType = .separator }
        for v in [top, lines[0], body, lines[1], bottom] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
            v.leadingAnchor.constraint(equalTo: root.leadingAnchor).isActive = true
            v.trailingAnchor.constraint(equalTo: root.trailingAnchor).isActive = true
        }
        NSLayoutConstraint.activate([
            top.topAnchor.constraint(equalTo: root.topAnchor), top.heightAnchor.constraint(equalToConstant: 49),
            lines[0].topAnchor.constraint(equalTo: top.bottomAnchor), lines[0].heightAnchor.constraint(equalToConstant: 1),
            body.topAnchor.constraint(equalTo: lines[0].bottomAnchor), body.bottomAnchor.constraint(equalTo: lines[1].topAnchor),
            lines[1].bottomAnchor.constraint(equalTo: bottom.topAnchor), lines[1].heightAnchor.constraint(equalToConstant: 1),
            bottom.heightAnchor.constraint(equalToConstant: 32), bottom.bottomAnchor.constraint(equalTo: root.bottomAnchor)
        ])
        let item = NSSplitViewItem(viewController: vc)
        item.minimumThickness = min
        split.addSplitViewItem(item)
    }
}

extension Workspace: NSMenuDelegate {
    func menus() {
        let root = NSMenu()
        NSApp.mainMenu = root
        func menu(_ title: String) -> NSMenu {
            let m = NSMenu(title: title)
            let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            parent.submenu = m
            root.addItem(parent)
            return m
        }
        func item(_ menu: NSMenu, _ title: String, _ action: Selector, _ key: String = "",
                  _ flags: NSEvent.ModifierFlags = .command, _ target: AnyObject? = nil, tag: Int = 0) {
            let i = menu.addItem(withTitle: title, action: action, keyEquivalent: key)
            i.keyEquivalentModifierMask = flags
            i.target = target
            i.tag = tag
        }
        let app = menu("TeXWren")
        item(app, "About TeXWren", #selector(NSApplication.orderFrontStandardAboutPanel(_:)))
        item(app, "Quick Guide", #selector(guide), "?", .command, self)
        app.addItem(.separator())
        item(app, "Hide TeXWren", #selector(NSApplication.hide(_:)), "h")
        item(app, "Quit TeXWren", #selector(NSApplication.terminate(_:)), "q")
        let file = menu("File")
        item(file, "Open Project…", #selector(openProject), "o", .command, self)
        file.addItem(.separator())
        item(file, "Save and Typeset", #selector(typeset), "s", .command, self)
        item(file, "Save Sources Only", #selector(saveOnly), "s", [.command,.option], self)
        item(file, "Reload from Disk…", #selector(reload), "", [], self)
        file.addItem(.separator())
        item(file, "Show Manuscript in Finder", #selector(reveal), "o", [.command,.shift], self)
        item(file, "Show Previous Versions", #selector(versions), "", [], self)
        item(file, "Open PDF", #selector(openPDF), "p", [.command,.shift], self)
        file.addItem(.separator())
        item(file, "Close", #selector(NSWindow.performClose(_:)), "w")
        let edit = menu("Edit")
        item(edit, "Undo", Selector(("undo:")), "z")
        item(edit, "Redo", Selector(("redo:")), "z", [.command,.shift])
        edit.addItem(.separator())
        item(edit, "Cut", #selector(NSText.cut(_:)), "x")
        item(edit, "Copy", #selector(NSText.copy(_:)), "c")
        item(edit, "Paste", #selector(NSText.paste(_:)), "v")
        item(edit, "Select All", #selector(NSText.selectAll(_:)), "a")
        edit.addItem(.separator())
        item(edit, "Find in Source…", #selector(findText), "f", .command, self)
        item(edit, "Find and Replace…", #selector(replaceText), "f", [.command,.option], self)
        item(edit, "Find Next", #selector(NSTextView.performTextFinderAction(_:)), "g", .command, nil, tag: NSTextFinder.Action.nextMatch.rawValue)
        item(edit, "Find Previous", #selector(NSTextView.performTextFinderAction(_:)), "g", [.command,.shift], nil, tag: NSTextFinder.Action.previousMatch.rawValue)
        item(edit, "Go to Line…", #selector(goTo), "l", .command, self)
        edit.addItem(.separator())
        let spelling = NSMenu(title: "Spelling")
        edit.addItem(withTitle: spelling.title, action: nil, keyEquivalent: "").submenu = spelling
        item(spelling, "Check Spelling Now", #selector(NSText.checkSpelling(_:)), ";", .command, sources[0].textView)
        item(spelling, "Check Spelling While Typing", #selector(NSTextView.toggleContinuousSpellChecking(_:)),
             "", [], sources[0].textView)
        let build = menu("Build")
        item(build, "Typeset", #selector(typeset), "r", .command, self)
        item(build, "Show Build Log", #selector(showLog), "l", [.command,.shift], self)
        item(build, "Typeset and Fetch Missing Packages…", #selector(online), "", [], self)
        let view = menu("View")
        item(view, "Manuscript", #selector(switchTab(_:)), "1", .command, self, tag: 0)
        item(view, "Bibliography", #selector(switchTab(_:)), "2", .command, self, tag: 1)
        item(view, "Increase Source Text Size", #selector(resizeText(_:)), "=", [.command,.option], self, tag: 1)
        item(view, "Decrease Source Text Size", #selector(resizeText(_:)), "-", [.command,.option], self, tag: -1)
        view.addItem(.separator())
        item(view, "Zoom In on PDF", #selector(zoomIn), "=", .command, self)
        item(view, "Zoom Out of PDF", #selector(zoomOut), "-", .command, self)
        item(view, "Fit PDF", #selector(fit), "0", .command, self)
        item(view, "Enter Full Screen", #selector(NSWindow.toggleFullScreen(_:)), "f", [.command,.control])
        let windows = menu("Window")
        NSApp.windowsMenu = windows
        item(windows, "Minimize", #selector(NSWindow.performMiniaturize(_:)), "m")
        item(windows, "Zoom", #selector(NSWindow.performZoom(_:)))
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === sections.menu else { return }
        while menu.numberOfItems > 1 { menu.removeItem(at: 1) }
        let list = pane.textView.string.components(separatedBy: "\n")
        let prefixes = ["\\section{", "\\section*{", "\\subsection{", "\\subsection*{"]
        func jump(_ title: String, _ line: Int, _ indent: Int = 0) {
            let m = menu.addItem(withTitle: title, action: #selector(jumpTo(_:)), keyEquivalent: "")
            m.tag = line
            m.indentationLevel = indent
            m.target = self
        }
        jump("Beginning", 1)
        for (i, line) in list.enumerated() {
            if let prefix = prefixes.first(where: { line.hasPrefix($0) }) {
                jump(String(line.dropFirst(prefix.count).prefix(while: { $0 != "}" })), i+1, prefix.contains("sub") ? 1 : 0)
            } else if line.hasPrefix("\\printbibliography") {
                jump("References", i+1)
            } else if current == 1, line.hasPrefix("@"), let start = line.firstIndex(of: "{") {
                jump(String(line[line.index(after: start)...].prefix(while: { $0 != "," })), i+1)
            }
        }
    }
    @objc func jumpTo(_ item: NSMenuItem) { pane.goToLine(item.tag); pane.textView.centerSelectionInVisibleArea(nil) }
    @objc func selectFile() {
        for i in sources.indices { sources[i].isHidden = i != current }
        sections.item(at: 0)?.title = current == 0 ? "Sections" : "Cite keys"
        window.makeFirstResponder(pane.textView)
        location()
    }
    @objc func switchTab(_ item: NSMenuItem) { files.selectedSegment = item.tag; selectFile() }
    @objc func resizeText(_ item: NSMenuItem) {
        let size = max(10, min(30, (pane.textView.font?.pointSize ?? 14) + CGFloat(item.tag)))
        for p in sources { p.textView.font = .monospacedSystemFont(ofSize: size, weight: .regular) }
    }
    @objc func goTo() {
        let a = NSAlert()
        a.messageText = "Go to line"
        let t = NSTextField(frame: NSRect(x: 0, y: 0, width: 180, height: 25))
        a.accessoryView = t
        a.addButton(withTitle: "Go")
        a.addButton(withTitle: "Cancel")
        a.window.initialFirstResponder = t
        if a.runModal() == .alertFirstButtonReturn, let n = Int(t.stringValue), n > 0 {
            pane.goToLine(n)
            pane.textView.centerSelectionInVisibleArea(nil)
        }
    }
    private func find(_ action: NSTextFinder.Action) {
        window.makeFirstResponder(pane.textView)
        let item = NSMenuItem()
        item.tag = action.rawValue
        pane.textView.performTextFinderAction(item)
    }
    @objc func findText() { find(.showFindInterface) }
    @objc func replaceText() { find(.showReplaceInterface) }
    @objc func location() {
        guard active else { return }
        let head = (pane.textView.string as NSString).substring(to: pane.textView.selectedRange.location) as NSString
        let pos = head.range(of: "\n", options: .backwards)
        let col = pos.location == NSNotFound ? head.length + 1 : head.length - pos.location
        let line = (head as String).utf8.reduce(1) { $1 == 10 ? $0+1 : $0 }
        position.stringValue = "Line \(line)   Col \(col)"
    }
    @objc func pageChanged() {
        guard let doc = pdf.document, let p = pdf.currentPage else { pages.stringValue = "—"; return }
        let n = doc.index(for: p)
        if n != NSNotFound { pages.stringValue = "\(n+1) / \(doc.pageCount)" }
    }
    @objc func previousPage() { pdf.goToPreviousPage(nil) }
    @objc func nextPage() { pdf.goToNextPage(nil) }
    @objc func zoomIn() { pdf.zoomIn(nil) }
    @objc func zoomOut() { pdf.zoomOut(nil) }
    @objc func fit() { pdf.autoScales = true }
    @objc func reveal() {
        let file = project.sources[current]
        NSWorkspace.shared.activateFileViewerSelecting([FileManager.default.fileExists(atPath: file.path) ? file : project.sources[0]])
    }
    @objc func versions() {
        guard FileManager.default.fileExists(atPath: project.history.path) else {
            message("Previous versions appear after the first edit.")
            return
        }
        NSWorkspace.shared.open(project.history)
    }
    @objc func guide() {
        if let url = Bundle.main.url(forResource: "Guide", withExtension: "txt") { NSWorkspace.shared.open(url) }
    }
    @objc func openProject() {
        guard !busy else { message("Wait for the current build to finish."); return }
        guard let next = Project.choose() else { return }
        do { try switchProject(to: next) }
        catch { NSAlert(error: error).runModal() }
    }
    func switchProject(to next: Project) throws {
        guard next.folder.resolvingSymlinksInPath().path != project.folder.resolvingSymlinksInPath().path else { return }
        guard !busy else { message("Wait for the current build to finish."); return }
        let text = try next.read()
        guard mayClose() else { return }
        project = next
        saved = text
        presentProject()
    }
    @objc func showLog() {
        if !FileManager.default.fileExists(atPath: project.log.path) || !NSWorkspace.shared.open(project.log) { message("Typeset once to create the build log.") }
    }
    @objc func openPDF() {
        if !FileManager.default.fileExists(atPath: project.pdf.path) || !NSWorkspace.shared.open(project.pdf) { message("Typeset once to create the PDF.") }
    }
    func loadPDF() {
        guard let data = try? Data(contentsOf: project.pdf), let doc = PDFDocument(data: data), doc.pageCount > 0 else { return }
        let fitted = pdf.autoScales
        let scale = pdf.scaleFactor
        let dest = pdf.currentDestination
        let number = dest?.page.flatMap { pdf.document?.index(for: $0) }
        let first = pdf.document == nil
        pdf.document = doc
        if first || fitted { pdf.autoScales = true } else { pdf.scaleFactor = scale }
        if let n = number, let destination = dest, let p = doc.page(at: min(n, doc.pageCount-1)) {
            pdf.go(to: PDFDestination(page: p, at: destination.point))
        }
        pageChanged()
    }
}

extension Workspace {
    func message(_ text: String, _ color: NSColor = .secondaryLabelColor) {
        status.stringValue = text
        status.textColor = color
        status.toolTip = text
        status.setAccessibilityValue(text)
    }
    func changed() {
        guard active else { return }
        window.isDocumentEdited = dirty
        if !busy { message(dirty ? "Unsaved edits  ·  ⌘S to refresh PDF" : "Edits reverted") }
    }
    func install(_ data: [String]) {
        saved = data
        for i in sources.indices where sources[i].textView.string != data[i] {
            let pos = sources[i].textView.selectedRange.location
            sources[i].load(data[i])
            let r = NSRange(location: min(pos, (data[i] as NSString).length), length: 0)
            sources[i].textView.setSelectedRange(r)
            sources[i].textView.scrollRangeToVisible(r)
        }
        window.isDocumentEdited = false
        location()
    }
    @objc func reload() {
        if dirty {
            let a = NSAlert()
            a.messageText = "Discard unsaved changes and reload both files?"
            a.addButton(withTitle: "Cancel")
            a.addButton(withTitle: "Discard and Reload")
            if a.runModal() != .alertSecondButtonReturn { return }
        }
        do { install(try project.read()); message("Source reloaded. Typeset to refresh the PDF.") }
        catch { NSAlert(error: error).runModal() }
    }
    func windowDidBecomeKey(_ notification: Notification) {
        guard active, let latest = try? project.read(), latest != saved else { return }
        if dirty {
            message("Source changed on disk. Your edits are still open.", .systemOrange)
        } else {
            install(latest)
            message("Source updated on disk. Typeset to refresh.", .systemOrange)
        }
    }
    @discardableResult func save() -> Bool {
        do {
            let latest = try project.read()
            if !dirty && saved != latest { install(latest) }
            let text = input
            try project.save(text, replacing: saved)
            saved = text
            window.isDocumentEdited = false
            return true
        } catch {
            NSAlert(error: error).runModal()
            return false
        }
    }
    @objc func saveOnly() {
        if save() { message("Source saved. Typeset to refresh the PDF.") }
    }
    @objc func typeset() { build(offline: true) }
    @objc func online() {
        let a = NSAlert()
        a.messageText = "Allow Tectonic to fetch missing TeX packages?"
        a.informativeText = "Only this build will use the network to obtain package files. Ordinary builds run offline."
        a.addButton(withTitle: "Fetch and Typeset")
        a.addButton(withTitle: "Cancel")
        if a.runModal() == .alertFirstButtonReturn { build(offline: false) }
    }
    private func build(offline: Bool) {
        guard save() else { return }
        if busy { queued = offline; message("Saved  ·  Another build is queued…"); return }
        busy = true
        let data = saved, project = self.project
        spinner.startAnimation(nil)
        run.isEnabled = false
        message(offline ? "Typesetting locally…" : "Typesetting with package downloads enabled…")
        let start = Date()
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try project.compile(data, offline: offline) }
            DispatchQueue.main.async { [self] in
                busy = false
                spinner.stopAnimation(nil)
                run.isEnabled = true
                switch result {
                case .success(let info):
                    loadPDF()
                    if dirty { message("PDF built from saved text. Unsaved edits remain.", .systemOrange) }
                    else if let warn = info.warning { message("PDF built  ·  " + warn, .systemOrange) }
                    else {
                        let time = String(format: "%.1f", Date().timeIntervalSince(start))
                        message("PDF updated  ·  \(info.pageCountDescription)  ·  \(time) s")
                    }
                case .failure(let error):
                    message("Build failed  ·  " + error.localizedDescription, .systemRed)
                    if queued == nil && !testing {
                        let a = NSAlert()
                        a.messageText = "Couldn’t update the PDF"
                        a.informativeText = error.localizedDescription + "\n\nYour source is saved. Any previous PDF is unchanged." +
                            (offline ? "\n\nIf this is your first build or a package is missing, use Build → Typeset and Fetch Missing Packages." : "")
                        a.addButton(withTitle: "OK")
                        a.addButton(withTitle: "Open Build Log")
                        a.beginSheetModal(for: window) { choice in
                            if choice == .alertSecondButtonReturn { self.showLog() }
                        }
                    }
                }
                if let next = queued {
                    queued = nil
                    if dirty { message("New unsaved edits. Save again to update the PDF.", .systemOrange) }
                    else { build(offline: next) }
                }
            }
        }
    }
    func mayClose() -> Bool {
        if busy {
            let a = NSAlert()
            a.messageText = "Typesetting is in progress"
            a.informativeText = "Wait for the PDF to finish, then close this window."
            a.runModal()
            return false
        }
        guard active && dirty else { return true }
        let a = NSAlert()
        a.messageText = "Save changes to the manuscript?"
        a.informativeText = "You can typeset the saved source next time you open the editor."
        a.addButton(withTitle: "Save Sources")
        a.addButton(withTitle: "Cancel")
        a.addButton(withTitle: "Discard Changes")
        switch a.runModal() {
        case .alertFirstButtonReturn: return save()
        case .alertThirdButtonReturn: active = false; return true
        default: return false
        }
    }
    func windowShouldClose(_ sender: NSWindow) -> Bool { mayClose() }
}
