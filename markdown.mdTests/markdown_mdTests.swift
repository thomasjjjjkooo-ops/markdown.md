//
//  markdown_mdTests.swift
//  markdown.mdTests
//
//  Created by Jjjjkooo on 2026/2/22.
//

import Testing
import Foundation
import AppKit
import SwiftUI
@testable import markdown_md

struct markdown_mdTests {

    @Test @MainActor func restoresSplitWidthAfterUsingSoloPaneModes() {
        var text = "# Pane test"
        var formattingAction: MarkdownFormattingAction?
        var editorStatus = EditorStatus.initial
        var navigationRequest: EditorNavigationRequest?
        var paneMode = EditorPaneMode.split

        func makeRepresentable() -> EditorPreviewSplitView {
            EditorPreviewSplitView(
                text: Binding(get: { text }, set: { text = $0 }),
                formattingAction: Binding(
                    get: { formattingAction },
                    set: { formattingAction = $0 }
                ),
                editorStatus: Binding(
                    get: { editorStatus },
                    set: { editorStatus = $0 }
                ),
                navigationRequest: Binding(
                    get: { navigationRequest },
                    set: { navigationRequest = $0 }
                ),
                paneMode: Binding(get: { paneMode }, set: { paneMode = $0 }),
                baseURL: nil,
                preferences: .defaults,
                selectionHighlightEnabled: false,
                typewriterScrolling: false,
                autosaveName: "PaneModeRegressionTest"
            )
        }

        let coordinator = makeRepresentable().makeCoordinator()
        let splitView = NSSplitView(frame: NSRect(x: 0, y: 0, width: 1_000, height: 600))
        splitView.isVertical = true
        splitView.delegate = coordinator
        let editor = NSView()
        let preview = NSView()
        splitView.addArrangedSubview(editor)
        splitView.addArrangedSubview(preview)
        splitView.adjustSubviews()
        splitView.setPosition(430, ofDividerAt: 0)

        coordinator.applyPaneMode(to: splitView)
        let expectedEditorWidth = editor.frame.width

        paneMode = .editor
        coordinator.parent = makeRepresentable()
        coordinator.applyPaneMode(to: splitView)
        #expect(!editor.isHidden)
        #expect(preview.isHidden)

        paneMode = .preview
        coordinator.parent = makeRepresentable()
        coordinator.applyPaneMode(to: splitView)
        #expect(editor.isHidden)
        #expect(!preview.isHidden)

        paneMode = .split
        coordinator.parent = makeRepresentable()
        coordinator.applyPaneMode(to: splitView)
        splitView.layoutSubtreeIfNeeded()

        #expect(!editor.isHidden)
        #expect(!preview.isHidden)
        #expect(abs(editor.frame.width - expectedEditorWidth) < 1)
    }

    @Test func rendersTables() {
        let markdown = """
        | Name | Value |
        | --- | --- |
        | foo | bar |
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(html.contains("<table>"))
        #expect(html.contains("<th>Name</th>"))
        #expect(html.contains("<td>bar</td>"))
    }

    @Test func rendersFootnotes() {
        let markdown = """
        Hello[^note]

        [^note]: Footnote with *formatting*.
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(html.contains("class=\"footnote-ref\""))
        #expect(html.contains("<section class=\"footnotes\""))
        #expect(html.contains("<em>formatting</em>"))
    }

    @Test func optionallyPreservesSoftBreaks() {
        let markdown = "first line\nsecond line"

        let defaultHTML = MarkdownRenderer().render(markdown)
        let preservingHTML = MarkdownRenderer(preserveSoftBreaks: true).render(markdown)

        #expect(!defaultHTML.contains("first line<br />"))
        #expect(preservingHTML.contains("first line<br />\nsecond line"))
    }

    @Test func rendersThematicBreaks() {
        let markdown = """
        before

        ---

        after
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(html.contains("<hr />"))
    }

    @Test @MainActor func registersUntitledDraftInChosenWorkspace() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("markdown-md-\(UUID().uuidString)")
            .standardizedFileURL
        try FileManager.default.createDirectory(
            at: directoryURL,
            withIntermediateDirectories: true
        )
        defer {
            try? FileManager.default.removeItem(at: directoryURL)
        }

        let controller = WorkspaceFileController()
        let didRegister = controller.registerUntitledDraftIfNeeded(
            currentText: "unsaved draft",
            in: directoryURL
        )
        controller.refreshFiles()

        #expect(didRegister)
        #expect(controller.activeURL?.lastPathComponent == "Untitled.md")
        #expect(controller.files.map(\.displayName).contains("Untitled.md"))

        let item = try #require(controller.files.first { $0.displayName == "Untitled.md" })
        #expect(controller.hasUnsavedChanges(item))
    }

    @Test @MainActor func keepsNewerDocumentTextWhenReturningToFunctionalMode() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("markdown-md-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let file = directory.appendingPathComponent("Switch modes.md")
        let originalText = "# Original"
        try originalText.write(to: file, atomically: true, encoding: .utf8)

        let firstWorkspace = WorkspaceFileController()
        firstWorkspace.configure(openedFileURL: file, currentText: originalText)
        firstWorkspace.recordActiveText("# Functional edit")
        firstWorkspace.flushAllAutosaves()
        #expect(WorkspaceFileController().configure(openedFileURL: file, currentText: originalText) == "# Functional edit")

        let simpleText = "# Newer simple edit"
        try simpleText.write(to: file, atomically: true, encoding: .utf8)
        let reopenedText = WorkspaceFileController().configure(
            openedFileURL: file,
            currentText: simpleText,
            restoreRecoveryDraft: false
        )
        #expect(reopenedText == simpleText)
    }

    @Test func rendersLatexDataForKaTeX() {
        let markdown = """
        Inline math $a^2 + b^2 = c^2$

        $$
        \\int_0^1 x^2 \\, dx
        $$
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(html.contains("class=\"math math-inline\""))
        #expect(html.contains("data-tex=\"a^2 + b^2 = c^2\""))
        #expect(html.contains("class=\"math math-display\""))
        #expect(html.contains("data-tex=\"\\int_0^1 x^2 \\, dx\""))
    }

    @Test func escapesRawHTMLByDefaultAndAllowsOptIn() {
        let markdown = "<script>alert('unsafe')</script>"

        let safeHTML = MarkdownRenderer().render(markdown)
        let optedInHTML = MarkdownRenderer(allowRawHTML: true).render(markdown)

        #expect(!safeHTML.contains("<script>"))
        #expect(safeHTML.contains("&lt;script&gt;"))
        #expect(optedInHTML.contains("<script>"))
    }

    @Test func filtersUnsafeLinkSchemes() {
        let html = MarkdownRenderer().render(
            "[unsafe](javascript:alert(1)) [safe](https://example.com)"
        )

        #expect(!html.contains("href=\"javascript:"))
        #expect(html.contains("href=\"https://example.com\""))
    }

    @Test func rendersInteractiveTasksAndMermaid() {
        let markdown = """
        - [ ] first
        - [x] second

        ~~~mermaid
        graph TD
          A --> B
        ~~~
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(html.contains("data-task-index=\"0\""))
        #expect(html.contains("data-task-index=\"1\" checked"))
        #expect(html.contains("<pre class=\"mermaid\">"))
    }

    @Test func togglesTheRequestedTaskOnly() {
        let markdown = "- [ ] first\n- [ ] second\n"
        let updated = MarkdownTextUtilities.toggleTask(
            at: 1,
            in: markdown,
            checked: true
        )

        #expect(updated == "- [ ] first\n- [x] second\n")
    }

    @Test func extractsOutlineAndStatistics() {
        let markdown = "# Title\n\n## Details\n\n你好 world"
        let outline = MarkdownTextUtilities.outline(in: markdown)
        let statistics = MarkdownTextUtilities.statistics(for: markdown)

        #expect(outline.map(\.title) == ["Title", "Details"])
        #expect(outline.map(\.level) == [1, 2])
        #expect(statistics.lines == 5)
        #expect(statistics.characters > 0)
        #expect(statistics.words >= 2)
    }

    @Test func readsAndUpdatesFrontMatter() {
        let markdown = """
        ---
        title: Existing
        tags: swift, markdown
        date: 2026-07-21
        draft: true
        custom: value
        ---

        # Body
        """
        var fields = MarkdownTextUtilities.frontMatter(from: markdown)
        #expect(fields.title == "Existing")
        #expect(fields.draft)
        #expect(fields.extra == "custom: value")

        fields.title = "Updated"
        fields.draft = false
        let updated = MarkdownTextUtilities.applyingFrontMatter(fields, to: markdown)
        #expect(updated.contains("title: Updated"))
        #expect(updated.contains("draft: false"))
        #expect(updated.contains("# Body"))
    }

    @Test func buildsSecureAdvancedPreviewDocument() {
        let html = MarkdownHTMLDocumentBuilder.build(
            markdown: "$x$",
            preferences: .defaults
        )

        #expect(html.contains("Content-Security-Policy"))
        #expect(html.contains("katex@0.17.0"))
        #expect(html.contains("mermaid@11"))
        #expect(html.contains("highlight.js/11.11.1"))
        #expect(html.contains("katex.render"))
    }

    @Test @MainActor func editorAppliesReadableTextAttributes() throws {
        let editor = MarkdownEditorScrollView()
        editor.update(text: "Visible plain text", preferences: .defaults)

        let storage = try #require(editor.textView.textStorage)
        let foreground = try #require(
            storage.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        )
        #expect(editor.textView.string == "Visible plain text")
        #expect(
            AppSettings.hexString(from: foreground)
                == AppSettings.hexString(from: AppAppearancePreferences.defaults.editorTextColor)
        )
        #expect(editor.textView.font?.pointSize == AppAppearancePreferences.defaults.editorFont.pointSize)
    }

    @Test @MainActor func sideFileAutosaveCannotOverwriteOpenedDocument() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("markdown-md-isolation-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let originalURL = directoryURL.appendingPathComponent("original.md")
        let siblingURL = directoryURL.appendingPathComponent("sibling.md")
        try "original contents".write(to: originalURL, atomically: true, encoding: .utf8)
        try "sibling contents".write(to: siblingURL, atomically: true, encoding: .utf8)

        let controller = WorkspaceFileController()
        _ = controller.configure(openedFileURL: originalURL, currentText: "original contents")
        let sibling = WorkspaceFileItem(url: siblingURL, rootURL: directoryURL)
        controller.select(sibling, currentText: "original contents") { loadedText in
            #expect(loadedText == "sibling contents")
        }
        controller.recordActiveText("changed sibling")
        controller.flushAllAutosaves()

        #expect(try String(contentsOf: originalURL, encoding: .utf8) == "original contents")
        #expect(try String(contentsOf: siblingURL, encoding: .utf8) == "changed sibling")
    }

    @Test func doesNotParseMathInsideCode() {
        let markdown = """
        Here is `price = $5`.

        ```swift
        let formula = "$x + y$"
        ```
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(!html.contains("class=\"math math-inline\""))
        #expect(html.contains("<code>price = $5</code>"))
        #expect(html.contains("let formula = &quot;$x + y$&quot;"))
    }

    @Test func stripsYAMLFrontMatterFromRenderedHTML() {
        let markdown = """
        ---
        title: Release Notes
        tags: macos, swift
        draft: false
        ---

        # Heading
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(!html.contains("<hr />"))
        #expect(!html.contains("<h2>"))
        #expect(!html.contains("Release Notes"))
        #expect(html.contains("<h1>Heading</h1>"))
    }

    @Test func preservesLatexUnderscoresAndMultilineDisplayMath() {
        let markdown = """
        Inline $a_1 + b_2 = c_3$ and $x * y * z$.

        $$
        a = 1

        b = 2
        $$
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(!html.contains("<em>"))
        #expect(html.contains("class=\"math math-inline\" data-tex=\"a_1 + b_2 = c_3\""))
        #expect(html.contains("class=\"math math-display\""))
        #expect(!html.contains("<p><div class=\"math math-display\""))
    }

    @Test func doesNotExtractFootnotesInsideFencedCodeBlocks() {
        let markdown = """
        ```markdown
        Example[^1]

        [^1]: Footnote inside code
        ```

        Real[^1]

        [^1]: Actual footnote
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(html.contains("[^1]: Footnote inside code"))
        #expect(html.contains("Actual footnote"))
        #expect(html.contains("data-footnote-ref"))
    }

    @Test func rendersTableColumnAlignments() {
        let markdown = """
        | Left | Center | Right |
        | :--- | :---: | ---: |
        | a | b | c |
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(html.contains("<th style=\"text-align: left\">Left</th>"))
        #expect(html.contains("<th style=\"text-align: center\">Center</th>"))
        #expect(html.contains("<th style=\"text-align: right\">Right</th>"))
        #expect(html.contains("<td style=\"text-align: right\">c</td>"))
    }

    @Test func blocksObfuscatedAndMalformedUnsafeURLSchemes() {
        let markdown = """
        [bad1](javascript:alert("xss"))
        [bad2](java\tscript:alert(1))
        [bad3](vbscript:msgbox(1))
        ![badimg1](data:text/html,<script>alert(1)</script>)
        ![badimg2](data:image/svg+xml;base64,PHN2Zz4=)
        ![goodimg](data:image/png;base64,iVBORw0KGgo=)
        ![relimg](Assets/photo.png)
        </span>
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(!html.contains("javascript:"))
        #expect(!html.contains("vbscript:"))
        #expect(!html.contains("data:text/html"))
        #expect(!html.contains("data:image/svg+xml"))
        #expect(html.contains("src=\"data:image/png;base64,iVBORw0KGgo=\""))
        #expect(html.contains("src=\"Assets/photo.png\""))
        #expect(html.contains("&lt;/span&gt;"))
    }

    @Test func outlineAndToggleTaskIgnoreFencedCodeBlocksAndFrontMatter() {
        let markdown = """
        ---
        title: Demo
        ---

        # Real Heading

        ```bash
        # Shell comment
        - [ ] Fake task in code
        ```

        - [ ] Real task 0
        - [ ] Real task 1
        """

        let outline = MarkdownTextUtilities.outline(in: markdown)
        #expect(outline.map(\.title) == ["Real Heading"])

        let updated = MarkdownTextUtilities.toggleTask(at: 0, in: markdown, checked: true)
        #expect(updated.contains("- [ ] Fake task in code"))
        #expect(updated.contains("- [x] Real task 0"))
        #expect(updated.contains("- [ ] Real task 1"))
    }

    @Test func applyingFrontMatterPreservesBodySeparationWithoutBlankLine() {
        let markdown = "---\ntitle: Old\n---\n# Heading\n"
        var fields = MarkdownTextUtilities.frontMatter(from: markdown)
        fields.title = "New"

        let updated = MarkdownTextUtilities.applyingFrontMatter(fields, to: markdown)

        #expect(!updated.contains("---# Heading"))
        #expect(updated.contains("---\n# Heading"))
        #expect(updated.contains("title: New"))
    }

    @Test func statisticsAccuratelyCountsMixedCJKAndLatin() {
        let mixed = MarkdownTextUtilities.statistics(for: "你好 world")
        #expect(mixed.words == 3)
        #expect(mixed.readingMinutes == 1)

        let empty = MarkdownTextUtilities.statistics(for: "")
        #expect(empty.words == 0)
        #expect(empty.readingMinutes == 0)
    }

    @Test func decodesUTF8BOMAndUTF16Documents() throws {
        let bomData = Data([0xEF, 0xBB, 0xBF]) + Data("---\ntitle: Hi\n---".utf8)
        let decodedBOM = try MarkdownTextUtilities.decodeText(from: bomData)
        #expect(decodedBOM.hasPrefix("---"))

        let utf16Data = try #require("Hello 世界".data(using: .utf16))
        let decodedUTF16 = try MarkdownTextUtilities.decodeText(from: utf16Data)
        #expect(decodedUTF16 == "Hello 世界")
    }

    @Test func previewHTMLAdaptsThemeAndAvoidsTopLevelCDNImport() {
        let lightPrefs = AppAppearancePreferences(
            editorBackgroundHex: "#FFFFFF",
            previewBackgroundHex: "#FFFFFF",
            editorFontIdentifier: AppSettings.defaultEditorFontIdentifier,
            previewFontIdentifier: AppSettings.defaultPreviewFontIdentifier,
            editorFontSize: 15,
            previewFontSize: 16,
            preservePreviewSoftBreaks: false,
            allowRawHTML: false
        )

        let lightHTML = MarkdownHTMLDocumentBuilder.build(markdown: "# Hello", preferences: lightPrefs)
        let darkHTML = MarkdownHTMLDocumentBuilder.build(markdown: "# Hello", preferences: .defaults)

        #expect(lightHTML.contains("github.min.css"))
        #expect(lightHTML.contains("theme: 'default'"))
        #expect(darkHTML.contains("github-dark.min.css"))
        #expect(darkHTML.contains("theme: 'dark'"))
        #expect(!lightHTML.contains("<script type=\"module\">"))
        #expect(lightHTML.contains("markdown-local:"))
    }

    @Test @MainActor func localAssetSchemeHandlerPreventsPathTraversal() throws {
        let baseDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("markdown-md-assets-\(UUID().uuidString)")
            .standardizedFileURL
        try FileManager.default.createDirectory(
            at: baseDir.appendingPathComponent("Assets"),
            withIntermediateDirectories: true
        )
        defer { try? FileManager.default.removeItem(at: baseDir) }

        let handler = LocalAssetSchemeHandler(baseDirectoryURL: baseDir)
        let validURL = URL(string: "markdown-local://document/Assets/pic.png")!
        let traversalURL = URL(string: "markdown-local://document/../secret.txt")!

        let resolvedValid = handler.resolveLocalFileURL(for: validURL)
        #expect(resolvedValid?.lastPathComponent == "pic.png")
        #expect(handler.resolveLocalFileURL(for: traversalURL) == nil)
    }

    @Test @MainActor func editorShrinkTextAndOrderedListWorkSafely() {
        let editor = MarkdownEditorScrollView()
        let longText = String(repeating: "Line of text\n", count: 40)
        editor.update(text: longText, preferences: .defaults)
        editor.textView.setSelectedRange(NSRange(location: (longText as NSString).length - 2, length: 0))

        // Shrinking text drastically must not crash current-line highlight cleanup.
        editor.update(text: "First\nSecond\nThird", preferences: .defaults)
        editor.textView.setSelectedRange(NSRange(location: 0, length: (editor.textView.string as NSString).length))
        editor.applyFormatting(.orderedList)

        #expect(editor.textView.string == "1. First\n2. Second\n3. Third")
    }

    @Test func rendersSourceLineNumbersWithFrontMatterOffset() {
        let markdown = """
        ---
        title: Sync
        ---

        # Heading

        Paragraph line
        """

        let html = MarkdownRenderer(includeSourceLines: true).render(markdown)

        #expect(html.contains("<h1 data-source-line=\"5\">Heading</h1>"))
        #expect(html.contains("<p data-source-line=\"7\">Paragraph line</p>"))
    }

    @Test func rendersWikiLinksAndSkipsCodeBlocks() {
        let markdown = """
        See [[Architecture]] and [[Docs/API Guide|API Reference]].

        Inline `[[NotALink]]`.

        ```markdown
        [[CodeBlockLink]]
        ```
        """

        let html = MarkdownRenderer().render(markdown)

        #expect(html.contains("class=\"wikilink\""))
        #expect(html.contains("data-wikilink=\"Architecture\""))
        #expect(html.contains(">API Reference</a>"))
        #expect(html.contains("<code>[[NotALink]]</code>"))
        #expect(!html.contains("data-wikilink=\"CodeBlockLink\""))
    }

    @Test func parsesEditsAndFormatsMarkdownTables() throws {
        let markdown = """
        Intro

        |Name|Score|
        |---|---:|
        |Alice|100|
        |Bob|95|
        """

        let tableOffset = (markdown as NSString).range(of: "Alice").location
        let located = try #require(MarkdownTableUtilities.table(at: tableOffset, in: markdown))
        #expect(located.model.headers == ["Name", "Score"])
        #expect(located.model.alignments == [.left, .right])
        #expect(located.model.rows.count == 2)

        var edited = located.model
        edited.addColumn(defaultHeader: "Note")
        edited.cycleAlignment(at: 2)
        edited.addRow()
        #expect(edited.columnCount == 3)
        #expect(edited.alignments[2] == .center)
        #expect(edited.rows.count == 3)

        let formatted = try #require(MarkdownTableUtilities.formatTable(at: tableOffset, in: markdown))
        #expect(formatted.updatedMarkdown.contains("| Name  | Score |"))
        #expect(formatted.updatedMarkdown.contains("| ----- | ----: |"))
        #expect(formatted.updatedMarkdown.contains("| Alice |   100 |"))
    }

    @Test func fuzzyMatcherRanksPrefixAndSubsequenceMatches() {
        let exact = FuzzySearchMatcher.score(query: "export", candidate: "Export") ?? 0
        let prefix = FuzzySearchMatcher.score(query: "exp", candidate: "Export PDF") ?? 0
        let subseq = FuzzySearchMatcher.score(query: "epdf", candidate: "Export PDF") ?? 0
        let miss = FuzzySearchMatcher.score(query: "xyz", candidate: "Export PDF")

        #expect(exact > prefix)
        #expect(prefix > subseq)
        #expect(subseq > 0)
        #expect(miss == nil)
    }

    @Test @MainActor func smartURLPasteWrapsSelectedTextAsMarkdownLink() {
        let editor = MarkdownEditorScrollView()
        editor.update(text: "Visit Apple website", preferences: .defaults)
        let range = (editor.textView.string as NSString).range(of: "Apple")
        editor.textView.setSelectedRange(range)

        let pasteboard = NSPasteboard.withUniqueName()
        pasteboard.declareTypes([.string], owner: nil)
        pasteboard.setString("https://www.apple.com", forType: .string)

        let handled = editor.handleSmartURLPaste(from: pasteboard)
        #expect(handled)
        #expect(editor.textView.string == "Visit [Apple](https://www.apple.com) website")

        // Non-URL paste should not be intercepted.
        editor.textView.setSelectedRange(NSRange(location: 0, length: 5))
        pasteboard.clearContents()
        pasteboard.setString("plain text", forType: .string)
        #expect(!editor.handleSmartURLPaste(from: pasteboard))
    }

    @Test @MainActor func buildsHierarchicalFolderTreeTracksTabsAndMovesFiles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("markdown-md-tree-\(UUID().uuidString)")
            .standardizedFileURL
        let subDir = root.appendingPathComponent("Notes", isDirectory: true)
        try FileManager.default.createDirectory(at: subDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let rootFile = root.appendingPathComponent("index.md")
        let nestedFile = subDir.appendingPathComponent("idea.md")
        try "# Index".write(to: rootFile, atomically: true, encoding: .utf8)
        try "# Idea\nSee [[index]]".write(to: nestedFile, atomically: true, encoding: .utf8)

        let controller = WorkspaceFileController()
        _ = controller.configure(openedFileURL: rootFile, currentText: "# Index")

        let tree = controller.fileTree()
        #expect(tree.count == 2)
        if case .folder(_, let name, let children) = tree[0].kind {
            #expect(name == "Notes")
            #expect(children.count == 1)
        } else {
            Issue.record("Expected first tree node to be folder 'Notes'")
        }

        // Backlinks for index.md should include Notes/idea.md
        let backlinks = controller.backlinks(for: rootFile)
        #expect(backlinks.count == 1)
        #expect(backlinks.first?.sourceName == "idea.md")
        #expect(backlinks.first?.lineNumber == 2)

        // Open WikiLink & tabs
        var currentEditorText = "# Index"
        controller.openWikiLink(target: "idea", currentText: currentEditorText) { currentEditorText = $0 }
        #expect(controller.activeURL == nestedFile.standardizedFileURL)
        #expect(controller.openTabURLs.count == 2)

        // Move nestedFile to root
        controller.moveFile(atPath: nestedFile.path, toDirectory: root, currentText: currentEditorText) { currentEditorText = $0 }
        let movedURL = root.appendingPathComponent("idea.md").standardizedFileURL
        #expect(FileManager.default.fileExists(atPath: movedURL.path))
        #expect(controller.activeURL == movedURL)
        #expect(controller.openTabURLs.contains(movedURL))

        // Close active tab switches back to remaining open tab
        controller.closeTab(movedURL, currentText: currentEditorText) { currentEditorText = $0 }
        #expect(controller.openTabURLs == [rootFile.standardizedFileURL])
        #expect(controller.activeURL == rootFile.standardizedFileURL)
    }

    @Test @MainActor func bundlesOfflinePreviewAssetsAndBuildsOfflineHTML() {
        #expect(LocalAssetSchemeHandler.hasBundledAssets)
        let handler = LocalAssetSchemeHandler()
        #expect(handler.resolveLocalFileURL(for: URL(string: "markdown-local://assets/katex@0.17.0/katex.min.js")!) != nil)
        #expect(handler.resolveLocalFileURL(for: URL(string: "markdown-local://assets/highlight.js/11.11.1/highlight.min.js")!) != nil)
        #expect(handler.resolveLocalFileURL(for: URL(string: "markdown-local://assets/mermaid@11/mermaid.min.js")!) != nil)
        #expect(handler.resolveLocalFileURL(for: URL(string: "markdown-local://assets/katex@0.17.0/fonts/KaTeX_Main-Regular.woff2")!) != nil)

        let html = MarkdownHTMLDocumentBuilder.build(markdown: "# Offline\n\n$x^2$", preferences: .defaults, interactive: true)
        #expect(html.contains("markdown-local://assets/katex@0.17.0/katex.min.js"))
        #expect(html.contains("syncPreviewToLine"))
        #expect(html.contains("md-lightbox"))
        #expect(!html.contains("https://cdn.jsdelivr.net"))
    }

    @Test func appliesThemePresetsAndGeneratesThemeCSSVariables() throws {
        let suiteName = "markdown-md-theme-test-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        AppThemePreset.apply(.paper, to: defaults)
        #expect(defaults.string(forKey: AppSettings.Keys.themePresetID) == AppThemePreset.paper.rawValue)
        #expect(defaults.string(forKey: AppSettings.Keys.previewBackgroundHex) == AppThemePreset.paper.previewBackgroundHex)
        #expect(defaults.string(forKey: AppSettings.Keys.previewFontIdentifier) == AppSettings.FontIdentifier.systemSerif)

        let paperPrefs = AppAppearancePreferences(
            editorBackgroundHex: AppThemePreset.paper.editorBackgroundHex,
            previewBackgroundHex: AppThemePreset.paper.previewBackgroundHex,
            editorFontIdentifier: AppThemePreset.paper.editorFontIdentifier,
            previewFontIdentifier: AppThemePreset.paper.previewFontIdentifier,
            editorFontSize: 15,
            previewFontSize: 16,
            preservePreviewSoftBreaks: false,
            allowRawHTML: false,
            themePresetID: AppThemePreset.paper.rawValue
        )
        #expect(paperPrefs.matchingThemePreset == .paper)
        #expect(AppSettings.hexString(from: paperPrefs.previewTextColor) == "#3B3126")

        let html = MarkdownHTMLDocumentBuilder.build(markdown: "# Paper", preferences: paperPrefs)
        #expect(html.contains("--md-bg: #F9F4E8;"))
        #expect(html.contains("<style id=\"theme-preset-css\">"))
        #expect(html.contains("max-width: 780px;"))

        // Manually overriding background to dark should drop mismatched light preset text color
        let overriddenPrefs = AppAppearancePreferences(
            editorBackgroundHex: "#141414",
            previewBackgroundHex: "#111111",
            editorFontIdentifier: AppSettings.defaultEditorFontIdentifier,
            previewFontIdentifier: AppSettings.defaultPreviewFontIdentifier,
            editorFontSize: 15,
            previewFontSize: 16,
            preservePreviewSoftBreaks: false,
            allowRawHTML: false,
            themePresetID: AppThemePreset.paper.rawValue
        )
        #expect(overriddenPrefs.matchingThemePreset == nil)
        #expect(AppSettings.hexString(from: overriddenPrefs.previewTextColor) != "#3B3126")
    }

    @Test func sanitizesCustomCSSAndRespectsEnableToggle() {
        let unsafeCSS = """
        body { max-width: 720px; }
        </style><script>alert(1)</script><style>
        h1 { color: var(--md-link); }
        """
        let sanitized = MarkdownThemeCSSSanitizer.sanitize(unsafeCSS)
        #expect(!sanitized.lowercased().contains("</style"))
        #expect(!sanitized.lowercased().contains("<script"))
        #expect(sanitized.contains("max-width: 720px;"))
        #expect(sanitized.contains("var(--md-link)"))

        let enabledPrefs = AppAppearancePreferences(
            editorBackgroundHex: AppSettings.defaultEditorBackgroundHex,
            previewBackgroundHex: AppSettings.defaultPreviewBackgroundHex,
            editorFontIdentifier: AppSettings.defaultEditorFontIdentifier,
            previewFontIdentifier: AppSettings.defaultPreviewFontIdentifier,
            editorFontSize: 15,
            previewFontSize: 16,
            preservePreviewSoftBreaks: false,
            allowRawHTML: false,
            customPreviewCSS: unsafeCSS,
            customPreviewCSSEnabled: true
        )
        let enabledHTML = MarkdownHTMLDocumentBuilder.build(markdown: "# Custom", preferences: enabledPrefs)
        #expect(enabledHTML.contains("<style id=\"custom-preview-css\">"))
        #expect(enabledHTML.contains("max-width: 720px;"))
        #expect(!enabledHTML.contains("<script>alert(1)</script>"))

        var disabledPrefs = enabledPrefs
        disabledPrefs.customPreviewCSSEnabled = false
        let disabledHTML = MarkdownHTMLDocumentBuilder.build(markdown: "# Custom", preferences: disabledPrefs)
        #expect(!disabledHTML.contains("<style id=\"custom-preview-css\">"))
    }

    @Test func parsesGeminiInteractionsSSEEvents() {
        let createdLine = #"data: {"interaction":{"id":"v1_abc123","status":"in_progress","model":"gemini-4-hydrogen"},"event_type":"interaction.created"}"#
        #expect(GeminiSSEParser.parseLine(createdLine) == .created(interactionID: "v1_abc123"))

        let eventHeader = "event: step.delta"
        #expect(GeminiSSEParser.parseLine(eventHeader) == nil)

        let textDeltaLine = #"data: {"index":1,"delta":{"type":"text","text":"Hello **Markdown**"},"event_type":"step.delta"}"#
        #expect(GeminiSSEParser.parseLine(textDeltaLine) == .textDelta("Hello **Markdown**"))

        let thoughtLine = #"data: {"index":0,"delta":{"type":"thought_summary","content":{"type":"text","text":"Planning structure..."}},"event_type":"step.delta"}"#
        #expect(GeminiSSEParser.parseLine(thoughtLine) == .thoughtSummaryDelta("Planning structure..."))

        let completedLine = #"data: {"interaction":{"id":"v1_abc123","status":"completed","usage":{"total_input_tokens":18,"total_output_tokens":42,"total_tokens":60}},"event_type":"interaction.completed"}"#
        #expect(
            GeminiSSEParser.parseLine(completedLine) == .completed(
                interactionID: "v1_abc123",
                usage: GeminiUsage(totalInputTokens: 18, totalOutputTokens: 42, totalTokens: 60)
            )
        )

        let errorLine = #"data: {"error":{"message":"Quota exceeded","code":"resource_exhausted"},"event_type":"error"}"#
        #expect(GeminiSSEParser.parseLine(errorLine) == .error(message: "Quota exceeded", code: "resource_exhausted"))

        #expect(GeminiSSEParser.parseLine("data: [DONE]") == .done)
    }

    @Test func buildsGeminiInteractionsV1RequestAndDecodesImageResponse() throws {
        let client = GeminiInteractionsClient()
        #expect(client.endpoint.absoluteString == "https://generativelanguage.googleapis.com/v1/interactions")

        let body = GeminiInteractionRequestBody(
            model: GeminiTextModel.hydrogen.rawValue,
            input: "Summarize this document.",
            systemInstruction: "Return concise Markdown.",
            previousInteractionID: "v1_prev_99",
            stream: true,
            store: true
        )
        let request = try client.buildRequest(apiKey: "test-key-123", body: body)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "test-key-123")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Accept") == "text/event-stream")

        let httpBody = try #require(request.httpBody)
        let decodedJSON = try #require(
            try JSONSerialization.jsonObject(with: httpBody) as? [String: Any]
        )
        #expect(decodedJSON["model"] as? String == "gemini-4-hydrogen")
        #expect(decodedJSON["input"] as? String == "Summarize this document.")
        #expect(decodedJSON["system_instruction"] as? String == "Return concise Markdown.")
        #expect(decodedJSON["previous_interaction_id"] as? String == "v1_prev_99")
        #expect(decodedJSON["stream"] as? Bool == true)
        #expect(decodedJSON["store"] as? Bool == true)

        #expect(throws: GeminiAPIError.missingAPIKey) {
            _ = try client.buildRequest(apiKey: "   ", body: body)
        }

        let sampleBytes = Data([0x89, 0x50, 0x4E, 0x47])
        let imageJSON = """
        {
          "id": "v1_img_1",
          "status": "completed",
          "steps": [
            {
              "type": "model_output",
              "content": [
                { "type": "text", "text": "Generated editorial header." },
                { "type": "image", "mime_type": "image/png", "data": "\(sampleBytes.base64EncodedString())" }
              ]
            }
          ]
        }
        """
        let image = try GeminiInteractionsClient.decodeGeneratedImage(from: Data(imageJSON.utf8))
        #expect(image.data == sampleBytes)
        #expect(image.mimeType == "image/png")
        #expect(image.fileExtension == "png")
        #expect(image.interactionID == "v1_img_1")
        #expect(image.caption == "Generated editorial header.")
    }

    @Test func appliesGeminiDocumentEditsAndSavesGeneratedAsset() throws {
        let markdown = "# Title\n\n你好世界 hello world\n"
        let status = EditorStatus(line: 3, column: 1, selectedLength: 4, cursorLocation: 9)
        #expect(GeminiDocumentEditUtilities.selectedText(for: status, in: markdown) == "你好世界")

        let replaced = GeminiDocumentEditUtilities.replacingSelection(
            in: markdown,
            status: status,
            with: "Markdown 助手"
        )
        #expect(replaced.updatedMarkdown == "# Title\n\nMarkdown 助手 hello world\n")
        #expect(replaced.insertedRange == NSRange(location: 9, length: ("Markdown 助手" as NSString).length))

        let inserted = GeminiDocumentEditUtilities.insertingAtCursor(
            in: markdown,
            status: status,
            text: "!"
        )
        #expect(inserted.updatedMarkdown == "# Title\n\n你好世界! hello world\n")

        let appended = GeminiDocumentEditUtilities.appending(to: "# Title", text: "## Summary\n\nDone")
        #expect(appended.updatedMarkdown == "# Title\n\n## Summary\n\nDone")

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("markdown-md-gemini-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let generated = GeminiGeneratedImage(
            data: Data([0x89, 0x50, 0x4E, 0x47]),
            mimeType: "image/png",
            interactionID: "v1_img_2",
            caption: nil
        )
        let snippet = try GeminiDocumentEditUtilities.saveGeneratedImageToAssets(
            generated,
            altText: "System [Architecture]",
            baseURL: tempDir,
            documentName: "My Notes",
            imageAssetFolderMode: AppSettings.ImageAssetFolderMode.perDocument
        )
        #expect(snippet.hasPrefix("![System Architecture](Assets/My%20Notes/gemini-"))
        #expect(snippet.hasSuffix(".png)"))

        let savedDir = tempDir.appendingPathComponent("Assets/My Notes", isDirectory: true)
        let savedFiles = try FileManager.default.contentsOfDirectory(atPath: savedDir.path)
        #expect(savedFiles.count == 1)
    }

    @Test func normalizesTxtFilenamesAndDecodesMultibyteEncodings() throws {
        #expect(TxtToMarkdownConverter.toMarkdownFilename("notes.txt") == "notes.md")
        #expect(TxtToMarkdownConverter.toMarkdownFilename("report.v2.TXT") == "report.v2.md")
        #expect(TxtToMarkdownConverter.toMarkdownFilename("draft.text") == "draft.md")
        #expect(TxtToMarkdownConverter.toMarkdownFilename("README.markdown") == "README.markdown")
        #expect(TxtToMarkdownConverter.toMarkdownFilename("untitled") == "untitled.md")
        #expect(TxtToMarkdownConverter.toMarkdownFilename(".txt") == "Untitled.md")
        #expect(TxtToMarkdownConverter.toMarkdownFilename("   ") == "Untitled.md")

        let utf8Bom = Data([0xEF, 0xBB, 0xBF]) + Data("你好世界".utf8)
        let decodedBom = try TxtToMarkdownConverter.decodeText(from: utf8Bom)
        #expect(decodedBom.text == "你好世界")
        #expect(decodedBom.encodingName == "UTF-8 (BOM)")

        let gbEncoding = String.Encoding(
            rawValue: CFStringConvertEncodingToNSStringEncoding(
                CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
            )
        )
        let gbData = try #require("中文纯文本测试".data(using: gbEncoding))
        let decodedGB = try TxtToMarkdownConverter.decodeText(from: gbData)
        #expect(decodedGB.text == "中文纯文本测试")
        #expect(decodedGB.encodingName == "GB18030")
    }

    @Test func convertsTxtToMarkdownOfflineInSmartAndPlainModes() {
        let sample = """
        项目周报\r\n\r\n第一章 背景说明\r\n1.1 核心进展\r\n• 完成离线转换器\r\n1）支持中文编码\r\n☐ 补充单元测试\r\n✅ 验证双端构建\r\n＞ 这是一段引用\r\n访问 https://example.com/docs，以及代码 `https://ignore.me`。\r\n--------\r\n```\r\n• 保持代码块内原样\r\n```\r\n
        """

        let smart = TxtToMarkdownConverter.convert(sample, mode: .smart)
        #expect(smart.contains("# 项目周报"))
        #expect(smart.contains("## 第一章 背景说明"))
        #expect(smart.contains("### 1.1 核心进展"))
        #expect(smart.contains("- 完成离线转换器"))
        #expect(smart.contains("1. 支持中文编码"))
        #expect(smart.contains("- [ ] 补充单元测试"))
        #expect(smart.contains("- [x] 验证双端构建"))
        #expect(smart.contains("> 这是一段引用"))
        #expect(smart.contains("<https://example.com/docs>，以及代码 `https://ignore.me`。"))
        #expect(smart.contains("\n---\n"))
        #expect(smart.contains("• 保持代码块内原样"))

        let plain = TxtToMarkdownConverter.convert("第一行\r\n第二行", mode: .plain)
        #expect(plain == "第一行\n第二行\n")
    }

    @Test @MainActor func supportsPendingUntitledDocumentAndWorkspaceTxtImport() throws {
        PendingNewDocumentStore.enqueue("# From TXT\n\nBody\n")
        let doc = MarkdownDocument()
        #expect(doc.text == "# From TXT\n\nBody\n")

        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("markdown-md-txt-ws-\(UUID().uuidString)", isDirectory: true)
            .standardizedFileURL
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let seedURL = tempDir.appendingPathComponent("Seed.md")
        try "# Seed\n".write(to: seedURL, atomically: true, encoding: .utf8)

        let controller = WorkspaceFileController()
        _ = controller.configure(openedFileURL: seedURL, currentText: "# Seed\n")

        var editorText = "# Seed\n"
        let imported = controller.importMarkdownDocument(
            suggestedFilename: "meeting.txt",
            content: "# Meeting\n",
            currentText: editorText
        ) { loaded in
            editorText = loaded
        }

        #expect(imported)
        #expect(editorText == "# Meeting\n")
        #expect(controller.activeURL?.lastPathComponent == "meeting.md")
        #expect(FileManager.default.fileExists(atPath: tempDir.appendingPathComponent("meeting.md").path))
    }

    @Test func suggestsAndOptimizesFilenameFromOpeningHeading() {
        // Basic opening headings (#, ##, ###, etc.)
        #expect(
            MarkdownFilenameUtilities.suggestedFilename(from: "### Coaching Overview & Date Note\n\nBody text")
                == "Coaching Overview & Date Note.md"
        )
        #expect(
            MarkdownFilenameUtilities.suggestedFilenameStem(from: "# C# 入门指南 ##")
                == "C# 入门指南"
        )

        // Skips leading blank lines, UTF-8 BOM, and YAML front matter
        let withFrontMatter = """
        \u{FEFF}---
        title: Ignored
        ---

        ## 2026/12/07 会议纪要：Q4 计划
        """
        #expect(
            MarkdownFilenameUtilities.suggestedFilename(from: withFrontMatter)
                == "2026-12-07 会议纪要：Q4 计划.md"
        )

        // Strips inline Markdown markup and sanitizes illegal characters
        let formattedHeading = "# **Project Plan**: CI/CD [Pipeline](https://example.com) `v2` *Draft*? <tag>[^1]"
        #expect(
            MarkdownFilenameUtilities.suggestedFilenameStem(from: formattedHeading)
                == "Project Plan - CI-CD Pipeline v2 Draft"
        )

        // Preserves snake_case identifiers and avoids duplicate .md extensions
        #expect(
            MarkdownFilenameUtilities.suggestedFilename(from: "## my_config_file.md")
                == "my_config_file.md"
        )
        #expect(
            MarkdownFilenameUtilities.suggestedFilenameStem(from: "# ...Hidden? *Name*")
                == "Hidden Name"
        )

        // Truncates overly long headings cleanly at word boundaries
        let longHeading = "# " + Array(repeating: "Architecture", count: 10).joined(separator: " ")
        let truncated = MarkdownFilenameUtilities.suggestedFilenameStem(from: longHeading)
        #expect(truncated != nil)
        #expect((truncated?.count ?? 0) <= MarkdownFilenameUtilities.maxCharacterCount)
        #expect(truncated?.hasSuffix("Architecture") == true)

        // Does NOT pick a heading if the first non-empty content line is not a heading
        #expect(
            MarkdownFilenameUtilities.suggestedFilenameStem(from: "Intro paragraph\n\n# Later Heading")
                == nil
        )
        #expect(MarkdownFilenameUtilities.suggestedFilenameStem(from: "# ###") == nil)
        #expect(MarkdownFilenameUtilities.suggestedFilenameStem(from: "# CON") == nil)
    }

    @Test @MainActor func synchronizesUntitledNSDocumentDisplayNameAndExportFilename() throws {
        let document = NSDocument()
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 400, height: 300),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        let controller = NSWindowController(window: window)
        document.addWindowController(controller)
        window.windowController = controller

        let coordinator = DocumentSaveFilenameSynchronizer.Coordinator()
        coordinator.update(
            documentText: "### Coaching Overview & Date Note\n\nDetails",
            fileURL: nil,
            window: window
        )
        #expect(document.displayName == "Coaching Overview & Date Note")

        // Removing the opening heading resets the untitled displayName back to AppKit default
        coordinator.update(
            documentText: "Plain text without heading",
            fileURL: nil,
            window: window
        )
        #expect(document.displayName != "Coaching Overview & Date Note")

        // Saved documents must keep their disk filename rather than heading
        let savedURL = URL(fileURLWithPath: "/tmp/ExistingFile.md")
        document.fileURL = savedURL
        coordinator.update(
            documentText: "# Different Heading",
            fileURL: savedURL,
            window: window
        )
        #expect(document.displayName != "Different Heading")

        // Export filename helper falls back to opening heading when unsaved
        #expect(
            MarkdownExportService.suggestedExportFilename(
                suggestedURL: nil,
                markdown: "### Coaching Overview & Date Note",
                fileExtension: "pdf"
            ) == "Coaching Overview & Date Note.pdf"
        )
        #expect(
            MarkdownExportService.suggestedExportFilename(
                suggestedURL: savedURL,
                markdown: "### Coaching Overview & Date Note",
                fileExtension: "html"
            ) == "ExistingFile.html"
        )
        #expect(
            MarkdownExportService.suggestedExportFilename(
                suggestedURL: nil,
                markdown: "Plain text",
                fileExtension: "html"
            ) == "Document.html"
        )

        #expect(DocumentSaveFilenameSynchronizer.Coordinator.isGenericUntitledFilename("Untitled.md"))
        #expect(DocumentSaveFilenameSynchronizer.Coordinator.isGenericUntitledFilename("Untitled 2.md"))
        #expect(DocumentSaveFilenameSynchronizer.Coordinator.isGenericUntitledFilename("未命名.md"))
        #expect(!DocumentSaveFilenameSynchronizer.Coordinator.isGenericUntitledFilename("Custom Note.md"))
    }

    @Test @MainActor func registersUntitledWorkspaceDraftUsingOpeningHeading() throws {
        let directoryURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("markdown-md-heading-draft-\(UUID().uuidString)")
            .standardizedFileURL
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directoryURL) }

        let controller = WorkspaceFileController()
        let didRegister = controller.registerUntitledDraftIfNeeded(
            currentText: "## Coaching Overview & Date Note\n\nBody",
            in: directoryURL
        )
        controller.refreshFiles()

        #expect(didRegister)
        #expect(controller.activeURL?.lastPathComponent == "Coaching Overview & Date Note.md")
    }

    @Test @MainActor func localizesMenuBarBidirectionallyBetweenChineseAndEnglish() {
        let mainMenu = NSMenu()

        // App menu
        let appTop = NSMenuItem(title: "markdown.md", action: nil, keyEquivalent: "")
        let appSub = NSMenu(title: "markdown.md")
        appSub.addItem(NSMenuItem(title: "About markdown.md", action: nil, keyEquivalent: ""))
        appSub.addItem(NSMenuItem(title: "Settings…", action: nil, keyEquivalent: ","))
        let servicesItem = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        let servicesSub = NSMenu(title: "Services")
        servicesSub.addItem(NSMenuItem(title: "Custom OS Service", action: nil, keyEquivalent: ""))
        servicesItem.submenu = servicesSub
        appSub.addItem(servicesItem)
        appSub.addItem(NSMenuItem(title: "Hide markdown.md", action: nil, keyEquivalent: "h"))
        appSub.addItem(NSMenuItem(title: "Quit markdown.md", action: nil, keyEquivalent: "q"))
        appTop.submenu = appSub
        mainMenu.addItem(appTop)

        // File menu
        let fileTop = NSMenuItem(title: "File", action: nil, keyEquivalent: "")
        let fileSub = NSMenu(title: "File")
        fileSub.addItem(NSMenuItem(title: "New", action: nil, keyEquivalent: "n"))
        fileSub.addItem(NSMenuItem(title: "Open…", action: nil, keyEquivalent: "o"))
        let recentItem = NSMenuItem(title: "Open Recent", action: nil, keyEquivalent: "")
        let recentSub = NSMenu(title: "Open Recent")
        recentSub.addItem(NSMenuItem(title: "Notes.md", action: nil, keyEquivalent: ""))
        recentSub.addItem(NSMenuItem(title: "Clear Menu", action: nil, keyEquivalent: ""))
        recentItem.submenu = recentSub
        fileSub.addItem(recentItem)
        fileSub.addItem(NSMenuItem(title: "Save", action: nil, keyEquivalent: "s"))
        fileSub.addItem(NSMenuItem(title: "Duplicate", action: nil, keyEquivalent: "S"))
        fileSub.addItem(NSMenuItem(title: "Rename…", action: nil, keyEquivalent: ""))
        fileSub.addItem(NSMenuItem(title: "Move To…", action: nil, keyEquivalent: ""))
        fileTop.submenu = fileSub
        mainMenu.addItem(fileTop)

        // Edit menu
        let editTop = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        let editSub = NSMenu(title: "Edit")
        editSub.addItem(NSMenuItem(title: "Undo Typing", action: nil, keyEquivalent: "z"))
        editSub.addItem(NSMenuItem(title: "Copy", action: nil, keyEquivalent: "c"))
        editTop.submenu = editSub
        mainMenu.addItem(editTop)

        // View & Window & Help
        let viewTop = NSMenuItem(title: "View", action: nil, keyEquivalent: "")
        let viewSub = NSMenu(title: "View")
        viewSub.addItem(NSMenuItem(title: "Enter Full Screen", action: nil, keyEquivalent: ""))
        viewTop.submenu = viewSub
        mainMenu.addItem(viewTop)

        let windowTop = NSMenuItem(title: "Window", action: nil, keyEquivalent: "")
        let windowSub = NSMenu(title: "Window")
        windowSub.addItem(NSMenuItem(title: "Minimize", action: nil, keyEquivalent: "m"))
        windowTop.submenu = windowSub
        mainMenu.addItem(windowTop)

        let helpTop = NSMenuItem(title: "Help", action: nil, keyEquivalent: "")
        let helpSub = NSMenu(title: "Help")
        helpSub.addItem(NSMenuItem(title: "markdown.md Help", action: nil, keyEquivalent: "?"))
        helpTop.submenu = helpSub
        mainMenu.addItem(helpTop)

        let localizer = MenuBarLocalizer.shared

        // Switch to Chinese
        localizer.localizeMenuBar(mainMenu, language: AppLanguage.chinese)
        #expect(fileTop.title == "文件")
        #expect(fileSub.title == "文件")
        #expect(fileSub.items[0].title == "新建")
        #expect(fileSub.items[1].title == "打开…")
        #expect(recentItem.title == "打开最近使用的文件")
        #expect(recentSub.items[0].title == "Notes.md")
        #expect(recentSub.items[1].title == "清除菜单")
        #expect(fileSub.items[3].title == "保存")
        #expect(fileSub.items[4].title == "创建副本")
        #expect(appSub.items[0].title == "关于 markdown.md")
        #expect(appSub.items[1].title == "设置…")
        #expect(servicesSub.items[0].title == "Custom OS Service")
        #expect(editTop.title == "编辑")
        #expect(editSub.items[0].title == "撤销键入")
        #expect(editSub.items[1].title == "拷贝")
        #expect(viewTop.title == "显示")
        #expect(viewSub.items[0].title == "进入全屏幕")
        #expect(windowTop.title == "窗口")
        #expect(windowSub.items[0].title == "最小化")
        #expect(helpTop.title == "帮助")
        #expect(helpSub.items[0].title == "markdown.md 帮助")

        // Round-trip back to English
        localizer.localizeMenuBar(mainMenu, language: AppLanguage.english)
        #expect(fileTop.title == "File")
        #expect(fileSub.items[0].title == "New")
        #expect(fileSub.items[1].title == "Open…")
        #expect(recentItem.title == "Open Recent")
        #expect(recentSub.items[0].title == "Notes.md")
        #expect(recentSub.items[1].title == "Clear Menu")
        #expect(fileSub.items[3].title == "Save")
        #expect(fileSub.items[4].title == "Duplicate")
        #expect(appSub.items[0].title == "About markdown.md")
        #expect(appSub.items[1].title == "Settings…")
        #expect(editTop.title == "Edit")
        #expect(editSub.items[0].title == "Undo Typing")
        #expect(viewTop.title == "View")
        #expect(viewSub.items[0].title == "Enter Full Screen")
        #expect(windowTop.title == "Window")
        #expect(helpTop.title == "Help")
        #expect(helpSub.items[0].title == "markdown.md Help")

        // Also verify AppText menu keys in both languages
        #expect(AppText.text(.menuImportTxt, language: AppLanguage.chinese) == "从 TXT 转换并打开…")
        #expect(AppText.text(.menuImportTxt, language: AppLanguage.english) == "Import TXT to Markdown…")
        #expect(AppText.text(.menuLanguage, language: AppLanguage.chinese) == "语言")
        #expect(AppText.text(.menuLanguage, language: AppLanguage.english) == "Language")
    }

}
