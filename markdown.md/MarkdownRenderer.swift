import Foundation
import Markdown

struct MarkdownRenderer: MarkupWalker {
    private var html = ""
    private var inTableHead = false
    private var currentTableAlignments: [Table.ColumnAlignment?] = []
    private var currentTableColumnIndex = 0
    private var taskIndex = 0
    private let preserveSoftBreaks: Bool
    private let allowRawHTML: Bool
    private let includeSourceLines: Bool
    private let sourceLineOffset: Int

    init(
        preserveSoftBreaks: Bool = false,
        allowRawHTML: Bool = false,
        includeSourceLines: Bool = false,
        sourceLineOffset: Int = 0
    ) {
        self.preserveSoftBreaks = preserveSoftBreaks
        self.allowRawHTML = allowRawHTML
        self.includeSourceLines = includeSourceLines
        self.sourceLineOffset = sourceLineOffset
    }

    func render(_ markdown: String) -> String {
        Self.renderHTML(
            markdown,
            collectFootnotes: true,
            stripFrontMatter: true,
            preserveSoftBreaks: preserveSoftBreaks,
            allowRawHTML: allowRawHTML,
            includeSourceLines: includeSourceLines
        )
    }

    private func sourceLineAttribute(for markup: any Markup) -> String {
        guard includeSourceLines, let line = markup.range?.lowerBound.line else { return "" }
        return " data-source-line=\"\(line + sourceLineOffset)\""
    }

    // MARK: - Block Elements

    mutating func visitHeading(_ heading: Heading) {
        html += "<h\(heading.level)\(sourceLineAttribute(for: heading))>"
        descendInto(heading)
        html += "</h\(heading.level)>\n"
    }

    mutating func visitParagraph(_ paragraph: Paragraph) {
        html += "<p\(sourceLineAttribute(for: paragraph))>"
        descendInto(paragraph)
        html += "</p>\n"
    }

    mutating func visitBlockQuote(_ blockQuote: BlockQuote) {
        html += "<blockquote\(sourceLineAttribute(for: blockQuote))>\n"
        descendInto(blockQuote)
        html += "</blockquote>\n"
    }

    mutating func visitCodeBlock(_ codeBlock: CodeBlock) {
        let escapedCode = Self.escapeHTML(codeBlock.code)
        let lineAttr = sourceLineAttribute(for: codeBlock)

        if codeBlock.language?.lowercased() == "mermaid" {
            html += "<pre class=\"mermaid\"\(lineAttr)>\(escapedCode)</pre>\n"
            return
        }

        if let language = codeBlock.language, !language.isEmpty {
            html += "<pre\(lineAttr)><code class=\"language-\(Self.escapeHTMLAttribute(language))\">\(escapedCode)</code></pre>\n"
        } else {
            html += "<pre\(lineAttr)><code>\(escapedCode)</code></pre>\n"
        }
    }

    mutating func visitHTMLBlock(_ htmlBlock: HTMLBlock) {
        let lineAttr = sourceLineAttribute(for: htmlBlock)
        html += allowRawHTML
            ? htmlBlock.rawHTML
            : "<pre class=\"raw-html\"\(lineAttr)><code>\(Self.escapeHTML(htmlBlock.rawHTML))</code></pre>\n"
    }

    mutating func visitOrderedList(_ orderedList: OrderedList) {
        let lineAttr = sourceLineAttribute(for: orderedList)
        if orderedList.startIndex == 1 {
            html += "<ol\(lineAttr)>\n"
        } else {
            html += "<ol start=\"\(orderedList.startIndex)\"\(lineAttr)>\n"
        }

        descendInto(orderedList)
        html += "</ol>\n"
    }

    mutating func visitUnorderedList(_ unorderedList: UnorderedList) {
        html += "<ul\(sourceLineAttribute(for: unorderedList))>\n"
        descendInto(unorderedList)
        html += "</ul>\n"
    }

    mutating func visitListItem(_ listItem: ListItem) {
        html += "<li\(sourceLineAttribute(for: listItem))>"
        if let checkbox = listItem.checkbox {
            let checked = checkbox == .checked
            html += "<input class=\"task-checkbox\" type=\"checkbox\" data-task-index=\"\(taskIndex)\""
            if checked { html += " checked" }
            html += " aria-label=\"Task item\" /> "
            taskIndex += 1
        }
        descendInto(listItem)
        html += "</li>\n"
    }

    mutating func visitThematicBreak(_ thematicBreak: ThematicBreak) {
        html += "<hr\(sourceLineAttribute(for: thematicBreak)) />\n"
    }

    mutating func visitTable(_ table: Table) {
        let previousAlignments = currentTableAlignments
        currentTableAlignments = table.columnAlignments
        html += "<table\(sourceLineAttribute(for: table))>\n"
        descendInto(table)
        html += "</table>\n"
        currentTableAlignments = previousAlignments
    }

    mutating func visitTableHead(_ tableHead: Table.Head) {
        html += "<thead>\n<tr>\n"
        inTableHead = true
        currentTableColumnIndex = 0
        descendInto(tableHead)
        inTableHead = false
        html += "</tr>\n</thead>\n"
    }

    mutating func visitTableBody(_ tableBody: Table.Body) {
        guard tableBody.childCount > 0 else { return }

        html += "<tbody>\n"
        descendInto(tableBody)
        html += "</tbody>\n"
    }

    mutating func visitTableRow(_ tableRow: Table.Row) {
        html += "<tr>\n"
        currentTableColumnIndex = 0
        descendInto(tableRow)
        html += "</tr>\n"
    }

    mutating func visitTableCell(_ tableCell: Table.Cell) {
        guard tableCell.colspan > 0, tableCell.rowspan > 0 else { return }

        let tag = inTableHead ? "th" : "td"
        html += "<\(tag)"

        if tableCell.rowspan > 1 {
            html += " rowspan=\"\(tableCell.rowspan)\""
        }
        if tableCell.colspan > 1 {
            html += " colspan=\"\(tableCell.colspan)\""
        }
        if currentTableColumnIndex < currentTableAlignments.count,
           let alignment = currentTableAlignments[currentTableColumnIndex] {
            let cssAlign: String
            switch alignment {
            case .left: cssAlign = "left"
            case .center: cssAlign = "center"
            case .right: cssAlign = "right"
            }
            html += " style=\"text-align: \(cssAlign)\""
        }
        currentTableColumnIndex += Int(tableCell.colspan)

        html += ">"
        descendInto(tableCell)
        html += "</\(tag)>\n"
    }

    // MARK: - Inline Elements

    mutating func visitText(_ text: Markdown.Text) {
        html += Self.escapeHTML(text.string)
    }

    mutating func visitStrong(_ strong: Strong) {
        html += "<strong>"
        descendInto(strong)
        html += "</strong>"
    }

    mutating func visitEmphasis(_ emphasis: Emphasis) {
        html += "<em>"
        descendInto(emphasis)
        html += "</em>"
    }

    mutating func visitStrikethrough(_ strikethrough: Strikethrough) {
        html += "<del>"
        descendInto(strikethrough)
        html += "</del>"
    }

    mutating func visitInlineCode(_ inlineCode: InlineCode) {
        html += "<code>\(Self.escapeHTML(inlineCode.code))</code>"
    }

    mutating func visitInlineHTML(_ inlineHTML: InlineHTML) {
        html += allowRawHTML ? inlineHTML.rawHTML : Self.escapeHTML(inlineHTML.rawHTML)
    }

    mutating func visitLink(_ link: Markdown.Link) {
        html += "<a"
        if let destination = link.destination,
           let safeDestination = Self.safeResourceDestination(destination, allowImages: false) {
            html += " href=\"\(Self.escapeHTMLAttribute(safeDestination))\""
        }
        if let title = link.title, !title.isEmpty {
            html += " title=\"\(Self.escapeHTMLAttribute(title))\""
        }
        html += ">"
        descendInto(link)
        html += "</a>"
    }

    mutating func visitImage(_ image: Markdown.Image) {
        html += "<img"
        if let source = image.source,
           let safeSource = Self.safeResourceDestination(source, allowImages: true) {
            html += " src=\"\(Self.escapeHTMLAttribute(safeSource))\""
        }
        if let title = image.title, !title.isEmpty {
            html += " title=\"\(Self.escapeHTMLAttribute(title))\""
        }
        html += " alt=\"\(Self.escapeHTMLAttribute(image.plainText))\" />"
    }

    mutating func visitInlineAttributes(_ attributes: InlineAttributes) {
        descendInto(attributes)
    }

    mutating func visitSoftBreak(_ softBreak: SoftBreak) {
        html += preserveSoftBreaks ? "<br />\n" : "\n"
    }

    mutating func visitLineBreak(_ lineBreak: LineBreak) {
        html += "<br />\n"
    }

    // MARK: - Rendering Pipeline

    private static func renderHTML(
        _ markdown: String,
        collectFootnotes: Bool,
        stripFrontMatter: Bool,
        preserveSoftBreaks: Bool,
        allowRawHTML: Bool,
        includeSourceLines: Bool
    ) -> String {
        let processed = MarkdownPreprocessor.process(
            markdown,
            collectFootnotes: collectFootnotes,
            stripFrontMatter: stripFrontMatter
        )

        var renderer = MarkdownRenderer(
            preserveSoftBreaks: preserveSoftBreaks,
            allowRawHTML: allowRawHTML,
            includeSourceLines: includeSourceLines,
            sourceLineOffset: processed.frontMatterLineCount
        )
        renderer.visit(Document(parsing: processed.markdown))

        var output = processed.restoreHTMLTokens(in: renderer.html)
        if collectFootnotes {
            output += renderFootnotes(
                processed.footnotes,
                orderedBy: processed.referenceOrder,
                referenceCounts: processed.referenceCounts,
                preserveSoftBreaks: preserveSoftBreaks,
                allowRawHTML: allowRawHTML
            )
        }

        return output
    }

    private static func renderFootnotes(
        _ footnotes: [String: String],
        orderedBy labels: [String],
        referenceCounts: [String: Int],
        preserveSoftBreaks: Bool,
        allowRawHTML: Bool
    ) -> String {
        guard !labels.isEmpty else { return "" }

        var items = ""

        for (index, label) in labels.enumerated() {
            guard let markdown = footnotes[label] else { continue }

            let number = index + 1
            let bodyHTML = renderHTML(
                markdown,
                collectFootnotes: false,
                stripFrontMatter: false,
                preserveSoftBreaks: preserveSoftBreaks,
                allowRawHTML: allowRawHTML,
                includeSourceLines: false
            )
            let backrefs = renderBackReferences(
                footnoteNumber: number,
                count: referenceCounts[label] ?? 1
            )

            items += """
            <li id="fn-\(number)">
            \(bodyHTML)
            <p class="footnote-backrefs">\(backrefs)</p>
            </li>
            """
            items += "\n"
        }

        guard !items.isEmpty else { return "" }

        return """
        <section class="footnotes" data-footnotes>
        <hr />
        <ol>
        \(items)</ol>
        </section>
        """
    }

    private static func renderBackReferences(footnoteNumber: Int, count: Int) -> String {
        (1...max(count, 1)).map { occurrence in
            let suffix = occurrence == 1 ? "" : "<sup>\(occurrence)</sup>"
            return """
            <a class="footnote-backref" href="#fnref-\(footnoteNumber)-\(occurrence)" aria-label="Back to reference">&#8617;</a>\(suffix)
            """
        }
        .joined(separator: " ")
    }

    // MARK: - Utility

    fileprivate static func escapeHTML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    fileprivate static func escapeHTMLAttribute(_ string: String) -> String {
        escapeHTML(string)
            .replacingOccurrences(of: "'", with: "&#39;")
    }

    private static func safeResourceDestination(_ destination: String, allowImages: Bool) -> String? {
        let trimmed = destination.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Strip ASCII control chars and whitespace before inspecting scheme so
        // obfuscated schemes like "java\tscript:" or "javascript:alert(\"x\")"
        // cannot bypass URLComponents parsing.
        let normalizedForScheme = String(trimmed.unicodeScalars.filter { scalar in
            scalar.value > 0x20 && scalar.value != 0x7F
        })

        if let colonIndex = normalizedForScheme.firstIndex(of: ":") {
            let beforeColon = normalizedForScheme[..<colonIndex]
            let isPathOrFragment = beforeColon.contains("/") || beforeColon.contains("?") || beforeColon.contains("#")
            if !isPathOrFragment {
                let scheme = beforeColon.lowercased()
                if scheme == "data" {
                    guard allowImages else { return nil }
                    let lowerNormalized = normalizedForScheme.lowercased()
                    let allowedDataPrefixes = [
                        "data:image/png;",
                        "data:image/jpeg;",
                        "data:image/jpg;",
                        "data:image/gif;",
                        "data:image/webp;",
                        "data:image/bmp;",
                        "data:image/avif;",
                    ]
                    return allowedDataPrefixes.contains(where: { lowerNormalized.hasPrefix($0) }) ? trimmed : nil
                }

                let allowedSchemes: Set<String> = allowImages
                    ? ["https", "http", "file"]
                    : ["https", "http", "mailto", "file"]
                return allowedSchemes.contains(scheme) ? trimmed : nil
            }
        }

        return trimmed
    }
}

private struct HTMLTokenReplacement {
    let token: String
    let html: String
    let isBlock: Bool
}

private struct ProcessedDocument {
    let markdown: String
    let footnotes: [String: String]
    let referenceOrder: [String]
    let referenceCounts: [String: Int]
    let htmlTokens: [HTMLTokenReplacement]
    let frontMatterLineCount: Int

    func restoreHTMLTokens(in renderedHTML: String) -> String {
        var result = renderedHTML
        for replacement in htmlTokens {
            if replacement.isBlock {
                let pPattern = #"<p(?:\s+data-source-line="(\d+)")?>"# + NSRegularExpression.escapedPattern(for: replacement.token) + "</p>"
                if let regex = try? NSRegularExpression(pattern: pPattern) {
                    let nsResult = result as NSString
                    let matches = regex.matches(in: result, range: NSRange(location: 0, length: nsResult.length))
                    if !matches.isEmpty {
                        var rebuilt = ""
                        var cursor = 0
                        for match in matches {
                            rebuilt += nsResult.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
                            if match.numberOfRanges > 1, match.range(at: 1).location != NSNotFound {
                                let line = nsResult.substring(with: match.range(at: 1))
                                rebuilt += replacement.html.replacingOccurrences(
                                    of: "<div ",
                                    with: "<div data-source-line=\"\(line)\" "
                                )
                            } else {
                                rebuilt += replacement.html
                            }
                            cursor = NSMaxRange(match.range)
                        }
                        rebuilt += nsResult.substring(from: cursor)
                        result = rebuilt
                        continue
                    }
                }
            }
            result = result.replacingOccurrences(of: replacement.token, with: replacement.html)
        }
        return result
    }
}

private enum MarkdownPreprocessor {
    static func process(
        _ markdown: String,
        collectFootnotes: Bool,
        stripFrontMatter: Bool
    ) -> ProcessedDocument {
        var source = markdown
        var frontMatterLineCount = 0
        if stripFrontMatter, let fmRange = MarkdownTextUtilities.frontMatterRange(in: source) {
            let nsSource = source as NSString
            let strippedBlock = nsSource.substring(with: fmRange)
            frontMatterLineCount = strippedBlock.reduce(into: 0) { count, char in
                if char == "\n" { count += 1 }
            }
            source = nsSource.substring(from: NSMaxRange(fmRange))
        }

        let extracted = collectFootnotes
            ? extractFootnoteDefinitions(from: source)
            : (markdown: source, footnotes: [String: String]())

        let protectedSegments = ProtectedSegments(markdown: extracted.markdown)
        var htmlStore = HTMLTokenStore()

        var transformed = replaceDisplayMath(in: protectedSegments.markdown, htmlStore: &htmlStore)
        transformed = replaceInlineMath(in: transformed, htmlStore: &htmlStore)
        transformed = replaceWikiLinks(in: transformed, htmlStore: &htmlStore)

        var referenceOrder: [String] = []
        var referenceCounts: [String: Int] = [:]

        if collectFootnotes {
            transformed = replaceFootnoteReferences(
                in: transformed,
                availableFootnotes: extracted.footnotes,
                referenceOrder: &referenceOrder,
                referenceCounts: &referenceCounts,
                htmlStore: &htmlStore
            )
        }

        transformed = protectedSegments.restore(in: transformed)

        return ProcessedDocument(
            markdown: transformed,
            footnotes: extracted.footnotes,
            referenceOrder: referenceOrder,
            referenceCounts: referenceCounts,
            htmlTokens: htmlStore.replacements,
            frontMatterLineCount: frontMatterLineCount
        )
    }

    private static func replaceWikiLinks(
        in markdown: String,
        htmlStore: inout HTMLTokenStore
    ) -> String {
        let pattern = #"(?<!\!)\[\[([^\]\r\n|]+)(?:\|([^\]\r\n]+))?\]\]"#
        return replaceMatches(in: markdown, pattern: pattern) { match, source in
            let rawTarget = source.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawTarget.isEmpty else {
                return source.substring(with: match.range)
            }

            let display: String
            if match.numberOfRanges > 2, match.range(at: 2).location != NSNotFound {
                let rawAlias = source.substring(with: match.range(at: 2))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                display = rawAlias.isEmpty ? rawTarget : rawAlias
            } else {
                display = rawTarget
            }

            let encodedTarget = rawTarget.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? rawTarget
            let escapedTarget = MarkdownRenderer.escapeHTMLAttribute(rawTarget)
            let escapedDisplay = MarkdownRenderer.escapeHTML(display)
            let html = "<a class=\"wikilink\" href=\"wikilink://open?target=\(encodedTarget)\" data-wikilink=\"\(escapedTarget)\">\(escapedDisplay)</a>"
            return htmlStore.store(html, isBlock: false)
        }
    }

    private static func extractFootnoteDefinitions(from markdown: String) -> (markdown: String, footnotes: [String: String]) {
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var keptLines: [String] = []
        var footnotes: [String: String] = [:]
        var index = 0
        var activeFenceChar: Character?
        var activeFenceLength = 0

        while index < lines.count {
            let currentLine = lines[index]
            let strippedCR = currentLine.hasSuffix("\r") ? String(currentLine.dropLast()) : currentLine

            if let fenceChar = activeFenceChar {
                keptLines.append(currentLine)
                if isClosingFence(strippedCR, character: fenceChar, minLength: activeFenceLength) {
                    activeFenceChar = nil
                    activeFenceLength = 0
                }
                index += 1
                continue
            }

            if let opening = openingFence(in: strippedCR) {
                activeFenceChar = opening.character
                activeFenceLength = opening.length
                keptLines.append(currentLine)
                index += 1
                continue
            }

            guard let match = matchFootnoteDefinition(in: strippedCR) else {
                keptLines.append(currentLine)
                index += 1
                continue
            }

            var contentLines = [match.content]
            index += 1

            while index < lines.count {
                let rawLine = lines[index]
                let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine

                if line.trimmingCharacters(in: .whitespaces).isEmpty {
                    contentLines.append("")
                    index += 1
                    continue
                }

                if line.hasPrefix("\t") {
                    contentLines.append(String(line.dropFirst()))
                    index += 1
                    continue
                }

                if line.hasPrefix("    ") {
                    contentLines.append(String(line.dropFirst(4)))
                    index += 1
                    continue
                }

                break
            }

            if footnotes[match.label] == nil {
                footnotes[match.label] = trimBlankLines(from: contentLines.joined(separator: "\n"))
            }
        }

        return (keptLines.joined(separator: "\n"), footnotes)
    }

    fileprivate static func openingFence(in line: String) -> (character: Character, length: Int)? {
        var index = line.startIndex
        var leadingSpaces = 0
        while index < line.endIndex, line[index] == " ", leadingSpaces < 3 {
            leadingSpaces += 1
            index = line.index(after: index)
        }
        guard index < line.endIndex else { return nil }
        let fenceChar = line[index]
        guard fenceChar == "`" || fenceChar == "~" else { return nil }
        var count = 0
        while index < line.endIndex, line[index] == fenceChar {
            count += 1
            index = line.index(after: index)
        }
        guard count >= 3 else { return nil }
        if fenceChar == "`", line[index...].contains("`") { return nil }
        return (fenceChar, count)
    }

    fileprivate static func isClosingFence(_ line: String, character: Character, minLength: Int) -> Bool {
        var index = line.startIndex
        var leadingSpaces = 0
        while index < line.endIndex, line[index] == " ", leadingSpaces < 3 {
            leadingSpaces += 1
            index = line.index(after: index)
        }
        var count = 0
        while index < line.endIndex, line[index] == character {
            count += 1
            index = line.index(after: index)
        }
        guard count >= minLength else { return false }
        while index < line.endIndex {
            if line[index] != " " && line[index] != "\t" { return false }
            index = line.index(after: index)
        }
        return true
    }

    private static let footnoteDefRegex = try? NSRegularExpression(
        pattern: #"^[ ]{0,3}\[\^([^\]\n]+)\]:[ \t]?(.*)$"#
    )

    private static func matchFootnoteDefinition(in line: String) -> (label: String, content: String)? {
        let nsLine = line as NSString
        guard
            let match = footnoteDefRegex?.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)),
            match.numberOfRanges == 3
        else {
            return nil
        }

        let label = nsLine.substring(with: match.range(at: 1))
        let content = nsLine.substring(with: match.range(at: 2))
        return (label, content)
    }

    private static func replaceFootnoteReferences(
        in markdown: String,
        availableFootnotes: [String: String],
        referenceOrder: inout [String],
        referenceCounts: inout [String: Int],
        htmlStore: inout HTMLTokenStore
    ) -> String {
        replaceMatches(in: markdown, pattern: #"\[\^([^\]\n]+)\]"#) { match, source in
            let label = source.substring(with: match.range(at: 1))

            guard availableFootnotes[label] != nil else {
                return source.substring(with: match.range)
            }

            let number: Int
            if let existingIndex = referenceOrder.firstIndex(of: label) {
                number = existingIndex + 1
            } else {
                referenceOrder.append(label)
                number = referenceOrder.count
            }

            let occurrence = (referenceCounts[label] ?? 0) + 1
            referenceCounts[label] = occurrence

            let html = """
            <sup class="footnote-ref"><a href="#fn-\(number)" id="fnref-\(number)-\(occurrence)" data-footnote-ref>\(number)</a></sup>
            """
            return htmlStore.store(html, isBlock: false)
        }
    }

    private static func replaceDisplayMath(
        in markdown: String,
        htmlStore: inout HTMLTokenStore
    ) -> String {
        let multilinePattern = #"(?ms)(^|\r?\n)[ ]{0,3}\$\$[ \t]*\r?\n(.*?)\r?\n[ ]{0,3}\$\$[ \t]*(?=\r?\n|$)"#
        let singleLinePattern = #"(?m)(^|\r?\n)[ ]{0,3}\$\$([^\r\n]+?)\$\$[ \t]*(?=\r?\n|$)"#

        let multiline = replaceMatches(in: markdown, pattern: multilinePattern) { match, source in
            let prefix = source.substring(with: match.range(at: 1))
            let body = source.substring(with: match.range(at: 2))
            let html = wrapDisplayMath(body)
            guard !html.isEmpty else { return prefix }
            return prefix + htmlStore.store(html, isBlock: true)
        }

        return replaceMatches(in: multiline, pattern: singleLinePattern) { match, source in
            let prefix = source.substring(with: match.range(at: 1))
            let body = source.substring(with: match.range(at: 2))
            let html = wrapDisplayMath(body)
            guard !html.isEmpty else { return prefix }
            return prefix + htmlStore.store(html, isBlock: true)
        }
    }

    private static func replaceInlineMath(
        in markdown: String,
        htmlStore: inout HTMLTokenStore
    ) -> String {
        var result = ""
        var index = markdown.startIndex

        while index < markdown.endIndex {
            let character = markdown[index]

            guard character == "$", !isEscaped(markdown, at: index) else {
                result.append(character)
                index = markdown.index(after: index)
                continue
            }

            let nextIndex = markdown.index(after: index)
            guard
                nextIndex < markdown.endIndex,
                markdown[nextIndex] != "$",
                !markdown[nextIndex].isWhitespace
            else {
                result.append(character)
                index = nextIndex
                continue
            }

            var cursor = nextIndex
            var matched = false

            while cursor < markdown.endIndex {
                let current = markdown[cursor]

                if current == "\n" || current == "\r" {
                    break
                }

                if current == "$" && !isEscaped(markdown, at: cursor) {
                    let beforeClose = markdown.index(before: cursor)
                    guard !markdown[beforeClose].isWhitespace else { break }

                    let tex = String(markdown[nextIndex..<cursor])
                    result += htmlStore.store(wrapInlineMath(tex), isBlock: false)
                    index = markdown.index(after: cursor)
                    matched = true
                    break
                }

                cursor = markdown.index(after: cursor)
            }

            if !matched {
                result.append(character)
                index = nextIndex
            }
        }

        return result
    }

    private static func wrapDisplayMath(_ tex: String) -> String {
        let trimmed = tex.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let escaped = MarkdownRenderer.escapeHTML(trimmed)
        let attribute = MarkdownRenderer.escapeHTMLAttribute(trimmed)
        return """
        <div class="math math-display" data-tex="\(attribute)">\(escaped)</div>
        """
    }

    private static func wrapInlineMath(_ tex: String) -> String {
        let escaped = MarkdownRenderer.escapeHTML(tex)
        let attribute = MarkdownRenderer.escapeHTMLAttribute(tex)
        return """
        <span class="math math-inline" data-tex="\(attribute)">\(escaped)</span>
        """
    }

    private static func trimBlankLines(from text: String) -> String {
        var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        while let first = lines.first, first.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeFirst()
        }

        while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty {
            lines.removeLast()
        }

        return lines.joined(separator: "\n")
    }

    private static func isEscaped(_ string: String, at index: String.Index) -> Bool {
        guard index > string.startIndex else { return false }

        var cursor = string.index(before: index)
        var slashCount = 0

        while true {
            guard string[cursor] == "\\" else { break }
            slashCount += 1

            guard cursor > string.startIndex else { break }
            cursor = string.index(before: cursor)
        }

        return slashCount.isMultiple(of: 2) == false
    }

    fileprivate static func replaceMatches(
        in source: String,
        pattern: String,
        options: NSRegularExpression.Options = [],
        using transform: (NSTextCheckingResult, NSString) -> String
    ) -> String {
        guard let expression = try? NSRegularExpression(pattern: pattern, options: options) else {
            return source
        }

        let nsSource = source as NSString
        let matches = expression.matches(in: source, range: NSRange(location: 0, length: nsSource.length))

        guard !matches.isEmpty else { return source }

        var result = ""
        var cursor = 0

        for match in matches {
            let range = match.range
            result += nsSource.substring(with: NSRange(location: cursor, length: range.location - cursor))
            result += transform(match, nsSource)
            cursor = range.location + range.length
        }

        result += nsSource.substring(from: cursor)
        return result
    }
}

private struct ProtectedSegments {
    let markdown: String
    private let replacements: [(token: String, original: String)]

    init(markdown: String) {
        var store = TokenStore()
        var protectedMarkdown = Self.protectFencedCodeBlocks(in: markdown, store: &store)
        protectedMarkdown = Self.protectInlineCode(in: protectedMarkdown, store: &store)

        self.markdown = protectedMarkdown
        self.replacements = store.replacements
    }

    func restore(in markdown: String) -> String {
        var restored = markdown
        for replacement in replacements {
            restored = restored.replacingOccurrences(of: replacement.token, with: replacement.original)
        }
        return restored
    }

    private static func protectFencedCodeBlocks(in markdown: String, store: inout TokenStore) -> String {
        let lines = markdown.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        var output: [String] = []
        var fenceBuffer: [String] = []
        var activeFenceChar: Character?
        var activeFenceLength = 0

        for rawLine in lines {
            let line = rawLine.hasSuffix("\r") ? String(rawLine.dropLast()) : rawLine
            if let fenceChar = activeFenceChar {
                fenceBuffer.append(rawLine)
                if MarkdownPreprocessor.isClosingFence(line, character: fenceChar, minLength: activeFenceLength) {
                    output.append(store.store(fenceBuffer.joined(separator: "\n")))
                    fenceBuffer.removeAll()
                    activeFenceChar = nil
                    activeFenceLength = 0
                }
            } else if let opening = MarkdownPreprocessor.openingFence(in: line) {
                activeFenceChar = opening.character
                activeFenceLength = opening.length
                fenceBuffer = [rawLine]
            } else {
                output.append(rawLine)
            }
        }

        if !fenceBuffer.isEmpty {
            output.append(store.store(fenceBuffer.joined(separator: "\n")))
        }

        return output.joined(separator: "\n")
    }

    private static func protectInlineCode(in markdown: String, store: inout TokenStore) -> String {
        var result = ""
        var index = markdown.startIndex

        while index < markdown.endIndex {
            guard markdown[index] == "`" else {
                result.append(markdown[index])
                index = markdown.index(after: index)
                continue
            }

            let openingStart = index
            var delimiterEnd = index
            while delimiterEnd < markdown.endIndex, markdown[delimiterEnd] == "`" {
                delimiterEnd = markdown.index(after: delimiterEnd)
            }

            let delimiter = String(markdown[openingStart..<delimiterEnd])

            if let closingRange = markdown[delimiterEnd...].range(of: delimiter) {
                let segment = String(markdown[openingStart..<closingRange.upperBound])
                result += store.store(segment)
                index = closingRange.upperBound
            } else {
                result += delimiter
                index = delimiterEnd
            }
        }

        return result
    }
}

private struct TokenStore {
    private let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    private(set) var replacements: [(token: String, original: String)] = []

    mutating func store(_ original: String) -> String {
        let token = "MDSEGTOKEN\(nonce)X\(replacements.count)END"
        replacements.append((token, original))
        return token
    }
}

private struct HTMLTokenStore {
    private let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "")
    private(set) var replacements: [HTMLTokenReplacement] = []

    mutating func store(_ html: String, isBlock: Bool) -> String {
        let kind = isBlock ? "B" : "I"
        let token = "MDHTMLTOKEN\(nonce)\(kind)\(replacements.count)END"
        replacements.append(HTMLTokenReplacement(token: token, html: html, isBlock: isBlock))
        return token
    }
}
