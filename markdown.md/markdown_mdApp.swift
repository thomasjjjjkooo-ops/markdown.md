//
//  markdown_mdApp.swift
//  markdown.md
//
//  Created by Jjjjkooo on 2026/2/22.
//

import SwiftUI
import AppKit

enum AppSettings {
    enum Keys {
        static let editorBackgroundHex = "editorBackgroundHex"
        static let previewBackgroundHex = "previewBackgroundHex"
        static let editorFontIdentifier = "editorFontIdentifier"
        static let previewFontIdentifier = "previewFontIdentifier"
        static let editorFontSize = "editorFontSize"
        static let previewFontSize = "previewFontSize"
        static let defaultWindowWidth = "defaultWindowWidth"
        static let defaultWindowHeight = "defaultWindowHeight"
        static let interfaceStyle = "interfaceStyle"
        static let linkedSelectionHighlightEnabled = "linkedSelectionHighlightEnabled"
        static let preservePreviewSoftBreaks = "preservePreviewSoftBreaks"
        static let workspaceBackgroundTransparency = "workspaceBackgroundTransparency"
        static let appLanguage = "appLanguage"
        static let editorPaneMode = "editorPaneMode"
        static let typewriterScrollingEnabled = "typewriterScrollingEnabled"
        static let allowRawHTML = "allowRawHTML"
        static let scrollSyncEnabled = "scrollSyncEnabled"
        static let imageAssetFolderMode = "imageAssetFolderMode"
        static let compressPastedImages = "compressPastedImages"
        static let themePresetID = "themePresetID"
        static let customPreviewCSS = "customPreviewCSS"
        static let customPreviewCSSEnabled = "customPreviewCSSEnabled"
        static let geminiModel = "geminiModel"
        static let geminiImageModel = "geminiImageModel"
    }

    enum ImageAssetFolderMode {
        static let shared = "shared"
        static let perDocument = "perDocument"
    }

    enum FontIdentifier {
        static let systemSans = "__systemSans"
        static let systemSerif = "__systemSerif"
        static let systemMonospaced = "__systemMonospaced"
    }

    enum InterfaceStyle {
        static let simple = "simple"
        static let functional = "functional"
    }

    struct FontChoice: Identifiable, Hashable {
        let id: String
        let label: String
    }

    static let defaultEditorBackgroundHex = "#141414"
    static let defaultPreviewBackgroundHex = "#1C1C1E"
    static let defaultEditorFontIdentifier = FontIdentifier.systemMonospaced
    static let defaultPreviewFontIdentifier = FontIdentifier.systemSans
    static let defaultEditorFontSize = 15.0
    static let defaultPreviewFontSize = 16.0
    static let defaultWindowWidth = 1360.0
    static let defaultWindowHeight = 860.0
    static let defaultInterfaceStyle = InterfaceStyle.simple
    static let defaultLinkedSelectionHighlightEnabled = true
    static let defaultPreservePreviewSoftBreaks = false
    static let defaultWorkspaceBackgroundTransparency = 0.60
    static let defaultAppLanguage = AppLanguage.chinese
    static let defaultEditorPaneMode = EditorPaneMode.split.rawValue
    static let defaultTypewriterScrollingEnabled = false
    static let defaultAllowRawHTML = false
    static let defaultScrollSyncEnabled = true
    static let defaultImageAssetFolderMode = ImageAssetFolderMode.shared
    static let defaultCompressPastedImages = false
    static let defaultThemePresetID = AppThemePreset.midnight.rawValue
    static let defaultCustomPreviewCSS = ""
    static let defaultCustomPreviewCSSEnabled = true
    static let defaultGeminiModel = GeminiTextModel.hydrogen.rawValue
    static let defaultGeminiImageModel = GeminiImageModel.nanoBanana21.rawValue

    static func availableFontChoices(language: String) -> [FontChoice] {
        let builtInChoices = [
            FontChoice(id: FontIdentifier.systemSans, label: AppText.text(.systemSans, language: language)),
            FontChoice(id: FontIdentifier.systemSerif, label: AppText.text(.systemSerif, language: language)),
            FontChoice(id: FontIdentifier.systemMonospaced, label: AppText.text(.systemMonospaced, language: language)),
        ]

        let familyChoices = NSFontManager.shared.availableFontFamilies
            .sorted()
            .map { FontChoice(id: $0, label: $0) }

        return builtInChoices + familyChoices
    }

    static var availableFontChoices: [FontChoice] {
        availableFontChoices(language: defaultAppLanguage)
    }

    static var currentLanguage: String {
        UserDefaults.standard.string(forKey: Keys.appLanguage) ?? defaultAppLanguage
    }

    static let registeredDefaults: [String: Any] = [
        Keys.editorBackgroundHex: defaultEditorBackgroundHex,
        Keys.previewBackgroundHex: defaultPreviewBackgroundHex,
        Keys.editorFontIdentifier: defaultEditorFontIdentifier,
        Keys.previewFontIdentifier: defaultPreviewFontIdentifier,
        Keys.editorFontSize: defaultEditorFontSize,
        Keys.previewFontSize: defaultPreviewFontSize,
        Keys.defaultWindowWidth: defaultWindowWidth,
        Keys.defaultWindowHeight: defaultWindowHeight,
        Keys.interfaceStyle: defaultInterfaceStyle,
        Keys.linkedSelectionHighlightEnabled: defaultLinkedSelectionHighlightEnabled,
        Keys.preservePreviewSoftBreaks: defaultPreservePreviewSoftBreaks,
        Keys.workspaceBackgroundTransparency: defaultWorkspaceBackgroundTransparency,
        Keys.appLanguage: defaultAppLanguage,
        Keys.editorPaneMode: defaultEditorPaneMode,
        Keys.typewriterScrollingEnabled: defaultTypewriterScrollingEnabled,
        Keys.allowRawHTML: defaultAllowRawHTML,
        Keys.scrollSyncEnabled: defaultScrollSyncEnabled,
        Keys.imageAssetFolderMode: defaultImageAssetFolderMode,
        Keys.compressPastedImages: defaultCompressPastedImages,
        Keys.themePresetID: defaultThemePresetID,
        Keys.customPreviewCSS: defaultCustomPreviewCSS,
        Keys.customPreviewCSSEnabled: defaultCustomPreviewCSSEnabled,
        Keys.geminiModel: defaultGeminiModel,
        Keys.geminiImageModel: defaultGeminiImageModel,
    ]

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: registeredDefaults)
    }

    static func color(from hex: String, fallback: NSColor) -> NSColor {
        let sanitized = hex
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")

        guard sanitized.count == 6, let value = Int(sanitized, radix: 16) else {
            return normalizedColor(fallback, fallback: fallback)
        }

        let red = CGFloat((value >> 16) & 0xFF) / 255
        let green = CGFloat((value >> 8) & 0xFF) / 255
        let blue = CGFloat(value & 0xFF) / 255

        return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
    }

    static func hexString(from color: NSColor) -> String {
        let normalized = normalizedColor(color, fallback: .black)
        let red = Int(round(normalized.redComponent * 255))
        let green = Int(round(normalized.greenComponent * 255))
        let blue = Int(round(normalized.blueComponent * 255))

        return String(format: "#%02X%02X%02X", red, green, blue)
    }

    static func normalizedColor(_ color: NSColor, fallback: NSColor) -> NSColor {
        color.usingColorSpace(.sRGB) ?? fallback
    }

    static func cssColorString(from color: NSColor) -> String {
        hexString(from: color)
    }

    static func isDarkColor(_ color: NSColor) -> Bool {
        let normalized = normalizedColor(color, fallback: .black)
        let luminance =
            (0.2126 * normalized.redComponent) +
            (0.7152 * normalized.greenComponent) +
            (0.0722 * normalized.blueComponent)

        return luminance < 0.52
    }

    static func adjustedColor(_ color: NSColor, amount: CGFloat) -> NSColor {
        let normalized = normalizedColor(color, fallback: color)
        let target = amount >= 0 ? NSColor.white : NSColor.black

        return normalized.blended(withFraction: abs(amount), of: target) ?? normalized
    }

    static func contrastingTextColor(for background: NSColor) -> NSColor {
        if isDarkColor(background) {
            return NSColor(calibratedWhite: 0.96, alpha: 1)
        }

        return NSColor(calibratedWhite: 0.1, alpha: 1)
    }

    static func secondaryTextColor(for background: NSColor) -> NSColor {
        let base = contrastingTextColor(for: background)
        return adjustedColor(base, amount: isDarkColor(background) ? -0.32 : 0.4)
    }

    static func linkColor(for background: NSColor) -> NSColor {
        if isDarkColor(background) {
            return NSColor(srgbRed: 0.49, green: 0.76, blue: 1, alpha: 1)
        }

        return NSColor(srgbRed: 0.05, green: 0.4, blue: 0.85, alpha: 1)
    }

    static func font(
        for identifier: String,
        size: CGFloat,
        fallbackIdentifier: String = FontIdentifier.systemSans
    ) -> NSFont {
        switch identifier {
        case FontIdentifier.systemSans:
            return NSFont.systemFont(ofSize: size)
        case FontIdentifier.systemSerif:
            if let serifFont = NSFont(name: "Times New Roman", size: size) {
                return serifFont
            }
            return NSFont.systemFont(ofSize: size)
        case FontIdentifier.systemMonospaced:
            return NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
        default:
            if let familyFont = NSFontManager.shared.font(
                withFamily: identifier,
                traits: [],
                weight: 5,
                size: size
            ) {
                return familyFont
            }

            if let namedFont = NSFont(name: identifier, size: size) {
                return namedFont
            }

            if fallbackIdentifier != identifier {
                return font(for: fallbackIdentifier, size: size)
            }

            return NSFont.systemFont(ofSize: size)
        }
    }

    static func cssFontStack(
        for identifier: String,
        fallbackIdentifier: String = FontIdentifier.systemSans
    ) -> String {
        switch identifier {
        case FontIdentifier.systemSans:
            return "-apple-system, BlinkMacSystemFont, \"Helvetica Neue\", sans-serif"
        case FontIdentifier.systemSerif:
            return "\"Times New Roman\", Georgia, serif"
        case FontIdentifier.systemMonospaced:
            return "\"SF Mono\", Menlo, Monaco, monospace"
        default:
            let escapedFamily = identifier.replacingOccurrences(of: "\"", with: "\\\"")
            return "\"\(escapedFamily)\", \(cssFontStack(for: fallbackIdentifier))"
        }
    }
}

struct AppAppearancePreferences: Equatable {
    let editorBackgroundHex: String
    let previewBackgroundHex: String
    let editorFontIdentifier: String
    let previewFontIdentifier: String
    let editorFontSize: Double
    let previewFontSize: Double
    let preservePreviewSoftBreaks: Bool
    let allowRawHTML: Bool
    var themePresetID: String = AppSettings.defaultThemePresetID
    var customPreviewCSS: String = AppSettings.defaultCustomPreviewCSS
    var customPreviewCSSEnabled: Bool = AppSettings.defaultCustomPreviewCSSEnabled

    static let defaults = AppAppearancePreferences(
        editorBackgroundHex: AppSettings.defaultEditorBackgroundHex,
        previewBackgroundHex: AppSettings.defaultPreviewBackgroundHex,
        editorFontIdentifier: AppSettings.defaultEditorFontIdentifier,
        previewFontIdentifier: AppSettings.defaultPreviewFontIdentifier,
        editorFontSize: AppSettings.defaultEditorFontSize,
        previewFontSize: AppSettings.defaultPreviewFontSize,
        preservePreviewSoftBreaks: AppSettings.defaultPreservePreviewSoftBreaks,
        allowRawHTML: AppSettings.defaultAllowRawHTML,
        themePresetID: AppSettings.defaultThemePresetID,
        customPreviewCSS: AppSettings.defaultCustomPreviewCSS,
        customPreviewCSSEnabled: AppSettings.defaultCustomPreviewCSSEnabled
    )

    var matchingThemePreset: AppThemePreset? {
        guard let preset = AppThemePreset(rawValue: themePresetID),
              preset.previewBackgroundHex.caseInsensitiveCompare(previewBackgroundHex) == .orderedSame
        else { return nil }
        return preset
    }

    var resolvedThemePreviewCSS: String {
        matchingThemePreset?.additionalPreviewCSS ?? ""
    }

    var resolvedCustomPreviewCSS: String {
        guard customPreviewCSSEnabled else { return "" }
        return MarkdownThemeCSSSanitizer.sanitize(customPreviewCSS)
    }

    var editorBackgroundColor: NSColor {
        AppSettings.color(
            from: editorBackgroundHex,
            fallback: NSColor(calibratedWhite: 0.08, alpha: 1)
        )
    }

    var previewBackgroundColor: NSColor {
        AppSettings.color(
            from: previewBackgroundHex,
            fallback: NSColor(calibratedWhite: 0.11, alpha: 1)
        )
    }

    var editorFont: NSFont {
        AppSettings.font(
            for: editorFontIdentifier,
            size: CGFloat(min(max(editorFontSize, 8), 72)),
            fallbackIdentifier: AppSettings.FontIdentifier.systemMonospaced
        )
    }

    var previewFont: NSFont {
        AppSettings.font(
            for: previewFontIdentifier,
            size: CGFloat(min(max(previewFontSize, 8), 72)),
            fallbackIdentifier: AppSettings.FontIdentifier.systemSans
        )
    }

    var editorTextColor: NSColor {
        AppSettings.contrastingTextColor(for: editorBackgroundColor)
    }

    var previewTextColor: NSColor {
        if let hex = matchingThemePreset?.previewTextHex {
            return AppSettings.color(from: hex, fallback: AppSettings.contrastingTextColor(for: previewBackgroundColor))
        }
        return AppSettings.contrastingTextColor(for: previewBackgroundColor)
    }

    var previewMutedTextColor: NSColor {
        AppSettings.secondaryTextColor(for: previewBackgroundColor)
    }

    var previewLinkColor: NSColor {
        if let hex = matchingThemePreset?.previewLinkHex {
            return AppSettings.color(from: hex, fallback: AppSettings.linkColor(for: previewBackgroundColor))
        }
        return AppSettings.linkColor(for: previewBackgroundColor)
    }

    var previewSurfaceColor: NSColor {
        AppSettings.adjustedColor(
            previewBackgroundColor,
            amount: AppSettings.isDarkColor(previewBackgroundColor) ? 0.08 : -0.04
        )
    }

    var previewCodeBackgroundColor: NSColor {
        AppSettings.adjustedColor(
            previewBackgroundColor,
            amount: AppSettings.isDarkColor(previewBackgroundColor) ? 0.14 : -0.08
        )
    }

    var previewBorderColor: NSColor {
        AppSettings.adjustedColor(
            previewBackgroundColor,
            amount: AppSettings.isDarkColor(previewBackgroundColor) ? 0.22 : -0.2
        )
    }

    var previewMathBackgroundColor: NSColor {
        AppSettings.adjustedColor(
            previewBackgroundColor,
            amount: AppSettings.isDarkColor(previewBackgroundColor) ? 0.18 : -0.1
        )
    }

    var previewMathTextColor: NSColor {
        AppSettings.adjustedColor(
            previewTextColor,
            amount: AppSettings.isDarkColor(previewBackgroundColor) ? -0.08 : 0.08
        )
    }

    var previewFontCSSStack: String {
        AppSettings.cssFontStack(for: previewFontIdentifier)
    }
}

struct SettingsView: View {
    @AppStorage(AppSettings.Keys.editorBackgroundHex)
    private var editorBackgroundHex = AppSettings.defaultEditorBackgroundHex
    @AppStorage(AppSettings.Keys.previewBackgroundHex)
    private var previewBackgroundHex = AppSettings.defaultPreviewBackgroundHex
    @AppStorage(AppSettings.Keys.editorFontIdentifier)
    private var editorFontIdentifier = AppSettings.defaultEditorFontIdentifier
    @AppStorage(AppSettings.Keys.previewFontIdentifier)
    private var previewFontIdentifier = AppSettings.defaultPreviewFontIdentifier
    @AppStorage(AppSettings.Keys.editorFontSize)
    private var editorFontSize = AppSettings.defaultEditorFontSize
    @AppStorage(AppSettings.Keys.previewFontSize)
    private var previewFontSize = AppSettings.defaultPreviewFontSize
    @AppStorage(AppSettings.Keys.defaultWindowWidth)
    private var defaultWindowWidth = AppSettings.defaultWindowWidth
    @AppStorage(AppSettings.Keys.defaultWindowHeight)
    private var defaultWindowHeight = AppSettings.defaultWindowHeight
    @AppStorage(AppSettings.Keys.interfaceStyle)
    private var interfaceStyle = AppSettings.defaultInterfaceStyle
    @AppStorage(AppSettings.Keys.linkedSelectionHighlightEnabled)
    private var linkedSelectionHighlightEnabled = AppSettings.defaultLinkedSelectionHighlightEnabled
    @AppStorage(AppSettings.Keys.preservePreviewSoftBreaks)
    private var preservePreviewSoftBreaks = AppSettings.defaultPreservePreviewSoftBreaks
    @AppStorage(AppSettings.Keys.workspaceBackgroundTransparency)
    private var workspaceBackgroundTransparency = AppSettings.defaultWorkspaceBackgroundTransparency
    @AppStorage(AppSettings.Keys.appLanguage)
    private var appLanguage = AppSettings.defaultAppLanguage
    @AppStorage(AppSettings.Keys.typewriterScrollingEnabled)
    private var typewriterScrollingEnabled = AppSettings.defaultTypewriterScrollingEnabled
    @AppStorage(AppSettings.Keys.allowRawHTML)
    private var allowRawHTML = AppSettings.defaultAllowRawHTML
    @AppStorage(AppSettings.Keys.scrollSyncEnabled)
    private var scrollSyncEnabled = AppSettings.defaultScrollSyncEnabled
    @AppStorage(AppSettings.Keys.imageAssetFolderMode)
    private var imageAssetFolderMode = AppSettings.defaultImageAssetFolderMode
    @AppStorage(AppSettings.Keys.compressPastedImages)
    private var compressPastedImages = AppSettings.defaultCompressPastedImages
    @AppStorage(AppSettings.Keys.themePresetID)
    private var themePresetID = AppSettings.defaultThemePresetID
    @AppStorage(AppSettings.Keys.customPreviewCSS)
    private var customPreviewCSS = AppSettings.defaultCustomPreviewCSS
    @AppStorage(AppSettings.Keys.customPreviewCSSEnabled)
    private var customPreviewCSSEnabled = AppSettings.defaultCustomPreviewCSSEnabled
    @AppStorage(AppSettings.Keys.geminiModel)
    private var geminiModel = AppSettings.defaultGeminiModel
    @AppStorage(AppSettings.Keys.geminiImageModel)
    private var geminiImageModel = AppSettings.defaultGeminiImageModel

    @State private var geminiAPIKeyInput = ""
    @State private var geminiKeySource: GeminiAPIKeyStore.Source = GeminiAPIKeyStore.keySource()
    @State private var geminiKeyStatusMessage: String?

    private var fontChoices: [AppSettings.FontChoice] {
        AppSettings.availableFontChoices(language: appLanguage)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                GroupBox(AppText.text(.interfaceStyle, language: appLanguage)) {
                    VStack(alignment: .leading, spacing: 12) {
                        Picker(AppText.text(.appLanguage, language: appLanguage), selection: $appLanguage) {
                            Text(AppText.text(.chinese, language: appLanguage)).tag(AppLanguage.chinese)
                            Text(AppText.text(.english, language: appLanguage)).tag(AppLanguage.english)
                        }
                        .pickerStyle(.segmented)

                        Picker(AppText.text(.interfaceStyle, language: appLanguage), selection: $interfaceStyle) {
                            Text(AppText.text(.simpleMode, language: appLanguage)).tag(AppSettings.InterfaceStyle.simple)
                            Text(AppText.text(.functionalMode, language: appLanguage)).tag(AppSettings.InterfaceStyle.functional)
                        }
                        .pickerStyle(.segmented)

                        Toggle(AppText.text(.linkedSelectionHighlight, language: appLanguage), isOn: $linkedSelectionHighlightEnabled)

                        Text(AppText.text(.interfaceStyleNote, language: appLanguage))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }

                GroupBox(appLanguage == AppLanguage.english ? "Theme Presets" : "主题预设") {
                    VStack(alignment: .leading, spacing: 10) {
                        ThemePresetPickerGrid(
                            selectedPresetID: activePresetSelectionID,
                            language: appLanguage
                        ) { preset in
                            applyThemePreset(preset)
                        }

                        Text(
                            appLanguage == AppLanguage.english
                                ? "Selecting a preset updates editor & preview colors, fonts, and typography styles immediately. You can still fine-tune any setting below."
                                : "选择预设后会立即应用编辑区与预览区配色、字体及排版样式；你仍可在下方继续微调任意项。"
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }

                GroupBox(AppText.text(.editorArea, language: appLanguage)) {
                    VStack(alignment: .leading, spacing: 12) {
                        colorRow(title: AppText.text(.backgroundColor, language: appLanguage), hex: $editorBackgroundHex)
                        fontRow(title: AppText.text(.font, language: appLanguage), selection: $editorFontIdentifier)
                        sizeRow(
                            title: AppText.text(.fontSize, language: appLanguage),
                            value: $editorFontSize,
                            range: 11...30,
                            step: 1
                        )
                    }
                    .padding(.top, 4)
                }

                GroupBox(AppText.text(.previewArea, language: appLanguage)) {
                    VStack(alignment: .leading, spacing: 12) {
                        colorRow(title: AppText.text(.backgroundColor, language: appLanguage), hex: $previewBackgroundHex)
                        fontRow(title: AppText.text(.font, language: appLanguage), selection: $previewFontIdentifier)
                        sizeRow(
                            title: AppText.text(.fontSize, language: appLanguage),
                            value: $previewFontSize,
                            range: 11...32,
                            step: 1
                        )

                        Toggle(AppText.text(.preserveMarkdownSoftBreaks, language: appLanguage), isOn: $preservePreviewSoftBreaks)

                        Toggle(
                            appLanguage == AppLanguage.english ? "Allow raw HTML" : "允许原始 HTML",
                            isOn: $allowRawHTML
                        )

                        Text(AppText.text(.preserveMarkdownSoftBreaksNote, language: appLanguage))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }

                GroupBox(appLanguage == AppLanguage.english ? "Custom Preview CSS" : "自定义预览 CSS") {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Toggle(
                                appLanguage == AppLanguage.english ? "Enable custom CSS" : "启用自定义 CSS",
                                isOn: $customPreviewCSSEnabled
                            )

                            Spacer()

                            Button(appLanguage == AppLanguage.english ? "Import .css…" : "导入 .css…") {
                                if let imported = CustomCSSFileIO.importCSSFile() {
                                    customPreviewCSS = imported
                                    customPreviewCSSEnabled = true
                                }
                            }

                            Button(appLanguage == AppLanguage.english ? "Export .css…" : "导出 .css…") {
                                CustomCSSFileIO.exportCSSFile(customPreviewCSS)
                            }
                            .disabled(customPreviewCSS.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            Button(appLanguage == AppLanguage.english ? "Example" : "示例") {
                                customPreviewCSS = AppThemePreset.sampleCustomCSS(language: appLanguage)
                                customPreviewCSSEnabled = true
                            }

                            Button(appLanguage == AppLanguage.english ? "Clear" : "清空") {
                                customPreviewCSS = ""
                            }
                            .disabled(customPreviewCSS.isEmpty)
                        }

                        TextEditor(text: $customPreviewCSS)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(minHeight: 130, maxHeight: 200)
                            .padding(6)
                            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 6))
                            .overlay {
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(.primary.opacity(0.14), lineWidth: 1)
                            }
                            .disabled(!customPreviewCSSEnabled)
                            .opacity(customPreviewCSSEnabled ? 1 : 0.55)

                        Text(
                            appLanguage == AppLanguage.english
                                ? "Applies live to preview, HTML/PDF export, and printing. Use variables like --md-bg, --md-text, --md-surface, --md-border, --md-link."
                                : "实时作用于预览、HTML/PDF 导出和打印。支持使用 --md-bg、--md-text、--md-surface、--md-border、--md-link 等主题变量。"
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }

                GroupBox(AppText.text(.functionalBackground, language: appLanguage)) {
                    VStack(alignment: .leading, spacing: 12) {
                        transparencyRow(
                            title: AppText.text(.backgroundTransparency, language: appLanguage),
                            value: $workspaceBackgroundTransparency
                        )

                        Text(AppText.text(.functionalBackgroundNote, language: appLanguage))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }

                GroupBox(appLanguage == AppLanguage.english ? "Writing & Images" : "写作与图片") {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle(
                            appLanguage == AppLanguage.english ? "Typewriter scrolling" : "打字机滚动",
                            isOn: $typewriterScrollingEnabled
                        )

                        Toggle(
                            appLanguage == AppLanguage.english ? "Synchronize editor & preview scrolling" : "双栏同步滚动",
                            isOn: $scrollSyncEnabled
                        )

                        Picker(
                            appLanguage == AppLanguage.english ? "Pasted image folder" : "粘贴图片保存位置",
                            selection: $imageAssetFolderMode
                        ) {
                            Text(appLanguage == AppLanguage.english ? "Assets/" : "统一 Assets/ 目录")
                                .tag(AppSettings.ImageAssetFolderMode.shared)
                            Text(appLanguage == AppLanguage.english ? "Assets/<Document>/" : "按文档分子目录 Assets/<文档名>/")
                                .tag(AppSettings.ImageAssetFolderMode.perDocument)
                        }

                        Toggle(
                            appLanguage == AppLanguage.english
                                ? "Compress large pasted images (max 1600px)"
                                : "自动压缩大型粘贴图片（最大宽度 1600px）",
                            isOn: $compressPastedImages
                        )
                    }
                    .padding(.top, 4)
                }

                GroupBox(appLanguage == AppLanguage.english ? "Gemini AI" : "Gemini AI 助手") {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text("API Key")
                                .frame(width: 96, alignment: .leading)

                            SecureField(
                                geminiKeySource == .keychain
                                    ? (appLanguage == AppLanguage.english ? "Saved in Keychain (paste to replace)" : "已保存至钥匙串（输入新值以替换）")
                                    : (appLanguage == AppLanguage.english ? "Paste Gemini API key…" : "粘贴 Gemini API Key…"),
                                text: $geminiAPIKeyInput
                            )
                            .textFieldStyle(.roundedBorder)

                            Button(appLanguage == AppLanguage.english ? "Save" : "保存") {
                                if GeminiAPIKeyStore.saveKey(geminiAPIKeyInput) {
                                    geminiAPIKeyInput = ""
                                    geminiKeySource = GeminiAPIKeyStore.keySource()
                                    geminiKeyStatusMessage = appLanguage == AppLanguage.english
                                        ? "Saved securely to macOS Keychain."
                                        : "已安全保存到 macOS 钥匙串。"
                                }
                            }
                            .disabled(geminiAPIKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                            if geminiKeySource == .keychain {
                                Button(appLanguage == AppLanguage.english ? "Clear" : "清除") {
                                    if GeminiAPIKeyStore.clearKey() {
                                        geminiKeySource = GeminiAPIKeyStore.keySource()
                                        geminiKeyStatusMessage = appLanguage == AppLanguage.english
                                            ? "Removed key from Keychain."
                                            : "已从钥匙串清除 API Key。"
                                    }
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            Spacer()
                                .frame(width: 96)

                            switch geminiKeySource {
                            case .keychain:
                                Label(
                                    appLanguage == AppLanguage.english ? "Configured (Keychain)" : "已配置（钥匙串）",
                                    systemImage: "checkmark.seal.fill"
                                )
                                .font(.caption)
                                .foregroundStyle(.green)
                            case .environment:
                                Label(
                                    appLanguage == AppLanguage.english ? "Using GEMINI_API_KEY env var" : "使用环境变量 GEMINI_API_KEY",
                                    systemImage: "terminal.fill"
                                )
                                .font(.caption)
                                .foregroundStyle(.blue)
                            case .missing:
                                Label(
                                    appLanguage == AppLanguage.english ? "Not configured" : "未配置",
                                    systemImage: "exclamationmark.circle"
                                )
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }

                            if let geminiKeyStatusMessage {
                                Text("· \(geminiKeyStatusMessage)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if let url = URL(string: "https://aistudio.google.com/apikey") {
                                Link(
                                    appLanguage == AppLanguage.english ? "Get API Key ↗" : "获取 API Key ↗",
                                    destination: url
                                )
                                .font(.caption)
                            }
                        }

                        HStack(spacing: 12) {
                            Text(appLanguage == AppLanguage.english ? "Writing Model" : "写作模型")
                                .frame(width: 96, alignment: .leading)

                            Picker(
                                appLanguage == AppLanguage.english ? "Writing Model" : "写作模型",
                                selection: $geminiModel
                            ) {
                                ForEach(GeminiTextModel.allCases) { model in
                                    Text("\(model.displayName) — \(model.subtitle(language: appLanguage))")
                                        .tag(model.rawValue)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity)
                        }

                        HStack(spacing: 12) {
                            Text(appLanguage == AppLanguage.english ? "Image Model" : "生图模型")
                                .frame(width: 96, alignment: .leading)

                            Picker(
                                appLanguage == AppLanguage.english ? "Image Model" : "生图模型",
                                selection: $geminiImageModel
                            ) {
                                ForEach(GeminiImageModel.allCases) { model in
                                    Text("\(model.displayName) — \(model.subtitle(language: appLanguage))")
                                        .tag(model.rawValue)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity)
                        }

                        Text(
                            appLanguage == AppLanguage.english
                                ? "Uses the Gemini Interactions API (v1) with streaming writing assistance and Nano Banana 2.1 illustration generation. Press ⇧⌘G to open."
                                : "使用 Gemini Interactions API (v1)，支持实时流式写作辅助与 Nano Banana 2.1 配图生成。按 ⇧⌘G 快速唤起。"
                        )
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                    .onAppear {
                        geminiKeySource = GeminiAPIKeyStore.keySource()
                    }
                }

                GroupBox(AppText.text(.defaultWindowSize, language: appLanguage)) {
                    VStack(alignment: .leading, spacing: 12) {
                        sizeRow(
                            title: AppText.text(.defaultWidth, language: appLanguage),
                            value: $defaultWindowWidth,
                            range: 700...2200,
                            step: 20,
                            unit: "px"
                        )
                        sizeRow(
                            title: AppText.text(.defaultHeight, language: appLanguage),
                            value: $defaultWindowHeight,
                            range: 500...1600,
                            step: 20,
                            unit: "px"
                        )

                        Text(AppText.text(.defaultWindowSizeNote, language: appLanguage))
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }

                HStack {
                    Spacer()

                    Button(AppText.text(.resetDefaults, language: appLanguage)) {
                        resetToDefaults()
                    }
                }
            }
            .padding(24)
        }
        .frame(width: 600, height: 760)
        .onChange(of: appLanguage) { _, newLanguage in
            AppLanguage.syncSystemPreference(newLanguage)
            MenuBarLocalizer.shared.apply(language: newLanguage)
        }
    }

    private func colorRow(title: String, hex: Binding<String>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(width: 96, alignment: .leading)

            ColorWellPicker(hex: hex)
                .frame(width: 48, height: 28)

            Text(hex.wrappedValue)
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.secondary)

            Spacer()
        }
    }

    private func fontRow(title: String, selection: Binding<String>) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(width: 96, alignment: .leading)

            Picker(title, selection: selection) {
                ForEach(fontChoices) { choice in
                    Text(choice.label).tag(choice.id)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity)
        }
    }

    private func sizeRow(
        title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double,
        unit: String = "pt"
    ) -> some View {
        let clampedBinding = Binding<Double>(
            get: { min(max(value.wrappedValue, range.lowerBound), range.upperBound) },
            set: { newValue in
                let safe = newValue.isFinite ? newValue : range.lowerBound
                value.wrappedValue = min(max(safe, range.lowerBound), range.upperBound)
            }
        )

        return HStack(spacing: 12) {
            Text(title)
                .frame(width: 96, alignment: .leading)

            Stepper(value: clampedBinding, in: range, step: step) {
                Text("\(Int(clampedBinding.wrappedValue)) \(unit)")
                    .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            TextField(
                title,
                value: clampedBinding,
                format: .number.precision(.fractionLength(0))
            )
            .textFieldStyle(.roundedBorder)
            .multilineTextAlignment(.trailing)
            .frame(width: 72)
        }
    }

    private func transparencyRow(
        title: String,
        value: Binding<Double>
    ) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(width: 96, alignment: .leading)

            Slider(value: value, in: 0...0.9, step: 0.05)
                .frame(maxWidth: .infinity)

            Text("\(Int(round(value.wrappedValue * 100)))%")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 48, alignment: .trailing)
        }
    }

    private var activePresetSelectionID: String {
        guard let preset = AppThemePreset(rawValue: themePresetID),
              preset.editorBackgroundHex.caseInsensitiveCompare(editorBackgroundHex) == .orderedSame,
              preset.previewBackgroundHex.caseInsensitiveCompare(previewBackgroundHex) == .orderedSame
        else { return "" }
        return preset.rawValue
    }

    private func applyThemePreset(_ preset: AppThemePreset) {
        themePresetID = preset.rawValue
        editorBackgroundHex = preset.editorBackgroundHex
        previewBackgroundHex = preset.previewBackgroundHex
        editorFontIdentifier = preset.editorFontIdentifier
        previewFontIdentifier = preset.previewFontIdentifier
    }

    private func resetToDefaults() {
        editorBackgroundHex = AppSettings.defaultEditorBackgroundHex
        previewBackgroundHex = AppSettings.defaultPreviewBackgroundHex
        editorFontIdentifier = AppSettings.defaultEditorFontIdentifier
        previewFontIdentifier = AppSettings.defaultPreviewFontIdentifier
        editorFontSize = AppSettings.defaultEditorFontSize
        previewFontSize = AppSettings.defaultPreviewFontSize
        defaultWindowWidth = AppSettings.defaultWindowWidth
        defaultWindowHeight = AppSettings.defaultWindowHeight
        interfaceStyle = AppSettings.defaultInterfaceStyle
        linkedSelectionHighlightEnabled = AppSettings.defaultLinkedSelectionHighlightEnabled
        preservePreviewSoftBreaks = AppSettings.defaultPreservePreviewSoftBreaks
        workspaceBackgroundTransparency = AppSettings.defaultWorkspaceBackgroundTransparency
        appLanguage = AppSettings.defaultAppLanguage
        typewriterScrollingEnabled = AppSettings.defaultTypewriterScrollingEnabled
        allowRawHTML = AppSettings.defaultAllowRawHTML
        scrollSyncEnabled = AppSettings.defaultScrollSyncEnabled
        imageAssetFolderMode = AppSettings.defaultImageAssetFolderMode
        compressPastedImages = AppSettings.defaultCompressPastedImages
        themePresetID = AppSettings.defaultThemePresetID
        customPreviewCSS = AppSettings.defaultCustomPreviewCSS
        customPreviewCSSEnabled = AppSettings.defaultCustomPreviewCSSEnabled
        geminiModel = AppSettings.defaultGeminiModel
        geminiImageModel = AppSettings.defaultGeminiImageModel
    }
}

private struct ColorWellPicker: NSViewRepresentable {
    @Binding var hex: String

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSColorWell {
        let colorWell = NSColorWell()
        colorWell.color = AppSettings.color(from: hex, fallback: .black)
        colorWell.target = context.coordinator
        colorWell.action = #selector(Coordinator.colorDidChange(_:))
        return colorWell
    }

    func updateNSView(_ colorWell: NSColorWell, context: Context) {
        context.coordinator.parent = self

        let nextHex = AppSettings.hexString(from: colorWell.color)
        if nextHex != hex {
            colorWell.color = AppSettings.color(from: hex, fallback: colorWell.color)
        }
    }

    final class Coordinator: NSObject {
        var parent: ColorWellPicker

        init(parent: ColorWellPicker) {
            self.parent = parent
        }

        @objc func colorDidChange(_ sender: NSColorWell) {
            parent.hex = AppSettings.hexString(from: sender.color)
        }
    }
}

private struct MarkdownEditorCommands: Commands {
    @FocusedValue(\.editorCommandActions)
    private var actions
    @AppStorage(AppSettings.Keys.appLanguage)
    private var appLanguage = AppSettings.defaultAppLanguage
    @AppStorage(AppSettings.Keys.themePresetID)
    private var themePresetID = AppSettings.defaultThemePresetID

    var body: some Commands {
        CommandMenu(AppText.text(.menuMarkdown, language: appLanguage)) {
            Button(AppText.text(.bold, language: appLanguage)) {
                actions?.format(.bold)
            }
            .keyboardShortcut("b", modifiers: .command)
            .disabled(actions == nil)

            Button(AppText.text(.italic, language: appLanguage)) {
                actions?.format(.italic)
            }
            .keyboardShortcut("i", modifiers: .command)
            .disabled(actions == nil)

            Button(AppText.text(.link, language: appLanguage)) {
                actions?.format(.link)
            }
            .keyboardShortcut("k", modifiers: .command)
            .disabled(actions == nil)

            Button(AppText.text(.inlineCode, language: appLanguage)) {
                actions?.format(.inlineCode)
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Button(AppText.text(.taskList, language: appLanguage)) {
                actions?.format(.taskList)
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Divider()

            ForEach(EditorPaneMode.allCases) { mode in
                Button(mode.title(language: appLanguage)) {
                    actions?.setPaneMode(mode)
                }
                .keyboardShortcut(
                    KeyEquivalent(Character(String(EditorPaneMode.allCases.firstIndex(of: mode)! + 1))),
                    modifiers: [.command, .option]
                )
                .disabled(actions == nil)
            }

            Divider()

            Button(AppText.text(.menuGeminiAssistant, language: appLanguage)) {
                actions?.showGeminiAssistant()
            }
            .keyboardShortcut("g", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Button(AppText.text(.menuCommandPalette, language: appLanguage)) {
                actions?.showCommandPalette()
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Button(AppText.text(.menuQuickOpen, language: appLanguage)) {
                actions?.showQuickOpen()
            }
            .keyboardShortcut("o", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Button(AppText.text(.menuVisualTableEditor, language: appLanguage)) {
                actions?.showTableEditor()
            }
            .keyboardShortcut("m", modifiers: [.command, .option])
            .disabled(actions == nil)

            Button(AppText.text(.menuFormatTable, language: appLanguage)) {
                actions?.formatTable()
            }
            .disabled(actions == nil)

            Button(AppText.text(.menuFrontMatter, language: appLanguage)) {
                actions?.showFrontMatter()
            }
            .keyboardShortcut(",", modifiers: [.command, .shift])
            .disabled(actions == nil)

            Divider()

            Menu(AppText.text(.menuThemePreset, language: appLanguage)) {
                ForEach(AppThemePreset.allCases) { preset in
                    Button {
                        AppThemePreset.apply(preset)
                    } label: {
                        if themePresetID == preset.rawValue {
                            Label(preset.title(language: appLanguage), systemImage: "checkmark")
                        } else {
                            Text(preset.title(language: appLanguage))
                        }
                    }
                }
            }

            Menu(AppText.text(.menuLanguage, language: appLanguage)) {
                Button {
                    setLanguage(AppLanguage.chinese)
                } label: {
                    if appLanguage == AppLanguage.chinese {
                        Label(AppText.text(.chinese, language: appLanguage), systemImage: "checkmark")
                    } else {
                        Text(AppText.text(.chinese, language: appLanguage))
                    }
                }

                Button {
                    setLanguage(AppLanguage.english)
                } label: {
                    if appLanguage == AppLanguage.english {
                        Label(AppText.text(.english, language: appLanguage), systemImage: "checkmark")
                    } else {
                        Text(AppText.text(.english, language: appLanguage))
                    }
                }
            }
        }

        CommandGroup(after: .newItem) {
            Button(AppText.text(.menuImportTxt, language: appLanguage)) {
                if let actions {
                    actions.importTxt()
                } else {
                    TxtImportService.pickAndImportStandalone()
                }
            }
            .keyboardShortcut("i", modifiers: [.command, .shift])
        }

        CommandGroup(after: .importExport) {
            Button(AppText.text(.menuExportHTML, language: appLanguage)) {
                actions?.exportHTML()
            }
            .keyboardShortcut("e", modifiers: [.command, .option])
            .disabled(actions == nil)

            Button(AppText.text(.menuExportPDF, language: appLanguage)) {
                actions?.exportPDF()
            }
            .keyboardShortcut("p", modifiers: [.command, .option])
            .disabled(actions == nil)

            Button(AppText.text(.menuCopyRenderedHTML, language: appLanguage)) {
                actions?.copyHTML()
            }
            .keyboardShortcut("c", modifiers: [.command, .option])
            .disabled(actions == nil)
        }

        CommandGroup(replacing: .printItem) {
            Button(AppText.text(.menuPrint, language: appLanguage)) {
                actions?.printDocument()
            }
            .keyboardShortcut("p", modifiers: .command)
            .disabled(actions == nil)
        }
    }

    private func setLanguage(_ language: String) {
        appLanguage = language
        AppLanguage.syncSystemPreference(language)
        MenuBarLocalizer.shared.apply(language: language)
    }
}

@main
struct markdown_mdApp: App {
    init() {
        AppSettings.registerDefaults()
        AppLanguage.syncSystemPreference(AppSettings.currentLanguage)
        MenuBarLocalizer.shared.install()
    }

    var body: some Scene {
        DocumentGroup(newDocument: MarkdownDocument()) { file in
            ContentView(
                document: file.$document,
                fileURL: file.fileURL
            )
        }
        .commands {
            MarkdownEditorCommands()
        }

        Settings {
            SettingsView()
        }
    }
}
