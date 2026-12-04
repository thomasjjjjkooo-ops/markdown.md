import SwiftUI
import AppKit

struct CommandPaletteItem: Identifiable {
    enum Category: String {
        case file
        case heading
        case ai
        case format
        case table
        case view
        case export

        func label(language: String) -> String {
            let en = language == AppLanguage.english
            switch self {
            case .file: return en ? "File" : "文件"
            case .heading: return en ? "Outline" : "大纲"
            case .ai: return "Gemini AI"
            case .format: return en ? "Format" : "格式"
            case .table: return en ? "Table" : "表格"
            case .view: return en ? "View" : "视图"
            case .export: return en ? "Export" : "导出"
            }
        }
    }

    let id: String
    let title: String
    let subtitle: String
    let category: Category
    let systemImage: String
    let shortcut: String?
    let keywords: String
    let action: () -> Void
}

enum CommandPaletteMode {
    case commands
    case quickOpen
}

enum FuzzySearchMatcher {
    /// Returns a positive match score when `query` matches `candidate` (prefix, substring, or subsequence), or `nil`.
    static func score(query rawQuery: String, candidate rawCandidate: String) -> Int? {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return 1 }
        let candidate = rawCandidate.lowercased()

        if candidate == query { return 10_000 }
        if candidate.hasPrefix(query) { return 5_000 - candidate.count }
        if let range = candidate.range(of: query) {
            let offset = candidate.distance(from: candidate.startIndex, to: range.lowerBound)
            return 2_000 - offset * 5 - candidate.count
        }

        // Subsequence fuzzy match
        var score = 0
        var consecutive = 0
        var searchIndex = candidate.startIndex
        for char in query {
            guard let found = candidate[searchIndex...].firstIndex(of: char) else {
                return nil
            }
            if found == searchIndex {
                consecutive += 1
                score += 15 * consecutive
            } else {
                consecutive = 0
                score += 5
            }
            searchIndex = candidate.index(after: found)
        }
        return max(score - candidate.count, 1)
    }
}

struct CommandPaletteOverlay: View {
    let mode: CommandPaletteMode
    let items: [CommandPaletteItem]
    let onDismiss: () -> Void

    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage
    @State private var query = ""
    @State private var selectedIndex = 0
    @FocusState private var isSearchFocused: Bool

    private var filteredItems: [CommandPaletteItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let scopedItems: [CommandPaletteItem]
        let effectiveQuery: String

        if trimmed.hasPrefix("#") {
            scopedItems = items.filter { $0.category == .heading }
            effectiveQuery = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
        } else if trimmed.hasPrefix(">") {
            scopedItems = items.filter { $0.category != .file && $0.category != .heading }
            effectiveQuery = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
        } else if mode == .quickOpen {
            scopedItems = items.filter { $0.category == .file || $0.category == .heading }
            effectiveQuery = trimmed
        } else {
            scopedItems = items
            effectiveQuery = trimmed
        }

        guard !effectiveQuery.isEmpty else {
            return Array(scopedItems.prefix(40))
        }

        return scopedItems.compactMap { item -> (CommandPaletteItem, Int)? in
            let titleScore = FuzzySearchMatcher.score(query: effectiveQuery, candidate: item.title) ?? 0
            let combinedScore = FuzzySearchMatcher.score(
                query: effectiveQuery,
                candidate: "\(item.title) \(item.subtitle) \(item.keywords)"
            ) ?? 0
            let best = max(titleScore * 2, combinedScore)
            return best > 0 ? (item, best) : nil
        }
        .sorted { $0.1 > $1.1 }
        .prefix(40)
        .map(\.0)
    }

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.opacity(0.32)
                .ignoresSafeArea()
                .onTapGesture { onDismiss() }

            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Image(systemName: mode == .quickOpen ? "doc.text.magnifyingglass" : "command")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.secondary)

                    TextField(placeholderText, text: $query)
                        .textFieldStyle(.plain)
                        .font(.system(size: 15))
                        .focused($isSearchFocused)
                        .onSubmit {
                            executeSelected()
                        }

                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Text("ESC")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)

                Divider()

                let matches = filteredItems
                if matches.isEmpty {
                    Text(language == AppLanguage.english ? "No matching commands or items" : "没有找到匹配的命令或项目")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 88)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(matches.enumerated()), id: \.element.id) { index, item in
                                    Button {
                                        execute(item)
                                    } label: {
                                        HStack(spacing: 10) {
                                            Image(systemName: item.systemImage)
                                                .frame(width: 18)
                                                .foregroundStyle(index == selectedIndex ? Color.white : Color.accentColor)

                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(item.title)
                                                    .font(.system(size: 13, weight: .medium))
                                                    .lineLimit(1)
                                                if !item.subtitle.isEmpty {
                                                    Text(item.subtitle)
                                                        .font(.caption2)
                                                        .foregroundStyle(index == selectedIndex ? .white.opacity(0.82) : .secondary)
                                                        .lineLimit(1)
                                                }
                                            }

                                            Spacer()

                                            Text(item.category.label(language: language))
                                                .font(.caption2)
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(
                                                    (index == selectedIndex ? Color.white.opacity(0.18) : Color.primary.opacity(0.07)),
                                                    in: Capsule()
                                                )

                                            if let shortcut = item.shortcut {
                                                Text(shortcut)
                                                    .font(.caption.monospaced())
                                                    .foregroundStyle(index == selectedIndex ? .white.opacity(0.9) : .secondary)
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 7)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(
                                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                .fill(index == selectedIndex ? Color.accentColor : Color.clear)
                                        )
                                        .foregroundStyle(index == selectedIndex ? Color.white : Color.primary)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .id(index)
                                }
                            }
                            .padding(8)
                        }
                        .frame(maxHeight: 360)
                        .onChange(of: selectedIndex) { _, newValue in
                            proxy.scrollTo(newValue, anchor: .center)
                        }
                    }
                }

                Divider()

                HStack(spacing: 12) {
                    Text(
                        language == AppLanguage.english
                            ? "Tip: prefix # for headings, > for commands"
                            : "提示：输入 # 仅搜标题大纲，输入 > 仅搜命令"
                    )
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    Spacer()
                    Text("↑↓ · ⏎")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }
            .frame(width: 560)
            .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(.primary.opacity(0.15), lineWidth: 1)
            }
            .shadow(color: .black.opacity(0.28), radius: 28, y: 12)
            .padding(.top, 72)
        }
        .onAppear {
            selectedIndex = 0
            isSearchFocused = true
        }
        .onChange(of: query) { _, _ in
            selectedIndex = 0
        }
        .onKeyPress(.downArrow) {
            let count = filteredItems.count
            if count > 0 { selectedIndex = (selectedIndex + 1) % count }
            return .handled
        }
        .onKeyPress(.upArrow) {
            let count = filteredItems.count
            if count > 0 { selectedIndex = (selectedIndex - 1 + count) % count }
            return .handled
        }
        .onKeyPress(.escape) {
            onDismiss()
            return .handled
        }
        .accessibilityIdentifier("markdown.commandPalette")
    }

    private var placeholderText: String {
        if mode == .quickOpen {
            return language == AppLanguage.english
                ? "Jump to file or heading…"
                : "快速跳转到文件或标题…"
        }
        return language == AppLanguage.english
            ? "Type a command, heading, or file name…"
            : "输入命令、标题或文件名…"
    }

    private func executeSelected() {
        let matches = filteredItems
        guard matches.indices.contains(selectedIndex) else { return }
        execute(matches[selectedIndex])
    }

    private func execute(_ item: CommandPaletteItem) {
        onDismiss()
        DispatchQueue.main.async {
            item.action()
        }
    }
}
