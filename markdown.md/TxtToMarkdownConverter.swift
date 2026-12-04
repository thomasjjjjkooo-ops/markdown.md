import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum TxtConversionMode: String, CaseIterable, Identifiable {
    case smart
    case plain

    var id: String { rawValue }

    func title(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .smart:
            return en ? "Smart Offline Markdown" : "智能离线排版"
        case .plain:
            return en ? "Preserve Original Text" : "保留原文排版"
        }
    }

    func subtitle(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .smart:
            return en
                ? "Auto-detects headings, lists, tasks, dividers, and bare links locally."
                : "纯离线自动识别标题、列表、任务项、分隔线与链接，整理段落空行。"
        case .plain:
            return en
                ? "Only normalizes encoding and line endings without altering structure."
                : "仅统一文本编码与换行符，完全保持原始纯文本内容。"
        }
    }
}

enum TxtSaveDestination: String, CaseIterable, Identifiable {
    case saveToPath
    case saveToWorkspace
    case openUntitled

    var id: String { rawValue }

    func title(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .saveToPath:
            return en ? "Choose Save Path & Open" : "选择保存路径并打开"
        case .saveToWorkspace:
            return en ? "Save to Current Workspace & Open" : "保存到当前工作区并打开"
        case .openUntitled:
            return en ? "Open as Unsaved New Document" : "新建未保存文档并打开"
        }
    }

    func subtitle(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .saveToPath:
            return en
                ? "Pick where to save the new .md file, then open it immediately."
                : "弹出系统保存对话框自选目录和 .md 文件名，保存后立即打开。"
        case .saveToWorkspace:
            return en
                ? "Create the .md file directly inside the active workspace folder."
                : "直接写入当前已打开的工作区目录，并在新标签页中打开。"
        case .openUntitled:
            return en
                ? "Open in a new untitled Markdown window; press ⌘S later to save."
                : "暂不写入磁盘，先打开新建的 Markdown 文档窗口，稍后按 ⌘S 保存。"
        }
    }
}

struct DecodedTxtContent: Equatable {
    let text: String
    let encodingName: String
}

struct TxtImportDraft: Identifiable {
    let id = UUID()
    let sourceURL: URL
    let decoded: DecodedTxtContent
}

enum PendingNewDocumentStore {
    private static let lock = NSLock()
    private static var queue: [String] = []

    static func enqueue(_ text: String) {
        lock.lock()
        queue.append(text)
        lock.unlock()
    }

    static func dequeue() -> String? {
        lock.lock()
        defer { lock.unlock() }
        guard !queue.isEmpty else { return nil }
        return queue.removeFirst()
    }
}

enum TxtToMarkdownConverter {
    private static let markdownExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "mkdn",
    ]

    private static let convertiblePlainTextExtensions: Set<String> = [
        "txt", "text",
    ]

    private static let trailingSentencePunctuation: Set<Character> = [
        ".", "。", ",", "，", ";", "；", "!", "！", "?", "？", ":", "：",
    ]

    private static func cfNSEncoding(_ encoding: CFStringEncodings) -> String.Encoding {
        let raw = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(encoding.rawValue))
        return String.Encoding(rawValue: raw)
    }

    nonisolated static func decodeText(from data: Data) throws -> DecodedTxtContent {
        if data.isEmpty {
            return DecodedTxtContent(text: "", encodingName: "UTF-8")
        }

        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            let text = String(decoding: data.dropFirst(3), as: UTF8.self)
            return DecodedTxtContent(text: text, encodingName: "UTF-8 (BOM)")
        }

        if data.starts(with: [0xFF, 0xFE]),
           let text = String(data: data.dropFirst(2), encoding: .utf16LittleEndian) {
            return DecodedTxtContent(text: text, encodingName: "UTF-16 LE")
        }

        if data.starts(with: [0xFE, 0xFF]),
           let text = String(data: data.dropFirst(2), encoding: .utf16BigEndian) {
            return DecodedTxtContent(text: text, encodingName: "UTF-16 BE")
        }

        if let utf8 = String(data: data, encoding: .utf8) {
            return DecodedTxtContent(text: utf8, encodingName: "UTF-8")
        }

        let gb18030 = cfNSEncoding(.GB_18030_2000)
        if let gbText = String(data: data, encoding: gb18030) {
            return DecodedTxtContent(text: gbText, encodingName: "GB18030")
        }

        let big5 = cfNSEncoding(.big5)
        if let big5Text = String(data: data, encoding: big5) {
            return DecodedTxtContent(text: big5Text, encodingName: "Big5")
        }

        let shiftJIS = cfNSEncoding(.shiftJIS)
        if let sjisText = String(data: data, encoding: shiftJIS) {
            return DecodedTxtContent(text: sjisText, encodingName: "Shift-JIS")
        }

        if let utf16 = String(data: data, encoding: .utf16) {
            return DecodedTxtContent(text: utf16, encodingName: "UTF-16")
        }

        if let latin1 = String(data: data, encoding: .isoLatin1) {
            return DecodedTxtContent(text: latin1, encodingName: "ISO-Latin-1")
        }

        throw CocoaError(.fileReadInapplicableStringEncoding)
    }

    nonisolated static func toMarkdownFilename(_ rawName: String) -> String {
        var cleaned = rawName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: "\\", with: "-")
            .replacingOccurrences(of: ":", with: "-")

        if cleaned.isEmpty {
            return "Untitled.md"
        }

        if let dotIndex = cleaned.lastIndex(of: ".") {
            let stem = String(cleaned[..<dotIndex]).trimmingCharacters(in: .whitespacesAndNewlines)
            let ext = String(cleaned[cleaned.index(after: dotIndex)...]).lowercased()

            if markdownExtensions.contains(ext) {
                return stem.isEmpty ? "Untitled.md" : cleaned
            }

            if convertiblePlainTextExtensions.contains(ext) {
                return stem.isEmpty ? "Untitled.md" : "\(stem).md"
            }
        }

        cleaned += ".md"
        return cleaned
    }

    nonisolated static func convert(_ rawText: String, mode: TxtConversionMode) -> String {
        var normalized = rawText
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")

        if normalized.hasPrefix("\u{FEFF}") {
            normalized.removeFirst()
        }

        if normalized.isEmpty {
            return ""
        }

        if mode == .plain {
            return normalized.hasSuffix("\n") ? normalized : normalized + "\n"
        }

        return convertSmart(normalized)
    }

    // MARK: - Smart Offline Conversion

    private nonisolated static func convertSmart(_ input: String) -> String {
        let lines = input.components(separatedBy: "\n")
        var output: [String] = []
        var inCodeFence = false
        var activeFenceChar: Character = "`"
        var activeFenceLength = 0
        var seenFirstContentLine = false
        var hasH1 = false

        var index = 0
        while index < lines.count {
            let rawLine = lines[index]

            if let fence = parseFenceDelimiter(rawLine) {
                if !inCodeFence {
                    inCodeFence = true
                    activeFenceChar = fence.char
                    activeFenceLength = fence.length
                } else if fence.char == activeFenceChar && fence.length >= activeFenceLength {
                    inCodeFence = false
                }
                output.append(rawLine)
                seenFirstContentLine = true
                index += 1
                continue
            }

            if inCodeFence {
                output.append(rawLine)
                index += 1
                continue
            }

            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)

            if trimmed.isEmpty {
                output.append("")
                index += 1
                continue
            }

            // Setext underline heading: current line + next line of === or ---
            if index + 1 < lines.count,
               isTitleCandidate(trimmed, maxLength: 60),
               let setextLevel = setextUnderlineLevel(lines[index + 1]) {
                let hashes = String(repeating: "#", count: setextLevel)
                appendBlockLine("\(hashes) \(trimmed)", to: &output, needsSurroundingBlank: true)
                if setextLevel == 1 { hasH1 = true }
                seenFirstContentLine = true
                index += 2
                continue
            }

            // Standalone divider line (e.g. ----, ====, ____, ————)
            if isStandaloneDivider(trimmed) {
                appendBlockLine("---", to: &output, needsSurroundingBlank: true)
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Preserve existing Markdown headings
            if trimmed.range(of: #"^#{1,6}\s+\S"#, options: .regularExpression) != nil {
                if trimmed.hasPrefix("# ") { hasH1 = true }
                appendBlockLine(trimmed, to: &output, needsSurroundingBlank: true)
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Preserve existing table rows
            if trimmed.hasPrefix("|") && trimmed.contains("|") && trimmed.count > 2 {
                output.append(rawLine.trimmingCharacters(in: .whitespaces))
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Fullwidth blockquote
            if let quote = convertFullwidthBlockquote(rawLine) {
                output.append(autolinkBareURLs(in: quote))
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Existing blockquote
            if trimmed.hasPrefix(">") {
                output.append(autolinkBareURLs(in: rawLine))
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Task list items ([ ], [x], ☐, ☑, ✅, □, ■)
            if let taskLine = convertTaskLine(rawLine) {
                output.append(autolinkBareURLs(in: taskLine))
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Unicode bullet list (•, ·, ▪, ●, ○, ◦, ※, ➤, etc.)
            if let bulletLine = convertUnicodeBulletLine(rawLine) {
                output.append(autolinkBareURLs(in: bulletLine))
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Non-standard ordered list (1), 1）, 1、, (1), （1）)
            if let orderedLine = convertOrderedListLine(rawLine) {
                output.append(autolinkBareURLs(in: orderedLine))
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Existing standard Markdown list
            if rawLine.range(of: #"^[ \t]*(?:[-*+]|\d+\.)\s+"#, options: .regularExpression) != nil {
                output.append(autolinkBareURLs(in: rawLine))
                seenFirstContentLine = true
                index += 1
                continue
            }

            let prevIsBlank = index == 0 || lines[index - 1].trimmingCharacters(in: .whitespaces).isEmpty
            let nextIsBlank = index + 1 >= lines.count || lines[index + 1].trimmingCharacters(in: .whitespaces).isEmpty

            // Document Title candidate (first non-empty short standalone line)
            if !seenFirstContentLine && !hasH1 && nextIsBlank && isTitleCandidate(trimmed, maxLength: 60) {
                appendBlockLine("# \(trimmed)", to: &output, needsSurroundingBlank: true)
                hasH1 = true
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Structured section headings (chapters, Chinese numerals, decimal subsections)
            if let headingLevel = detectHeadingLevel(
                trimmed,
                prevIsBlank: prevIsBlank,
                nextIsBlank: nextIsBlank
            ) {
                let hashes = String(repeating: "#", count: headingLevel)
                appendBlockLine("\(hashes) \(trimmed)", to: &output, needsSurroundingBlank: true)
                seenFirstContentLine = true
                index += 1
                continue
            }

            // Regular prose line (trim trailing spaces except Markdown hard break "  ")
            let cleanedLine = trimTrailingSpacesPreservingHardBreak(rawLine)
            output.append(autolinkBareURLs(in: cleanedLine))
            seenFirstContentLine = true
            index += 1
        }

        // Collapse excessive consecutive blank lines (max 1 blank line between blocks)
        var collapsed: [String] = []
        var blankRun = 0
        for line in output {
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                blankRun += 1
                if blankRun <= 1 && !collapsed.isEmpty {
                    collapsed.append("")
                }
            } else {
                blankRun = 0
                collapsed.append(line)
            }
        }

        while collapsed.last == "" {
            collapsed.removeLast()
        }

        return collapsed.isEmpty ? "" : collapsed.joined(separator: "\n") + "\n"
    }

    private nonisolated static func appendBlockLine(
        _ line: String,
        to output: inout [String],
        needsSurroundingBlank: Bool
    ) {
        if needsSurroundingBlank, let last = output.last, !last.trimmingCharacters(in: .whitespaces).isEmpty {
            output.append("")
        }
        output.append(line)
        if needsSurroundingBlank {
            output.append("")
        }
    }

    private nonisolated static func parseFenceDelimiter(_ line: String) -> (char: Character, length: Int)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        let count = trimmed.prefix(while: { $0 == first }).count
        guard count >= 3 else { return nil }
        return (first, count)
    }

    private nonisolated static func setextUnderlineLevel(_ line: String) -> Int? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.count >= 3 else { return nil }
        if trimmed.allSatisfy({ $0 == "=" }) { return 1 }
        if trimmed.allSatisfy({ $0 == "-" }) { return 2 }
        return nil
    }

    private nonisolated static func isStandaloneDivider(_ trimmed: String) -> Bool {
        guard trimmed.count >= 4 else { return false }
        let dividerChars: Set<Character> = ["-", "=", "_", "*", "—", "─", "━", "·"]
        guard let first = trimmed.first, dividerChars.contains(first) else { return false }
        return trimmed.allSatisfy { $0 == first || $0 == " " }
    }

    private nonisolated static func isMarkdownSpecialLine(_ trimmed: String) -> Bool {
        if trimmed.hasPrefix("#") || trimmed.hasPrefix(">") || trimmed.hasPrefix("|") { return true }
        if trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://") { return true }
        if trimmed.range(of: #"^(?:[-*+]|\d+\.)\s+"#, options: .regularExpression) != nil { return true }
        return false
    }

    private nonisolated static func isTitleCandidate(_ trimmed: String, maxLength: Int) -> Bool {
        guard !trimmed.isEmpty, trimmed.count <= maxLength else { return false }
        guard !isMarkdownSpecialLine(trimmed) else { return false }
        if let last = trimmed.last, trailingSentencePunctuation.contains(last) {
            return false
        }
        return true
    }

    private nonisolated static func detectHeadingLevel(
        _ trimmed: String,
        prevIsBlank: Bool,
        nextIsBlank: Bool
    ) -> Int? {
        guard trimmed.count <= 64 else { return nil }
        if let last = trimmed.last, trailingSentencePunctuation.contains(last) {
            return nil
        }

        // Chapter headings: 第一章 / 第1卷 / 第十篇 ...
        if trimmed.range(
            of: #"^第[一二三四五六七八九十百千万零两0-9]+[章卷部篇](?:$|[\s　：:\-].*)"#,
            options: .regularExpression
        ) != nil {
            return 2
        }

        // Section headings: 第一节 / 第2讲 / 第3回 ...
        if trimmed.range(
            of: #"^第[一二三四五六七八九十百千万零两0-9]+[节回讲课](?:$|[\s　：:\-].*)"#,
            options: .regularExpression
        ) != nil {
            return 3
        }

        // Chinese numeral major headings: 一、概述 / 二、核心步骤
        if (prevIsBlank || nextIsBlank),
           trimmed.count <= 48,
           trimmed.range(
               of: #"^[一二三四五六七八九十]+[、．.]\s*\S.*"#,
               options: .regularExpression
           ) != nil {
            return 2
        }

        // Decimal subsections: 1.1.2 Details -> H4, 1.1 Overview -> H3
        if trimmed.range(of: #"^\d+\.\d+\.\d+\s+\S.*"#, options: .regularExpression) != nil {
            return 4
        }
        if trimmed.range(of: #"^\d+\.\d+\s+\S.*"#, options: .regularExpression) != nil {
            return 3
        }

        return nil
    }

    private nonisolated static func convertFullwidthBlockquote(_ rawLine: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"^([ \t]*)＞\s?(.*)$"#) else { return nil }
        let ns = rawLine as NSString
        guard let match = regex.firstMatch(in: rawLine, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        let indent = ns.substring(with: match.range(at: 1))
        let body = ns.substring(with: match.range(at: 2))
        return "\(indent)> \(body)"
    }

    private nonisolated static func convertTaskLine(_ rawLine: String) -> String? {
        let uncheckedPattern = #"^([ \t]*)(?:[-*+•·▪●○◦‣⁃]\s*)?(?:\[\s?\]|☐|□)\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: uncheckedPattern) {
            let ns = rawLine as NSString
            if let match = regex.firstMatch(in: rawLine, range: NSRange(location: 0, length: ns.length)) {
                let indent = ns.substring(with: match.range(at: 1))
                let body = ns.substring(with: match.range(at: 2))
                return "\(indent)- [ ] \(body)"
            }
        }

        let checkedPattern = #"^([ \t]*)(?:[-*+•·▪●○◦‣⁃]\s*)?(?:\[[xX✓✔]\]|☑|✅|■)\s+(.+)$"#
        if let regex = try? NSRegularExpression(pattern: checkedPattern) {
            let ns = rawLine as NSString
            if let match = regex.firstMatch(in: rawLine, range: NSRange(location: 0, length: ns.length)) {
                let indent = ns.substring(with: match.range(at: 1))
                let body = ns.substring(with: match.range(at: 2))
                return "\(indent)- [x] \(body)"
            }
        }

        return nil
    }

    private nonisolated static func convertUnicodeBulletLine(_ rawLine: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: #"^([ \t]*)[•·▪▫●○◦‣⁃※➤➢▸▹►]\s*(.+)$"#) else {
            return nil
        }
        let ns = rawLine as NSString
        guard let match = regex.firstMatch(in: rawLine, range: NSRange(location: 0, length: ns.length)) else {
            return nil
        }
        let indent = ns.substring(with: match.range(at: 1))
        let body = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
        guard !body.isEmpty else { return nil }
        return "\(indent)- \(body)"
    }

    private nonisolated static func convertOrderedListLine(_ rawLine: String) -> String? {
        let patterns = [
            #"^([ \t]*)(\d+)\)\s+(.+)$"#,
            #"^([ \t]*)(\d+)[）、．]\s*(.+)$"#,
            #"^([ \t]*)[(（](\d+)[)）]\s*(.+)$"#,
        ]
        let ns = rawLine as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: rawLine, range: NSRange(location: 0, length: ns.length))
            else { continue }
            let indent = ns.substring(with: match.range(at: 1))
            let num = ns.substring(with: match.range(at: 2))
            let body = ns.substring(with: match.range(at: 3)).trimmingCharacters(in: .whitespaces)
            guard !body.isEmpty else { continue }
            return "\(indent)\(num). \(body)"
        }
        return nil
    }

    private nonisolated static func trimTrailingSpacesPreservingHardBreak(_ line: String) -> String {
        if line.hasSuffix("  ") {
            let trimmed = line.replacingOccurrences(of: #"[ \t]+$"#, with: "", options: .regularExpression)
            return trimmed + "  "
        }
        return line.replacingOccurrences(of: #"[ \t]+$"#, with: "", options: .regularExpression)
    }

    private nonisolated static func autolinkBareURLs(in line: String) -> String {
        guard line.contains("http://") || line.contains("https://") else { return line }
        guard let regex = try? NSRegularExpression(pattern: #"https?://[^\s<>()\[\]"`'，。；：！？、）]+"#) else {
            return line
        }

        // Split by inline code spans so we never modify code
        let parts = line.components(separatedBy: "`")
        var rebuilt: [String] = []

        for (idx, part) in parts.enumerated() {
            if idx % 2 == 1 {
                rebuilt.append(part)
                continue
            }

            let ns = part as NSString
            let matches = regex.matches(in: part, range: NSRange(location: 0, length: ns.length))
            if matches.isEmpty {
                rebuilt.append(part)
                continue
            }

            let mutable = NSMutableString(string: part)
            for match in matches.reversed() {
                let start = match.range.location
                if start > 0 {
                    let prevChar = ns.substring(with: NSRange(location: start - 1, length: 1))
                    if prevChar == "(" || prevChar == "<" || prevChar == "\"" || prevChar == "'" {
                        continue
                    }
                }
                var urlStr = ns.substring(with: match.range)
                var trailing = ""
                while let last = urlStr.last, [".", ",", ";", ":", "!", "?"].contains(last) {
                    trailing.insert(last, at: trailing.startIndex)
                    urlStr.removeLast()
                }
                guard !urlStr.isEmpty else { continue }
                mutable.replaceCharacters(in: match.range, with: "<\(urlStr)>\(trailing)")
            }
            rebuilt.append(mutable as String)
        }

        return rebuilt.joined(separator: "`")
    }
}

// MARK: - macOS Import Service & Sheet

@MainActor
enum TxtImportService {
    static func pickTxtFile(initialDirectory: URL? = nil) -> TxtImportDraft? {
        let language = AppSettings.currentLanguage
        let panel = NSOpenPanel()
        panel.title = language == AppLanguage.english
            ? "Choose a TXT File to Convert"
            : "选择要转换为 Markdown 的 TXT 文件"
        panel.prompt = language == AppLanguage.english ? "Choose" : "选择"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        var allowedTypes: [UTType] = [.plainText]
        if let txtType = UTType(filenameExtension: "txt") {
            allowedTypes.insert(txtType, at: 0)
        }
        panel.allowedContentTypes = allowedTypes
        panel.directoryURL = initialDirectory

        guard panel.runModal() == .OK, let url = panel.url else {
            return nil
        }

        return loadTxtDraft(from: url)
    }

    static func loadTxtDraft(from url: URL) -> TxtImportDraft? {
        let language = AppSettings.currentLanguage
        do {
            let data = try Data(contentsOf: url)
            let decoded = try TxtToMarkdownConverter.decodeText(from: data)
            return TxtImportDraft(sourceURL: url.standardizedFileURL, decoded: decoded)
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = language == AppLanguage.english
                ? "Unable to Read TXT File"
                : "无法读取 TXT 文件"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return nil
        }
    }

    @discardableResult
    static func saveAndOpenConvertedMarkdown(
        markdown: String,
        sourceURL: URL,
        suggestedFilename: String,
        onSavedURL: ((URL) -> Bool)? = nil
    ) -> Bool {
        let language = AppSettings.currentLanguage
        let panel = NSSavePanel()
        panel.title = language == AppLanguage.english
            ? "Save Converted Markdown Document"
            : "保存转换后的 Markdown 文档"
        panel.prompt = language == AppLanguage.english ? "Save & Open" : "保存并打开"
        panel.allowedContentTypes = [.markdownText]
        panel.canCreateDirectories = true
        panel.directoryURL = sourceURL.deletingLastPathComponent()
        panel.nameFieldStringValue = TxtToMarkdownConverter.toMarkdownFilename(suggestedFilename)

        guard panel.runModal() == .OK, let destinationURL = panel.url else {
            return false
        }

        do {
            try Data(markdown.utf8).write(to: destinationURL, options: .atomic)
            if let onSavedURL, onSavedURL(destinationURL) {
                return true
            }
            openMarkdownDocument(at: destinationURL)
            return true
        } catch {
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = language == AppLanguage.english
                ? "Unable to Save Markdown File"
                : "无法保存 Markdown 文件"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            return false
        }
    }

    static func openMarkdownDocument(at url: URL) {
        let language = AppSettings.currentLanguage
        NSDocumentController.shared.openDocument(withContentsOf: url, display: true) { _, _, error in
            if let error {
                DispatchQueue.main.async {
                    let alert = NSAlert()
                    alert.alertStyle = .warning
                    alert.messageText = language == AppLanguage.english
                        ? "Unable to Open Markdown Document"
                        : "无法打开 Markdown 文档"
                    alert.informativeText = error.localizedDescription
                    alert.runModal()
                }
            }
        }
    }

    static func openAsUntitledMarkdownDocument(markdown: String) {
        PendingNewDocumentStore.enqueue(markdown)
        NSDocumentController.shared.newDocument(nil)
    }

    /// Fallback entry when the user invokes Import TXT from the File menu with no document window open.
    static func pickAndImportStandalone() {
        guard let draft = pickTxtFile() else { return }
        let converted = TxtToMarkdownConverter.convert(draft.decoded.text, mode: .smart)
        let suggestedName = TxtToMarkdownConverter.toMarkdownFilename(draft.sourceURL.lastPathComponent)
        _ = saveAndOpenConvertedMarkdown(
            markdown: converted,
            sourceURL: draft.sourceURL,
            suggestedFilename: suggestedName
        )
    }
}

struct TxtImportSheet: View {
    @State private var draft: TxtImportDraft
    let workspaceDirectoryURL: URL?
    let onSaveToWorkspace: ((String, String) -> Bool)?
    let onSavedExternalURL: ((URL) -> Bool)?

    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage

    @State private var conversionMode: TxtConversionMode = .smart
    @State private var saveDestination: TxtSaveDestination
    @State private var targetFilename: String

    init(
        draft: TxtImportDraft,
        workspaceDirectoryURL: URL? = nil,
        onSaveToWorkspace: ((String, String) -> Bool)? = nil,
        onSavedExternalURL: ((URL) -> Bool)? = nil
    ) {
        _draft = State(initialValue: draft)
        self.workspaceDirectoryURL = workspaceDirectoryURL
        self.onSaveToWorkspace = onSaveToWorkspace
        self.onSavedExternalURL = onSavedExternalURL
        _saveDestination = State(initialValue: .saveToPath)
        _targetFilename = State(
            initialValue: TxtToMarkdownConverter.toMarkdownFilename(draft.sourceURL.lastPathComponent)
        )
    }

    private var availableDestinations: [TxtSaveDestination] {
        if workspaceDirectoryURL != nil && onSaveToWorkspace != nil {
            return [.saveToPath, .saveToWorkspace, .openUntitled]
        }
        return [.saveToPath, .openUntitled]
    }

    private var convertedMarkdown: String {
        TxtToMarkdownConverter.convert(draft.decoded.text, mode: conversionMode)
    }

    private var stats: MarkdownStatistics {
        MarkdownTextUtilities.statistics(for: convertedMarkdown)
    }

    private var isEnglish: Bool {
        language == AppLanguage.english
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(.tint)

                VStack(alignment: .leading, spacing: 2) {
                    Text(isEnglish ? "Convert TXT to Markdown" : "将 TXT 转换为 Markdown")
                        .font(.headline)
                    Text(
                        isEnglish
                            ? "Offline conversion · \(draft.sourceURL.lastPathComponent) (\(draft.decoded.encodingName))"
                            : "纯离线转换 · \(draft.sourceURL.lastPathComponent)（\(draft.decoded.encodingName)）"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }

                Spacer()

                Button(isEnglish ? "Choose Another…" : "重选文件…") {
                    if let next = TxtImportService.pickTxtFile(
                        initialDirectory: draft.sourceURL.deletingLastPathComponent()
                    ) {
                        draft = next
                        targetFilename = TxtToMarkdownConverter.toMarkdownFilename(next.sourceURL.lastPathComponent)
                    }
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                Text(isEnglish ? "Offline Conversion Mode" : "离线转换方式")
                    .font(.subheadline.weight(.semibold))

                Picker("", selection: $conversionMode) {
                    ForEach(TxtConversionMode.allCases) { mode in
                        Text(mode.title(language: language)).tag(mode)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)

                Text(conversionMode.subtitle(language: language))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(isEnglish ? "Save & Open Mode" : "保存路径与打开方式")
                    .font(.subheadline.weight(.semibold))

                Picker("", selection: $saveDestination) {
                    ForEach(availableDestinations) { dest in
                        Text(dest.title(language: language)).tag(dest)
                    }
                }
                .labelsHidden()
                .pickerStyle(.radioGroup)

                Text(saveDestination.subtitle(language: language))
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if saveDestination != .openUntitled {
                    HStack(spacing: 10) {
                        Text(isEnglish ? "Target Filename" : "目标文件名")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 88, alignment: .leading)

                        TextField("Document.md", text: $targetFilename)
                            .textFieldStyle(.roundedBorder)

                        if saveDestination == .saveToWorkspace, let workspaceDirectoryURL {
                            Text("→ \(workspaceDirectoryURL.lastPathComponent)/")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.top, 2)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(isEnglish ? "Converted Markdown Preview" : "Markdown 转换预览")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(
                        isEnglish
                            ? "\(stats.lines) lines · \(stats.characters) chars"
                            : "\(stats.lines) 行 · \(stats.characters) 字符"
                    )
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                ScrollView {
                    Text(convertedMarkdown.isEmpty ? (isEnglish ? "(Empty file)" : "（空文件）") : convertedMarkdown)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(10)
                }
                .frame(minHeight: 150, maxHeight: 220)
                .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(.primary.opacity(0.14), lineWidth: 1)
                }
            }

            HStack {
                Spacer()

                Button(isEnglish ? "Cancel" : "取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(primaryActionTitle) {
                    performConvertAndOpen()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 580)
    }

    private var primaryActionTitle: String {
        switch saveDestination {
        case .saveToPath:
            return isEnglish ? "Choose Path & Open…" : "选择保存路径并打开…"
        case .saveToWorkspace:
            return isEnglish ? "Save to Workspace & Open" : "保存到工作区并打开"
        case .openUntitled:
            return isEnglish ? "Create & Open Document" : "新建并打开文档"
        }
    }

    private func performConvertAndOpen() {
        let markdown = convertedMarkdown
        let safeFilename = TxtToMarkdownConverter.toMarkdownFilename(targetFilename)

        switch saveDestination {
        case .saveToPath:
            let didSave = TxtImportService.saveAndOpenConvertedMarkdown(
                markdown: markdown,
                sourceURL: draft.sourceURL,
                suggestedFilename: safeFilename,
                onSavedURL: onSavedExternalURL
            )
            if didSave {
                dismiss()
            }
        case .saveToWorkspace:
            if let onSaveToWorkspace, onSaveToWorkspace(safeFilename, markdown) {
                dismiss()
            }
        case .openUntitled:
            TxtImportService.openAsUntitledMarkdownDocument(markdown: markdown)
            dismiss()
        }
    }
}
