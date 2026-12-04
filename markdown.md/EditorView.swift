import AppKit

final class MarkdownEditorScrollView: NSScrollView, NSTextViewDelegate {
    let textView = MarkdownTextView(frame: .zero)

    var onTextChange: ((String) -> Void)?
    var onSelectionChange: ((NSRange) -> Void)?
    var onVisualStyleChange: (() -> Void)?
    var onVisibleLineChange: ((Double) -> Void)?

    private static let headingRegex = try? NSRegularExpression(pattern: #"(?m)^[ ]{0,3}#{1,6}[ \t]+.*$"#)
    private static let quoteRegex = try? NSRegularExpression(pattern: #"(?m)^[ ]{0,3}>\s?.*$"#)
    private static let listRegex = try? NSRegularExpression(pattern: #"(?m)^\s*(?:[-*+]|\d+\.)\s+"#)
    private static let taskRegex = try? NSRegularExpression(pattern: #"(?m)^\s*[-*+]\s+\[[ xX]\]"#)
    private static let boldRegex = try? NSRegularExpression(pattern: #"\*\*[^*\n]+\*\*|__[^_\n]+__"#)
    private static let strikeRegex = try? NSRegularExpression(pattern: #"~~[^~\n]+~~"#)
    private static let linkRegex = try? NSRegularExpression(pattern: #"!?\[[^\]]+\]\([^)]+\)"#)
    private static let wikiLinkRegex = try? NSRegularExpression(pattern: #"(?<!\!)\[\[[^\]\r\n]+\]\]"#)
    private static let inlineCodeRegex = try? NSRegularExpression(pattern: #"`[^`\n]+`"#)
    private static let listContinuePatterns: [NSRegularExpression] = [
        #"^(\s*[-*+]\s+\[[ xX]\]\s+)(.*)$"#,
        #"^(\s*[-*+]\s+)(.*)$"#,
        #"^(\s*)(\d+)\.\s+(.*)$"#,
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    private var lastLaidOutWidth: CGFloat = -1
    private var isApplyingExternalText = false
    private var preferences = AppAppearancePreferences.defaults
    private var highlightedRange: NSRange?
    private var currentLineRange: NSRange?
    private var syntaxWorkItem: DispatchWorkItem?
    private var typewriterScrolling = false
    private var baseURL: URL?
    private var documentName: String?
    private var imageAssetFolderMode = AppSettings.defaultImageAssetFolderMode
    private var compressPastedImages = AppSettings.defaultCompressPastedImages
    private var workspaceLinkTargets: [String] = []
    private var suppressScrollSyncUntil = Date.distantPast
    private lazy var wikiCompletion = WikiLinkCompletionController { [weak self] target in
        self?.insertWikiLinkCompletion(target)
    }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        configureScrollView()
        configureTextView()
        documentView = textView
        contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(scrollViewBoundsDidChange(_:)),
            name: NSView.boundsDidChangeNotification,
            object: contentView
        )
        updateTextViewLayout(force: true)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        syntaxWorkItem?.cancel()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(
        text: String,
        preferences: AppAppearancePreferences,
        typewriterScrolling: Bool = false,
        baseURL: URL? = nil,
        documentName: String? = nil,
        imageAssetFolderMode: String = AppSettings.defaultImageAssetFolderMode,
        compressPastedImages: Bool = AppSettings.defaultCompressPastedImages,
        workspaceLinkTargets: [String] = []
    ) {
        let preferencesChanged = self.preferences != preferences
        self.preferences = preferences
        self.typewriterScrolling = typewriterScrolling
        self.baseURL = baseURL
        self.documentName = documentName
        self.imageAssetFolderMode = imageAssetFolderMode
        self.compressPastedImages = compressPastedImages
        self.workspaceLinkTargets = workspaceLinkTargets

        if preferencesChanged {
            applyPreferences()
        }

        if textView.string != text {
            let currentSelection = textView.selectedRange()
            let newLength = (text as NSString).length
            let selectionLocation = min(currentSelection.location, newLength)
            let selectionLength = min(
                currentSelection.length,
                max(newLength - selectionLocation, 0)
            )

            isApplyingExternalText = true
            textView.string = text
            textView.setSelectedRange(
                NSRange(location: selectionLocation, length: selectionLength)
            )
            isApplyingExternalText = false

            applyPreferences()
            applySyntaxHighlighting()
            updateTextViewLayout(force: true)
        } else {
            updateTextViewLayout(force: preferencesChanged)
            if preferencesChanged { scheduleSyntaxHighlighting() }
        }
    }

    override func layout() {
        super.layout()
        updateTextViewLayout(force: contentSize.width > 0 && textView.frame.width <= 1)
    }

    override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateTextViewLayout(force: true)
        textView.setNeedsDisplay(textView.bounds)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            self?.updateTextViewLayout(force: true)
            if let self {
                self.textView.setNeedsDisplay(self.textView.bounds)
            }
        }
    }

    func textDidChange(_ notification: Notification) {
        guard !isApplyingExternalText else { return }
        onTextChange?(textView.string)
        updateTextViewLayout(force: true)
        scheduleSyntaxHighlighting()
        updateCurrentLineHighlight()
        centerInsertionPointIfNeeded()
        updateWikiLinkCompletion()
    }

    func textViewDidChangeSelection(_ notification: Notification) {
        let range = textView.selectedRange()
        onSelectionChange?(range)
        updateCurrentLineHighlight()
        centerInsertionPointIfNeeded()
        updateWikiLinkCompletion()
    }

    func reveal(_ range: NSRange) {
        let safeRange = MarkdownSelectionMapper.clampedRange(
            range,
            length: (textView.string as NSString).length
        )
        textView.setSelectedRange(safeRange)
        textView.scrollRangeToVisible(safeRange)
        window?.makeFirstResponder(textView)
    }

    func scrollToLine(_ line: Double) {
        guard line.isFinite,
              line >= 1,
              let layoutManager = textView.layoutManager
        else { return }

        let nsText = textView.string as NSString
        guard nsText.length > 0 else { return }

        let wholeLine = max(1, Int(floor(line)))
        let fraction = max(0, min(1, line - floor(line)))

        var currentLine = 1
        var charIndex = 0
        while currentLine < wholeLine && charIndex < nsText.length {
            let range = nsText.lineRange(for: NSRange(location: charIndex, length: 0))
            let next = NSMaxRange(range)
            if next <= charIndex { break }
            charIndex = next
            currentLine += 1
        }

        let safeChar = min(charIndex, max(nsText.length - 1, 0))
        let glyphIndex = layoutManager.glyphIndexForCharacter(at: safeChar)
        let lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let targetY = lineRect.minY + (lineRect.height * CGFloat(fraction)) + textView.textContainerInset.height
        let maxOffsetY = max(0, textView.frame.height - contentSize.height)
        let clampedY = min(max(targetY - 12, 0), maxOffsetY)

        suppressScrollSyncUntil = Date().addingTimeInterval(0.22)
        contentView.scroll(to: NSPoint(x: 0, y: clampedY))
        reflectScrolledClipView(contentView)
    }

    @objc private func scrollViewBoundsDidChange(_ notification: Notification) {
        guard Date() >= suppressScrollSyncUntil,
              let onVisibleLineChange,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer
        else { return }

        let nsText = textView.string as NSString
        guard nsText.length > 0 else { return }

        let topPoint = NSPoint(
            x: 0,
            y: max(0, contentView.bounds.minY - textView.textContainerInset.height + 12)
        )
        let glyphIndex = layoutManager.glyphIndex(for: topPoint, in: textContainer)
        let charIndex = layoutManager.characterIndexForGlyph(at: glyphIndex)
        let lineInfo = MarkdownTextUtilities.lineAndColumn(in: textView.string, location: charIndex)
        let lineRect = layoutManager.lineFragmentRect(forGlyphAt: glyphIndex, effectiveRange: nil)
        let fraction: Double
        if lineRect.height > 0 {
            fraction = min(max(Double((topPoint.y - lineRect.minY) / lineRect.height), 0), 0.99)
        } else {
            fraction = 0
        }
        onVisibleLineChange(Double(lineInfo.line) + fraction)
    }

    @discardableResult
    func formatCurrentTable() -> Bool {
        let selection = textView.selectedRange()
        guard let located = MarkdownTableUtilities.table(at: selection.location, in: textView.string) else {
            return false
        }
        let formatted = located.model.formattedMarkdown()
        replaceCharacters(
            in: located.range,
            with: formatted,
            selectedRange: NSRange(location: located.range.location, length: (formatted as NSString).length)
        )
        return true
    }

    func applyTemporaryHighlight(_ range: NSRange?) {
        clearTemporaryHighlight()

        guard let range else { return }
        let textLength = (textView.string as NSString).length
        guard textLength > 0, let layoutManager = textView.layoutManager else { return }

        let safeRange = MarkdownSelectionMapper.clampedRange(range, length: textLength)
        let visibleRange = safeRange.length > 0
            ? safeRange
            : MarkdownSelectionMapper.expandedLineRange(for: safeRange, in: textView.string)
        guard visibleRange.length > 0 else { return }

        layoutManager.addTemporaryAttribute(
            .backgroundColor,
            value: NSColor.systemYellow.withAlphaComponent(0.28),
            forCharacterRange: visibleRange
        )
        highlightedRange = visibleRange
        textView.setNeedsDisplay(textView.bounds)
    }

    func clearTemporaryHighlight() {
        guard let highlightedRange,
              let layoutManager = textView.layoutManager
        else {
            return
        }

        let textLength = (textView.string as NSString).length
        let safeRange = MarkdownSelectionMapper.clampedRange(
            highlightedRange,
            length: textLength
        )

        if safeRange.length > 0 {
            layoutManager.removeTemporaryAttribute(
                .backgroundColor,
                forCharacterRange: safeRange
            )
        }

        self.highlightedRange = nil
        updateCurrentLineHighlight()
        textView.setNeedsDisplay(textView.bounds)
    }

    func applyFormatting(_ action: MarkdownFormattingAction) {
        switch action {
        case .heading1:
            applyHeading(level: 1)
        case .heading2:
            applyHeading(level: 2)
        case .heading3:
            applyHeading(level: 3)
        case .bold:
            wrapSelection(prefix: "**", suffix: "**", placeholder: AppText.text(.placeholderText, language: AppSettings.currentLanguage))
        case .italic:
            wrapSelection(prefix: "*", suffix: "*", placeholder: AppText.text(.placeholderText, language: AppSettings.currentLanguage))
        case .strikethrough:
            wrapSelection(prefix: "~~", suffix: "~~", placeholder: AppText.text(.placeholderText, language: AppSettings.currentLanguage))
        case .inlineCode:
            wrapSelection(prefix: "`", suffix: "`", placeholder: "code")
        case .link:
            applyLink()
        case .quote:
            applyLinePrefix("> ")
        case .unorderedList:
            applyLinePrefix("- ")
        case .orderedList:
            applyOrderedList()
        case .taskList:
            applyLinePrefix("- [ ] ")
        case .codeBlock:
            applyCodeBlock()
        case .table:
            insertBlock("""
            | \(AppText.text(.tableHeader, language: AppSettings.currentLanguage)) | \(AppText.text(.tableContent, language: AppSettings.currentLanguage)) |
            | --- | --- |
            | \(AppText.text(.tableItem, language: AppSettings.currentLanguage)) | \(AppText.text(.tableDescription, language: AppSettings.currentLanguage)) |
            """)
        case .divider:
            insertBlock("---")
        }
    }

    private func configureScrollView() {
        borderType = .noBorder
        drawsBackground = true
        backgroundColor = preferences.editorBackgroundColor
        hasVerticalScroller = true
        hasHorizontalScroller = false
        autohidesScrollers = true
        hasVerticalRuler = false
        rulersVisible = false
    }

    private func configureTextView() {
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.importsGraphics = false
        textView.allowsUndo = true
        textView.usesFindBar = true
        textView.drawsBackground = true
        textView.backgroundColor = preferences.editorBackgroundColor
        textView.delegate = self
        textView.markdownKeyHandler = { [weak self] event in
            self?.handleMarkdownKey(event) ?? false
        }
        textView.smartPasteHandler = { [weak self] pasteboard in
            self?.handleSmartURLPaste(from: pasteboard) ?? false
        }
        textView.imagePasteHandler = { [weak self] pasteboard in
            if self?.insertMarkdownFileLinks(from: pasteboard) == true { return true }
            return self?.insertImages(from: pasteboard) ?? false
        }
        textView.textContainerInset = NSSize(width: 18, height: 18)
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.heightTracksTextView = false
        textView.textContainer?.lineFragmentPadding = 0
        textView.minSize = .zero
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )

        applyPreferences()
        textView.setAccessibilityLabel(
            AppSettings.currentLanguage == AppLanguage.english ? "Markdown Editor" : "Markdown 编辑器"
        )
        textView.setAccessibilityIdentifier("markdown.editor")
    }

    private func updateTextViewLayout(force: Bool) {
        guard
            let textContainer = textView.textContainer,
            let layoutManager = textView.layoutManager
        else {
            return
        }

        let availableWidth = max(contentSize.width, 0)
        guard force || abs(availableWidth - lastLaidOutWidth) > 0.5 else { return }

        lastLaidOutWidth = availableWidth

        let horizontalInsets = textView.textContainerInset.width * 2
        let verticalInsets = textView.textContainerInset.height * 2
        let containerWidth = max(availableWidth - horizontalInsets, 0)

        textView.minSize = NSSize(width: availableWidth, height: 0)
        textView.maxSize = NSSize(
            width: availableWidth,
            height: CGFloat.greatestFiniteMagnitude
        )
        textContainer.containerSize = NSSize(
            width: containerWidth,
            height: CGFloat.greatestFiniteMagnitude
        )

        layoutManager.ensureLayout(for: textContainer)

        let usedRect = layoutManager.usedRect(for: textContainer)
        let fittedHeight = ceil(usedRect.height + verticalInsets)
        let frameHeight = max(fittedHeight, contentSize.height)

        textView.frame = NSRect(
            x: 0,
            y: 0,
            width: availableWidth,
            height: frameHeight
        )

        clampScrollPosition()
    }

    private func clampScrollPosition() {
        let maxOffsetY = max(0, textView.frame.height - contentSize.height)
        let currentOrigin = contentView.bounds.origin

        let clampedOrigin = NSPoint(
            x: 0,
            y: min(max(currentOrigin.y, 0), maxOffsetY)
        )

        if currentOrigin != clampedOrigin {
            contentView.scroll(to: clampedOrigin)
            reflectScrolledClipView(contentView)
        }
    }

    private func applyPreferences() {
        backgroundColor = preferences.editorBackgroundColor
        contentView.drawsBackground = true
        contentView.backgroundColor = preferences.editorBackgroundColor
        textView.backgroundColor = preferences.editorBackgroundColor
        textView.textColor = preferences.editorTextColor
        textView.insertionPointColor = preferences.editorTextColor
        textView.selectedTextAttributes = [
            .backgroundColor: NSColor.controlAccentColor.withAlphaComponent(0.72),
            .foregroundColor: NSColor.white,
        ]
        textView.font = preferences.editorFont

        var typingAttributes = textView.typingAttributes
        typingAttributes[.font] = preferences.editorFont
        typingAttributes[.foregroundColor] = preferences.editorTextColor
        textView.typingAttributes = typingAttributes

        if let textStorage = textView.textStorage, textStorage.length > 0 {
            textStorage.addAttributes(
                [
                    .font: preferences.editorFont,
                    .foregroundColor: preferences.editorTextColor,
                ],
                range: NSRange(location: 0, length: textStorage.length)
            )
        }

        textView.setNeedsDisplay(textView.bounds)
        onVisualStyleChange?()
    }

    private func scheduleSyntaxHighlighting() {
        syntaxWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.applySyntaxHighlighting()
        }
        syntaxWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: workItem)
    }

    private func applySyntaxHighlighting() {
        guard !isApplyingExternalText,
              let storage = textView.textStorage,
              storage.length > 0
        else { return }

        let fullRange = NSRange(location: 0, length: storage.length)
        let text = storage.string
        let frontMatter = MarkdownTextUtilities.frontMatterRange(in: text)
        let fencedCodeRanges = MarkdownTextUtilities.fencedCodeBlockRanges(in: text)

        var excludedRanges = fencedCodeRanges
        if let frontMatter {
            excludedRanges.append(frontMatter)
        }

        func intersectsExcluded(_ range: NSRange) -> Bool {
            excludedRanges.contains { NSIntersectionRange($0, range).length > 0 }
        }

        storage.beginEditing()
        storage.setAttributes(
            [
                .font: preferences.editorFont,
                .foregroundColor: preferences.editorTextColor,
            ],
            range: fullRange
        )

        let headingFont = NSFont.boldSystemFont(ofSize: CGFloat(max(8, min(preferences.editorFontSize, 72))))
        let rules: [(NSRegularExpression?, NSColor, NSFont?)] = [
            (Self.headingRegex, .systemBlue, headingFont),
            (Self.quoteRegex, .systemTeal, nil),
            (Self.listRegex, .systemOrange, nil),
            (Self.taskRegex, .systemGreen, nil),
            (Self.boldRegex, .systemPurple, nil),
            (Self.strikeRegex, .systemGray, nil),
            (Self.linkRegex, .systemIndigo, nil),
            (Self.wikiLinkRegex, .systemCyan, nil),
            (Self.inlineCodeRegex, .systemPink, nil),
        ]

        for (expression, color, font) in rules {
            guard let expression else { continue }
            for match in expression.matches(in: text, range: fullRange) {
                if intersectsExcluded(match.range) { continue }
                storage.addAttribute(.foregroundColor, value: color, range: match.range)
                if let font { storage.addAttribute(.font, value: font, range: match.range) }
            }
        }

        if let frontMatter {
            let safeFM = MarkdownSelectionMapper.clampedRange(frontMatter, length: storage.length)
            if safeFM.length > 0 {
                storage.addAttribute(.foregroundColor, value: NSColor.systemBrown, range: safeFM)
            }
        }

        let codeColor = AppSettings.isDarkColor(preferences.editorBackgroundColor)
            ? NSColor.systemMint
            : NSColor.systemTeal
        for codeRange in fencedCodeRanges {
            let safeCode = MarkdownSelectionMapper.clampedRange(codeRange, length: storage.length)
            if safeCode.length > 0 {
                storage.addAttribute(.foregroundColor, value: codeColor, range: safeCode)
            }
        }

        storage.endEditing()
        updateCurrentLineHighlight()
    }

    private func updateCurrentLineHighlight() {
        guard let layoutManager = textView.layoutManager else { return }
        let nsText = textView.string as NSString
        let textLength = nsText.length

        if let currentLineRange {
            let safePrevious = MarkdownSelectionMapper.clampedRange(currentLineRange, length: textLength)
            if safePrevious.length > 0 {
                layoutManager.removeTemporaryAttribute(.backgroundColor, forCharacterRange: safePrevious)
            }
        }

        guard textLength > 0 else {
            currentLineRange = nil
            return
        }

        let location = min(textView.selectedRange().location, max(textLength - 1, 0))
        let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
        layoutManager.addTemporaryAttribute(
            .backgroundColor,
            value: preferences.editorTextColor.withAlphaComponent(0.055),
            forCharacterRange: lineRange
        )
        currentLineRange = lineRange

        if let highlightedRange {
            let safeHighlight = MarkdownSelectionMapper.clampedRange(highlightedRange, length: textLength)
            if safeHighlight.length > 0 {
                layoutManager.addTemporaryAttribute(
                    .backgroundColor,
                    value: NSColor.systemYellow.withAlphaComponent(0.28),
                    forCharacterRange: safeHighlight
                )
            }
        }
    }

    private func centerInsertionPointIfNeeded() {
        guard typewriterScrolling,
              let layoutManager = textView.layoutManager,
              let textContainer = textView.textContainer,
              !textView.string.isEmpty
        else { return }
        let character = min(
            textView.selectedRange().location,
            max((textView.string as NSString).length - 1, 0)
        )
        let glyph = layoutManager.glyphIndexForCharacter(at: character)
        var rect = layoutManager.boundingRect(
            forGlyphRange: NSRange(location: glyph, length: 0),
            in: textContainer
        )
        rect.origin.y += textView.textContainerInset.height
        let targetY = max(0, rect.midY - contentSize.height / 2)
        contentView.scroll(to: NSPoint(x: 0, y: targetY))
        reflectScrolledClipView(contentView)
    }

    private func handleMarkdownKey(_ event: NSEvent) -> Bool {
        // Never intercept keys while an IME (e.g., Chinese Pinyin) is composing text.
        guard !textView.hasMarkedText() else { return false }

        if wikiCompletion.isShown {
            switch event.keyCode {
            case 125: // Down arrow
                wikiCompletion.moveSelection(delta: 1)
                return true
            case 126: // Up arrow
                wikiCompletion.moveSelection(delta: -1)
                return true
            case 36, 76, 48: // Return / Enter / Tab
                return wikiCompletion.confirmSelection()
            case 53: // Escape
                wikiCompletion.dismiss()
                return true
            default:
                break
            }
        }

        let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let characters = event.charactersIgnoringModifiers ?? ""

        if modifiers.isDisjoint(with: [.command, .control, .option]),
           (event.keyCode == 48 || characters == "\t" || characters == "\u{19}") {
            adjustIndent(outdent: modifiers.contains(.shift))
            return true
        }
        if modifiers.isDisjoint(with: [.command, .control, .option]),
           (event.keyCode == 36 || event.keyCode == 76) {
            return continueList()
        }
        guard modifiers.isDisjoint(with: [.command, .control, .option]),
              let character = characters.first
        else { return false }

        let nsText = textView.string as NSString
        let range = textView.selectedRange()

        // Skip over an existing closing delimiter before considering auto-pairing.
        if [")", "]", "}", "\"", "'"].contains(character),
           range.length == 0,
           range.location < nsText.length,
           nsText.substring(with: NSRange(location: range.location, length: 1)) == String(character) {
            textView.setSelectedRange(NSRange(location: range.location + 1, length: 0))
            return true
        }

        let pairs: [Character: Character] = ["(": ")", "[": "]", "{": "}", "\"": "\"", "'": "'"]
        if let closing = pairs[character] {
            // Avoid auto-pairing quotes immediately after alphanumeric characters (e.g., don't, it's).
            if (character == "'" || character == "\""),
               range.length == 0,
               range.location > 0 {
                let prevStr = nsText.substring(with: NSRange(location: range.location - 1, length: 1))
                if let prevScalar = prevStr.unicodeScalars.first,
                   CharacterSet.alphanumerics.contains(prevScalar) {
                    return false
                }
            }

            let selected = selectedText(in: range)
            let replacement = "\(character)\(selected)\(closing)"
            let nextRange = selected.isEmpty
                ? NSRange(location: range.location + 1, length: 0)
                : NSRange(location: range.location + 1, length: (selected as NSString).length)
            replaceCharacters(in: range, with: replacement, selectedRange: nextRange)
            return true
        }
        return false
    }

    private func continueList() -> Bool {
        let selection = textView.selectedRange()
        guard selection.length == 0 else { return false }
        let nsText = textView.string as NSString
        let location = min(selection.location, nsText.length)
        let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
        let rawLine = nsText.substring(with: lineRange)
        let line = rawLine.trimmingCharacters(in: .newlines)
        guard !line.isEmpty else { return false }

        let nsLine = line as NSString
        for (index, expression) in Self.listContinuePatterns.enumerated() {
            guard let match = expression.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length))
            else { continue }
            let prefix: String
            let contentRange: NSRange
            if index == 2 {
                let indent = nsLine.substring(with: match.range(at: 1))
                let number = Int(nsLine.substring(with: match.range(at: 2))) ?? 0
                prefix = "\(indent)\(number + 1). "
                contentRange = match.range(at: 3)
            } else {
                let rawPrefix = nsLine.substring(with: match.range(at: 1))
                prefix = index == 0
                    ? rawPrefix.replacingOccurrences(of: #"\[[ xX]\]"#, with: "[ ]", options: .regularExpression)
                    : rawPrefix
                contentRange = match.range(at: 2)
            }

            let markerEnd = lineRange.location + contentRange.location
            guard location >= markerEnd else { return false }

            if contentRange.length == 0 {
                let contentOnlyRange = NSRange(location: lineRange.location, length: nsLine.length)
                replaceCharacters(
                    in: contentOnlyRange,
                    with: "",
                    selectedRange: NSRange(location: lineRange.location, length: 0)
                )
            } else {
                replaceCharacters(
                    in: selection,
                    with: "\n\(prefix)",
                    selectedRange: NSRange(location: location + 1 + (prefix as NSString).length, length: 0)
                )
            }
            return true
        }
        return false
    }

    private func adjustIndent(outdent: Bool) {
        let range = selectedLineRange()
        let text = selectedText(in: range)
        let lines = text.components(separatedBy: "\n")
        let replacement = lines.map { line in
            if outdent {
                if line.hasPrefix("    ") { return String(line.dropFirst(4)) }
                if line.hasPrefix("\t") { return String(line.dropFirst()) }
                return line
            }
            return line.isEmpty ? line : "    " + line
        }.joined(separator: "\n")
        replaceCharacters(
            in: range,
            with: replacement,
            selectedRange: NSRange(location: range.location, length: (replacement as NSString).length)
        )
    }

    @discardableResult
    func handleSmartURLPaste(from pasteboard: NSPasteboard) -> Bool {
        let range = textView.selectedRange()
        guard range.length > 0,
              let raw = pasteboard.string(forType: .string)
        else { return false }

        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("\n"),
              !trimmed.contains("\r"),
              !trimmed.contains(" "),
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              (scheme == "https" || scheme == "http"),
              let host = url.host,
              !host.isEmpty
        else { return false }

        let selected = selectedText(in: range)
        guard !selected.isEmpty else { return false }
        let replacement = "[\(selected)](\(trimmed))"
        replaceCharacters(
            in: range,
            with: replacement,
            selectedRange: NSRange(location: range.location + (replacement as NSString).length, length: 0)
        )
        return true
    }

    private func insertMarkdownFileLinks(from pasteboard: NSPasteboard) -> Bool {
        let fileURLs = pasteboard.readObjects(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true,
        ]) as? [URL] ?? []

        let markdownExts: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn"]
        let mdURLs = fileURLs.filter { markdownExts.contains($0.pathExtension.lowercased()) }
        guard !mdURLs.isEmpty else { return false }

        let snippets = mdURLs.map { url -> String in
            let title = url.deletingPathExtension().lastPathComponent
            let linkPath = Self.relativePath(from: baseURL, to: url)
                .addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? url.lastPathComponent
            return "[\(title)](\(linkPath))"
        }

        let range = textView.selectedRange()
        let replacement = snippets.joined(separator: "\n")
        replaceCharacters(
            in: range,
            with: replacement,
            selectedRange: NSRange(location: range.location + (replacement as NSString).length, length: 0)
        )
        return true
    }

    static func relativePath(from baseDirectory: URL?, to targetURL: URL) -> String {
        guard let baseDirectory else { return targetURL.lastPathComponent }
        let baseComponents = baseDirectory.standardizedFileURL.pathComponents
        let targetComponents = targetURL.standardizedFileURL.pathComponents

        var sharedCount = 0
        while sharedCount < baseComponents.count
            && sharedCount < targetComponents.count
            && baseComponents[sharedCount] == targetComponents[sharedCount] {
            sharedCount += 1
        }

        let upMoves = Array(repeating: "..", count: max(baseComponents.count - sharedCount, 0))
        let downMoves = Array(targetComponents[sharedCount...])
        let combined = (upMoves + downMoves).joined(separator: "/")
        return combined.isEmpty ? targetURL.lastPathComponent : combined
    }

    private func insertImages(from pasteboard: NSPasteboard) -> Bool {
        guard let baseURL else { return false }
        let fileURLs = pasteboard.readObjects(forClasses: [NSURL.self], options: [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: NSImage.imageTypes,
        ]) as? [URL] ?? []

        var imageData: [(Data, String)] = fileURLs.compactMap { url in
            guard let data = try? Data(contentsOf: url) else { return nil }
            let ext = url.pathExtension.isEmpty ? "png" : url.pathExtension.lowercased()
            if compressPastedImages, let image = NSImage(data: data),
               let compressed = Self.compressedImageData(from: image) {
                return compressed
            }
            return (data, ext)
        }
        if imageData.isEmpty,
           let image = NSImage(pasteboard: pasteboard) {
            if compressPastedImages, let compressed = Self.compressedImageData(from: image) {
                imageData = [compressed]
            } else if let tiff = image.tiffRepresentation,
                      let representation = NSBitmapImageRep(data: tiff),
                      let png = representation.representation(using: .png, properties: [:]) {
                imageData = [(png, "png")]
            }
        }
        guard !imageData.isEmpty else { return false }

        let relativeFolder: String
        if imageAssetFolderMode == AppSettings.ImageAssetFolderMode.perDocument,
           let docName = documentName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !docName.isEmpty {
            let safeDocFolder = docName
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            relativeFolder = "Assets/\(safeDocFolder)"
        } else {
            relativeFolder = "Assets"
        }

        let assetsURL = baseURL.appendingPathComponent(relativeFolder, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: assetsURL, withIntermediateDirectories: true)
            var snippets: [String] = []
            for (data, fileExtension) in imageData {
                let filename = "image-\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(6)).\(fileExtension.lowercased())"
                let destination = assetsURL.appendingPathComponent(filename)
                try data.write(to: destination, options: .atomic)
                let encodedFolder = relativeFolder.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? relativeFolder
                snippets.append("![\(destination.deletingPathExtension().lastPathComponent)](\(encodedFolder)/\(filename))")
            }
            let range = textView.selectedRange()
            let replacement = snippets.joined(separator: "\n")
            replaceCharacters(
                in: range,
                with: replacement,
                selectedRange: NSRange(location: range.location + (replacement as NSString).length, length: 0)
            )
            return true
        } catch {
            NSSound.beep()
            return false
        }
    }

    private static func compressedImageData(from image: NSImage, maxWidth: CGFloat = 1600) -> (Data, String)? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff)
        else { return nil }

        let originalWidth = CGFloat(rep.pixelsWide)
        let originalHeight = CGFloat(rep.pixelsHigh)
        guard originalWidth > 0, originalHeight > 0 else { return nil }

        let targetRep: NSBitmapImageRep
        if originalWidth > maxWidth {
            let scale = maxWidth / originalWidth
            let newWidth = max(1, Int((originalWidth * scale).rounded()))
            let newHeight = max(1, Int((originalHeight * scale).rounded()))
            guard let resized = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: newWidth,
                pixelsHigh: newHeight,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
            ) else { return nil }
            resized.size = NSSize(width: newWidth, height: newHeight)
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: resized)
            NSGraphicsContext.current?.imageInterpolation = .high
            image.draw(
                in: NSRect(x: 0, y: 0, width: newWidth, height: newHeight),
                from: .zero,
                operation: .copy,
                fraction: 1.0
            )
            NSGraphicsContext.restoreGraphicsState()
            targetRep = resized
        } else {
            targetRep = rep
        }

        if let jpeg = targetRep.representation(using: .jpeg, properties: [.compressionFactor: 0.82]) {
            return (jpeg, "jpg")
        }
        if let png = targetRep.representation(using: .png, properties: [:]) {
            return (png, "png")
        }
        return nil
    }

    private func activeWikiLinkQuery() -> (query: String, queryRange: NSRange)? {
        let selection = textView.selectedRange()
        guard selection.length == 0 else { return nil }
        let nsText = textView.string as NSString
        guard selection.location >= 2, selection.location <= nsText.length else { return nil }

        let lineRange = nsText.lineRange(for: NSRange(location: selection.location, length: 0))
        let prefixLength = selection.location - lineRange.location
        guard prefixLength >= 2 else { return nil }
        let linePrefix = nsText.substring(with: NSRange(location: lineRange.location, length: prefixLength))

        guard let openRange = linePrefix.range(of: "[[", options: .backwards) else { return nil }
        let afterOpen = String(linePrefix[openRange.upperBound...])
        if afterOpen.contains("]") || afterOpen.contains("[") || afterOpen.contains("|") {
            return nil
        }

        let offsetInLine = linePrefix.utf16.distance(from: linePrefix.startIndex, to: openRange.upperBound)
        let queryStart = lineRange.location + offsetInLine
        return (afterOpen, NSRange(location: queryStart, length: selection.location - queryStart))
    }

    private func updateWikiLinkCompletion() {
        guard !workspaceLinkTargets.isEmpty,
              let window = textView.window,
              window.firstResponder === textView,
              let active = activeWikiLinkQuery()
        else {
            wikiCompletion.dismiss()
            return
        }

        let matches: [String]
        if active.query.isEmpty {
            matches = Array(workspaceLinkTargets.prefix(12))
        } else {
            matches = workspaceLinkTargets.compactMap { target -> (String, Int)? in
                guard let score = FuzzySearchMatcher.score(query: active.query, candidate: target) else { return nil }
                return (target, score)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(12)
            .map(\.0)
        }

        guard !matches.isEmpty else {
            wikiCompletion.dismiss()
            return
        }

        let screenRect = textView.firstRect(forCharacterRange: textView.selectedRange(), actualRange: nil)
        let windowRect = window.convertFromScreen(screenRect)
        let viewRect = textView.convert(windowRect, from: nil)
        wikiCompletion.show(suggestions: matches, relativeTo: viewRect, of: textView)
    }

    private func insertWikiLinkCompletion(_ target: String) {
        wikiCompletion.dismiss()
        guard let active = activeWikiLinkQuery() else { return }
        let nsText = textView.string as NSString
        let afterCursor = NSMaxRange(active.queryRange)

        var replaceLength = active.queryRange.length
        var closingAlreadyPresent = false
        if afterCursor + 2 <= nsText.length,
           nsText.substring(with: NSRange(location: afterCursor, length: 2)) == "]]" {
            closingAlreadyPresent = true
        } else if afterCursor + 1 <= nsText.length,
                  nsText.substring(with: NSRange(location: afterCursor, length: 1)) == "]" {
            replaceLength += 1
        }

        let replacement = closingAlreadyPresent ? target : "\(target)]]"
        let targetRange = NSRange(location: active.queryRange.location, length: replaceLength)
        let caretAfter = active.queryRange.location + (target as NSString).length + 2
        replaceCharacters(
            in: targetRange,
            with: replacement,
            selectedRange: NSRange(location: caretAfter, length: 0)
        )
    }

    private func wrapSelection(prefix: String, suffix: String, placeholder: String) {
        let range = textView.selectedRange()
        let selectedText = selectedText(in: range)
        let content = selectedText.isEmpty ? placeholder : selectedText
        let replacement = "\(prefix)\(content)\(suffix)"
        let selectedLocation = range.location + (prefix as NSString).length
        let selectedLength = (content as NSString).length

        replaceCharacters(
            in: range,
            with: replacement,
            selectedRange: NSRange(location: selectedLocation, length: selectedLength)
        )
    }

    private func applyLink() {
        let range = textView.selectedRange()
        let selectedText = selectedText(in: range)
        let label = selectedText.isEmpty
            ? AppText.text(.linkText, language: AppSettings.currentLanguage)
            : selectedText
        let replacement = "[\(label)](https://)"
        let urlLocation = range.location + (label as NSString).length + 3

        replaceCharacters(
            in: range,
            with: replacement,
            selectedRange: NSRange(location: urlLocation, length: 8)
        )
    }

    private func applyHeading(level: Int) {
        let lineRange = selectedLineRange()
        let nsText = textView.string as NSString
        let selectedLines = nsText.substring(with: lineRange)
        let prefix = String(repeating: "#", count: level) + " "
        let formatted = selectedLines
            .components(separatedBy: "\n")
            .enumerated()
            .map { index, line in
                if index == selectedLines.components(separatedBy: "\n").count - 1,
                   line.isEmpty {
                    return line
                }

                let stripped = line.replacingOccurrences(
                    of: #"^#{1,6}\s+"#,
                    with: "",
                    options: .regularExpression
                )
                return prefix + stripped
            }
            .joined(separator: "\n")

        replaceCharacters(
            in: lineRange,
            with: formatted,
            selectedRange: NSRange(location: lineRange.location, length: (formatted as NSString).length)
        )
    }

    private func applyLinePrefix(_ prefix: String) {
        let lineRange = selectedLineRange()
        let nsText = textView.string as NSString
        let selectedLines = nsText.substring(with: lineRange)
        let lines = selectedLines.components(separatedBy: "\n")
        let formatted = lines
            .enumerated()
            .map { index, line in
                if index == lines.count - 1, line.isEmpty {
                    return line
                }
                return prefix + line
            }
            .joined(separator: "\n")

        replaceCharacters(
            in: lineRange,
            with: formatted,
            selectedRange: NSRange(location: lineRange.location, length: (formatted as NSString).length)
        )
    }

    private func applyOrderedList() {
        let lineRange = selectedLineRange()
        let nsText = textView.string as NSString
        let selectedLines = nsText.substring(with: lineRange)
        let lines = selectedLines.components(separatedBy: "\n")
        var itemIndex = 1
        let formatted = lines
            .enumerated()
            .map { index, line in
                if index == lines.count - 1, line.isEmpty {
                    return line
                }
                defer { itemIndex += 1 }
                return "\(itemIndex). " + line
            }
            .joined(separator: "\n")

        replaceCharacters(
            in: lineRange,
            with: formatted,
            selectedRange: NSRange(location: lineRange.location, length: (formatted as NSString).length)
        )
    }

    private func applyCodeBlock() {
        let range = textView.selectedRange()
        let blockRange = range.length > 0 ? selectedLineRange() : range
        let selectedText = selectedText(in: blockRange)
        let content = selectedText.isEmpty ? "code" : selectedText.trimmingCharacters(in: .newlines)
        let replacement = "```\n\(content)\n```"
        let contentLocation = blockRange.location + 4
        let contentLength = (content as NSString).length

        replaceCharacters(
            in: blockRange,
            with: replacement,
            selectedRange: NSRange(location: contentLocation, length: contentLength)
        )
    }

    private func insertBlock(_ block: String) {
        let range = textView.selectedRange()
        let nsText = textView.string as NSString
        let selectionEnd = min(NSMaxRange(range), nsText.length)
        let needsLeadingBreak = range.location > 0 &&
            !nsText.substring(to: range.location).hasSuffix("\n\n")
        let needsTrailingBreak = selectionEnd < nsText.length &&
            !nsText.substring(from: selectionEnd).hasPrefix("\n\n")
        let replacement = "\(needsLeadingBreak ? "\n\n" : "")\(block)\(needsTrailingBreak ? "\n\n" : "")"
        let selectionLocation = range.location + (replacement as NSString).length

        replaceCharacters(
            in: range,
            with: replacement,
            selectedRange: NSRange(location: selectionLocation, length: 0)
        )
    }

    private func selectedText(in range: NSRange) -> String {
        let nsText = textView.string as NSString
        let safeRange = MarkdownSelectionMapper.clampedRange(range, length: nsText.length)
        guard safeRange.length > 0 else { return "" }
        return nsText.substring(with: safeRange)
    }

    private func selectedLineRange() -> NSRange {
        let nsText = textView.string as NSString
        guard nsText.length > 0 else { return NSRange(location: 0, length: 0) }
        let selection = textView.selectedRange()
        let location = min(selection.location, max(nsText.length - 1, 0))
        let length = min(selection.length, max(nsText.length - location, 0))
        return nsText.lineRange(for: NSRange(location: location, length: length))
    }

    private func replaceCharacters(
        in range: NSRange,
        with replacement: String,
        selectedRange: NSRange
    ) {
        let textLength = (textView.string as NSString).length
        let safeRange = MarkdownSelectionMapper.clampedRange(range, length: textLength)
        guard textView.shouldChangeText(in: safeRange, replacementString: replacement) else {
            return
        }

        isApplyingExternalText = true
        textView.textStorage?.replaceCharacters(in: safeRange, with: replacement)
        textView.didChangeText()
        isApplyingExternalText = false

        let newLength = (textView.string as NSString).length
        let safeSelection = MarkdownSelectionMapper.clampedRange(selectedRange, length: newLength)
        textView.setSelectedRange(safeSelection)
        onTextChange?(textView.string)
        updateTextViewLayout(force: true)
        scheduleSyntaxHighlighting()
        updateCurrentLineHighlight()
        centerInsertionPointIfNeeded()
    }
}

final class MarkdownTextView: NSTextView {
    var markdownKeyHandler: ((NSEvent) -> Bool)?
    var smartPasteHandler: ((NSPasteboard) -> Bool)?
    var imagePasteHandler: ((NSPasteboard) -> Bool)?

    override func keyDown(with event: NSEvent) {
        if markdownKeyHandler?(event) == true { return }
        super.keyDown(with: event)
    }

    override func paste(_ sender: Any?) {
        if smartPasteHandler?(NSPasteboard.general) == true { return }
        if imagePasteHandler?(NSPasteboard.general) == true { return }
        super.paste(sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        if imagePasteHandler?(sender.draggingPasteboard) == true { return true }
        return super.performDragOperation(sender)
    }
}

private final class WikiLinkCompletionController: NSObject, NSTableViewDataSource, NSTableViewDelegate {
    private let popover = NSPopover()
    private let tableView = NSTableView()
    private let scrollView = NSScrollView()
    private var suggestions: [String] = []
    private let onSelect: (String) -> Void

    var isShown: Bool { popover.isShown }

    init(onSelect: @escaping (String) -> Void) {
        self.onSelect = onSelect
        super.init()

        let column = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("WikiLink"))
        column.width = 240
        tableView.addTableColumn(column)
        tableView.headerView = nil
        tableView.rowHeight = 24
        tableView.intercellSpacing = NSSize(width: 0, height: 2)
        tableView.backgroundColor = .clear
        tableView.dataSource = self
        tableView.delegate = self
        tableView.target = self
        tableView.action = #selector(tableViewClicked)
        tableView.doubleAction = #selector(tableViewClicked)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false

        let viewController = NSViewController()
        viewController.view = scrollView
        popover.contentViewController = viewController
        popover.behavior = .semitransient
        popover.animates = false
    }

    func show(suggestions: [String], relativeTo rect: NSRect, of view: NSView) {
        self.suggestions = suggestions
        tableView.reloadData()
        if !suggestions.isEmpty {
            tableView.selectRowIndexes(IndexSet(integer: 0), byExtendingSelection: false)
        }
        let height = min(CGFloat(suggestions.count) * 26 + 8, 220)
        popover.contentSize = NSSize(width: 260, height: max(height, 34))
        let anchorRect = NSRect(
            x: max(0, rect.minX),
            y: max(0, rect.minY),
            width: max(rect.width, 2),
            height: max(rect.height, 16)
        )
        if !popover.isShown {
            popover.show(relativeTo: anchorRect, of: view, preferredEdge: .maxY)
        }
    }

    func dismiss() {
        if popover.isShown {
            popover.performClose(nil)
        }
    }

    func moveSelection(delta: Int) {
        guard !suggestions.isEmpty else { return }
        let current = tableView.selectedRow >= 0 ? tableView.selectedRow : 0
        let next = (current + delta + suggestions.count) % suggestions.count
        tableView.selectRowIndexes(IndexSet(integer: next), byExtendingSelection: false)
        tableView.scrollRowToVisible(next)
    }

    @discardableResult
    func confirmSelection() -> Bool {
        let row = tableView.selectedRow
        guard suggestions.indices.contains(row) else {
            dismiss()
            return false
        }
        onSelect(suggestions[row])
        return true
    }

    @objc private func tableViewClicked() {
        _ = confirmSelection()
    }

    func numberOfRows(in tableView: NSTableView) -> Int {
        suggestions.count
    }

    func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
        let id = NSUserInterfaceItemIdentifier("WikiCell")
        let cell: NSTableCellView
        if let reused = tableView.makeView(withIdentifier: id, owner: nil) as? NSTableCellView {
            cell = reused
        } else {
            cell = NSTableCellView()
            cell.identifier = id
            let textField = NSTextField(labelWithString: "")
            textField.lineBreakMode = .byTruncatingMiddle
            textField.font = NSFont.systemFont(ofSize: 12)
            textField.translatesAutoresizingMaskIntoConstraints = false
            cell.addSubview(textField)
            cell.textField = textField
            NSLayoutConstraint.activate([
                textField.leadingAnchor.constraint(equalTo: cell.leadingAnchor, constant: 8),
                textField.trailingAnchor.constraint(equalTo: cell.trailingAnchor, constant: -8),
                textField.centerYAnchor.constraint(equalTo: cell.centerYAnchor),
            ])
        }
        cell.textField?.stringValue = suggestions[row]
        return cell
    }
}

final class MarkdownEditorHostView: NSView {
    let editorView = MarkdownEditorScrollView()
    private lazy var gutterView = MarkdownLineNumberGutterView(editorView: editorView)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        addSubview(gutterView)
        addSubview(editorView)
        editorView.autoresizingMask = []
        editorView.onVisualStyleChange = { [weak self] in
            self?.gutterView.needsDisplay = true
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layout() {
        super.layout()
        let gutterWidth: CGFloat = 42
        gutterView.frame = NSRect(x: 0, y: 0, width: gutterWidth, height: bounds.height)
        editorView.frame = NSRect(
            x: gutterWidth,
            y: 0,
            width: max(bounds.width - gutterWidth, 0),
            height: bounds.height
        )
        gutterView.needsDisplay = true
    }
}

private final class MarkdownLineNumberGutterView: NSView {
    private weak var editorView: MarkdownEditorScrollView?

    override var isFlipped: Bool { true }

    init(editorView: MarkdownEditorScrollView) {
        self.editorView = editorView
        super.init(frame: .zero)
        editorView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(invalidateLineNumbers),
            name: NSText.didChangeNotification,
            object: editorView.textView
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(invalidateLineNumbers),
            name: NSView.boundsDidChangeNotification,
            object: editorView.contentView
        )
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func invalidateLineNumbers() {
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let editorView,
              let layoutManager = editorView.textView.layoutManager,
              let textContainer = editorView.textView.textContainer
        else { return }

        let background = editorView.textView.backgroundColor
        background.setFill()
        dirtyRect.fill()

        let visibleRect = editorView.contentView.bounds
        let containerRect = NSRect(
            x: max(visibleRect.minX - editorView.textView.textContainerInset.width, 0),
            y: max(visibleRect.minY - editorView.textView.textContainerInset.height, 0),
            width: visibleRect.width,
            height: visibleRect.height
        )
        let visibleGlyphRange = layoutManager.glyphRange(
            forBoundingRect: containerRect,
            in: textContainer
        )
        let text = editorView.textView.string as NSString
        let lineColor = AppSettings.contrastingTextColor(for: background)
            .withAlphaComponent(0.48)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular),
            .foregroundColor: lineColor,
        ]

        var lineNumber = 1
        var lineStart = 0
        while lineStart < max(text.length, 1) {
            let lineRange = text.length == 0
                ? NSRange(location: 0, length: 0)
                : text.lineRange(for: NSRange(location: min(lineStart, text.length - 1), length: 0))
            let glyphRange = layoutManager.glyphRange(
                forCharacterRange: lineRange,
                actualCharacterRange: nil
            )
            if text.length == 0 || NSIntersectionRange(glyphRange, visibleGlyphRange).length > 0 {
                let location = layoutManager.boundingRect(
                    forGlyphRange: NSRange(location: glyphRange.location, length: 0),
                    in: textContainer
                )
                let label = "\(lineNumber)" as NSString
                let size = label.size(withAttributes: attributes)
                let verticalOffset = max((location.height - size.height) / 2, 0)
                let y = location.minY
                    + verticalOffset
                    + editorView.textView.textContainerInset.height
                    - visibleRect.minY
                label.draw(
                    at: NSPoint(x: bounds.width - size.width - 8, y: y),
                    withAttributes: attributes
                )
            }
            if text.length == 0 { break }
            let next = NSMaxRange(lineRange)
            if next <= lineStart { break }
            lineStart = next
            lineNumber += 1
        }

        if text.length > 0, text.character(at: text.length - 1) == 0x0A {
            let extraRect = layoutManager.extraLineFragmentRect
            if extraRect.height > 0 {
                let label = "\(lineNumber)" as NSString
                let size = label.size(withAttributes: attributes)
                let verticalOffset = max((extraRect.height - size.height) / 2, 0)
                let y = extraRect.minY
                    + verticalOffset
                    + editorView.textView.textContainerInset.height
                    - visibleRect.minY
                if y + size.height >= 0 && y <= bounds.height {
                    label.draw(
                        at: NSPoint(x: bounds.width - size.width - 8, y: y),
                        withAttributes: attributes
                    )
                }
            }
        }

        AppSettings.adjustedColor(background, amount: 0.14).setFill()
        NSRect(x: bounds.maxX - 1, y: 0, width: 1, height: bounds.height).fill()
    }
}
