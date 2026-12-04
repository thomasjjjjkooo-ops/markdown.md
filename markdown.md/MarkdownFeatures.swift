import AppKit
import Foundation
import SwiftUI

enum EditorPaneMode: String, CaseIterable, Identifiable {
    case split
    case editor
    case preview

    var id: String { rawValue }

    func title(language: String) -> String {
        switch self {
        case .split:
            return language == AppLanguage.english ? "Split" : "双栏"
        case .editor:
            return language == AppLanguage.english ? "Editor" : "编辑"
        case .preview:
            return language == AppLanguage.english ? "Preview" : "预览"
        }
    }

    var systemImage: String {
        switch self {
        case .split: return "rectangle.split.2x1"
        case .editor: return "square.and.pencil"
        case .preview: return "doc.richtext"
        }
    }
}

struct EditorStatus: Equatable {
    var line = 1
    var column = 1
    var selectedLength = 0
    var cursorLocation = 0

    static let initial = EditorStatus()
}

struct EditorNavigationRequest: Equatable {
    let id = UUID()
    let range: NSRange
}

struct MarkdownOutlineItem: Identifiable, Hashable {
    let id: String
    let level: Int
    let title: String
    let range: NSRange
}

struct MarkdownStatistics: Equatable {
    let characters: Int
    let words: Int
    let lines: Int
    let readingMinutes: Int
}

struct FrontMatterFields: Equatable {
    var title = ""
    var tags = ""
    var date = ""
    var draft = false
    var extra = ""
}

enum MarkdownDocumentTemplate: String, CaseIterable, Identifiable {
    case blank
    case note
    case meeting
    case article
    case readme

    var id: String { rawValue }

    func title(language: String) -> String {
        switch self {
        case .blank: return language == AppLanguage.english ? "Blank" : "空白文档"
        case .note: return language == AppLanguage.english ? "Note" : "笔记"
        case .meeting: return language == AppLanguage.english ? "Meeting" : "会议记录"
        case .article: return language == AppLanguage.english ? "Article" : "文章"
        case .readme: return "README"
        }
    }

    func content(language: String) -> String {
        let isEnglish = language == AppLanguage.english
        switch self {
        case .blank:
            return ""
        case .note:
            return isEnglish
                ? "# Note\n\n## Summary\n\n## Details\n\n- \n"
                : "# 笔记\n\n## 摘要\n\n## 详细内容\n\n- \n"
        case .meeting:
            return isEnglish
                ? "# Meeting Notes\n\n- Date: \n- Attendees: \n\n## Agenda\n\n## Decisions\n\n## Action Items\n\n- [ ] \n"
                : "# 会议记录\n\n- 日期：\n- 参与者：\n\n## 议程\n\n## 决议\n\n## 待办事项\n\n- [ ] \n"
        case .article:
            let date = ISO8601DateFormatter().string(from: Date()).prefix(10)
            return "---\ntitle: \ntags: \ndate: \(date)\ndraft: true\n---\n\n# \(isEnglish ? "Title" : "标题")\n\n"
        case .readme:
            return isEnglish
                ? "# Project Name\n\nShort project description.\n\n## Features\n\n- \n\n## Installation\n\n## Usage\n\n## License\n"
                : "# 项目名称\n\n项目简介。\n\n## 功能\n\n- \n\n## 安装\n\n## 使用\n\n## 许可证\n"
        }
    }
}

enum MarkdownTextUtilities {
    nonisolated static func decodeText(from data: Data) throws -> String {
        if data.starts(with: [0xEF, 0xBB, 0xBF]) {
            return String(decoding: data.dropFirst(3), as: UTF8.self)
        }
        if let utf8 = String(data: data, encoding: .utf8) { return utf8 }
        if let utf16 = String(data: data, encoding: .utf16) { return utf16 }
        if let utf16LE = String(data: data, encoding: .utf16LittleEndian) { return utf16LE }
        if let utf16BE = String(data: data, encoding: .utf16BigEndian) { return utf16BE }
        throw CocoaError(.fileReadInapplicableStringEncoding)
    }

    private static let headingRegex = try? NSRegularExpression(
        pattern: #"^[ ]{0,3}(#{1,6})[ \t]+(.+?)[ \t]*#*[ \t]*$"#
    )
    private static let taskItemRegex = try? NSRegularExpression(
        pattern: #"^([ \t]*[-*+][ \t]+)\[([ xX])\](?=[ \t]|$)"#
    )
    private static let fenceOpenRegex = try? NSRegularExpression(
        pattern: #"^[ ]{0,3}(`{3,}|~{3,})(.*)$"#
    )

    static func fencedCodeBlockRanges(in markdown: String) -> [NSRange] {
        let nsMarkdown = markdown as NSString
        let totalLength = nsMarkdown.length
        guard totalLength > 0 else { return [] }

        var ranges: [NSRange] = []
        var location = 0
        var activeFenceChar: Character?
        var activeFenceLength = 0
        var activeFenceStart = 0

        if let frontMatter = frontMatterRange(in: markdown) {
            location = NSMaxRange(frontMatter)
        }

        while location < totalLength {
            let lineRange = nsMarkdown.lineRange(for: NSRange(location: location, length: 0))
            let line = nsMarkdown.substring(with: lineRange).trimmingCharacters(in: .newlines)

            if let fenceChar = activeFenceChar {
                if isClosingFence(line, character: fenceChar, minLength: activeFenceLength) {
                    ranges.append(NSRange(location: activeFenceStart, length: NSMaxRange(lineRange) - activeFenceStart))
                    activeFenceChar = nil
                    activeFenceLength = 0
                }
            } else if let opening = openingFence(in: line) {
                activeFenceChar = opening.character
                activeFenceLength = opening.length
                activeFenceStart = lineRange.location
            }

            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next
        }

        if activeFenceChar != nil {
            ranges.append(NSRange(location: activeFenceStart, length: totalLength - activeFenceStart))
        }

        return ranges
    }

    private static func openingFence(in line: String) -> (character: Character, length: Int)? {
        guard let regex = fenceOpenRegex else { return nil }
        let nsLine = line as NSString
        guard let match = regex.firstMatch(in: line, range: NSRange(location: 0, length: nsLine.length)),
              match.numberOfRanges >= 3
        else { return nil }
        let fence = nsLine.substring(with: match.range(at: 1))
        let info = nsLine.substring(with: match.range(at: 2))
        guard let char = fence.first else { return nil }
        if char == "`", info.contains("`") { return nil }
        return (char, fence.count)
    }

    private static func isClosingFence(_ line: String, character: Character, minLength: Int) -> Bool {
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

    static func outline(in markdown: String) -> [MarkdownOutlineItem] {
        let nsMarkdown = markdown as NSString
        let totalLength = nsMarkdown.length
        guard totalLength > 0, let expression = headingRegex else {
            return []
        }

        var items: [MarkdownOutlineItem] = []
        var location = frontMatterRange(in: markdown).map(NSMaxRange) ?? 0
        var activeFenceChar: Character?
        var activeFenceLength = 0

        while location < totalLength {
            let lineRange = nsMarkdown.lineRange(for: NSRange(location: location, length: 0))
            let line = nsMarkdown.substring(with: lineRange).trimmingCharacters(in: .newlines)

            if let fenceChar = activeFenceChar {
                if isClosingFence(line, character: fenceChar, minLength: activeFenceLength) {
                    activeFenceChar = nil
                    activeFenceLength = 0
                }
            } else if let opening = openingFence(in: line) {
                activeFenceChar = opening.character
                activeFenceLength = opening.length
            } else if let match = expression.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)),
                      match.numberOfRanges >= 3 {
                let nsLine = line as NSString
                let marker = nsLine.substring(with: match.range(at: 1))
                let title = nsLine.substring(with: match.range(at: 2))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if !title.isEmpty {
                    items.append(
                        MarkdownOutlineItem(
                            id: "\(lineRange.location)-\(marker.count)-\(title)",
                            level: marker.count,
                            title: title,
                            range: lineRange
                        )
                    )
                }
            }

            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next
        }

        return items
    }

    static func statistics(for markdown: String) -> MarkdownStatistics {
        let nsMarkdown = markdown as NSString
        var cjkCount = 0
        var nonCJKWords = 0
        var inNonCJKWord = false

        for scalar in markdown.unicodeScalars {
            let value = Int(scalar.value)
            let isCJK = (0x3400...0x9FFF).contains(value)
                || (0xF900...0xFAFF).contains(value)
                || (0x20000...0x2EBEF).contains(value)
            if isCJK {
                cjkCount += 1
                if inNonCJKWord {
                    nonCJKWords += 1
                    inNonCJKWord = false
                }
            } else if CharacterSet.alphanumerics.contains(scalar) {
                inNonCJKWord = true
            } else if inNonCJKWord {
                nonCJKWords += 1
                inNonCJKWord = false
            }
        }
        if inNonCJKWord {
            nonCJKWords += 1
        }

        let effectiveWords = cjkCount + nonCJKWords
        let lines = max(markdown.components(separatedBy: .newlines).count, 1)
        let readingMinutes = effectiveWords == 0 ? 0 : max(1, Int(ceil(Double(effectiveWords) / 240.0)))
        return MarkdownStatistics(
            characters: nsMarkdown.length,
            words: effectiveWords,
            lines: lines,
            readingMinutes: readingMinutes
        )
    }

    static func lineAndColumn(in text: String, location: Int) -> (line: Int, column: Int) {
        let nsText = text as NSString
        let safeLocation = min(max(location, 0), nsText.length)
        let prefix = nsText.substring(to: safeLocation)
        let line = prefix.reduce(into: 1) { count, character in
            if character == "\n" { count += 1 }
        }
        let lastBreak = (prefix as NSString).range(of: "\n", options: .backwards).location
        let column = lastBreak == NSNotFound ? safeLocation + 1 : safeLocation - lastBreak
        return (line, column)
    }

    static func toggleTask(at index: Int, in markdown: String, checked: Bool) -> String {
        guard index >= 0, let expression = taskItemRegex else { return markdown }
        let nsMarkdown = markdown as NSString
        let totalLength = nsMarkdown.length
        guard totalLength > 0 else { return markdown }

        var location = frontMatterRange(in: markdown).map(NSMaxRange) ?? 0
        var activeFenceChar: Character?
        var activeFenceLength = 0
        var taskCounter = 0

        while location < totalLength {
            let lineRange = nsMarkdown.lineRange(for: NSRange(location: location, length: 0))
            let line = nsMarkdown.substring(with: lineRange).trimmingCharacters(in: .newlines)

            if let fenceChar = activeFenceChar {
                if isClosingFence(line, character: fenceChar, minLength: activeFenceLength) {
                    activeFenceChar = nil
                    activeFenceLength = 0
                }
            } else if let opening = openingFence(in: line) {
                activeFenceChar = opening.character
                activeFenceLength = opening.length
            } else if let match = expression.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)),
                      match.numberOfRanges >= 3 {
                if taskCounter == index {
                    let checkboxRange = NSRange(
                        location: lineRange.location + match.range(at: 2).location,
                        length: match.range(at: 2).length
                    )
                    let result = NSMutableString(string: markdown)
                    result.replaceCharacters(in: checkboxRange, with: checked ? "x" : " ")
                    return result as String
                }
                taskCounter += 1
            }

            let next = NSMaxRange(lineRange)
            if next <= location { break }
            location = next
        }

        return markdown
    }

    static func frontMatter(from markdown: String) -> FrontMatterFields {
        guard let range = frontMatterRange(in: markdown) else { return FrontMatterFields() }
        let nsMarkdown = markdown as NSString
        let block = nsMarkdown.substring(with: range)
        var lines = block.components(separatedBy: .newlines)
        if lines.first?.trimmingCharacters(in: .whitespaces) == "---" {
            lines.removeFirst()
        }
        while lines.last?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == true {
            lines.removeLast()
        }
        if lines.last?.trimmingCharacters(in: .whitespaces) == "---" {
            lines.removeLast()
        }
        var fields = FrontMatterFields()
        var extras: [String] = []

        for line in lines {
            let components = line.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard components.count == 2 else {
                if !line.isEmpty { extras.append(line) }
                continue
            }
            let key = components[0].trimmingCharacters(in: .whitespaces).lowercased()
            let value = components[1].trimmingCharacters(in: .whitespaces)
            switch key {
            case "title": fields.title = value
            case "tags": fields.tags = value
            case "date": fields.date = value
            case "draft": fields.draft = ["true", "yes", "1"].contains(value.lowercased())
            default: extras.append(line)
            }
        }
        fields.extra = extras.joined(separator: "\n")
        return fields
    }

    static func applyingFrontMatter(_ fields: FrontMatterFields, to markdown: String) -> String {
        var lines = [
            "---",
            "title: \(fields.title)",
            "tags: \(fields.tags)",
            "date: \(fields.date)",
            "draft: \(fields.draft ? "true" : "false")",
        ]
        let extra = fields.extra.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty { lines.append(extra) }
        lines.append("---")
        let block = lines.joined(separator: "\n")

        guard let range = frontMatterRange(in: markdown) else {
            let trimmedBody = markdown.trimmingCharacters(in: .newlines)
            return trimmedBody.isEmpty ? block + "\n" : block + "\n\n" + trimmedBody
        }
        let nsMarkdown = markdown as NSString
        let existingBlock = nsMarkdown.substring(with: range)
        let trailingNewline = existingBlock.hasSuffix("\r\n") ? "\r\n" : (existingBlock.hasSuffix("\n") ? "\n" : "")
        let result = NSMutableString(string: markdown)
        result.replaceCharacters(in: range, with: block + trailingNewline)
        return result as String
    }

    static func frontMatterRange(in markdown: String) -> NSRange? {
        let nsMarkdown = markdown as NSString
        guard let expression = try? NSRegularExpression(pattern: #"\A---[ \t]*\r?\n[\s\S]*?\r?\n---[ \t]*(?:\r?\n|\z)"#),
              let match = expression.firstMatch(
                  in: markdown,
                  range: NSRange(location: 0, length: nsMarkdown.length)
              )
        else {
            return nil
        }
        return match.range
    }

    static func plainText(from markdown: String) -> String {
        var text = markdown
        let replacements: [(String, String)] = [
            (#"(?m)^---[\s\S]*?^---\s*$"#, ""),
            (#"(?m)^#{1,6}\s+"#, ""),
            (#"(?m)^\s{0,3}>\s?"#, ""),
            (#"(?m)^\s*[-*+]\s+(?:\[[ xX]\]\s+)?"#, ""),
            (#"(?m)^\s*\d+\.\s+"#, ""),
            (#"!\[([^\]]*)\]\([^)]+\)"#, "$1"),
            (#"\[([^\]]+)\]\([^)]+\)"#, "$1"),
            (#"\*\*([^*]+)\*\*"#, "$1"),
            (#"__([^_]+)__"#, "$1"),
            (#"~~([^~]+)~~"#, "$1"),
            (#"`([^`]+)`"#, "$1"),
            (#"[*_]+"#, ""),
        ]
        for (pattern, template) in replacements {
            text = text.replacingOccurrences(of: pattern, with: template, options: .regularExpression)
        }
        return text
    }
}

struct EditorCommandActions {
    let format: (MarkdownFormattingAction) -> Void
    let setPaneMode: (EditorPaneMode) -> Void
    let showFrontMatter: () -> Void
    let showCommandPalette: () -> Void
    let showQuickOpen: () -> Void
    let showTableEditor: () -> Void
    let showGeminiAssistant: () -> Void
    let formatTable: () -> Void
    let exportHTML: () -> Void
    let exportPDF: () -> Void
    let printDocument: () -> Void
    let copyHTML: () -> Void
    let importTxt: () -> Void
}

private struct EditorCommandActionsKey: FocusedValueKey {
    typealias Value = EditorCommandActions
}

extension FocusedValues {
    var editorCommandActions: EditorCommandActions? {
        get { self[EditorCommandActionsKey.self] }
        set { self[EditorCommandActionsKey.self] = newValue }
    }
}
