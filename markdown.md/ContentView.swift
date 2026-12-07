//
//  ContentView.swift
//  markdown.md
//
//  Created by Jjjjkooo on 2026/2/22.
//

import SwiftUI
import AppKit

private enum SplitLayout {
    static let minEditorWidth: CGFloat = 320
    static let minPreviewWidth: CGFloat = 320
    static let dividerVisualWidth: CGFloat = 10
    static let dividerHitWidth: CGFloat = 18
    static let minWindowWidth: CGFloat =
        minEditorWidth + minPreviewWidth + dividerVisualWidth
    static let minWindowHeight: CGFloat = 400
    static let defaultEditorWidth: CGFloat = 420
}

struct ContentView: View {
    @Binding var document: MarkdownDocument
    let fileURL: URL?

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
    @AppStorage(AppSettings.Keys.allowRawHTML)
    private var allowRawHTML = AppSettings.defaultAllowRawHTML
    @AppStorage(AppSettings.Keys.editorPaneMode)
    private var editorPaneMode = AppSettings.defaultEditorPaneMode
    @AppStorage(AppSettings.Keys.typewriterScrollingEnabled)
    private var typewriterScrollingEnabled = AppSettings.defaultTypewriterScrollingEnabled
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

    @State private var pendingFormattingAction: MarkdownFormattingAction?
    @State private var editorStatus = EditorStatus.initial
    @State private var navigationRequest: EditorNavigationRequest?
    @State private var showsFrontMatter = false
    @State private var showsTableEditor = false
    @State private var geminiAssistantRequest: GeminiAssistantRequest?
    @State private var commandPaletteMode: CommandPaletteMode?
    @State private var txtImportDraft: TxtImportDraft?
    @State private var lastConfiguredWorkspaceFileURL: URL?

    private var appearancePreferences: AppAppearancePreferences {
        AppAppearancePreferences(
            editorBackgroundHex: editorBackgroundHex,
            previewBackgroundHex: previewBackgroundHex,
            editorFontIdentifier: editorFontIdentifier,
            previewFontIdentifier: previewFontIdentifier,
            editorFontSize: editorFontSize,
            previewFontSize: previewFontSize,
            preservePreviewSoftBreaks: preservePreviewSoftBreaks,
            allowRawHTML: allowRawHTML,
            themePresetID: themePresetID,
            customPreviewCSS: customPreviewCSS,
            customPreviewCSSEnabled: customPreviewCSSEnabled
        )
    }

    private var minimumWindowWidth: CGFloat {
        interfaceStyle == AppSettings.InterfaceStyle.functional
            ? FunctionalWorkspaceLayout.minWindowWidth
            : SplitLayout.minWindowWidth
    }

    private var minimumWindowHeight: CGFloat {
        interfaceStyle == AppSettings.InterfaceStyle.functional
            ? FunctionalWorkspaceLayout.minWindowHeight
            : SplitLayout.minWindowHeight
    }

    var body: some View {
        Group {
            if interfaceStyle == AppSettings.InterfaceStyle.functional {
                FunctionalWorkspaceView(
                    documentText: $document.text,
                    lastConfiguredFileURL: $lastConfiguredWorkspaceFileURL,
                    fileURL: fileURL,
                    baseURL: fileURL?.deletingLastPathComponent(),
                    preferences: appearancePreferences,
                    selectionHighlightEnabled: linkedSelectionHighlightEnabled
                )
            } else {
                SimpleEditorWorkspaceView(
                    text: $document.text,
                    formattingAction: $pendingFormattingAction,
                    editorStatus: $editorStatus,
                    navigationRequest: $navigationRequest,
                    paneMode: paneModeBinding,
                    showsFrontMatter: $showsFrontMatter,
                    showsTableEditor: $showsTableEditor,
                    geminiAssistantRequest: $geminiAssistantRequest,
                    commandPaletteMode: $commandPaletteMode,
                    txtImportDraft: $txtImportDraft,
                    baseURL: fileURL?.deletingLastPathComponent(),
                    fileURL: fileURL,
                    preferences: appearancePreferences,
                    selectionHighlightEnabled: linkedSelectionHighlightEnabled,
                    scrollSyncEnabled: scrollSyncEnabled,
                    typewriterScrolling: typewriterScrollingEnabled,
                    imageAssetFolderMode: imageAssetFolderMode,
                    compressPastedImages: compressPastedImages,
                    autosaveName: "MainEditorPreviewSplitView",
                    onFormatTable: formatTableInDocument
                )
                .focusedValue(\.editorCommandActions, commandActions)
            }
        }
        .background(
            ZStack {
                DefaultWindowSizeApplier(
                    width: defaultWindowWidth,
                    height: defaultWindowHeight,
                    minWidth: Double(minimumWindowWidth),
                    minHeight: Double(minimumWindowHeight)
                )
                DocumentSaveFilenameSynchronizer(
                    documentText: document.text,
                    fileURL: fileURL
                )
            }
        )
        .frame(
            minWidth: minimumWindowWidth,
            minHeight: minimumWindowHeight
        )
    }

    private var paneModeBinding: Binding<EditorPaneMode> {
        Binding(
            get: { EditorPaneMode(rawValue: editorPaneMode) ?? .split },
            set: { editorPaneMode = $0.rawValue }
        )
    }

    private func formatTableInDocument() {
        if let result = MarkdownTableUtilities.formatTable(at: editorStatus.cursorLocation, in: document.text) {
            document.text = result.updatedMarkdown
            navigationRequest = EditorNavigationRequest(range: result.range)
        }
    }

    private var commandActions: EditorCommandActions {
        EditorCommandActions(
            format: { pendingFormattingAction = $0 },
            setPaneMode: { paneModeBinding.wrappedValue = $0 },
            showFrontMatter: { showsFrontMatter = true },
            showCommandPalette: { commandPaletteMode = .commands },
            showQuickOpen: { commandPaletteMode = .quickOpen },
            showTableEditor: { showsTableEditor = true },
            showGeminiAssistant: { geminiAssistantRequest = GeminiAssistantRequest() },
            formatTable: { formatTableInDocument() },
            exportHTML: {
                MarkdownExportService.exportHTML(
                    markdown: document.text,
                    suggestedURL: fileURL,
                    preferences: appearancePreferences
                )
            },
            exportPDF: {
                MarkdownExportService.exportPDF(
                    markdown: document.text,
                    baseURL: fileURL?.deletingLastPathComponent(),
                    suggestedURL: fileURL,
                    preferences: appearancePreferences
                )
            },
            printDocument: {
                MarkdownExportService.printDocument(
                    markdown: document.text,
                    baseURL: fileURL?.deletingLastPathComponent(),
                    preferences: appearancePreferences
                )
            },
            copyHTML: {
                MarkdownExportService.copyHTML(
                    markdown: document.text,
                    preferences: appearancePreferences
                )
            },
            importTxt: {
                if let draft = TxtImportService.pickTxtFile(initialDirectory: fileURL?.deletingLastPathComponent()) {
                    txtImportDraft = draft
                }
            }
        )
    }
}

private struct SimpleEditorWorkspaceView: View {
    @Binding var text: String
    @Binding var formattingAction: MarkdownFormattingAction?
    @Binding var editorStatus: EditorStatus
    @Binding var navigationRequest: EditorNavigationRequest?
    @Binding var paneMode: EditorPaneMode
    @Binding var showsFrontMatter: Bool
    @Binding var showsTableEditor: Bool
    @Binding var geminiAssistantRequest: GeminiAssistantRequest?
    @Binding var commandPaletteMode: CommandPaletteMode?
    @Binding var txtImportDraft: TxtImportDraft?

    let baseURL: URL?
    let fileURL: URL?
    let preferences: AppAppearancePreferences
    let selectionHighlightEnabled: Bool
    let scrollSyncEnabled: Bool
    let typewriterScrolling: Bool
    let imageAssetFolderMode: String
    let compressPastedImages: Bool
    let autosaveName: String
    let onFormatTable: () -> Void

    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage
    @AppStorage(AppSettings.Keys.scrollSyncEnabled)
    private var storedScrollSyncEnabled = AppSettings.defaultScrollSyncEnabled
    @State private var showsOutline = true
    @State private var showsWelcome = false
    @State private var isFocusMode = false
    @State private var paneModeBeforeFocus: EditorPaneMode = .split

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                if !isFocusMode {
                    EditorCompactToolbar(
                        paneMode: $paneMode,
                        showsOutline: $showsOutline,
                        isFocusMode: $isFocusMode,
                        scrollSyncEnabled: $storedScrollSyncEnabled,
                        onEnterFocusMode: {
                            paneModeBeforeFocus = paneMode
                            isFocusMode = true
                            paneMode = .editor
                        },
                        onFormat: { formattingAction = $0 },
                        onShowCommandPalette: { commandPaletteMode = .commands },
                        onShowTableEditor: { showsTableEditor = true },
                        onShowGeminiAssistant: { geminiAssistantRequest = GeminiAssistantRequest() },
                        onImportTxt: {
                            if let draft = TxtImportService.pickTxtFile(initialDirectory: baseURL) {
                                txtImportDraft = draft
                            }
                        },
                        onFrontMatter: { showsFrontMatter = true },
                        onExportHTML: {
                            MarkdownExportService.exportHTML(
                                markdown: text,
                                suggestedURL: fileURL,
                                preferences: preferences
                            )
                        },
                        onExportPDF: {
                            MarkdownExportService.exportPDF(
                                markdown: text,
                                baseURL: baseURL,
                                suggestedURL: fileURL,
                                preferences: preferences
                            )
                        }
                    )
                }

                ZStack {
                    HStack(spacing: 0) {
                        if showsOutline && !isFocusMode {
                            MarkdownOutlineSidebar(text: text) { range in
                                navigationRequest = EditorNavigationRequest(range: range)
                                paneMode = paneMode == .preview ? .split : paneMode
                            }
                            .frame(width: 220)
                            Divider()
                        }

                        EditorPreviewSplitView(
                            text: $text,
                            formattingAction: $formattingAction,
                            editorStatus: $editorStatus,
                            navigationRequest: $navigationRequest,
                            paneMode: $paneMode,
                            baseURL: baseURL,
                            preferences: preferences,
                            selectionHighlightEnabled: selectionHighlightEnabled,
                            scrollSyncEnabled: scrollSyncEnabled,
                            typewriterScrolling: typewriterScrolling,
                            documentName: fileURL?.deletingPathExtension().lastPathComponent,
                            imageAssetFolderMode: imageAssetFolderMode,
                            compressPastedImages: compressPastedImages,
                            autosaveName: autosaveName,
                            onWikiLinkClick: { target in
                                openRelativeWikiLink(target)
                            }
                        )
                    }

                    if showsWelcome && text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        MarkdownWelcomeCard(
                            onChooseTemplate: { template in
                                text = template.content(language: language)
                                showsWelcome = false
                            },
                            onImportTxt: {
                                if let draft = TxtImportService.pickTxtFile(initialDirectory: baseURL) {
                                    txtImportDraft = draft
                                }
                            },
                            onDismiss: { showsWelcome = false }
                        )
                    }

                    if isFocusMode {
                        VStack {
                            HStack {
                                Spacer()
                                Button {
                                    isFocusMode = false
                                    paneMode = paneModeBeforeFocus
                                } label: {
                                    Label(
                                        language == AppLanguage.english ? "Exit Focus" : "退出专注",
                                        systemImage: "arrow.down.right.and.arrow.up.left"
                                    )
                                }
                                .buttonStyle(.borderedProminent)
                            }
                            Spacer()
                        }
                        .padding(14)
                    }
                }

                if !isFocusMode {
                    EditorStatusBar(text: text, status: editorStatus)
                }
            }

            if let mode = commandPaletteMode {
                CommandPaletteOverlay(
                    mode: mode,
                    items: buildPaletteItems(),
                    onDismiss: { commandPaletteMode = nil }
                )
            }
        }
        .onAppear {
            showsWelcome = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        .onChange(of: text) { _, newText in
            if !newText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                showsWelcome = false
            }
        }
        .sheet(isPresented: $showsFrontMatter) {
            FrontMatterEditorSheet(markdown: $text)
        }
        .sheet(isPresented: $showsTableEditor) {
            MarkdownTableEditorSheet(markdown: $text, cursorLocation: editorStatus.cursorLocation)
        }
        .sheet(item: $geminiAssistantRequest) { request in
            GeminiAssistantSheet(
                markdown: $text,
                editorStatus: editorStatus,
                baseURL: baseURL,
                documentName: fileURL?.deletingPathExtension().lastPathComponent,
                imageAssetFolderMode: imageAssetFolderMode,
                initialTab: request.initialTab,
                initialAction: request.initialAction,
                onApplyResult: { _, insertedRange in
                    navigationRequest = EditorNavigationRequest(range: insertedRange)
                    if paneMode == .preview { paneMode = .split }
                }
            )
        }
        .sheet(item: $txtImportDraft) { draft in
            TxtImportSheet(draft: draft)
        }
    }

    private func openRelativeWikiLink(_ target: String) {
        guard let baseURL else { return }
        let key = MarkdownWikiLinkUtilities.normalizedLinkKey(target)
        let extensions = ["md", "markdown", "mdown", "mkd", "mkdn"]
        for ext in extensions {
            let candidate = baseURL.appendingPathComponent("\(target).\(ext)")
            if FileManager.default.fileExists(atPath: candidate.path) {
                NSWorkspace.shared.open(candidate)
                return
            }
        }
        if let contents = try? FileManager.default.contentsOfDirectory(at: baseURL, includingPropertiesForKeys: nil),
           let matched = contents.first(where: { MarkdownWikiLinkUtilities.normalizedLinkKey($0.lastPathComponent) == key }) {
            NSWorkspace.shared.open(matched)
        }
    }

    private func buildPaletteItems() -> [CommandPaletteItem] {
        var items: [CommandPaletteItem] = []

        for heading in MarkdownTextUtilities.outline(in: text) {
            items.append(CommandPaletteItem(
                id: "heading-\(heading.id)",
                title: String(repeating: "#", count: heading.level) + " " + heading.title,
                subtitle: language == AppLanguage.english ? "Jump to heading" : "跳转到标题",
                category: .heading,
                systemImage: "number",
                shortcut: nil,
                keywords: heading.title,
                action: {
                    navigationRequest = EditorNavigationRequest(range: heading.range)
                    if paneMode == .preview { paneMode = .split }
                }
            ))
        }

        items.append(CommandPaletteItem(
            id: "file-import-txt",
            title: language == AppLanguage.english ? "Import TXT to Markdown…" : "从 TXT 转换并打开…",
            subtitle: language == AppLanguage.english
                ? "Convert a plain text (.txt) file offline and open as Markdown"
                : "纯离线将 .txt 转换为 Markdown 文档并打开",
            category: .file,
            systemImage: "doc.badge.arrow.up",
            shortcut: "⇧⌘I",
            keywords: "txt text import convert markdown 文本 导入 转换",
            action: {
                if let draft = TxtImportService.pickTxtFile(initialDirectory: baseURL) {
                    txtImportDraft = draft
                }
            }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-assistant",
            title: language == AppLanguage.english ? "Gemini AI Assistant" : "Gemini AI 写作助手",
            subtitle: language == AppLanguage.english ? "Write, polish, translate, or generate diagrams & images" : "流式写作、润色、翻译、生成 Mermaid 图表与配图",
            category: .ai,
            systemImage: "sparkles",
            shortcut: "⇧⌘G",
            keywords: "gemini ai assistant write polish summarize translate 写作 助手 润色 翻译",
            action: { geminiAssistantRequest = GeminiAssistantRequest() }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-polish",
            title: language == AppLanguage.english ? "Gemini: Polish Text" : "Gemini：润色优化文本",
            subtitle: language == AppLanguage.english ? "Improve clarity and flow of selection or document" : "优化选区或全文表达与流畅度",
            category: .ai,
            systemImage: "wand.and.stars",
            shortcut: nil,
            keywords: "gemini ai polish rewrite improve 润色 改写 优化",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .write, initialAction: .polish) }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-summarize",
            title: language == AppLanguage.english ? "Gemini: Summarize" : "Gemini：生成摘要",
            subtitle: language == AppLanguage.english ? "Create a concise Markdown summary" : "提炼当前内容的 Markdown 核心摘要",
            category: .ai,
            systemImage: "text.quote",
            shortcut: nil,
            keywords: "gemini ai summarize summary tldr 摘要 总结",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .write, initialAction: .summarize) }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-translate",
            title: language == AppLanguage.english ? "Gemini: Translate (EN ↔ 中文)" : "Gemini：中英互译",
            subtitle: language == AppLanguage.english ? "Translate while preserving Markdown formatting" : "保留 Markdown 语法进行中英互译",
            category: .ai,
            systemImage: "globe",
            shortcut: nil,
            keywords: "gemini ai translate chinese english 翻译 中英",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .write, initialAction: .translate) }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-mermaid",
            title: language == AppLanguage.english ? "Gemini: Generate Mermaid Diagram" : "Gemini：生成 Mermaid 图表",
            subtitle: language == AppLanguage.english ? "Visualize concepts or workflows as a Mermaid block" : "将文本逻辑转为 Mermaid 流程图或时序图",
            category: .ai,
            systemImage: "point.3.connected.trianglepath.dotted",
            shortcut: nil,
            keywords: "gemini ai mermaid diagram flowchart chart 图表 流程图",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .write, initialAction: .mermaidDiagram) }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-illustrate",
            title: language == AppLanguage.english ? "Gemini: Generate Illustration (Nano Banana 2.1)" : "Gemini：AI 生成文档配图 (Nano Banana 2.1)",
            subtitle: language == AppLanguage.english ? "Generate an image and save to Assets/" : "生成插画并保存到 Assets/ 目录",
            category: .ai,
            systemImage: "photo.badge.plus",
            shortcut: nil,
            keywords: "gemini ai image illustration cover nano banana 配图 插画 生图",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .illustrate) }
        ))

        items.append(CommandPaletteItem(
            id: "table-visual",
            title: language == AppLanguage.english ? "Visual Table Editor" : "可视化表格编辑器",
            subtitle: language == AppLanguage.english ? "Insert or edit Markdown table at cursor" : "插入或编辑光标处的 Markdown 表格",
            category: .table,
            systemImage: "tablecells",
            shortcut: "⌥⌘M",
            keywords: "table grid edit align 表格 编辑",
            action: { showsTableEditor = true }
        ))

        items.append(CommandPaletteItem(
            id: "table-format",
            title: language == AppLanguage.english ? "Format Markdown Table" : "格式化当前表格",
            subtitle: language == AppLanguage.english ? "Align columns in current table" : "自动对齐当前表格列宽",
            category: .table,
            systemImage: "text.alignleft",
            shortcut: nil,
            keywords: "format align table 格式化 表格 对齐",
            action: onFormatTable
        ))

        for action in MarkdownFormattingAction.allCases {
            items.append(CommandPaletteItem(
                id: "format-\(action.rawValue)",
                title: action.title(language: language),
                subtitle: language == AppLanguage.english ? "Markdown formatting" : "Markdown 格式操作",
                category: .format,
                systemImage: action.systemImage,
                shortcut: nil,
                keywords: "\(action.rawValue) \(action.title(language: AppLanguage.english)) \(action.title(language: AppLanguage.chinese))",
                action: { formattingAction = action }
            ))
        }

        for mode in EditorPaneMode.allCases {
            items.append(CommandPaletteItem(
                id: "pane-\(mode.rawValue)",
                title: mode.title(language: language),
                subtitle: language == AppLanguage.english ? "Switch editor pane layout" : "切换编辑/预览布局",
                category: .view,
                systemImage: mode.systemImage,
                shortcut: nil,
                keywords: "pane view layout split editor preview 面板 布局",
                action: { paneMode = mode }
            ))
        }

        for preset in AppThemePreset.allCases {
            items.append(CommandPaletteItem(
                id: "theme-\(preset.rawValue)",
                title: (language == AppLanguage.english ? "Theme: " : "切换主题：") + preset.title(language: language),
                subtitle: preset.subtitle(language: language),
                category: .view,
                systemImage: preset.isDark ? "moon.stars" : "sun.max",
                shortcut: nil,
                keywords: "theme preset color style css \(preset.rawValue) \(preset.title(language: AppLanguage.english)) \(preset.title(language: AppLanguage.chinese)) 主题 配色",
                action: { AppThemePreset.apply(preset) }
            ))
        }

        items.append(CommandPaletteItem(
            id: "view-scroll-sync",
            title: language == AppLanguage.english
                ? (storedScrollSyncEnabled ? "Disable Scroll Sync" : "Enable Scroll Sync")
                : (storedScrollSyncEnabled ? "关闭双栏同步滚动" : "开启双栏同步滚动"),
            subtitle: language == AppLanguage.english ? "Toggle synchronized scrolling" : "切换编辑区与预览区同步滚动",
            category: .view,
            systemImage: "arrow.up.arrow.down",
            shortcut: nil,
            keywords: "scroll sync 同步 滚动",
            action: { storedScrollSyncEnabled.toggle() }
        ))

        items.append(CommandPaletteItem(
            id: "view-outline",
            title: language == AppLanguage.english ? "Toggle Outline Sidebar" : "显示或隐藏文档大纲",
            subtitle: "",
            category: .view,
            systemImage: "sidebar.left",
            shortcut: nil,
            keywords: "outline sidebar toc 大纲 目录",
            action: { showsOutline.toggle() }
        ))

        items.append(CommandPaletteItem(
            id: "view-frontmatter",
            title: "Front Matter",
            subtitle: language == AppLanguage.english ? "Edit document YAML metadata" : "编辑文档 YAML 元数据",
            category: .format,
            systemImage: "list.bullet.rectangle",
            shortcut: "⇧⌘,",
            keywords: "front matter yaml metadata 元数据",
            action: { showsFrontMatter = true }
        ))

        items.append(CommandPaletteItem(
            id: "export-html",
            title: language == AppLanguage.english ? "Export HTML…" : "导出 HTML…",
            subtitle: "",
            category: .export,
            systemImage: "square.and.arrow.up",
            shortcut: "⌥⌘E",
            keywords: "export html 导出",
            action: {
                MarkdownExportService.exportHTML(markdown: text, suggestedURL: fileURL, preferences: preferences)
            }
        ))

        items.append(CommandPaletteItem(
            id: "export-pdf",
            title: language == AppLanguage.english ? "Export PDF…" : "导出 PDF…",
            subtitle: "",
            category: .export,
            systemImage: "doc.richtext",
            shortcut: "⌥⌘P",
            keywords: "export pdf 导出",
            action: {
                MarkdownExportService.exportPDF(markdown: text, baseURL: baseURL, suggestedURL: fileURL, preferences: preferences)
            }
        ))

        items.append(CommandPaletteItem(
            id: "export-copy-html",
            title: language == AppLanguage.english ? "Copy Rendered HTML" : "复制渲染后的 HTML",
            subtitle: "",
            category: .export,
            systemImage: "doc.on.doc",
            shortcut: "⌥⌘C",
            keywords: "copy html 复制",
            action: {
                MarkdownExportService.copyHTML(markdown: text, preferences: preferences)
            }
        ))

        return items
    }
}

private struct EditorCompactToolbar: View {
    @Binding var paneMode: EditorPaneMode
    @Binding var showsOutline: Bool
    @Binding var isFocusMode: Bool
    @Binding var scrollSyncEnabled: Bool
    let onEnterFocusMode: () -> Void
    let onFormat: (MarkdownFormattingAction) -> Void
    let onShowCommandPalette: () -> Void
    let onShowTableEditor: () -> Void
    let onShowGeminiAssistant: () -> Void
    let onImportTxt: () -> Void
    let onFrontMatter: () -> Void
    let onExportHTML: () -> Void
    let onExportPDF: () -> Void

    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage

    var body: some View {
        HStack(spacing: 8) {
            Button {
                showsOutline.toggle()
            } label: {
                Image(systemName: "sidebar.left")
            }
            .help(language == AppLanguage.english ? "Toggle Outline" : "显示或隐藏大纲")

            ForEach([MarkdownFormattingAction.bold, .italic, .link, .inlineCode, .taskList]) { action in
                Button {
                    onFormat(action)
                } label: {
                    Image(systemName: action.systemImage)
                }
                .help(action.title(language: language))
            }

            Button(action: onShowTableEditor) {
                Image(systemName: "tablecells")
            }
            .help(language == AppLanguage.english ? "Visual Table Editor (⌥⌘M)" : "可视化表格编辑 (⌥⌘M)")

            Button(action: onShowCommandPalette) {
                Label(language == AppLanguage.english ? "Commands" : "命令面板", systemImage: "command")
            }
            .help(language == AppLanguage.english ? "Command Palette (⇧⌘P)" : "命令面板 (⇧⌘P)")

            Button(action: onShowGeminiAssistant) {
                Label("Gemini", systemImage: "sparkles")
            }
            .help(language == AppLanguage.english ? "Gemini AI Assistant (⇧⌘G)" : "Gemini AI 助手 (⇧⌘G)")

            Button(action: onImportTxt) {
                Label(language == AppLanguage.english ? "Import TXT" : "导入 TXT", systemImage: "doc.badge.arrow.up")
            }
            .help(language == AppLanguage.english ? "Convert TXT to Markdown (⇧⌘I)" : "从 TXT 转换并打开 (⇧⌘I)")

            Spacer()

            InterfaceStyleSwitchButton()

            Button {
                scrollSyncEnabled.toggle()
            } label: {
                Image(systemName: scrollSyncEnabled ? "arrow.up.arrow.down.circle.fill" : "arrow.up.arrow.down.circle")
                    .foregroundStyle(scrollSyncEnabled ? Color.accentColor : .secondary)
            }
            .help(language == AppLanguage.english ? "Toggle Scroll Sync" : "开启或关闭双栏同步滚动")

            Menu {
                ForEach(AppThemePreset.allCases) { preset in
                    Button(preset.title(language: language)) {
                        AppThemePreset.apply(preset)
                    }
                }
            } label: {
                Image(systemName: "paintpalette")
            }
            .help(language == AppLanguage.english ? "Theme Preset" : "切换主题预设")

            Button(action: onEnterFocusMode) {
                Image(systemName: "arrow.up.left.and.arrow.down.right")
            }
            .help(language == AppLanguage.english ? "Focus Mode" : "专注模式")

            Button(action: onFrontMatter) {
                Label("Front Matter", systemImage: "list.bullet.rectangle")
            }

            Menu {
                Button(language == AppLanguage.english ? "Export HTML…" : "导出 HTML…", action: onExportHTML)
                Button(language == AppLanguage.english ? "Export PDF…" : "导出 PDF…", action: onExportPDF)
            } label: {
                Label(language == AppLanguage.english ? "Export" : "导出", systemImage: "square.and.arrow.up")
            }

            Picker(language == AppLanguage.english ? "Pane" : "面板", selection: $paneMode) {
                ForEach(EditorPaneMode.allCases) { mode in
                    Label(mode.title(language: language), systemImage: mode.systemImage).tag(mode)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 210)
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(.bar)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("markdown.toolbar")
    }
}

struct InterfaceStyleSwitchButton: View {
    @AppStorage(AppSettings.Keys.interfaceStyle)
    private var interfaceStyle = AppSettings.defaultInterfaceStyle
    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage

    var body: some View {
        let isFunctional = interfaceStyle == AppSettings.InterfaceStyle.functional
        let title = AppText.text(isFunctional ? .simpleMode : .functionalMode, language: language)

        Button {
            interfaceStyle = isFunctional ? AppSettings.InterfaceStyle.simple : AppSettings.InterfaceStyle.functional
        } label: {
            Label(title, systemImage: isFunctional ? "rectangle.split.2x1" : "sidebar.left")
        }
        .labelStyle(.titleAndIcon)
        .buttonStyle(.bordered)
        .fixedSize()
        .layoutPriority(1)
        .help(title)
        .accessibilityIdentifier("markdown.interfaceStyleSwitch")
    }
}

private struct MarkdownWelcomeCard: View {
    let onChooseTemplate: (MarkdownDocumentTemplate) -> Void
    let onImportTxt: () -> Void
    let onDismiss: () -> Void

    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 42))
                .foregroundStyle(.tint)
            Text(language == AppLanguage.english ? "Start writing" : "开始写作")
                .font(.title.bold())
            Text(language == AppLanguage.english
                 ? "Choose a template or dismiss this card to begin with a blank document."
                 : "选择模板，或关闭此卡片从空白文档开始。")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .frame(maxWidth: 380)
            HStack(spacing: 10) {
                ForEach([MarkdownDocumentTemplate.note, .meeting, .article, .readme]) { template in
                    Button(template.title(language: language)) {
                        onChooseTemplate(template)
                    }
                }
            }
            HStack(spacing: 16) {
                Button(language == AppLanguage.english ? "Import TXT…" : "从 TXT 转换…") {
                    onImportTxt()
                }
                .buttonStyle(.bordered)

                Button(language == AppLanguage.english ? "Blank document" : "空白文档") {
                    onDismiss()
                }
                .buttonStyle(.link)
            }
        }
        .padding(28)
        .background(.ultraThickMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay {
            RoundedRectangle(cornerRadius: 18)
                .stroke(.primary.opacity(0.12))
        }
        .shadow(radius: 24, y: 10)
        .accessibilityIdentifier("markdown.welcome")
    }
}

struct MarkdownOutlineSidebar: View {
    let text: String
    let onSelect: (NSRange) -> Void

    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage

    var body: some View {
        let items = MarkdownTextUtilities.outline(in: text)
        VStack(alignment: .leading, spacing: 8) {
            Label(language == AppLanguage.english ? "Outline" : "文档大纲", systemImage: "list.bullet.indent")
                .font(.headline)
                .padding(.horizontal, 12)
                .padding(.top, 12)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    if items.isEmpty {
                        Text(language == AppLanguage.english ? "Add headings to build an outline." : "添加标题后会自动生成大纲。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .padding(12)
                    }
                    ForEach(items) { item in
                        Button {
                            onSelect(item.range)
                        } label: {
                            Text(item.title)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.leading, CGFloat(max(item.level - 1, 0)) * 12)
                                .padding(.vertical, 5)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 8)
            }
        }
        .background(.regularMaterial)
        .accessibilityIdentifier("markdown.outline")
    }
}

struct EditorStatusBar: View {
    let text: String
    let status: EditorStatus

    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage

    var body: some View {
        let statistics = MarkdownTextUtilities.statistics(for: text)
        HStack(spacing: 14) {
            Text(language == AppLanguage.english
                 ? "Ln \(status.line), Col \(status.column)"
                 : "第 \(status.line) 行，第 \(status.column) 列")
            if status.selectedLength > 0 {
                Text(language == AppLanguage.english
                     ? "\(status.selectedLength) selected"
                     : "已选 \(status.selectedLength) 字符")
            }
            Spacer()
            Text(language == AppLanguage.english
                 ? "\(statistics.words) words · \(statistics.characters) characters · \(statistics.readingMinutes) min read"
                 : "\(statistics.words) 字词 · \(statistics.characters) 字符 · 约 \(statistics.readingMinutes) 分钟")
        }
        .font(.caption.monospacedDigit())
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(.bar)
        .accessibilityIdentifier("markdown.status")
    }
}

struct FrontMatterEditorSheet: View {
    @Binding var markdown: String
    @Environment(\.dismiss) private var dismiss
    @State private var fields = FrontMatterFields()
    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Front Matter").font(.title2.bold())
            Form {
                TextField(language == AppLanguage.english ? "Title" : "标题", text: $fields.title)
                TextField(language == AppLanguage.english ? "Tags" : "标签", text: $fields.tags)
                TextField(language == AppLanguage.english ? "Date" : "日期", text: $fields.date)
                Toggle(language == AppLanguage.english ? "Draft" : "草稿", isOn: $fields.draft)
                TextField(language == AppLanguage.english ? "Additional YAML" : "其他 YAML", text: $fields.extra, axis: .vertical)
                    .lineLimit(3...8)
            }
            HStack {
                Spacer()
                Button(language == AppLanguage.english ? "Cancel" : "取消") { dismiss() }
                Button(language == AppLanguage.english ? "Apply" : "应用") {
                    markdown = MarkdownTextUtilities.applyingFrontMatter(fields, to: markdown)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(22)
        .frame(width: 480)
        .onAppear {
            fields = MarkdownTextUtilities.frontMatter(from: markdown)
            if fields.date.isEmpty {
                fields.date = String(ISO8601DateFormatter().string(from: Date()).prefix(10))
            }
        }
    }
}

struct EditorPreviewSplitView: NSViewRepresentable {
    @Binding var text: String
    @Binding var formattingAction: MarkdownFormattingAction?
    @Binding var editorStatus: EditorStatus
    @Binding var navigationRequest: EditorNavigationRequest?
    @Binding var paneMode: EditorPaneMode
    let baseURL: URL?
    let preferences: AppAppearancePreferences
    let selectionHighlightEnabled: Bool
    var scrollSyncEnabled: Bool = true
    let typewriterScrolling: Bool
    var documentName: String? = nil
    var imageAssetFolderMode: String = AppSettings.defaultImageAssetFolderMode
    var compressPastedImages: Bool = AppSettings.defaultCompressPastedImages
    var workspaceLinkTargets: [String] = []
    let autosaveName: String
    var onWikiLinkClick: ((String) -> Void)? = nil

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSSplitView {
        let splitView = WideDividerSplitView()
        splitView.isVertical = true
        splitView.dividerStyle = .thin
        splitView.delegate = context.coordinator
        splitView.autosaveName = autosaveName

        let editorHostView = MarkdownEditorHostView()
        editorHostView.autoresizingMask = [.width, .height]
        let editorView = editorHostView.editorView
        editorView.onTextChange = { newText in
            context.coordinator.editorTextDidChange(newText)
        }
        editorView.onSelectionChange = { range in
            context.coordinator.selectionDidChange(from: .editor, range: range)
        }
        editorView.onVisibleLineChange = { line in
            context.coordinator.editorVisibleLineDidChange(line)
        }
        editorView.update(
            text: text,
            preferences: preferences,
            typewriterScrolling: typewriterScrolling,
            baseURL: baseURL,
            documentName: documentName,
            imageAssetFolderMode: imageAssetFolderMode,
            compressPastedImages: compressPastedImages,
            workspaceLinkTargets: workspaceLinkTargets
        )

        let previewView = MarkdownPreviewScrollView()
        previewView.autoresizingMask = [.width, .height]
        previewView.onSelectionChange = { range in
            context.coordinator.selectionDidChange(from: .preview, range: range)
        }
        previewView.onTaskToggle = { index, checked in
            context.coordinator.toggleTask(index: index, checked: checked)
        }
        previewView.onScrollLineChange = { line in
            context.coordinator.previewVisibleLineDidChange(line)
        }
        previewView.onWikiLinkClick = { target in
            context.coordinator.wikiLinkClicked(target)
        }
        previewView.update(
            markdown: text,
            baseURL: baseURL,
            preferences: preferences
        )

        splitView.addArrangedSubview(editorHostView)
        splitView.addArrangedSubview(previewView)

        context.coordinator.editorView = editorView
        context.coordinator.previewView = previewView

        DispatchQueue.main.async {
            context.coordinator.applyPaneMode(to: splitView)
        }

        return splitView
    }

    func updateNSView(_ splitView: NSSplitView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.editorView?.update(
            text: text,
            preferences: preferences,
            typewriterScrolling: typewriterScrolling,
            baseURL: baseURL,
            documentName: documentName,
            imageAssetFolderMode: imageAssetFolderMode,
            compressPastedImages: compressPastedImages,
            workspaceLinkTargets: workspaceLinkTargets
        )
        context.coordinator.previewView?.update(
            markdown: text,
            baseURL: baseURL,
            preferences: preferences
        )

        if let formattingAction,
           context.coordinator.consumeFormattingActionIfNeeded(formattingAction) {
            context.coordinator.editorView?.applyFormatting(formattingAction)
            DispatchQueue.main.async {
                self.formattingAction = nil
            }
        } else if formattingAction == nil {
            context.coordinator.resetConsumedFormattingAction()
        }

        context.coordinator.applySelectionHighlightSetting()
        context.coordinator.applyPaneMode(to: splitView)
        if let navigationRequest,
           context.coordinator.consumeNavigationRequestIfNeeded(navigationRequest) {
            context.coordinator.editorView?.reveal(navigationRequest.range)
            DispatchQueue.main.async {
                self.navigationRequest = nil
            }
        } else if navigationRequest == nil {
            context.coordinator.resetConsumedNavigationRequest()
        }
    }

    final class Coordinator: NSObject, NSSplitViewDelegate {
        var parent: EditorPreviewSplitView
        weak var editorView: MarkdownEditorScrollView?
        weak var previewView: MarkdownPreviewScrollView?

        private var preferredEditorWidth: CGFloat = SplitLayout.defaultEditorWidth
        private var appliedPaneMode: EditorPaneMode?
        private var lastSelectionSource: SelectionSource?
        private var lastSelectionRange: NSRange?
        private var consumedFormattingAction: MarkdownFormattingAction?
        private var consumedNavigationID: UUID?

        init(parent: EditorPreviewSplitView) {
            self.parent = parent
        }

        func editorTextDidChange(_ newText: String) {
            if parent.text != newText {
                parent.text = newText
            }
        }

        func toggleTask(index: Int, checked: Bool) {
            let updated = MarkdownTextUtilities.toggleTask(at: index, in: parent.text, checked: checked)
            if updated != parent.text { parent.text = updated }
        }

        func editorVisibleLineDidChange(_ line: Double) {
            guard parent.scrollSyncEnabled, parent.paneMode == .split else { return }
            previewView?.scrollToSourceLine(line)
        }

        func previewVisibleLineDidChange(_ line: Double) {
            guard parent.scrollSyncEnabled, parent.paneMode == .split else { return }
            editorView?.scrollToLine(line)
        }

        func wikiLinkClicked(_ target: String) {
            parent.onWikiLinkClick?(target)
        }

        func selectionDidChange(from source: SelectionSource, range: NSRange) {
            if source == .editor {
                let position = MarkdownTextUtilities.lineAndColumn(in: parent.text, location: range.location)
                let nextStatus = EditorStatus(
                    line: position.line,
                    column: position.column,
                    selectedLength: range.length,
                    cursorLocation: range.location
                )
                if parent.editorStatus != nextStatus {
                    parent.editorStatus = nextStatus
                }
            }
            guard range.length > 0 else {
                lastSelectionSource = nil
                lastSelectionRange = nil
                clearSelectionHighlights()
                return
            }

            lastSelectionSource = source
            lastSelectionRange = range
            applySelectionHighlight(source: source, range: range)
        }

        func applySelectionHighlightSetting() {
            guard parent.selectionHighlightEnabled,
                  let lastSelectionSource,
                  let lastSelectionRange
            else {
                clearSelectionHighlights()
                return
            }

            applySelectionHighlight(source: lastSelectionSource, range: lastSelectionRange)
        }

        func consumeFormattingActionIfNeeded(_ action: MarkdownFormattingAction) -> Bool {
            guard consumedFormattingAction != action else { return false }
            consumedFormattingAction = action
            return true
        }

        func resetConsumedFormattingAction() {
            consumedFormattingAction = nil
        }

        func consumeNavigationRequestIfNeeded(_ request: EditorNavigationRequest) -> Bool {
            guard consumedNavigationID != request.id else { return false }
            consumedNavigationID = request.id
            return true
        }

        func resetConsumedNavigationRequest() {
            consumedNavigationID = nil
        }

        func applyPaneMode(to splitView: NSSplitView) {
            guard splitView.arrangedSubviews.count == 2 else { return }
            let editor = splitView.arrangedSubviews[0]
            let preview = splitView.arrangedSubviews[1]

            if appliedPaneMode == parent.paneMode {
                if parent.paneMode == .split,
                   (editor.frame.width < SplitLayout.minEditorWidth || preview.frame.width < SplitLayout.minPreviewWidth) {
                    restoreSplitPositionIfNeeded(to: splitView)
                }
                return
            }

            capturePreferredEditorWidth(from: splitView)

            switch parent.paneMode {
            case .split:
                editor.isHidden = false
                preview.isHidden = false
            case .editor:
                editor.isHidden = false
                preview.isHidden = true
            case .preview:
                editor.isHidden = true
                preview.isHidden = false
            }

            appliedPaneMode = parent.paneMode
            splitView.adjustSubviews()

            guard parent.paneMode == .split else { return }
            restoreSplitPositionIfNeeded(to: splitView)

            // NSSplitView may finish expanding a previously hidden arranged
            // subview on the next layout pass. Restore once more afterwards so
            // a solo-pane transition cannot leave the divider at 0/full width.
            DispatchQueue.main.async { [weak splitView, weak self] in
                guard let splitView, let self, self.parent.paneMode == .split else { return }
                self.restoreSplitPositionIfNeeded(to: splitView)
            }
        }

        private func restoreSplitPositionIfNeeded(to splitView: NSSplitView) {
            guard splitView.arrangedSubviews.count == 2 else { return }
            let availableWidth = splitView.bounds.width - splitView.dividerThickness
            guard availableWidth >= SplitLayout.minEditorWidth + SplitLayout.minPreviewWidth else {
                return
            }

            let restoredWidth = clampedEditorWidth(
                preferredEditorWidth,
                availableWidth: availableWidth
            )
            splitView.setPosition(restoredWidth, ofDividerAt: 0)
            preferredEditorWidth = restoredWidth
        }

        private func capturePreferredEditorWidth(from splitView: NSSplitView) {
            guard
                splitView.arrangedSubviews.count == 2,
                !splitView.arrangedSubviews[0].isHidden,
                !splitView.arrangedSubviews[1].isHidden
            else { return }

            let editorWidth = splitView.arrangedSubviews[0].frame.width
            let previewWidth = splitView.arrangedSubviews[1].frame.width
            guard
                editorWidth >= SplitLayout.minEditorWidth,
                previewWidth >= SplitLayout.minPreviewWidth
            else { return }

            preferredEditorWidth = editorWidth
        }

        func splitViewDidResizeSubviews(_ notification: Notification) {
            guard
                let splitView = notification.object as? NSSplitView,
                splitView.arrangedSubviews.count == 2
            else {
                return
            }

            guard parent.paneMode == .split else { return }
            capturePreferredEditorWidth(from: splitView)
        }

        func splitView(
            _ splitView: NSSplitView,
            constrainSplitPosition proposedPosition: CGFloat,
            ofSubviewAt dividerIndex: Int
        ) -> CGFloat {
            guard parent.paneMode == .split else { return proposedPosition }
            let availableWidth = splitView.bounds.width - splitView.dividerThickness
            return clampedEditorWidth(proposedPosition, availableWidth: availableWidth)
        }

        func splitView(
            _ splitView: NSSplitView,
            effectiveRect proposedEffectiveRect: NSRect,
            forDrawnRect drawnRect: NSRect,
            ofDividerAt dividerIndex: Int
        ) -> NSRect {
            let extraWidth = max(SplitLayout.dividerHitWidth - drawnRect.width, 0)
            return drawnRect.insetBy(dx: -(extraWidth / 2), dy: 0)
        }

        private func clampedEditorWidth(
            _ proposedWidth: CGFloat,
            availableWidth: CGFloat
        ) -> CGFloat {
            let maxEditorWidth = max(
                SplitLayout.minEditorWidth,
                availableWidth - SplitLayout.minPreviewWidth
            )

            return min(max(proposedWidth, SplitLayout.minEditorWidth), maxEditorWidth)
        }

        private func applySelectionHighlight(source: SelectionSource, range: NSRange) {
            guard parent.selectionHighlightEnabled else {
                clearSelectionHighlights()
                return
            }

            switch source {
            case .editor:
                editorView?.clearTemporaryHighlight()
                let previewRange = MarkdownSelectionMapper.previewRange(
                    forMarkdown: parent.text,
                    selectedRange: range,
                    previewText: previewView?.plainText ?? ""
                )
                previewView?.applyTemporaryHighlight(previewRange)
            case .preview:
                previewView?.clearTemporaryHighlight()
                let editorRange = MarkdownSelectionMapper.markdownRange(
                    forMarkdown: parent.text,
                    previewText: previewView?.plainText ?? "",
                    selectedRange: range
                )
                editorView?.applyTemporaryHighlight(editorRange)
            }
        }

        private func clearSelectionHighlights() {
            editorView?.clearTemporaryHighlight()
            previewView?.clearTemporaryHighlight()
        }
    }
}

enum SelectionSource {
    case editor
    case preview
}

private final class WideDividerSplitView: NSSplitView {
    override var dividerThickness: CGFloat {
        SplitLayout.dividerVisualWidth
    }

    override func drawDivider(in rect: NSRect) {
        NSColor.clear.setFill()
        rect.fill()

        let trackHeight = max(rect.height - 44, 64)
        let trackRect = NSRect(
            x: rect.midX - 5,
            y: rect.midY - (trackHeight / 2),
            width: 10,
            height: trackHeight
        )
        let lineRect = NSRect(
            x: rect.midX - 1,
            y: rect.midY - (trackHeight / 2),
            width: 2,
            height: trackHeight
        )

        NSColor.labelColor.withAlphaComponent(0.05).setFill()
        NSBezierPath(roundedRect: trackRect, xRadius: 5, yRadius: 5).fill()

        NSColor.separatorColor.withAlphaComponent(0.92).setFill()
        NSBezierPath(roundedRect: lineRect, xRadius: 1, yRadius: 1).fill()
    }

}

private struct DefaultWindowSizeApplier: NSViewRepresentable {
    let width: Double
    let height: Double
    let minWidth: Double
    let minHeight: Double

    func makeNSView(context: Context) -> WindowSizeObserverView {
        let view = WindowSizeObserverView()
        view.desiredContentSize = NSSize(width: width, height: height)
        view.minimumContentSize = NSSize(width: minWidth, height: minHeight)
        return view
    }

    func updateNSView(_ nsView: WindowSizeObserverView, context: Context) {
        nsView.desiredContentSize = NSSize(width: width, height: height)
        nsView.minimumContentSize = NSSize(width: minWidth, height: minHeight)
        nsView.applyWindowConstraints()
    }
}

private final class WindowSizeObserverView: NSView {
    var desiredContentSize: NSSize = .zero
    var minimumContentSize: NSSize = NSSize(
        width: SplitLayout.minWindowWidth,
        height: SplitLayout.minWindowHeight
    )

    private weak var appliedWindow: NSWindow?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            self?.applyDefaultWindowSizeIfNeeded()
        }
    }

    func applyWindowConstraints() {
        guard let window else { return }
        window.contentMinSize = minimumContentSize
    }

    private func applyDefaultWindowSizeIfNeeded() {
        guard let window else { return }
        applyWindowConstraints()
        guard appliedWindow !== window else { return }

        let targetSize = NSSize(
            width: max(desiredContentSize.width, minimumContentSize.width),
            height: max(desiredContentSize.height, minimumContentSize.height)
        )

        window.setContentSize(targetSize)
        appliedWindow = window
    }
}
