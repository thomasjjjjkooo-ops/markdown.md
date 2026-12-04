import Foundation
import SwiftUI

enum MarkdownTableAlignment: String, CaseIterable, Identifiable {
    case left
    case center
    case right

    var id: String { rawValue }

    var next: MarkdownTableAlignment {
        switch self {
        case .left: return .center
        case .center: return .right
        case .right: return .left
        }
    }

    var systemImage: String {
        switch self {
        case .left: return "text.alignleft"
        case .center: return "text.aligncenter"
        case .right: return "text.alignright"
        }
    }

    func separator(width: Int) -> String {
        let dashes = max(width, 3)
        switch self {
        case .left:
            return String(repeating: "-", count: dashes)
        case .center:
            return ":" + String(repeating: "-", count: max(dashes - 2, 1)) + ":"
        case .right:
            return String(repeating: "-", count: max(dashes - 1, 2)) + ":"
        }
    }
}

struct MarkdownTableModel: Equatable {
    var headers: [String]
    var alignments: [MarkdownTableAlignment]
    var rows: [[String]]

    static func defaultTable(language: String) -> MarkdownTableModel {
        MarkdownTableModel(
            headers: [
                AppText.text(.tableHeader, language: language),
                AppText.text(.tableContent, language: language),
            ],
            alignments: [.left, .left],
            rows: [
                [
                    AppText.text(.tableItem, language: language),
                    AppText.text(.tableDescription, language: language),
                ],
                ["", ""],
            ]
        )
    }

    var columnCount: Int {
        headers.count
    }

    mutating func addColumn(defaultHeader: String = "") {
        headers.append(defaultHeader)
        alignments.append(.left)
        for index in rows.indices {
            rows[index].append("")
        }
    }

    mutating func removeColumn(at index: Int) {
        guard headers.count > 1, headers.indices.contains(index) else { return }
        headers.remove(at: index)
        if alignments.indices.contains(index) {
            alignments.remove(at: index)
        }
        for rowIndex in rows.indices where rows[rowIndex].indices.contains(index) {
            rows[rowIndex].remove(at: index)
        }
    }

    mutating func addRow() {
        rows.append(Array(repeating: "", count: max(headers.count, 1)))
    }

    mutating func removeRow(at index: Int) {
        guard rows.indices.contains(index) else { return }
        rows.remove(at: index)
    }

    mutating func cycleAlignment(at column: Int) {
        guard alignments.indices.contains(column) else { return }
        alignments[column] = alignments[column].next
    }

    func formattedMarkdown() -> String {
        let cols = max(headers.count, 1)
        let normalizedHeaders = (0..<cols).map { idx in
            idx < headers.count ? Self.escapeCell(headers[idx]) : ""
        }
        let normalizedAlignments = (0..<cols).map { idx in
            idx < alignments.count ? alignments[idx] : .left
        }
        let normalizedRows = rows.map { row in
            (0..<cols).map { idx in
                idx < row.count ? Self.escapeCell(row[idx]) : ""
            }
        }

        var widths = (0..<cols).map { col in
            max(3, Self.displayWidth(of: normalizedHeaders[col]))
        }
        for row in normalizedRows {
            for col in 0..<cols {
                widths[col] = max(widths[col], Self.displayWidth(of: row[col]))
            }
        }

        func formatRow(_ cells: [String]) -> String {
            let padded = (0..<cols).map { col in
                let cell = cells[col]
                let pad = max(0, widths[col] - Self.displayWidth(of: cell))
                switch normalizedAlignments[col] {
                case .left:
                    return cell + String(repeating: " ", count: pad)
                case .right:
                    return String(repeating: " ", count: pad) + cell
                case .center:
                    let leftPad = pad / 2
                    let rightPad = pad - leftPad
                    return String(repeating: " ", count: leftPad) + cell + String(repeating: " ", count: rightPad)
                }
            }
            return "| " + padded.joined(separator: " | ") + " |"
        }

        let headerLine = formatRow(normalizedHeaders)
        let separatorLine = "| " + (0..<cols).map { col in
            normalizedAlignments[col].separator(width: widths[col])
        }.joined(separator: " | ") + " |"
        let bodyLines = normalizedRows.map(formatRow)

        return ([headerLine, separatorLine] + bodyLines).joined(separator: "\n")
    }

    private static func escapeCell(_ raw: String) -> String {
        raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "|", with: "\\|")
    }

    private static func displayWidth(of string: String) -> Int {
        var width = 0
        for scalar in string.unicodeScalars {
            let v = scalar.value
            if (0x1100...0x115F).contains(v)
                || (0x2E80...0xA4CF).contains(v)
                || (0xAC00...0xD7A3).contains(v)
                || (0xF900...0xFAFF).contains(v)
                || (0xFE10...0xFE6F).contains(v)
                || (0xFF00...0xFF60).contains(v)
                || (0x20000...0x2FFFD).contains(v) {
                width += 2
            } else {
                width += 1
            }
        }
        return width
    }
}

enum MarkdownTableUtilities {
    struct LocatedTable: Equatable {
        let range: NSRange
        let model: MarkdownTableModel
    }

    static func table(at location: Int, in markdown: String) -> LocatedTable? {
        let nsMarkdown = markdown as NSString
        guard nsMarkdown.length > 0 else { return nil }

        struct LineInfo {
            let range: NSRange
            let content: String
        }

        var lines: [LineInfo] = []
        var cursor = 0
        while cursor < nsMarkdown.length {
            let range = nsMarkdown.lineRange(for: NSRange(location: cursor, length: 0))
            let content = nsMarkdown.substring(with: range).trimmingCharacters(in: .newlines)
            lines.append(LineInfo(range: range, content: content))
            let next = NSMaxRange(range)
            if next <= cursor { break }
            cursor = next
        }

        let safeLocation = min(max(location, 0), max(nsMarkdown.length - 1, 0))
        guard let targetIndex = lines.firstIndex(where: {
            safeLocation >= $0.range.location && safeLocation <= NSMaxRange($0.range)
        }) else {
            return nil
        }

        guard isPotentialTableLine(lines[targetIndex].content) else { return nil }

        var start = targetIndex
        while start > 0, isPotentialTableLine(lines[start - 1].content) {
            start -= 1
        }
        var end = targetIndex
        while end + 1 < lines.count, isPotentialTableLine(lines[end + 1].content) {
            end += 1
        }

        guard end - start >= 1 else { return nil }
        guard let alignments = parseAlignmentRow(lines[start + 1].content) else { return nil }

        let headers = parseRowCells(lines[start].content)
        guard !headers.isEmpty, headers.count == alignments.count else { return nil }

        let colCount = headers.count
        var rows: [[String]] = []
        if start + 2 <= end {
            for idx in (start + 2)...end {
                var cells = parseRowCells(lines[idx].content)
                while cells.count < colCount { cells.append("") }
                if cells.count > colCount { cells = Array(cells.prefix(colCount)) }
                rows.append(cells)
            }
        }

        let startLoc = lines[start].range.location
        let lastLine = lines[end]
        let lastContentLen = (lastLine.content as NSString).length
        let tableRange = NSRange(
            location: startLoc,
            length: (lastLine.range.location + lastContentLen) - startLoc
        )

        return LocatedTable(
            range: tableRange,
            model: MarkdownTableModel(headers: headers, alignments: alignments, rows: rows)
        )
    }

    static func formatTable(at location: Int, in markdown: String) -> (updatedMarkdown: String, range: NSRange)? {
        guard let located = table(at: location, in: markdown) else { return nil }
        let formatted = located.model.formattedMarkdown()
        let mutable = NSMutableString(string: markdown)
        mutable.replaceCharacters(in: located.range, with: formatted)
        let newRange = NSRange(location: located.range.location, length: (formatted as NSString).length)
        return (mutable as String, newRange)
    }

    private static func isPotentialTableLine(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        return !trimmed.isEmpty && trimmed.contains("|")
    }

    private static func parseRowCells(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") {
            trimmed.removeFirst()
        }
        if trimmed.hasSuffix("|") && !trimmed.hasSuffix("\\|") {
            trimmed.removeLast()
        }

        var cells: [String] = []
        var current = ""
        var escaped = false
        for char in trimmed {
            if escaped {
                if char == "|" {
                    current.append("|")
                } else {
                    current.append("\\")
                    current.append(char)
                }
                escaped = false
            } else if char == "\\" {
                escaped = true
            } else if char == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(char)
            }
        }
        if escaped { current.append("\\") }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func parseAlignmentRow(_ line: String) -> [MarkdownTableAlignment]? {
        let cells = parseRowCells(line)
        guard !cells.isEmpty else { return nil }
        var alignments: [MarkdownTableAlignment] = []
        for rawCell in cells {
            let cell = rawCell.trimmingCharacters(in: .whitespaces)
            guard cell.range(of: #"^:?-{1,}:?$"#, options: .regularExpression) != nil else {
                return nil
            }
            let startsColon = cell.hasPrefix(":")
            let endsColon = cell.hasSuffix(":")
            if startsColon && endsColon {
                alignments.append(.center)
            } else if endsColon {
                alignments.append(.right)
            } else {
                alignments.append(.left)
            }
        }
        return alignments
    }
}

struct MarkdownTableEditorSheet: View {
    @Binding var markdown: String
    let cursorLocation: Int
    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage

    @State private var model = MarkdownTableModel.defaultTable(language: AppSettings.defaultAppLanguage)
    @State private var editingRange: NSRange?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(
                    editingRange != nil
                        ? (language == AppLanguage.english ? "Edit Markdown Table" : "编辑 Markdown 表格")
                        : (language == AppLanguage.english ? "Insert Markdown Table" : "插入 Markdown 表格"),
                    systemImage: "tablecells"
                )
                .font(.title3.bold())

                Spacer()

                Button {
                    model.addColumn(
                        defaultHeader: language == AppLanguage.english
                            ? "Column \(model.columnCount + 1)"
                            : "列 \(model.columnCount + 1)"
                    )
                } label: {
                    Label(language == AppLanguage.english ? "Add Column" : "添加列", systemImage: "plus.rectangle.on.rectangle")
                }

                Button {
                    model.addRow()
                } label: {
                    Label(language == AppLanguage.english ? "Add Row" : "添加行", systemImage: "plus")
                }
            }

            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 6) {
                    // Column controls + Header row
                    HStack(spacing: 6) {
                        Text("#")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 24)

                        ForEach(0..<model.columnCount, id: \.self) { col in
                            VStack(spacing: 4) {
                                HStack(spacing: 4) {
                                    Button {
                                        model.cycleAlignment(at: col)
                                    } label: {
                                        Image(systemName: model.alignments[col].systemImage)
                                            .font(.caption)
                                    }
                                    .buttonStyle(.bordered)
                                    .help(language == AppLanguage.english ? "Toggle alignment" : "切换列对齐")

                                    Spacer()

                                    if model.columnCount > 1 {
                                        Button(role: .destructive) {
                                            model.removeColumn(at: col)
                                        } label: {
                                            Image(systemName: "minus.circle")
                                                .font(.caption)
                                        }
                                        .buttonStyle(.borderless)
                                        .help(language == AppLanguage.english ? "Delete column" : "删除列")
                                    }
                                }

                                TextField(
                                    language == AppLanguage.english ? "Header" : "表头",
                                    text: Binding(
                                        get: { col < model.headers.count ? model.headers[col] : "" },
                                        set: { if col < model.headers.count { model.headers[col] = $0 } }
                                    )
                                )
                                .textFieldStyle(.roundedBorder)
                                .font(.system(.body, weight: .semibold))
                            }
                            .frame(width: 150)
                        }

                        Color.clear.frame(width: 24)
                    }

                    Divider()

                    // Body rows
                    ForEach(0..<model.rows.count, id: \.self) { row in
                        HStack(spacing: 6) {
                            Text("\(row + 1)")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 24)

                            ForEach(0..<model.columnCount, id: \.self) { col in
                                TextField(
                                    "",
                                    text: Binding(
                                        get: {
                                            row < model.rows.count && col < model.rows[row].count
                                                ? model.rows[row][col]
                                                : ""
                                        },
                                        set: { value in
                                            if row < model.rows.count && col < model.rows[row].count {
                                                model.rows[row][col] = value
                                            }
                                        }
                                    )
                                )
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 150)
                            }

                            Button(role: .destructive) {
                                model.removeRow(at: row)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                            }
                            .buttonStyle(.borderless)
                            .frame(width: 24)
                            .help(language == AppLanguage.english ? "Delete row" : "删除行")
                        }
                    }
                }
                .padding(8)
            }
            .frame(minHeight: 220, maxHeight: 380)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))

            HStack {
                Text(
                    language == AppLanguage.english
                        ? "\(model.columnCount) columns · \(model.rows.count) rows"
                        : "\(model.columnCount) 列 · \(model.rows.count) 行"
                )
                .font(.caption)
                .foregroundStyle(.secondary)

                Spacer()

                Button(language == AppLanguage.english ? "Cancel" : "取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)

                Button(language == AppLanguage.english ? "Apply" : "应用") {
                    applyChanges()
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 560, idealWidth: 660)
        .onAppear {
            if let located = MarkdownTableUtilities.table(at: cursorLocation, in: markdown) {
                editingRange = located.range
                model = located.model
            } else {
                editingRange = nil
                model = MarkdownTableModel.defaultTable(language: language)
            }
        }
    }

    private func applyChanges() {
        let formatted = model.formattedMarkdown()
        let nsText = markdown as NSString
        if let range = editingRange {
            let safeRange = MarkdownSelectionMapper.clampedRange(range, length: nsText.length)
            let mutable = NSMutableString(string: markdown)
            mutable.replaceCharacters(in: safeRange, with: formatted)
            markdown = mutable as String
        } else {
            let safeLoc = min(max(cursorLocation, 0), nsText.length)
            let needsLeading = safeLoc > 0 && !nsText.substring(to: safeLoc).hasSuffix("\n\n")
            let needsTrailing = safeLoc < nsText.length && !nsText.substring(from: safeLoc).hasPrefix("\n\n")
            let snippet = "\(needsLeading ? "\n\n" : "")\(formatted)\(needsTrailing ? "\n\n" : "")"
            let mutable = NSMutableString(string: markdown)
            mutable.replaceCharacters(in: NSRange(location: safeLoc, length: 0), with: snippet)
            markdown = mutable as String
        }
    }
}

struct WikiLinkMatch: Equatable {
    let target: String
    let alias: String?
    let range: NSRange
    let lineSnippet: String
}

struct WorkspaceBacklink: Identifiable, Hashable {
    let id: String
    let sourceURL: URL
    let sourceName: String
    let lineNumber: Int
    let lineSnippet: String
    let range: NSRange
}

enum MarkdownWikiLinkUtilities {
    private static let wikiLinkRegex = try? NSRegularExpression(
        pattern: #"(?<!\!)\[\[([^\]\r\n|]+)(?:\|([^\]\r\n]+))?\]\]"#
    )
    private static let inlineCodeRegex = try? NSRegularExpression(
        pattern: #"`[^`\n]+`"#
    )

    static func wikiLinks(in markdown: String) -> [WikiLinkMatch] {
        guard let regex = wikiLinkRegex else { return [] }
        let nsMarkdown = markdown as NSString
        guard nsMarkdown.length > 0 else { return [] }

        var excludedRanges = MarkdownTextUtilities.fencedCodeBlockRanges(in: markdown)
        if let fm = MarkdownTextUtilities.frontMatterRange(in: markdown) {
            excludedRanges.append(fm)
        }
        if let codeRegex = inlineCodeRegex {
            for match in codeRegex.matches(in: markdown, range: NSRange(location: 0, length: nsMarkdown.length)) {
                excludedRanges.append(match.range)
            }
        }

        func isExcluded(_ range: NSRange) -> Bool {
            excludedRanges.contains { NSIntersectionRange($0, range).length > 0 }
        }

        var results: [WikiLinkMatch] = []
        for match in regex.matches(in: markdown, range: NSRange(location: 0, length: nsMarkdown.length)) {
            if isExcluded(match.range) { continue }
            let target = nsMarkdown.substring(with: match.range(at: 1))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !target.isEmpty else { continue }
            let alias: String?
            if match.range(at: 2).location != NSNotFound {
                let rawAlias = nsMarkdown.substring(with: match.range(at: 2))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                alias = rawAlias.isEmpty ? nil : rawAlias
            } else {
                alias = nil
            }
            let lineRange = nsMarkdown.lineRange(for: NSRange(location: match.range.location, length: 0))
            let snippet = nsMarkdown.substring(with: lineRange).trimmingCharacters(in: .whitespacesAndNewlines)
            results.append(WikiLinkMatch(target: target, alias: alias, range: match.range, lineSnippet: snippet))
        }
        return results
    }

    static func normalizedLinkKey(_ raw: String) -> String {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hashIndex = cleaned.firstIndex(of: "#") {
            cleaned = String(cleaned[..<hashIndex])
        }
        let lower = cleaned.lowercased()
        for ext in [".md", ".markdown", ".mdown", ".mkd", ".mkdn"] {
            if lower.hasSuffix(ext) {
                cleaned = String(cleaned.dropLast(ext.count))
                break
            }
        }
        return cleaned.lowercased()
    }

    static func resolve(target: String, in files: [WorkspaceFileItem]) -> WorkspaceFileItem? {
        let key = normalizedLinkKey(target)
        guard !key.isEmpty else { return nil }

        // 1. Exact relative path without extension
        if let exactRelative = files.first(where: {
            normalizedLinkKey($0.relativePath) == key
        }) {
            return exactRelative
        }
        // 2. Case-insensitive filename stem
        return files.first(where: {
            normalizedLinkKey($0.displayName) == key
        })
    }

    static func matches(target: String, fileURL: URL, rootURL: URL?) -> Bool {
        let key = normalizedLinkKey(target)
        guard !key.isEmpty else { return false }
        let stemKey = normalizedLinkKey(fileURL.lastPathComponent)
        if stemKey == key { return true }
        let item = WorkspaceFileItem(url: fileURL, rootURL: rootURL)
        return normalizedLinkKey(item.relativePath) == key
    }
}
