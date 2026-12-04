import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum AppThemePreset: String, CaseIterable, Identifiable {
    case midnight
    case githubLight
    case githubDark
    case paper
    case newsprint
    case solarizedLight
    case solarizedDark
    case nord

    var id: String { rawValue }

    var isDark: Bool {
        AppSettings.isDarkColor(AppSettings.color(from: previewBackgroundHex, fallback: .black))
    }

    func title(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .midnight: return en ? "Midnight (Default)" : "暗夜默认"
        case .githubLight: return en ? "GitHub Light" : "GitHub 浅色"
        case .githubDark: return en ? "GitHub Dark" : "GitHub 暗色"
        case .paper: return en ? "Warm Paper" : "暖纸护眼"
        case .newsprint: return en ? "Newsprint" : "报刊排版"
        case .solarizedLight: return en ? "Solarized Light" : "Solarized 浅色"
        case .solarizedDark: return en ? "Solarized Dark" : "Solarized 暗色"
        case .nord: return en ? "Nord" : "北欧极光 Nord"
        }
    }

    func subtitle(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .midnight: return en ? "Classic macOS dark writing" : "经典原生深色写作"
        case .githubLight: return en ? "Clean documentation style" : "清爽技术文档风格"
        case .githubDark: return en ? "GitHub dark slate palette" : "GitHub 深灰代码风格"
        case .paper: return en ? "Warm cream serif reading" : "柔和米色衬线阅读"
        case .newsprint: return en ? "Editorial book typography" : "典雅书刊排印风格"
        case .solarizedLight: return en ? "Low-glare warm contrast" : "低眩光经典暖色"
        case .solarizedDark: return en ? "Deep cyan-slate contrast" : "经典青灰护眼暗色"
        case .nord: return en ? "Arctic blue-gray calm" : "柔和极光冷色调"
        }
    }

    var editorBackgroundHex: String {
        switch self {
        case .midnight: return "#141414"
        case .githubLight: return "#F6F8FA"
        case .githubDark: return "#0D1117"
        case .paper: return "#FAF6EC"
        case .newsprint: return "#F5F4F0"
        case .solarizedLight: return "#FDF6E3"
        case .solarizedDark: return "#002B36"
        case .nord: return "#2E3440"
        }
    }

    var previewBackgroundHex: String {
        switch self {
        case .midnight: return "#1C1C1E"
        case .githubLight: return "#FFFFFF"
        case .githubDark: return "#0D1117"
        case .paper: return "#F9F4E8"
        case .newsprint: return "#F3F2EE"
        case .solarizedLight: return "#FDF6E3"
        case .solarizedDark: return "#002B36"
        case .nord: return "#2E3440"
        }
    }

    var previewTextHex: String? {
        switch self {
        case .midnight: return nil
        case .githubLight: return "#1F2328"
        case .githubDark: return "#E6EDF3"
        case .paper: return "#3B3126"
        case .newsprint: return "#1F1F1F"
        case .solarizedLight: return "#586E75"
        case .solarizedDark: return "#93A1A1"
        case .nord: return "#ECEFF4"
        }
    }

    var previewLinkHex: String? {
        switch self {
        case .midnight: return nil
        case .githubLight: return "#0969DA"
        case .githubDark: return "#58A6FF"
        case .paper: return "#9A5B13"
        case .newsprint: return "#2D5A88"
        case .solarizedLight: return "#268BD2"
        case .solarizedDark: return "#2AA198"
        case .nord: return "#88C0D0"
        }
    }

    var editorFontIdentifier: String {
        AppSettings.FontIdentifier.systemMonospaced
    }

    var previewFontIdentifier: String {
        switch self {
        case .paper, .newsprint:
            return AppSettings.FontIdentifier.systemSerif
        default:
            return AppSettings.FontIdentifier.systemSans
        }
    }

    var accentSwatchHex: String {
        previewLinkHex ?? (isDark ? "#7DC2FF" : "#0D66D9")
    }

    var additionalPreviewCSS: String {
        switch self {
        case .midnight:
            return ""
        case .githubLight:
            return """
            body { max-width: 920px; line-height: 1.65; }
            h1, h2 { border-bottom-color: #D0D7DE; }
            blockquote { border-left-color: #D0D7DE; color: #656D76; }
            pre { background: #F6F8FA; border-color: #D0D7DE; }
            code { background: rgba(175, 184, 193, 0.22); }
            th { background: #F6F8FA; }
            """
        case .githubDark:
            return """
            body { max-width: 920px; line-height: 1.65; }
            h1, h2 { border-bottom-color: #30363D; }
            blockquote { border-left-color: #3B434B; color: #8B949E; }
            pre { background: #161B22; border-color: #30363D; }
            code { background: rgba(110, 118, 129, 0.35); }
            th { background: #161B22; }
            """
        case .paper:
            return """
            body { max-width: 780px; line-height: 1.85; letter-spacing: 0.01em; }
            h1, h2, h3 { color: #2A2118; border-bottom-color: #E2D6BE; }
            blockquote { background: rgba(154, 91, 19, 0.05); border-left: 3px solid #C9A97C; border-radius: 0 8px 8px 0; padding: .55em 1em; }
            pre { background: #F2EBD9; border-color: #DFD2B8; }
            code { background: #EFE6D1; }
            """
        case .newsprint:
            return """
            body { max-width: 760px; line-height: 1.82; }
            h1 { text-align: center; border-bottom: 2px double var(--md-border); padding-bottom: .45em; }
            h2 { border-bottom: 1px solid var(--md-border); }
            blockquote { font-style: italic; border-left: 3px solid #888; }
            """
        case .solarizedLight:
            return """
            body { max-width: 860px; }
            h1, h2, h3 { color: #073642; border-bottom-color: #E3DAC0; }
            pre { background: #EEE8D5; border-color: #DDD5BD; }
            code { background: #EEE8D5; color: #B58900; }
            blockquote { border-left-color: #2AA198; color: #657B83; }
            th { background: #EEE8D5; }
            """
        case .solarizedDark:
            return """
            body { max-width: 860px; }
            h1, h2, h3 { color: #EEE8D5; border-bottom-color: #073642; }
            pre { background: #073642; border-color: #154B59; }
            code { background: #073642; color: #B58900; }
            blockquote { border-left-color: #268BD2; color: #839496; }
            th { background: #073642; }
            """
        case .nord:
            return """
            body { max-width: 880px; }
            h1, h2 { border-bottom-color: #434C5E; color: #ECEFF4; }
            pre { background: #3B4252; border-color: #4C566A; }
            code { background: #3B4252; color: #88C0D0; }
            blockquote { border-left-color: #81A1C1; color: #D8DEE9; }
            th { background: #3B4252; }
            """
        }
    }

    static func apply(_ preset: AppThemePreset, to defaults: UserDefaults = .standard) {
        defaults.set(preset.rawValue, forKey: AppSettings.Keys.themePresetID)
        defaults.set(preset.editorBackgroundHex, forKey: AppSettings.Keys.editorBackgroundHex)
        defaults.set(preset.previewBackgroundHex, forKey: AppSettings.Keys.previewBackgroundHex)
        defaults.set(preset.editorFontIdentifier, forKey: AppSettings.Keys.editorFontIdentifier)
        defaults.set(preset.previewFontIdentifier, forKey: AppSettings.Keys.previewFontIdentifier)
    }

    static func sampleCustomCSS(language: String) -> String {
        if language == AppLanguage.english {
            return """
            /* Custom preview CSS — available variables:
               --md-bg, --md-text, --md-muted, --md-surface,
               --md-code-bg, --md-border, --md-link */
            body {
              max-width: 840px;
            }

            h1 {
              letter-spacing: -0.02em;
            }

            blockquote {
              border-left-width: 4px;
              border-radius: 0 8px 8px 0;
              background: var(--md-surface);
              padding: 0.6em 1em;
            }
            """
        }
        return """
        /* 自定义预览 CSS — 可用主题变量：
           --md-bg, --md-text, --md-muted, --md-surface,
           --md-code-bg, --md-border, --md-link */
        body {
          max-width: 840px;
        }

        h1 {
          letter-spacing: -0.02em;
        }

        blockquote {
          border-left-width: 4px;
          border-radius: 0 8px 8px 0;
          background: var(--md-surface);
          padding: 0.6em 1em;
        }
        """
    }
}

enum MarkdownThemeCSSSanitizer {
    /// Prevents custom CSS from closing the enclosing `<style>` tag or injecting HTML/script blocks.
    static func sanitize(_ rawCSS: String) -> String {
        let trimmed = rawCSS.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        var cleaned = trimmed
            .replacingOccurrences(of: "\0", with: "")
            .replacingOccurrences(
                of: #"</\s*style\b[^>]*>"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .replacingOccurrences(
                of: #"<\s*/?\s*script\b[^>]*>"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
            .replacingOccurrences(
                of: #"</\s*style"#,
                with: "",
                options: [.regularExpression, .caseInsensitive]
            )
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        return cleaned
    }
}

struct ThemePresetPickerGrid: View {
    let selectedPresetID: String
    let language: String
    let onSelect: (AppThemePreset) -> Void

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
    ]

    var body: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(AppThemePreset.allCases) { preset in
                let isSelected = selectedPresetID == preset.rawValue
                Button {
                    onSelect(preset)
                } label: {
                    HStack(spacing: 10) {
                        HStack(spacing: 0) {
                            Color(nsColor: AppSettings.color(from: preset.editorBackgroundHex, fallback: .black))
                            Color(nsColor: AppSettings.color(from: preset.previewBackgroundHex, fallback: .black))
                                .overlay(alignment: .bottomTrailing) {
                                    Circle()
                                        .fill(Color(nsColor: AppSettings.color(from: preset.accentSwatchHex, fallback: .systemBlue)))
                                        .frame(width: 8, height: 8)
                                        .padding(3)
                                }
                        }
                        .frame(width: 38, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(.primary.opacity(0.18), lineWidth: 1)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(preset.title(language: language))
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .font(.caption)
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            Text(preset.subtitle(language: language))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(isSelected ? Color.accentColor.opacity(0.12) : Color.primary.opacity(0.04))
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(isSelected ? Color.accentColor : Color.primary.opacity(0.10), lineWidth: isSelected ? 1.5 : 1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

enum CustomCSSFileIO {
    @MainActor
    static func importCSSFile() -> String? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        var types: [UTType] = [.plainText]
        if let cssType = UTType(filenameExtension: "css") {
            types.insert(cssType, at: 0)
        }
        panel.allowedContentTypes = types

        guard panel.runModal() == .OK,
              let url = panel.url,
              let data = try? Data(contentsOf: url),
              let content = try? MarkdownTextUtilities.decodeText(from: data)
        else { return nil }
        return content
    }

    @MainActor
    static func exportCSSFile(_ css: String) {
        let panel = NSSavePanel()
        if let cssType = UTType(filenameExtension: "css") {
            panel.allowedContentTypes = [cssType]
        } else {
            panel.allowedContentTypes = [.plainText]
        }
        panel.nameFieldStringValue = "custom-preview.css"
        panel.canCreateDirectories = true

        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? css.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}
