import SwiftUI
import AppKit
import Combine
import Darwin

enum FunctionalWorkspaceLayout {
    static let compactSidebarWidth: CGFloat = 232
    static let expandedSidebarWidth: CGFloat = 320
    static let compactRibbonHeight: CGFloat = 132
    static let expandedRibbonHeight: CGFloat = 154
    static let minWindowWidth: CGFloat = 1040
    static let minWindowHeight: CGFloat = 640

    static func sidebarWidth(for availableWidth: CGFloat) -> CGFloat {
        let proposedWidth = availableWidth * 0.18
        return min(
            max(proposedWidth, compactSidebarWidth),
            expandedSidebarWidth
        )
    }

    static func ribbonHeight(for availableWidth: CGFloat) -> CGFloat {
        isExpanded(for: availableWidth) ? expandedRibbonHeight : compactRibbonHeight
    }

    static func isExpanded(for availableWidth: CGFloat) -> Bool {
        availableWidth >= 1480
    }
}

struct FunctionalWorkspaceView: View {
    @Binding var documentText: String
    @Binding var lastConfiguredFileURL: URL?

    let fileURL: URL?
    let baseURL: URL?
    let preferences: AppAppearancePreferences
    let selectionHighlightEnabled: Bool

    @StateObject private var fileController = WorkspaceFileController()
    @State private var pendingFormattingAction: MarkdownFormattingAction?
    @State private var editorText = ""
    @State private var isConfigured = false
    @State private var editorStatus = EditorStatus.initial
    @State private var navigationRequest: EditorNavigationRequest?
    @State private var showsFrontMatter = false
    @State private var showsTableEditor = false
    @State private var geminiAssistantRequest: GeminiAssistantRequest?
    @State private var commandPaletteMode: CommandPaletteMode?
    @State private var txtImportDraft: TxtImportDraft?
    @AppStorage(AppSettings.Keys.appLanguage)
    private var appLanguage = AppSettings.defaultAppLanguage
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

    var body: some View {
        ZStack {
            FrostedGlassWorkspaceBackground()

            GeometryReader { proxy in
                let isExpanded = FunctionalWorkspaceLayout.isExpanded(for: proxy.size.width)
                let sidebarWidth = FunctionalWorkspaceLayout.sidebarWidth(for: proxy.size.width)

                VStack(spacing: 0) {
                    FunctionalFormattingRibbon(
                        isExpanded: isExpanded,
                        onAction: { action in pendingFormattingAction = action },
                        onShowCommandPalette: { commandPaletteMode = .commands },
                        onShowTableEditor: { showsTableEditor = true },
                        onShowGeminiAssistant: { geminiAssistantRequest = GeminiAssistantRequest() }
                    )
                    .frame(height: FunctionalWorkspaceLayout.ribbonHeight(for: proxy.size.width))

                    HStack(spacing: 0) {
                        FileManagementSidebar(
                            controller: fileController,
                            isExpanded: isExpanded,
                            onSelect: selectFile,
                            onRename: renameFile,
                            onDelete: deleteFile,
                            onCreateDocument: { template in createDocument(template, in: nil) },
                            onCreateDocumentInFolder: { folderURL in createDocument(.blank, in: folderURL) },
                            onImportTxt: { startTxtImport() },
                            onMoveFile: moveFile,
                            onChooseFolder: chooseFolder,
                            onRefresh: refreshFiles,
                            outline: MarkdownTextUtilities.outline(in: editorText),
                            backlinks: fileController.backlinks(for: fileController.activeURL),
                            onNavigate: { range in
                                navigationRequest = EditorNavigationRequest(range: range)
                                if paneModeBinding.wrappedValue == .preview {
                                    paneModeBinding.wrappedValue = .split
                                }
                            },
                            onOpenBacklink: openBacklink
                        )
                        .frame(
                            width: sidebarWidth,
                            alignment: .leading
                        )
                        .layoutPriority(1)

                        VStack(spacing: 0) {
                            if !fileController.openTabURLs.isEmpty {
                                WorkspaceTabBar(
                                    controller: fileController,
                                    onSelectURL: { url in
                                        selectFile(WorkspaceFileItem(url: url, rootURL: fileController.workspaceDirectoryURL))
                                    },
                                    onCloseURL: closeTab
                                )
                            }

                            EditorPreviewSplitView(
                                text: $editorText,
                                formattingAction: $pendingFormattingAction,
                                editorStatus: $editorStatus,
                                navigationRequest: $navigationRequest,
                                paneMode: paneModeBinding,
                                baseURL: activeBaseURL,
                                preferences: preferences,
                                selectionHighlightEnabled: selectionHighlightEnabled,
                                scrollSyncEnabled: scrollSyncEnabled,
                                typewriterScrolling: typewriterScrollingEnabled,
                                documentName: fileController.activeURL?.deletingPathExtension().lastPathComponent,
                                imageAssetFolderMode: imageAssetFolderMode,
                                compressPastedImages: compressPastedImages,
                                workspaceLinkTargets: fileController.workspaceLinkTargets,
                                autosaveName: "FunctionalEditorPreviewSplitView",
                                onWikiLinkClick: openWikiLink
                            )
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(.white.opacity(0.20), lineWidth: 1)
                        }
                        .shadow(color: .black.opacity(0.18), radius: 18, x: 0, y: 10)
                        .padding(isExpanded ? 16 : 12)
                        .layoutPriority(2)
                    }

                    EditorStatusBar(text: editorText, status: editorStatus)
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
        .frame(
            minWidth: FunctionalWorkspaceLayout.minWindowWidth,
            minHeight: FunctionalWorkspaceLayout.minWindowHeight
        )
        .onAppear {
            let initialText = configureWorkspace(for: fileURL)
            editorText = initialText
            if fileController.activeURL == fileURL?.standardizedFileURL, documentText != initialText {
                documentText = initialText
            }
            isConfigured = true
        }
        .onChange(of: fileURL) { _, newValue in
            editorText = configureWorkspace(for: newValue)
        }
        .onChange(of: editorText) { _, newText in
            guard isConfigured else { return }
            fileController.recordActiveText(newText)
            if fileController.activeURL == fileURL?.standardizedFileURL,
               documentText != newText {
                documentText = newText
            }
        }
        .onChange(of: documentText) { _, newText in
            guard isConfigured,
                  fileController.activeURL == fileURL?.standardizedFileURL,
                  editorText != newText
            else { return }
            editorText = newText
        }
        .onChange(of: fileController.externalUpdate?.id) { _, _ in
            guard let update = fileController.externalUpdate,
                  update.url == fileController.activeURL,
                  editorText != update.text
            else { return }
            editorText = update.text
            if update.url == fileURL?.standardizedFileURL {
                documentText = update.text
            }
        }
        .onDisappear { fileController.flushAllAutosaves() }
        .sheet(isPresented: $showsFrontMatter) {
            FrontMatterEditorSheet(markdown: $editorText)
        }
        .sheet(isPresented: $showsTableEditor) {
            MarkdownTableEditorSheet(markdown: $editorText, cursorLocation: editorStatus.cursorLocation)
        }
        .sheet(item: $geminiAssistantRequest) { request in
            GeminiAssistantSheet(
                markdown: $editorText,
                editorStatus: editorStatus,
                baseURL: activeBaseURL,
                documentName: (fileController.activeURL ?? fileURL)?.deletingPathExtension().lastPathComponent,
                imageAssetFolderMode: imageAssetFolderMode,
                initialTab: request.initialTab,
                initialAction: request.initialAction,
                onApplyResult: { _, insertedRange in
                    navigationRequest = EditorNavigationRequest(range: insertedRange)
                    if paneModeBinding.wrappedValue == .preview {
                        paneModeBinding.wrappedValue = .split
                    }
                }
            )
        }
        .sheet(item: $txtImportDraft) { draft in
            TxtImportSheet(
                draft: draft,
                workspaceDirectoryURL: fileController.workspaceDirectoryURL,
                onSaveToWorkspace: { filename, markdown in
                    fileController.importMarkdownDocument(
                        suggestedFilename: filename,
                        content: markdown,
                        currentText: editorText
                    ) { loadedText in
                        editorText = loadedText
                    }
                },
                onSavedExternalURL: { savedURL in
                    fileController.openFileIfInsideWorkspace(
                        savedURL,
                        currentText: editorText
                    ) { loadedText in
                        editorText = loadedText
                    }
                }
            )
        }
        .focusedValue(\.editorCommandActions, commandActions)
        .background {
            SaveShortcutHandler {
                saveActiveDocument()
            }
            .frame(width: 0, height: 0)
        }
    }

    private var activeBaseURL: URL? {
        fileController.activeURL?.deletingLastPathComponent() ?? baseURL
    }

    private func configureWorkspace(for url: URL?) -> String {
        let fileURL = url?.standardizedFileURL
        let text = fileController.configure(
            openedFileURL: fileURL,
            currentText: documentText,
            restoreRecoveryDraft: fileURL != lastConfiguredFileURL
        )
        lastConfiguredFileURL = fileURL
        return text
    }

    private func selectFile(_ item: WorkspaceFileItem) {
        fileController.select(item, currentText: editorText) { loadedText in
            editorText = loadedText
        }
    }

    private func closeTab(_ url: URL) {
        fileController.closeTab(url, currentText: editorText) { nextText in
            editorText = nextText
        }
    }

    private func moveFile(path: String, toDirectory directoryURL: URL) {
        fileController.moveFile(atPath: path, toDirectory: directoryURL, currentText: editorText) { updatedText in
            editorText = updatedText
        }
    }

    private func openWikiLink(_ target: String) {
        fileController.openWikiLink(target: target, currentText: editorText) { loadedText in
            editorText = loadedText
        }
    }

    private func openBacklink(_ backlink: WorkspaceBacklink) {
        let item = WorkspaceFileItem(url: backlink.sourceURL, rootURL: fileController.workspaceDirectoryURL)
        if fileController.activeURL != item.url {
            selectFile(item)
        }
        DispatchQueue.main.async {
            navigationRequest = EditorNavigationRequest(range: backlink.range)
            if paneModeBinding.wrappedValue == .preview {
                paneModeBinding.wrappedValue = .split
            }
        }
    }

    private func renameFile(_ item: WorkspaceFileItem) {
        fileController.rename(item, currentText: editorText) { loadedText in
            editorText = loadedText
        }
    }

    private func deleteFile(_ item: WorkspaceFileItem) {
        fileController.delete(item, currentText: editorText) { loadedText in
            editorText = loadedText
        }
    }

    private func createDocument(_ template: MarkdownDocumentTemplate, in directoryURL: URL?) {
        fileController.createMarkdownDocument(
            currentText: editorText,
            template: template,
            in: directoryURL
        ) { newText in
            editorText = newText
        }
    }

    private func formatTableInEditor() {
        if let result = MarkdownTableUtilities.formatTable(at: editorStatus.cursorLocation, in: editorText) {
            editorText = result.updatedMarkdown
            navigationRequest = EditorNavigationRequest(range: result.range)
        }
    }

    private func refreshFiles() {
        fileController.refreshFiles()
    }

    private func chooseFolder() {
        fileController.chooseWorkspaceFolder(currentText: editorText)
    }

    private func startTxtImport() {
        let initialDir = fileController.workspaceDirectoryURL ?? activeBaseURL
        if let draft = TxtImportService.pickTxtFile(initialDirectory: initialDir) {
            txtImportDraft = draft
        }
    }

    @discardableResult
    private func saveActiveDocument() -> Bool {
        guard let activeURL = fileController.activeURL else {
            return false
        }

        if fileController.saveActive(text: editorText) {
            if activeURL == fileURL?.standardizedFileURL {
                let targetDoc = NSDocumentController.shared.document(for: activeURL)
                    ?? NSDocumentController.shared.currentDocument
                targetDoc?.updateChangeCount(.changeCleared)
            }
            return true
        } else {
            return false
        }
    }

    private var paneModeBinding: Binding<EditorPaneMode> {
        Binding(
            get: { EditorPaneMode(rawValue: editorPaneMode) ?? .split },
            set: { editorPaneMode = $0.rawValue }
        )
    }

    private func buildPaletteItems() -> [CommandPaletteItem] {
        var items: [CommandPaletteItem] = []

        for file in fileController.files {
            items.append(CommandPaletteItem(
                id: "file-\(file.id)",
                title: file.displayName,
                subtitle: file.relativePath,
                category: .file,
                systemImage: fileController.activeURL == file.url ? "doc.text.fill" : "doc.text",
                shortcut: nil,
                keywords: file.relativePath,
                action: { selectFile(file) }
            ))
        }

        for heading in MarkdownTextUtilities.outline(in: editorText) {
            items.append(CommandPaletteItem(
                id: "heading-\(heading.id)",
                title: String(repeating: "#", count: heading.level) + " " + heading.title,
                subtitle: appLanguage == AppLanguage.english ? "Jump to heading" : "跳转到标题",
                category: .heading,
                systemImage: "number",
                shortcut: nil,
                keywords: heading.title,
                action: {
                    navigationRequest = EditorNavigationRequest(range: heading.range)
                    if paneModeBinding.wrappedValue == .preview {
                        paneModeBinding.wrappedValue = .split
                    }
                }
            ))
        }

        items.append(CommandPaletteItem(
            id: "file-import-txt",
            title: appLanguage == AppLanguage.english ? "Import TXT to Markdown…" : "从 TXT 转换并打开…",
            subtitle: appLanguage == AppLanguage.english
                ? "Convert a plain text (.txt) file offline and open as Markdown"
                : "纯离线将 .txt 转换为 Markdown 文档并打开",
            category: .file,
            systemImage: "doc.badge.arrow.up",
            shortcut: "⇧⌘I",
            keywords: "txt text import convert markdown 文本 导入 转换",
            action: { startTxtImport() }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-assistant",
            title: appLanguage == AppLanguage.english ? "Gemini AI Assistant" : "Gemini AI 写作助手",
            subtitle: appLanguage == AppLanguage.english ? "Write, polish, translate, or generate diagrams & images" : "流式写作、润色、翻译、生成 Mermaid 图表与配图",
            category: .ai,
            systemImage: "sparkles",
            shortcut: "⇧⌘G",
            keywords: "gemini ai assistant write polish summarize translate 写作 助手 润色 翻译",
            action: { geminiAssistantRequest = GeminiAssistantRequest() }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-polish",
            title: appLanguage == AppLanguage.english ? "Gemini: Polish Text" : "Gemini：润色优化文本",
            subtitle: appLanguage == AppLanguage.english ? "Improve clarity and flow of selection or document" : "优化选区或全文表达与流畅度",
            category: .ai,
            systemImage: "wand.and.stars",
            shortcut: nil,
            keywords: "gemini ai polish rewrite improve 润色 改写 优化",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .write, initialAction: .polish) }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-summarize",
            title: appLanguage == AppLanguage.english ? "Gemini: Summarize" : "Gemini：生成摘要",
            subtitle: appLanguage == AppLanguage.english ? "Create a concise Markdown summary" : "提炼当前内容的 Markdown 核心摘要",
            category: .ai,
            systemImage: "text.quote",
            shortcut: nil,
            keywords: "gemini ai summarize summary tldr 摘要 总结",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .write, initialAction: .summarize) }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-translate",
            title: appLanguage == AppLanguage.english ? "Gemini: Translate (EN ↔ 中文)" : "Gemini：中英互译",
            subtitle: appLanguage == AppLanguage.english ? "Translate while preserving Markdown formatting" : "保留 Markdown 语法进行中英互译",
            category: .ai,
            systemImage: "globe",
            shortcut: nil,
            keywords: "gemini ai translate chinese english 翻译 中英",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .write, initialAction: .translate) }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-mermaid",
            title: appLanguage == AppLanguage.english ? "Gemini: Generate Mermaid Diagram" : "Gemini：生成 Mermaid 图表",
            subtitle: appLanguage == AppLanguage.english ? "Visualize concepts or workflows as a Mermaid block" : "将文本逻辑转为 Mermaid 流程图或时序图",
            category: .ai,
            systemImage: "point.3.connected.trianglepath.dotted",
            shortcut: nil,
            keywords: "gemini ai mermaid diagram flowchart chart 图表 流程图",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .write, initialAction: .mermaidDiagram) }
        ))

        items.append(CommandPaletteItem(
            id: "ai-gemini-illustrate",
            title: appLanguage == AppLanguage.english ? "Gemini: Generate Illustration (Nano Banana 2.1)" : "Gemini：AI 生成文档配图 (Nano Banana 2.1)",
            subtitle: appLanguage == AppLanguage.english ? "Generate an image and save to Assets/" : "生成插画并保存到 Assets/ 目录",
            category: .ai,
            systemImage: "photo.badge.plus",
            shortcut: nil,
            keywords: "gemini ai image illustration cover nano banana 配图 插画 生图",
            action: { geminiAssistantRequest = GeminiAssistantRequest(initialTab: .illustrate) }
        ))

        items.append(CommandPaletteItem(
            id: "table-visual",
            title: appLanguage == AppLanguage.english ? "Visual Table Editor" : "可视化表格编辑器",
            subtitle: appLanguage == AppLanguage.english ? "Insert or edit Markdown table at cursor" : "插入或编辑光标处的 Markdown 表格",
            category: .table,
            systemImage: "tablecells",
            shortcut: "⌥⌘M",
            keywords: "table grid edit align 表格 编辑",
            action: { showsTableEditor = true }
        ))

        items.append(CommandPaletteItem(
            id: "table-format",
            title: appLanguage == AppLanguage.english ? "Format Markdown Table" : "格式化当前表格",
            subtitle: appLanguage == AppLanguage.english ? "Align columns in current table" : "自动对齐当前表格列宽",
            category: .table,
            systemImage: "text.alignleft",
            shortcut: nil,
            keywords: "format align table 格式化 表格 对齐",
            action: formatTableInEditor
        ))

        for action in MarkdownFormattingAction.allCases {
            items.append(CommandPaletteItem(
                id: "format-\(action.rawValue)",
                title: action.title(language: appLanguage),
                subtitle: appLanguage == AppLanguage.english ? "Markdown formatting" : "Markdown 格式操作",
                category: .format,
                systemImage: action.systemImage,
                shortcut: nil,
                keywords: "\(action.rawValue) \(action.title(language: AppLanguage.english)) \(action.title(language: AppLanguage.chinese))",
                action: { pendingFormattingAction = action }
            ))
        }

        for mode in EditorPaneMode.allCases {
            items.append(CommandPaletteItem(
                id: "pane-\(mode.rawValue)",
                title: mode.title(language: appLanguage),
                subtitle: appLanguage == AppLanguage.english ? "Switch editor pane layout" : "切换编辑/预览布局",
                category: .view,
                systemImage: mode.systemImage,
                shortcut: nil,
                keywords: "pane view layout split editor preview 面板 布局",
                action: { paneModeBinding.wrappedValue = mode }
            ))
        }

        for preset in AppThemePreset.allCases {
            items.append(CommandPaletteItem(
                id: "theme-\(preset.rawValue)",
                title: (appLanguage == AppLanguage.english ? "Theme: " : "切换主题：") + preset.title(language: appLanguage),
                subtitle: preset.subtitle(language: appLanguage),
                category: .view,
                systemImage: preset.isDark ? "moon.stars" : "sun.max",
                shortcut: nil,
                keywords: "theme preset color style css \(preset.rawValue) \(preset.title(language: AppLanguage.english)) \(preset.title(language: AppLanguage.chinese)) 主题 配色",
                action: { AppThemePreset.apply(preset) }
            ))
        }

        items.append(CommandPaletteItem(
            id: "view-scroll-sync",
            title: appLanguage == AppLanguage.english
                ? (scrollSyncEnabled ? "Disable Scroll Sync" : "Enable Scroll Sync")
                : (scrollSyncEnabled ? "关闭双栏同步滚动" : "开启双栏同步滚动"),
            subtitle: appLanguage == AppLanguage.english ? "Toggle synchronized scrolling" : "切换编辑区与预览区同步滚动",
            category: .view,
            systemImage: "arrow.up.arrow.down",
            shortcut: nil,
            keywords: "scroll sync 同步 滚动",
            action: { scrollSyncEnabled.toggle() }
        ))

        items.append(CommandPaletteItem(
            id: "view-frontmatter",
            title: "Front Matter",
            subtitle: appLanguage == AppLanguage.english ? "Edit document YAML metadata" : "编辑文档 YAML 元数据",
            category: .format,
            systemImage: "list.bullet.rectangle",
            shortcut: "⇧⌘,",
            keywords: "front matter yaml metadata 元数据",
            action: { showsFrontMatter = true }
        ))

        items.append(CommandPaletteItem(
            id: "export-html",
            title: appLanguage == AppLanguage.english ? "Export HTML…" : "导出 HTML…",
            subtitle: "",
            category: .export,
            systemImage: "square.and.arrow.up",
            shortcut: "⌥⌘E",
            keywords: "export html 导出",
            action: { commandActions.exportHTML() }
        ))

        items.append(CommandPaletteItem(
            id: "export-pdf",
            title: appLanguage == AppLanguage.english ? "Export PDF…" : "导出 PDF…",
            subtitle: "",
            category: .export,
            systemImage: "doc.richtext",
            shortcut: "⌥⌘P",
            keywords: "export pdf 导出",
            action: { commandActions.exportPDF() }
        ))

        items.append(CommandPaletteItem(
            id: "export-copy-html",
            title: appLanguage == AppLanguage.english ? "Copy Rendered HTML" : "复制渲染后的 HTML",
            subtitle: "",
            category: .export,
            systemImage: "doc.on.doc",
            shortcut: "⌥⌘C",
            keywords: "copy html 复制",
            action: { commandActions.copyHTML() }
        ))

        return items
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
            formatTable: { formatTableInEditor() },
            exportHTML: {
                MarkdownExportService.exportHTML(
                    markdown: editorText,
                    suggestedURL: fileController.activeURL,
                    preferences: preferences
                )
            },
            exportPDF: {
                MarkdownExportService.exportPDF(
                    markdown: editorText,
                    baseURL: activeBaseURL,
                    suggestedURL: fileController.activeURL,
                    preferences: preferences
                )
            },
            printDocument: {
                MarkdownExportService.printDocument(
                    markdown: editorText,
                    baseURL: activeBaseURL,
                    preferences: preferences
                )
            },
            copyHTML: {
                MarkdownExportService.copyHTML(
                    markdown: editorText,
                    preferences: preferences
                )
            },
            importTxt: {
                startTxtImport()
            }
        )
    }
}

private struct SaveShortcutHandler: NSViewRepresentable {
    let onSave: () -> Bool

    func makeCoordinator() -> Coordinator {
        Coordinator(onSave: onSave)
    }

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        context.coordinator.view = view
        context.coordinator.installIfNeeded()
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        context.coordinator.view = nsView
        context.coordinator.onSave = onSave
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.removeMonitor()
    }

    final class Coordinator {
        weak var view: NSView?
        var onSave: () -> Bool

        private var monitor: Any?

        init(onSave: @escaping () -> Bool) {
            self.onSave = onSave
        }

        func installIfNeeded() {
            guard monitor == nil else { return }

            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                guard let self else { return event }
                guard event.window === self.view?.window else { return event }

                let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                let key = event.charactersIgnoringModifiers?.lowercased()
                guard key == "s", flags == .command else {
                    return event
                }

                return self.onSave() ? nil : event
            }
        }

        func removeMonitor() {
            if let monitor {
                NSEvent.removeMonitor(monitor)
            }
            monitor = nil
        }

        deinit {
            removeMonitor()
        }
    }
}

private struct FunctionalFormattingRibbon: View {
    private enum RibbonTab: String, CaseIterable, Identifiable {
        case home
        case insert
        case view

        var id: String { rawValue }

        var title: String {
            title(language: AppSettings.currentLanguage)
        }

        func title(language: String) -> String {
            switch self {
            case .home:
                return AppText.text(.home, language: language)
            case .insert:
                return AppText.text(.insert, language: language)
            case .view:
                return AppText.text(.view, language: language)
            }
        }
    }

    let isExpanded: Bool
    let onAction: (MarkdownFormattingAction) -> Void
    let onShowCommandPalette: () -> Void
    let onShowTableEditor: () -> Void
    let onShowGeminiAssistant: () -> Void

    @AppStorage(AppSettings.Keys.interfaceStyle)
    private var interfaceStyle = AppSettings.defaultInterfaceStyle
    @AppStorage(AppSettings.Keys.linkedSelectionHighlightEnabled)
    private var linkedSelectionHighlightEnabled = AppSettings.defaultLinkedSelectionHighlightEnabled
    @AppStorage(AppSettings.Keys.preservePreviewSoftBreaks)
    private var preservePreviewSoftBreaks = AppSettings.defaultPreservePreviewSoftBreaks
    @AppStorage(AppSettings.Keys.scrollSyncEnabled)
    private var scrollSyncEnabled = AppSettings.defaultScrollSyncEnabled
    @AppStorage(AppSettings.Keys.appLanguage)
    private var appLanguage = AppSettings.defaultAppLanguage
    @AppStorage(AppSettings.Keys.editorPaneMode)
    private var editorPaneMode = AppSettings.defaultEditorPaneMode
    @State private var selectedTab = RibbonTab.home

    var body: some View {
        VStack(alignment: .leading, spacing: isExpanded ? 12 : 10) {
            HStack(spacing: 12) {
                Picker(AppText.text(.workspaceTabs, language: appLanguage), selection: $selectedTab) {
                    ForEach(RibbonTab.allCases) { tab in
                        Text(tab.title(language: appLanguage)).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: isExpanded ? 260 : 220)

                Spacer()

                Button(action: onShowCommandPalette) {
                    Label(appLanguage == AppLanguage.english ? "Commands" : "命令面板", systemImage: "command")
                        .font(.system(size: isExpanded ? 12 : 11, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .buttonStyle(GlassIconButtonStyle())
                .help(appLanguage == AppLanguage.english ? "Command Palette (⇧⌘P)" : "命令面板 (⇧⌘P)")

                Button(action: onShowGeminiAssistant) {
                    Label("Gemini AI", systemImage: "sparkles")
                        .font(.system(size: isExpanded ? 12 : 11, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                }
                .buttonStyle(GlassIconButtonStyle())
                .help(appLanguage == AppLanguage.english ? "Gemini AI Assistant (⇧⌘G)" : "Gemini AI 助手 (⇧⌘G)")

                Picker(
                    appLanguage == AppLanguage.english ? "Pane" : "面板",
                    selection: $editorPaneMode
                ) {
                    ForEach(EditorPaneMode.allCases) { mode in
                        Image(systemName: mode.systemImage)
                            .help(mode.title(language: appLanguage))
                            .tag(mode.rawValue)
                    }
                }
                .labelsHidden()
                .pickerStyle(.segmented)
                .frame(width: 132)

                InterfaceStyleSwitchButton()
            }

            ScrollView(.horizontal, showsIndicators: false) {
                ribbonContent
            }
            .frame(height: isExpanded ? 94 : 76)
        }
        .padding(.horizontal, isExpanded ? 20 : 14)
        .padding(.vertical, isExpanded ? 12 : 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(.primary.opacity(0.08))
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private var ribbonContent: some View {
        switch selectedTab {
        case .home:
            HStack(spacing: isExpanded ? 14 : 10) {
                RibbonGroup(
                    title: AppText.text(.headings, language: appLanguage),
                    actions: [.heading1, .heading2, .heading3],
                    isExpanded: isExpanded,
                    language: appLanguage,
                    onAction: onAction
                )
                RibbonGroup(
                    title: AppText.text(.text, language: appLanguage),
                    actions: [.bold, .italic, .strikethrough, .inlineCode],
                    isExpanded: isExpanded,
                    language: appLanguage,
                    onAction: onAction
                )
                RibbonGroup(
                    title: AppText.text(.paragraph, language: appLanguage),
                    actions: [.quote, .unorderedList, .orderedList, .taskList],
                    isExpanded: isExpanded,
                    language: appLanguage,
                    onAction: onAction
                )
            }
            .padding(.vertical, 1)

        case .insert:
            HStack(spacing: isExpanded ? 14 : 10) {
                RibbonGroup(
                    title: AppText.text(.link, language: appLanguage),
                    actions: [.link],
                    isExpanded: isExpanded,
                    language: appLanguage,
                    onAction: onAction
                )
                RibbonGroup(
                    title: AppText.text(.code, language: appLanguage),
                    actions: [.inlineCode, .codeBlock],
                    isExpanded: isExpanded,
                    language: appLanguage,
                    onAction: onAction
                )
                RibbonGroup(
                    title: AppText.text(.structure, language: appLanguage),
                    actions: [.table, .divider],
                    isExpanded: isExpanded,
                    language: appLanguage,
                    onAction: onAction
                )
                RibbonSettingGroup(
                    title: appLanguage == AppLanguage.english ? "Table" : "表格工具",
                    isExpanded: isExpanded
                ) {
                    RibbonCommandButton(
                        title: appLanguage == AppLanguage.english ? "Table UI" : "编辑表格",
                        systemImage: "tablecells.badge.ellipsis",
                        isExpanded: isExpanded,
                        action: onShowTableEditor
                    )
                }
            }
            .padding(.vertical, 1)

        case .view:
            HStack(spacing: isExpanded ? 14 : 10) {
                RibbonSettingGroup(title: AppText.text(.preview, language: appLanguage), isExpanded: isExpanded) {
                    RibbonToggleButton(
                        title: AppText.text(.keepLineBreaks, language: appLanguage),
                        systemImage: "return",
                        isExpanded: isExpanded,
                        isOn: $preservePreviewSoftBreaks
                    )
                    RibbonToggleButton(
                        title: AppText.text(.linkedHighlight, language: appLanguage),
                        systemImage: "paintbrush",
                        isExpanded: isExpanded,
                        isOn: $linkedSelectionHighlightEnabled
                    )
                    RibbonToggleButton(
                        title: appLanguage == AppLanguage.english ? "Scroll Sync" : "同步滚动",
                        systemImage: "arrow.up.arrow.down",
                        isExpanded: isExpanded,
                        isOn: $scrollSyncEnabled
                    )
                }
                RibbonSettingGroup(title: AppText.text(.interface, language: appLanguage), isExpanded: isExpanded) {
                    RibbonCommandButton(
                        title: AppText.text(.simpleMode, language: appLanguage),
                        systemImage: "rectangle.split.2x1",
                        isExpanded: isExpanded
                    ) {
                        interfaceStyle = AppSettings.InterfaceStyle.simple
                    }

                    Menu {
                        ForEach(AppThemePreset.allCases) { preset in
                            Button(preset.title(language: appLanguage)) {
                                AppThemePreset.apply(preset)
                            }
                        }
                    } label: {
                        RibbonControlLabel(
                            title: appLanguage == AppLanguage.english ? "Theme" : "主题",
                            systemImage: "paintpalette",
                            isExpanded: isExpanded
                        )
                    }
                    .menuStyle(.borderlessButton)
                    .buttonStyle(GlassRibbonButtonStyle())
                    .help(appLanguage == AppLanguage.english ? "Switch Theme Preset" : "切换主题预设")
                }
            }
            .padding(.vertical, 1)
        }
    }
}

private struct RibbonGroup: View {
    let title: String
    let actions: [MarkdownFormattingAction]
    let isExpanded: Bool
    let language: String
    let onAction: (MarkdownFormattingAction) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: isExpanded ? 8 : 6) {
            HStack(spacing: isExpanded ? 8 : 6) {
                ForEach(actions) { action in
                    Button {
                        onAction(action)
                    } label: {
                        VStack(spacing: isExpanded ? 5 : 4) {
                            Image(systemName: action.systemImage)
                                .font(.system(size: isExpanded ? 18 : 15, weight: .semibold))
                                .frame(height: isExpanded ? 20 : 17)

                            Text(action.title(language: language))
                                .font(.system(size: isExpanded ? 11 : 10, weight: .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.78)
                        }
                        .frame(width: isExpanded ? 70 : 56, height: isExpanded ? 60 : 48)
                    }
                    .buttonStyle(GlassRibbonButtonStyle())
                    .help(action.title(language: language))
                }
            }

            Text(title)
                .font(.system(size: isExpanded ? 11 : 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .padding(isExpanded ? 9 : 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.white.opacity(0.10))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.white.opacity(0.20), lineWidth: 1)
        }
    }
}

private struct GlassRibbonButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(configuration.isPressed ? .white.opacity(0.28) : .white.opacity(0.14))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(.white.opacity(configuration.isPressed ? 0.36 : 0.18), lineWidth: 1)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

private struct RibbonSettingGroup<Content: View>: View {
    let title: String
    let isExpanded: Bool
    let content: Content

    init(
        title: String,
        isExpanded: Bool,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.isExpanded = isExpanded
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isExpanded ? 8 : 6) {
            HStack(spacing: isExpanded ? 8 : 6) {
                content
            }

            Text(title)
                .font(.system(size: isExpanded ? 11 : 10, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
        }
        .padding(isExpanded ? 9 : 7)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(.primary.opacity(0.045))
        )
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(.primary.opacity(0.09), lineWidth: 1)
        }
    }
}

private struct RibbonToggleButton: View {
    let title: String
    let systemImage: String
    let isExpanded: Bool
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            RibbonControlLabel(
                title: title,
                systemImage: systemImage,
                isExpanded: isExpanded
            )
        }
        .buttonStyle(GlassRibbonToggleButtonStyle(isOn: isOn))
        .help(title)
    }
}

private struct RibbonCommandButton: View {
    let title: String
    let systemImage: String
    let isExpanded: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            RibbonControlLabel(
                title: title,
                systemImage: systemImage,
                isExpanded: isExpanded
            )
        }
        .buttonStyle(GlassRibbonButtonStyle())
        .help(title)
    }
}

private struct RibbonControlLabel: View {
    let title: String
    let systemImage: String
    let isExpanded: Bool

    var body: some View {
        VStack(spacing: isExpanded ? 5 : 4) {
            Image(systemName: systemImage)
                .font(.system(size: isExpanded ? 18 : 15, weight: .semibold))
                .frame(height: isExpanded ? 20 : 17)

            Text(title)
                .font(.system(size: isExpanded ? 11 : 10, weight: .medium))
                .lineLimit(1)
                .minimumScaleFactor(0.78)
        }
        .frame(width: isExpanded ? 70 : 56, height: isExpanded ? 60 : 48)
    }
}

private struct GlassRibbonToggleButtonStyle: ButtonStyle {
    let isOn: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isOn ? Color.accentColor : .primary)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(backgroundOpacity(isPressed: configuration.isPressed))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(
                        isOn ? Color.accentColor.opacity(0.35) : .primary.opacity(0.10),
                        lineWidth: 1
                    )
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }

    private func backgroundOpacity(isPressed: Bool) -> Color {
        if isOn {
            return Color.accentColor.opacity(isPressed ? 0.26 : 0.16)
        }

        return Color.primary.opacity(isPressed ? 0.10 : 0.055)
    }
}

private struct WorkspaceTabBar: View {
    @ObservedObject var controller: WorkspaceFileController
    let onSelectURL: (URL) -> Void
    let onCloseURL: (URL) -> Void

    @AppStorage(AppSettings.Keys.appLanguage)
    private var appLanguage = AppSettings.defaultAppLanguage

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(controller.openTabURLs, id: \.path) { url in
                    let isActive = controller.activeURL == url
                    let item = WorkspaceFileItem(url: url, rootURL: controller.workspaceDirectoryURL)
                    let isDirty = controller.hasUnsavedChanges(item)

                    HStack(spacing: 6) {
                        if isDirty {
                            Circle()
                                .fill(Color.orange)
                                .frame(width: 6, height: 6)
                        }

                        Image(systemName: isActive ? "doc.text.fill" : "doc.text")
                            .font(.system(size: 11))
                            .foregroundStyle(isActive ? Color.accentColor : .secondary)

                        Text(item.displayName)
                            .font(.system(size: 12, weight: isActive ? .semibold : .regular))
                            .lineLimit(1)

                        Button {
                            onCloseURL(url)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.secondary)
                                .frame(width: 16, height: 16)
                        }
                        .buttonStyle(.plain)
                        .help(appLanguage == AppLanguage.english ? "Close Tab" : "关闭标签页")
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(isActive ? Color.primary.opacity(0.14) : Color.primary.opacity(0.04))
                    )
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(isActive ? Color.accentColor.opacity(0.42) : Color.primary.opacity(0.08), lineWidth: 1)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        onSelectURL(url)
                    }
                    .help(item.relativePath)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(.ultraThinMaterial)
        .overlay(alignment: .bottom) {
            Divider()
        }
        .accessibilityIdentifier("markdown.tabs")
    }
}

private struct FileManagementSidebar: View {
    @ObservedObject var controller: WorkspaceFileController
    @AppStorage(AppSettings.Keys.appLanguage)
    private var appLanguage = AppSettings.defaultAppLanguage

    let isExpanded: Bool
    let onSelect: (WorkspaceFileItem) -> Void
    let onRename: (WorkspaceFileItem) -> Void
    let onDelete: (WorkspaceFileItem) -> Void
    let onCreateDocument: (MarkdownDocumentTemplate) -> Void
    let onCreateDocumentInFolder: (URL) -> Void
    let onImportTxt: () -> Void
    let onMoveFile: (String, URL) -> Void
    let onChooseFolder: () -> Void
    let onRefresh: () -> Void
    let outline: [MarkdownOutlineItem]
    let backlinks: [WorkspaceBacklink]
    let onNavigate: (NSRange) -> Void
    let onOpenBacklink: (WorkspaceBacklink) -> Void
    @State private var searchText = ""
    @State private var collapsedFolders: Set<String> = []
    @State private var showsBacklinks = true

    private var filteredFiles: [WorkspaceFileItem] {
        controller.filteredFiles(matching: searchText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isExpanded ? 14 : 12) {
            HStack(spacing: isExpanded ? 8 : 6) {
                Label(AppText.text(.documents, language: appLanguage), systemImage: "folder")
                    .font(.system(size: isExpanded ? 15 : 13, weight: .semibold))
                    .lineLimit(1)

                Spacer()

                Menu {
                    ForEach(MarkdownDocumentTemplate.allCases) { template in
                        Button(template.title(language: appLanguage)) {
                            onCreateDocument(template)
                        }
                    }

                    Divider()

                    Button(appLanguage == AppLanguage.english ? "Import TXT to Markdown…" : "从 TXT 转换并打开…") {
                        onImportTxt()
                    }
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: isExpanded ? 14 : 12, weight: .semibold))
                        .frame(width: isExpanded ? 30 : 26, height: isExpanded ? 28 : 24)
                }
                .buttonStyle(GlassIconButtonStyle())
                .help(AppText.text(.newMarkdownDocument, language: appLanguage))

                Button(action: onChooseFolder) {
                    Image(systemName: "folder.badge.plus")
                        .font(.system(size: isExpanded ? 14 : 12, weight: .semibold))
                        .frame(width: isExpanded ? 30 : 26, height: isExpanded ? 28 : 24)
                }
                .buttonStyle(GlassIconButtonStyle())
                .help(AppText.text(.chooseFolder, language: appLanguage))

                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: isExpanded ? 14 : 12, weight: .semibold))
                        .frame(width: isExpanded ? 30 : 26, height: isExpanded ? 28 : 24)
                }
                .buttonStyle(GlassIconButtonStyle())
                .help(AppText.text(.refresh, language: appLanguage))
            }

            TextField(
                appLanguage == AppLanguage.english ? "Filter files" : "筛选文件",
                text: $searchText
            )
            .textFieldStyle(.roundedBorder)

            ScrollView {
                LazyVStack(alignment: .leading, spacing: 6) {
                    if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        let treeNodes = controller.fileTree()
                        if treeNodes.isEmpty {
                            FileRow(
                                title: AppText.text(.untitledDocument, language: appLanguage),
                                subtitle: AppText.text(.currentWindow, language: appLanguage),
                                isActive: true,
                                showsUnsavedIndicator: false,
                                isExpanded: isExpanded,
                                language: appLanguage
                            )
                        } else {
                            ForEach(treeNodes) { node in
                                WorkspaceTreeRowView(
                                    node: node,
                                    depth: 0,
                                    controller: controller,
                                    collapsedFolders: $collapsedFolders,
                                    isExpanded: isExpanded,
                                    language: appLanguage,
                                    onSelect: onSelect,
                                    onRename: onRename,
                                    onDelete: onDelete,
                                    onCreateDocumentInFolder: onCreateDocumentInFolder,
                                    onMoveFile: onMoveFile
                                )
                            }
                        }
                    } else if filteredFiles.isEmpty {
                        FileRow(
                            title: appLanguage == AppLanguage.english ? "No matches" : "没有匹配文件",
                            subtitle: searchText,
                            isActive: false,
                            showsUnsavedIndicator: false,
                            isExpanded: isExpanded,
                            language: appLanguage
                        )
                    } else {
                        ForEach(filteredFiles) { item in
                            FileRow(
                                title: item.displayName,
                                subtitle: item.directoryName,
                                isActive: controller.activeURL == item.url,
                                showsUnsavedIndicator: controller.hasUnsavedChanges(item),
                                isExpanded: isExpanded,
                                language: appLanguage,
                                onSelect: { onSelect(item) },
                                onRename: { onRename(item) },
                                onDelete: { onDelete(item) }
                            )
                            .draggable(item.url.path)
                        }
                    }

                    if searchText.isEmpty, !backlinks.isEmpty {
                        Divider().padding(.vertical, 4)
                        Button {
                            showsBacklinks.toggle()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: showsBacklinks ? "chevron.down" : "chevron.right")
                                    .font(.caption2)
                                Label(
                                    appLanguage == AppLanguage.english
                                        ? "Backlinks (\(backlinks.count))"
                                        : "反向链接 (\(backlinks.count))",
                                    systemImage: "link"
                                )
                                .font(.caption.bold())
                                Spacer()
                            }
                            .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)

                        if showsBacklinks {
                            ForEach(backlinks) { backlink in
                                Button {
                                    onOpenBacklink(backlink)
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack {
                                            Text(backlink.sourceName)
                                                .font(.caption.weight(.semibold))
                                                .lineLimit(1)
                                            Spacer()
                                            Text("L\(backlink.lineNumber)")
                                                .font(.caption2.monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        Text(backlink.lineSnippet)
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
                                    }
                                    .padding(6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 6))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }

                    if searchText.isEmpty, !outline.isEmpty {
                        Divider().padding(.vertical, 4)
                        Label(
                            appLanguage == AppLanguage.english ? "Outline" : "文档大纲",
                            systemImage: "list.bullet.indent"
                        )
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        ForEach(outline) { item in
                            Button {
                                onNavigate(item.range)
                            } label: {
                                Text(item.title)
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.leading, CGFloat(max(item.level - 1, 0)) * 10)
                                    .padding(.vertical, 3)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if searchText.isEmpty, !controller.recentURLs.isEmpty {
                        Divider().padding(.vertical, 4)
                        Label(
                            appLanguage == AppLanguage.english ? "Recent" : "最近打开",
                            systemImage: "clock"
                        )
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        ForEach(controller.recentURLs.prefix(6), id: \.path) { url in
                            Button {
                                onSelect(WorkspaceFileItem(
                                    url: url,
                                    rootURL: controller.workspaceDirectoryURL
                                ))
                            } label: {
                                Label(url.lastPathComponent, systemImage: "doc.text")
                                    .lineLimit(1)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .dropDestination(for: String.self) { items, _ in
                guard let rootURL = controller.workspaceDirectoryURL,
                      let sourcePath = items.first
                else { return false }
                onMoveFile(sourcePath, rootURL)
                return true
            }

            if let lastError = controller.lastError {
                Text(lastError)
                    .font(.system(size: 11))
                    .foregroundStyle(.red)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(isExpanded ? 16 : 12)
        .background(.thinMaterial)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(.white.opacity(0.20))
                .frame(width: 1)
        }
    }
}

private struct WorkspaceTreeRowView: View {
    let node: WorkspaceTreeNode
    let depth: Int
    @ObservedObject var controller: WorkspaceFileController
    @Binding var collapsedFolders: Set<String>
    let isExpanded: Bool
    let language: String
    let onSelect: (WorkspaceFileItem) -> Void
    let onRename: (WorkspaceFileItem) -> Void
    let onDelete: (WorkspaceFileItem) -> Void
    let onCreateDocumentInFolder: (URL) -> Void
    let onMoveFile: (String, URL) -> Void

    @State private var isDropTargeted = false

    var body: some View {
        switch node.kind {
        case .file(let item):
            FileRow(
                title: item.displayName,
                subtitle: item.directoryName,
                isActive: controller.activeURL == item.url,
                showsUnsavedIndicator: controller.hasUnsavedChanges(item),
                isExpanded: isExpanded,
                language: language,
                onSelect: { onSelect(item) },
                onRename: { onRename(item) },
                onDelete: { onDelete(item) }
            )
            .padding(.leading, CGFloat(depth) * 12)
            .draggable(item.url.path)

        case .folder(let folderURL, let name, let children):
            let isCollapsed = collapsedFolders.contains(folderURL.path)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)

                    Image(systemName: isCollapsed ? "folder" : "folder.fill")
                        .font(.system(size: 13))
                        .foregroundStyle(Color.accentColor)

                    Text(name)
                        .font(.system(size: isExpanded ? 12.5 : 11.5, weight: .semibold))
                        .lineLimit(1)

                    Spacer()

                    Button {
                        onCreateDocumentInFolder(folderURL)
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(language == AppLanguage.english ? "New Document in Folder" : "在此文件夹新建文档")
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(isDropTargeted ? Color.accentColor.opacity(0.22) : Color.white.opacity(0.06))
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(isDropTargeted ? Color.accentColor : Color.clear, lineWidth: 1)
                }
                .padding(.leading, CGFloat(depth) * 12)
                .contentShape(Rectangle())
                .onTapGesture {
                    if isCollapsed {
                        collapsedFolders.remove(folderURL.path)
                    } else {
                        collapsedFolders.insert(folderURL.path)
                    }
                }
                .dropDestination(for: String.self) { items, _ in
                    guard let sourcePath = items.first else { return false }
                    onMoveFile(sourcePath, folderURL)
                    return true
                } isTargeted: { targeted in
                    isDropTargeted = targeted
                }

                if !isCollapsed {
                    ForEach(children) { child in
                        WorkspaceTreeRowView(
                            node: child,
                            depth: depth + 1,
                            controller: controller,
                            collapsedFolders: $collapsedFolders,
                            isExpanded: isExpanded,
                            language: language,
                            onSelect: onSelect,
                            onRename: onRename,
                            onDelete: onDelete,
                            onCreateDocumentInFolder: onCreateDocumentInFolder,
                            onMoveFile: onMoveFile
                        )
                    }
                }
            }
        }
    }
}

private struct FileRow: View {
    let title: String
    let subtitle: String
    let isActive: Bool
    let showsUnsavedIndicator: Bool
    let isExpanded: Bool
    var language: String = AppSettings.currentLanguage
    var onSelect: (() -> Void)?
    var onRename: (() -> Void)?
    var onDelete: (() -> Void)?

    var body: some View {
        HStack(spacing: isExpanded ? 10 : 8) {
            selectableContent

            if let onRename = onRename, let onDelete = onDelete {
                HStack(spacing: 4) {
                    Button(action: onRename) {
                        Image(systemName: "pencil")
                            .font(.system(size: isExpanded ? 12 : 11, weight: .semibold))
                            .frame(width: isExpanded ? 28 : 24, height: isExpanded ? 26 : 22)
                    }
                    .buttonStyle(GlassIconButtonStyle())
                    .help(AppText.text(.rename, language: language))

                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.system(size: isExpanded ? 12 : 11, weight: .semibold))
                            .frame(width: isExpanded ? 28 : 24, height: isExpanded ? 26 : 22)
                    }
                    .buttonStyle(GlassIconButtonStyle())
                    .help(AppText.text(.delete, language: language))
                }
            }
        }
        .padding(.horizontal, isExpanded ? 10 : 8)
        .padding(.vertical, isExpanded ? 9 : 7)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isActive ? .white.opacity(0.24) : .white.opacity(0.08))
        }
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(isActive ? .blue.opacity(0.35) : .white.opacity(0.14), lineWidth: 1)
        }
    }

    private var selectableContent: some View {
        Group {
            if let onSelect {
                Button(action: onSelect) {
                    rowLabel
                }
                .buttonStyle(.plain)
            } else {
                rowLabel
            }
        }
    }

    private var rowLabel: some View {
        HStack(spacing: isExpanded ? 10 : 8) {
            Circle()
                .fill(Color.orange)
                .frame(width: isExpanded ? 8 : 7, height: isExpanded ? 8 : 7)
                .opacity(showsUnsavedIndicator ? 1 : 0)

            Image(systemName: isActive ? "doc.text.fill" : "doc.text")
                .font(.system(size: isExpanded ? 17 : 15, weight: .semibold))
                .foregroundStyle(isActive ? .blue : .secondary)
                .frame(width: isExpanded ? 22 : 20)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: isExpanded ? 13 : 12, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(subtitle)
                    .font(.system(size: isExpanded ? 11 : 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

private struct GlassIconButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.primary)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(configuration.isPressed ? .white.opacity(0.28) : .white.opacity(0.12))
            )
            .overlay {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(.white.opacity(0.16), lineWidth: 1)
            }
    }
}

private struct FrostedGlassWorkspaceBackground: View {
    @AppStorage(AppSettings.Keys.workspaceBackgroundTransparency)
    private var transparency = AppSettings.defaultWorkspaceBackgroundTransparency

    var body: some View {
        let opacity = 1 - min(max(transparency, 0), 0.9)

        ZStack {
            FrostedWorkspaceMaterial()

            Color(nsColor: .windowBackgroundColor)
                .opacity(opacity * 0.55)

            Color(nsColor: .controlBackgroundColor)
                .opacity(opacity * 0.35)
        }
        .ignoresSafeArea()
    }
}

private struct FrostedWorkspaceMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .underWindowBackground
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.isEmphasized = false
    }
}

struct WorkspaceFileItem: Identifiable, Hashable {
    let url: URL
    var rootURL: URL?

    init(url: URL, rootURL: URL? = nil) {
        self.url = url.standardizedFileURL
        self.rootURL = rootURL?.standardizedFileURL
    }

    var id: String { url.path }
    var displayName: String { url.lastPathComponent }

    var relativePath: String {
        guard let rootURL else { return displayName }
        let rootPath = rootURL.path.hasSuffix("/") ? rootURL.path : rootURL.path + "/"
        guard url.path.hasPrefix(rootPath) else { return displayName }
        return String(url.path.dropFirst(rootPath.count))
    }

    var directoryName: String {
        let directory = (relativePath as NSString).deletingLastPathComponent
        return directory.isEmpty ? (rootURL?.lastPathComponent ?? url.deletingLastPathComponent().lastPathComponent) : directory
    }
}

struct WorkspaceTreeNode: Identifiable {
    enum Kind {
        case folder(url: URL, name: String, children: [WorkspaceTreeNode])
        case file(WorkspaceFileItem)
    }

    let id: String
    let kind: Kind
}

struct WorkspaceExternalUpdate: Identifiable, Equatable {
    let id = UUID()
    let url: URL
    let text: String
}

@MainActor
final class WorkspaceFileController: ObservableObject {
    private struct RecoveryDraft: Codable {
        let url: URL
        let text: String
        let updatedAt: Date
    }

    @Published private(set) var files: [WorkspaceFileItem] = []
    @Published private(set) var activeURL: URL?
    @Published private(set) var openTabURLs: [URL] = []
    @Published private(set) var recentURLs: [URL] = []
    @Published var lastError: String?
    @Published private(set) var externalUpdate: WorkspaceExternalUpdate?
    @Published private var dirtyURLs: Set<URL> = []
    @Published private var unsavedNewURLs: Set<URL> = []

    private(set) var openedFileURL: URL?
    private(set) var workspaceDirectoryURL: URL?
    private var securityScopedDirectoryURL: URL?
    private var draftTexts: [URL: String] = [:]
    private var savedTexts: [URL: String] = [:]
    private var cachedDiskTexts: [URL: String] = [:]
    private var autosaveWorkItems: [URL: DispatchWorkItem] = [:]
    private var recoveryWorkItems: [URL: DispatchWorkItem] = [:]
    private var directoryRefreshWorkItem: DispatchWorkItem?
    private var directoryMonitor: DispatchSourceFileSystemObject?
    private var isPresentingExternalChangeAlert = false
    private let markdownExtensions: Set<String> = ["md", "markdown", "mdown", "mkd", "mkdn"]
    private let bookmarkDefaultsKey = "workspaceSecurityScopedBookmark"
    private let recentDefaultsKey = "workspaceRecentMarkdownFiles"

    init() {
        recentURLs = (UserDefaults.standard.array(forKey: recentDefaultsKey) as? [String] ?? [])
            .map { URL(fileURLWithPath: $0).standardizedFileURL }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    deinit {
        directoryRefreshWorkItem?.cancel()
        directoryMonitor?.cancel()
        securityScopedDirectoryURL?.stopAccessingSecurityScopedResource()
    }

    @discardableResult
    func configure(openedFileURL: URL?, currentText: String, restoreRecoveryDraft: Bool = true) -> String {
        let standardizedURL = openedFileURL?.standardizedFileURL
        guard self.openedFileURL != standardizedURL || activeURL == nil else {
            return draftTexts[activeURL ?? standardizedURL ?? URL(fileURLWithPath: "/")] ?? currentText
        }

        flushAllAutosaves()
        self.openedFileURL = standardizedURL
        activeURL = standardizedURL

        if let standardizedURL {
            workspaceDirectoryURL = standardizedURL.deletingLastPathComponent()
            let savedText = (try? readText(at: standardizedURL)) ?? currentText
            // An in-memory edit takes precedence over a draft from an earlier session.
            let recoveredText = restoreRecoveryDraft && currentText == savedText
                ? loadRecoveryDraft(for: standardizedURL)?.text
                : nil
            let resolvedText = recoveredText ?? currentText
            savedTexts[standardizedURL] = savedText
            draftTexts[standardizedURL] = resolvedText
            if resolvedText == savedText {
                dirtyURLs.remove(standardizedURL)
                removeRecoveryDraft(for: standardizedURL)
            } else {
                dirtyURLs.insert(standardizedURL)
                if recoveredText == nil {
                    scheduleRecoveryDraft(for: standardizedURL, text: resolvedText)
                }
            }
            unsavedNewURLs.remove(standardizedURL)
            ensureOpenTab(standardizedURL)
            addRecent(standardizedURL)
            startMonitoring(directory: workspaceDirectoryURL)
            refreshFiles()
            return resolvedText
        }

        if workspaceDirectoryURL == nil {
            restoreWorkspaceBookmark()
        }
        refreshFiles()
        return currentText
    }

    var workspaceLinkTargets: [String] {
        var stemCounts: [String: Int] = [:]
        for file in files {
            let stem = file.url.deletingPathExtension().lastPathComponent
            stemCounts[stem.lowercased(), default: 0] += 1
        }
        return files.map { file in
            let stem = file.url.deletingPathExtension().lastPathComponent
            if (stemCounts[stem.lowercased()] ?? 0) > 1 {
                return (file.relativePath as NSString).deletingPathExtension
            }
            return stem
        }
        .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    func fileTree() -> [WorkspaceTreeNode] {
        guard let rootURL = workspaceDirectoryURL else {
            return files.map { WorkspaceTreeNode(id: "file:\($0.id)", kind: .file($0)) }
        }

        final class Builder {
            let url: URL
            let name: String
            var folders: [String: Builder] = [:]
            var files: [WorkspaceFileItem] = []

            init(url: URL, name: String) {
                self.url = url
                self.name = name
            }

            func toNodes() -> [WorkspaceTreeNode] {
                let folderNodes = folders.values
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
                    .map { folder in
                        WorkspaceTreeNode(
                            id: "folder:\(folder.url.path)",
                            kind: .folder(url: folder.url, name: folder.name, children: folder.toNodes())
                        )
                    }
                let fileNodes = files
                    .sorted { $0.displayName.localizedStandardCompare($1.displayName) == .orderedAscending }
                    .map { WorkspaceTreeNode(id: "file:\($0.id)", kind: .file($0)) }
                return folderNodes + fileNodes
            }
        }

        let root = Builder(url: rootURL, name: rootURL.lastPathComponent)
        for item in files {
            let components = item.relativePath.split(separator: "/").map(String.init)
            guard components.count > 1 else {
                root.files.append(item)
                continue
            }
            var current = root
            var currentURL = rootURL
            for folderName in components.dropLast() {
                currentURL = currentURL.appendingPathComponent(folderName, isDirectory: true).standardizedFileURL
                if let existing = current.folders[folderName] {
                    current = existing
                } else {
                    let created = Builder(url: currentURL, name: folderName)
                    current.folders[folderName] = created
                    current = created
                }
            }
            current.files.append(item)
        }
        return root.toNodes()
    }

    func backlinks(for targetURL: URL?) -> [WorkspaceBacklink] {
        guard let targetURL = targetURL?.standardizedFileURL else { return [] }
        var results: [WorkspaceBacklink] = []
        for item in files where item.url != targetURL {
            let contents: String
            if let draft = draftTexts[item.url] {
                contents = draft
            } else if let cached = cachedDiskTexts[item.url] {
                contents = cached
            } else {
                let loaded = (try? readText(at: item.url)) ?? ""
                cachedDiskTexts[item.url] = loaded
                contents = loaded
            }

            for link in MarkdownWikiLinkUtilities.wikiLinks(in: contents) {
                if MarkdownWikiLinkUtilities.matches(
                    target: link.target,
                    fileURL: targetURL,
                    rootURL: workspaceDirectoryURL
                ) {
                    let pos = MarkdownTextUtilities.lineAndColumn(in: contents, location: link.range.location)
                    results.append(WorkspaceBacklink(
                        id: "\(item.url.path):\(link.range.location)",
                        sourceURL: item.url,
                        sourceName: item.displayName,
                        lineNumber: pos.line,
                        lineSnippet: link.lineSnippet,
                        range: link.range
                    ))
                }
            }
        }
        return results
    }

    func openWikiLink(
        target: String,
        currentText: String,
        updateText: (String) -> Void
    ) {
        if let matched = MarkdownWikiLinkUtilities.resolve(target: target, in: files) {
            select(matched, currentText: currentText, updateText: updateText)
            return
        }

        guard let directoryURL = workspaceDirectoryURL ?? activeURL?.deletingLastPathComponent() else {
            return
        }

        let cleanName = target.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty,
              let filename = normalizedMarkdownFilename(cleanName, fallbackExtension: "md")
        else { return }

        let targetURL = directoryURL.appendingPathComponent(filename).standardizedFileURL
        recordActiveText(currentText)
        flushAllAutosaves()

        let initialContent = "# \(cleanName)\n\n"
        do {
            if !FileManager.default.fileExists(atPath: targetURL.path) {
                try initialContent.write(to: targetURL, atomically: true, encoding: .utf8)
            }
            let text = (try? readText(at: targetURL)) ?? initialContent
            activeURL = targetURL
            savedTexts[targetURL] = text
            draftTexts[targetURL] = text
            dirtyURLs.remove(targetURL)
            unsavedNewURLs.remove(targetURL)
            ensureOpenTab(targetURL)
            updateText(text)
            addRecent(targetURL)
            refreshFiles()
            lastError = nil
        } catch {
            lastError = AppText.cannotSave(filename, language: AppSettings.currentLanguage)
        }
    }

    func closeTab(
        _ rawURL: URL,
        currentText: String,
        updateText: (String) -> Void
    ) {
        let url = rawURL.standardizedFileURL
        guard let index = openTabURLs.firstIndex(of: url) else { return }

        if activeURL == url {
            recordActiveText(currentText)
            flushAutosave(for: url)
        }
        openTabURLs.remove(at: index)

        if activeURL == url {
            if !openTabURLs.isEmpty {
                let nextIndex = min(index, openTabURLs.count - 1)
                let nextURL = openTabURLs[nextIndex]
                select(WorkspaceFileItem(url: nextURL, rootURL: workspaceDirectoryURL), currentText: currentText, updateText: updateText)
            } else {
                activeURL = nil
                updateText("")
            }
        }
    }

    func moveFile(
        atPath sourcePath: String,
        toDirectory targetDirectoryURL: URL,
        currentText: String,
        updateText: (String) -> Void
    ) {
        let oldURL = URL(fileURLWithPath: sourcePath).standardizedFileURL
        let directory = targetDirectoryURL.standardizedFileURL
        guard oldURL != openedFileURL else {
            lastError = AppSettings.currentLanguage == AppLanguage.english
                ? "Close or use macOS Move menu to relocate the document currently owned by this window."
                : "当前窗口文档请使用系统菜单移动，以避免文档状态冲突。"
            return
        }

        let newURL = directory.appendingPathComponent(oldURL.lastPathComponent).standardizedFileURL
        guard newURL != oldURL else { return }
        guard !FileManager.default.fileExists(atPath: newURL.path) else {
            lastError = AppText.duplicateFilename(language: AppSettings.currentLanguage)
            return
        }

        recordActiveText(currentText)
        flushAutosave(for: oldURL)

        do {
            if FileManager.default.fileExists(atPath: oldURL.path) {
                try FileManager.default.moveItem(at: oldURL, to: newURL)
            }
            moveTrackedState(from: oldURL, to: newURL)
            if activeURL == oldURL {
                activeURL = newURL
                updateText(draftTexts[newURL] ?? currentText)
            }
            addRecent(newURL)
            refreshFiles()
            lastError = nil
        } catch {
            lastError = AppText.cannotRename(oldURL.lastPathComponent, language: AppSettings.currentLanguage)
        }
    }

    private func ensureOpenTab(_ url: URL) {
        let standardized = url.standardizedFileURL
        if !openTabURLs.contains(standardized) {
            openTabURLs.append(standardized)
        }
    }

    func refreshFiles() {
        guard let directoryURL = workspaceDirectoryURL
            ?? activeURL?.deletingLastPathComponent()
            ?? openedFileURL?.deletingLastPathComponent()
        else {
            files = []
            return
        }

        guard let enumerator = FileManager.default.enumerator(
            at: directoryURL,
            includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
            options: [.skipsHiddenFiles, .skipsPackageDescendants],
            errorHandler: { _, _ in true }
        ) else {
            files = activeURL.map { [WorkspaceFileItem(url: $0, rootURL: directoryURL)] } ?? []
            lastError = AppText.cannotReadFolder(language: AppSettings.currentLanguage)
            return
        }

        var markdownFiles: [URL] = []
        for case let url as URL in enumerator {
            let values = try? url.resourceValues(forKeys: [.isRegularFileKey])
            if values?.isRegularFile == true,
               markdownExtensions.contains(url.pathExtension.lowercased()) {
                markdownFiles.append(url.standardizedFileURL)
            }
        }

        if let activeURL, !markdownFiles.contains(activeURL) {
            markdownFiles.append(activeURL)
        }
        for url in unsavedNewURLs where url.path.hasPrefix(directoryURL.path) && !markdownFiles.contains(url) {
            markdownFiles.append(url)
        }

        cachedDiskTexts.removeAll()
        files = markdownFiles
            .map { WorkspaceFileItem(url: $0, rootURL: directoryURL) }
            .sorted { $0.relativePath.localizedStandardCompare($1.relativePath) == .orderedAscending }
        lastError = nil
        detectExternalChangeIfNeeded()
    }

    func hasUnsavedChanges(_ item: WorkspaceFileItem) -> Bool {
        let url = item.url.standardizedFileURL
        return dirtyURLs.contains(url) || unsavedNewURLs.contains(url)
    }

    func filteredFiles(matching rawQuery: String) -> [WorkspaceFileItem] {
        let query = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return files }
        return files.filter { item in
            if item.relativePath.localizedCaseInsensitiveContains(query) {
                return true
            }
            let contents: String
            if let draft = draftTexts[item.url] {
                contents = draft
            } else if let cached = cachedDiskTexts[item.url] {
                contents = cached
            } else {
                let loaded = (try? readText(at: item.url)) ?? ""
                cachedDiskTexts[item.url] = loaded
                contents = loaded
            }
            return contents.localizedCaseInsensitiveContains(query)
        }
    }

    func recordActiveText(_ text: String) {
        guard let activeURL else { return }
        let url = activeURL.standardizedFileURL
        draftTexts[url] = text

        if savedTexts[url] == nil,
           let savedText = try? readText(at: url) {
            savedTexts[url] = savedText
        }

        if savedTexts[url] == text, !unsavedNewURLs.contains(url) {
            dirtyURLs.remove(url)
            removeRecoveryDraft(for: url)
        } else {
            dirtyURLs.insert(url)
            scheduleRecoveryDraft(for: url, text: text)
            if url != openedFileURL {
                scheduleAutosave(for: url, text: text)
            }
        }
    }

    @discardableResult
    func chooseWorkspaceFolder(currentText: String? = nil) -> Bool {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true

        guard panel.runModal() == .OK, let url = panel.url?.standardizedFileURL else { return false }
        setWorkspaceDirectory(url, persistBookmark: true)
        if let currentText {
            _ = registerUntitledDraftIfNeeded(currentText: currentText, in: url)
        }
        refreshFiles()
        return true
    }

    @discardableResult
    func registerUntitledDraftIfNeeded(currentText: String, in directoryURL: URL) -> Bool {
        guard activeURL == nil, openedFileURL == nil else { return false }
        let preferredStem = MarkdownFilenameUtilities.suggestedFilenameStem(from: currentText)
        let newURL = uniqueNewDocumentURL(
            in: directoryURL.standardizedFileURL,
            preferredStem: preferredStem
        )
        activeURL = newURL
        draftTexts[newURL] = currentText
        savedTexts.removeValue(forKey: newURL)
        unsavedNewURLs.insert(newURL)
        dirtyURLs.insert(newURL)
        ensureOpenTab(newURL)
        scheduleRecoveryDraft(for: newURL, text: currentText)
        scheduleAutosave(for: newURL, text: currentText)
        addRecent(newURL)
        return true
    }

    func createMarkdownDocument(
        currentText: String,
        template: MarkdownDocumentTemplate = .blank,
        in targetDirectory: URL? = nil,
        updateText: (String) -> Void
    ) {
        recordActiveText(currentText)
        if targetDirectory == nil,
           workspaceDirectoryURL == nil,
           !chooseWorkspaceFolder(currentText: currentText) {
            lastError = AppText.chooseFolderFirst(language: AppSettings.currentLanguage)
            return
        }
        flushAllAutosaves()

        guard let directoryURL = targetDirectory?.standardizedFileURL ?? workspaceDirectoryURL else { return }
        let newURL = uniqueNewDocumentURL(in: directoryURL)
        let defaultText = template == .blank
            ? AppText.newDocumentDefaultText(language: AppSettings.currentLanguage)
            : template.content(language: AppSettings.currentLanguage)

        do {
            try defaultText.write(to: newURL, atomically: true, encoding: .utf8)
            activeURL = newURL
            savedTexts[newURL] = defaultText
            draftTexts[newURL] = defaultText
            dirtyURLs.remove(newURL)
            unsavedNewURLs.remove(newURL)
            ensureOpenTab(newURL)
            updateText(defaultText)
            addRecent(newURL)
            refreshFiles()
            lastError = nil
        } catch {
            lastError = AppText.cannotSave(newURL.lastPathComponent, language: AppSettings.currentLanguage)
        }
    }

    @discardableResult
    func importMarkdownDocument(
        suggestedFilename: String,
        content: String,
        currentText: String,
        updateText: (String) -> Void
    ) -> Bool {
        guard let directoryURL = workspaceDirectoryURL else {
            lastError = AppText.chooseFolderFirst(language: AppSettings.currentLanguage)
            return false
        }
        recordActiveText(currentText)
        flushAllAutosaves()

        let normalizedName = TxtToMarkdownConverter.toMarkdownFilename(suggestedFilename)
        let targetURL = uniqueMarkdownURL(named: normalizedName, in: directoryURL)

        do {
            try Data(content.utf8).write(to: targetURL, options: .atomic)
            activeURL = targetURL
            savedTexts[targetURL] = content
            draftTexts[targetURL] = content
            dirtyURLs.remove(targetURL)
            unsavedNewURLs.remove(targetURL)
            ensureOpenTab(targetURL)
            updateText(content)
            addRecent(targetURL)
            refreshFiles()
            lastError = nil
            return true
        } catch {
            lastError = AppText.cannotSave(targetURL.lastPathComponent, language: AppSettings.currentLanguage)
            return false
        }
    }

    @discardableResult
    func openFileIfInsideWorkspace(
        _ rawURL: URL,
        currentText: String,
        updateText: (String) -> Void
    ) -> Bool {
        guard let workspaceRoot = workspaceDirectoryURL?.standardizedFileURL else {
            return false
        }
        let targetURL = rawURL.standardizedFileURL
        let rootPath = workspaceRoot.path.hasSuffix("/") ? workspaceRoot.path : workspaceRoot.path + "/"
        guard targetURL.path.hasPrefix(rootPath) else {
            return false
        }

        recordActiveText(currentText)
        flushAllAutosaves()

        do {
            let text = try readText(at: targetURL)
            activeURL = targetURL
            savedTexts[targetURL] = text
            draftTexts[targetURL] = text
            dirtyURLs.remove(targetURL)
            unsavedNewURLs.remove(targetURL)
            ensureOpenTab(targetURL)
            updateText(text)
            addRecent(targetURL)
            refreshFiles()
            lastError = nil
            return true
        } catch {
            lastError = AppText.cannotOpen(targetURL.lastPathComponent, language: AppSettings.currentLanguage)
            return false
        }
    }

    private func uniqueMarkdownURL(named filename: String, in directoryURL: URL) -> URL {
        let baseCandidate = directoryURL.appendingPathComponent(filename).standardizedFileURL
        if !FileManager.default.fileExists(atPath: baseCandidate.path), !unsavedNewURLs.contains(baseCandidate) {
            return baseCandidate
        }
        let stem = baseCandidate.deletingPathExtension().lastPathComponent
        let ext = baseCandidate.pathExtension.isEmpty ? "md" : baseCandidate.pathExtension
        for index in 2...999 {
            let candidate = directoryURL.appendingPathComponent("\(stem) \(index).\(ext)").standardizedFileURL
            if !FileManager.default.fileExists(atPath: candidate.path), !unsavedNewURLs.contains(candidate) {
                return candidate
            }
        }
        return directoryURL.appendingPathComponent("\(stem)-\(Int(Date().timeIntervalSince1970)).\(ext)")
            .standardizedFileURL
    }

    func select(
        _ item: WorkspaceFileItem,
        currentText: String,
        updateText: (String) -> Void
    ) {
        let nextURL = item.url.standardizedFileURL
        guard nextURL != activeURL else {
            ensureOpenTab(nextURL)
            return
        }
        recordActiveText(currentText)
        flushAutosave(for: activeURL)

        do {
            let diskText = try readText(at: nextURL)
            let recovered = loadRecoveryDraft(for: nextURL)?.text
            let loadedText = draftTexts[nextURL] ?? recovered ?? diskText
            savedTexts[nextURL] = diskText
            draftTexts[nextURL] = loadedText
            if loadedText == diskText {
                dirtyURLs.remove(nextURL)
            } else {
                dirtyURLs.insert(nextURL)
            }
            activeURL = nextURL
            ensureOpenTab(nextURL)
            updateText(loadedText)
            addRecent(nextURL)
            refreshFiles()
            lastError = nil
        } catch {
            if !FileManager.default.fileExists(atPath: nextURL.path) {
                recentURLs.removeAll { $0 == nextURL }
                UserDefaults.standard.set(recentURLs.map(\.path), forKey: recentDefaultsKey)
            }
            lastError = AppText.cannotOpen(item.displayName, language: AppSettings.currentLanguage)
        }
    }

    @discardableResult
    func saveActive(text: String) -> Bool {
        guard let activeURL else {
            lastError = AppText.noSaveLocation(language: AppSettings.currentLanguage)
            return false
        }
        return save(text: text, to: activeURL)
    }

    func flushAllAutosaves() {
        let pendingURLs = dirtyURLs
        for url in pendingURLs where url != openedFileURL {
            if let text = draftTexts[url] { _ = save(text: text, to: url) }
        }
        if let openedFileURL, let text = draftTexts[openedFileURL], dirtyURLs.contains(openedFileURL) {
            persistRecoveryDraft(RecoveryDraft(url: openedFileURL, text: text, updatedAt: Date()))
        }
    }

    func rename(
        _ item: WorkspaceFileItem,
        currentText: String,
        updateText: (String) -> Void
    ) {
        recordActiveText(currentText)
        let oldURL = item.url.standardizedFileURL
        guard oldURL != openedFileURL else {
            lastError = AppSettings.currentLanguage == AppLanguage.english
                ? "Use the document title menu to rename the file currently owned by the window."
                : "当前窗口文档请使用标题栏菜单重命名，以避免文档状态冲突。"
            return
        }
        flushAutosave(for: oldURL)

        guard let rawName = requestFilename(
            title: AppText.text(.renameDocument, language: AppSettings.currentLanguage),
            message: AppText.text(.renameDocumentMessage, language: AppSettings.currentLanguage),
            defaultName: item.displayName
        ), let filename = normalizedMarkdownFilename(rawName, fallbackExtension: oldURL.pathExtension)
        else { return }

        let newURL = oldURL.deletingLastPathComponent().appendingPathComponent(filename).standardizedFileURL
        guard newURL != oldURL else { lastError = nil; return }
        guard !FileManager.default.fileExists(atPath: newURL.path) else {
            lastError = AppText.duplicateFilename(language: AppSettings.currentLanguage)
            return
        }

        do {
            if FileManager.default.fileExists(atPath: oldURL.path) {
                try FileManager.default.moveItem(at: oldURL, to: newURL)
            }
            moveTrackedState(from: oldURL, to: newURL)
            if activeURL == oldURL {
                activeURL = newURL
                updateText(draftTexts[newURL] ?? currentText)
            }
            addRecent(newURL)
            refreshFiles()
            lastError = nil
        } catch {
            lastError = AppText.cannotRename(item.displayName, language: AppSettings.currentLanguage)
        }
    }

    func delete(
        _ item: WorkspaceFileItem,
        currentText: String,
        updateText: (String) -> Void
    ) {
        recordActiveText(currentText)
        let url = item.url.standardizedFileURL
        guard url != openedFileURL else {
            lastError = AppSettings.currentLanguage == AppLanguage.english
                ? "Close the document window before deleting this file."
                : "请先关闭当前文档窗口，再删除该文件。"
            return
        }
        guard confirmDelete(item) else { return }

        do {
            let wasActive = activeURL == url
            if FileManager.default.fileExists(atPath: url.path) {
                var trashedURL: NSURL?
                try FileManager.default.trashItem(at: url, resultingItemURL: &trashedURL)
            }
            removeTrackedState(for: url)
            if wasActive { activateFallback(afterRemoving: url, updateText: updateText) }
            refreshFiles()
            lastError = nil
        } catch {
            lastError = AppText.cannotDelete(item.displayName, language: AppSettings.currentLanguage)
        }
    }

    private func uniqueNewDocumentURL(in directoryURL: URL, preferredStem: String? = nil) -> URL {
        let baseStem: String
        if let preferredStem, !preferredStem.isEmpty {
            baseStem = preferredStem
        } else {
            baseStem = "Untitled"
        }

        for index in 1...999 {
            let filename = index == 1 ? "\(baseStem).md" : "\(baseStem) \(index).md"
            let candidate = directoryURL.appendingPathComponent(filename).standardizedFileURL
            if !FileManager.default.fileExists(atPath: candidate.path), !unsavedNewURLs.contains(candidate) {
                return candidate
            }
        }
        return directoryURL.appendingPathComponent("\(baseStem)-\(Int(Date().timeIntervalSince1970)).md")
            .standardizedFileURL
    }

    private func readText(at url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        return try MarkdownTextUtilities.decodeText(from: data)
    }

    @discardableResult
    private func save(text: String, to rawURL: URL) -> Bool {
        let url = rawURL.standardizedFileURL
        autosaveWorkItems[url]?.cancel()
        autosaveWorkItems[url] = nil
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            savedTexts[url] = text
            draftTexts[url] = text
            dirtyURLs.remove(url)
            unsavedNewURLs.remove(url)
            removeRecoveryDraft(for: url)
            addRecent(url)
            lastError = nil
            return true
        } catch {
            lastError = AppText.cannotSave(url.lastPathComponent, language: AppSettings.currentLanguage)
            scheduleRecoveryDraft(for: url, text: text)
            return false
        }
    }

    private func scheduleAutosave(for url: URL, text: String) {
        let url = url.standardizedFileURL
        autosaveWorkItems[url]?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            guard let self else { return }
            Task { @MainActor in
                guard self.draftTexts[url] == text, self.dirtyURLs.contains(url) else { return }
                _ = self.save(text: text, to: url)
                self.refreshFiles()
            }
        }
        autosaveWorkItems[url] = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: workItem)
    }

    private func flushAutosave(for rawURL: URL?) {
        guard let url = rawURL?.standardizedFileURL,
              url != openedFileURL,
              dirtyURLs.contains(url),
              let text = draftTexts[url]
        else { return }
        _ = save(text: text, to: url)
    }

    private func recoveryDirectoryURL() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let directory = base
            .appendingPathComponent(Bundle.main.bundleIdentifier ?? "markdown-md", isDirectory: true)
            .appendingPathComponent("Recovery", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return directory
        } catch {
            return nil
        }
    }

    private func stableURLHash(_ url: URL) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in url.standardizedFileURL.path.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return String(hash, radix: 16)
    }

    private func recoveryFileURL(for url: URL) -> URL? {
        recoveryDirectoryURL()?.appendingPathComponent(stableURLHash(url) + ".json")
    }

    private func scheduleRecoveryDraft(for url: URL, text: String) {
        let url = url.standardizedFileURL
        recoveryWorkItems[url]?.cancel()
        let draft = RecoveryDraft(url: url, text: text, updatedAt: Date())
        let workItem = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.persistRecoveryDraft(draft) }
        }
        recoveryWorkItems[url] = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: workItem)
    }

    private func persistRecoveryDraft(_ draft: RecoveryDraft) {
        guard let url = recoveryFileURL(for: draft.url),
              let data = try? JSONEncoder().encode(draft)
        else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func loadRecoveryDraft(for url: URL) -> RecoveryDraft? {
        guard let fileURL = recoveryFileURL(for: url),
              let data = try? Data(contentsOf: fileURL),
              let draft = try? JSONDecoder().decode(RecoveryDraft.self, from: data),
              draft.url.standardizedFileURL == url.standardizedFileURL
        else { return nil }
        return draft
    }

    private func removeRecoveryDraft(for url: URL) {
        recoveryWorkItems[url]?.cancel()
        recoveryWorkItems[url] = nil
        if let fileURL = recoveryFileURL(for: url) {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private func addRecent(_ url: URL) {
        let url = url.standardizedFileURL
        recentURLs.removeAll { $0 == url }
        recentURLs.insert(url, at: 0)
        recentURLs = Array(recentURLs.prefix(12))
        UserDefaults.standard.set(recentURLs.map(\.path), forKey: recentDefaultsKey)
    }

    private func setWorkspaceDirectory(_ url: URL, persistBookmark: Bool) {
        directoryRefreshWorkItem?.cancel()
        directoryRefreshWorkItem = nil
        directoryMonitor?.cancel()
        directoryMonitor = nil
        securityScopedDirectoryURL?.stopAccessingSecurityScopedResource()

        let standardizedURL = url.standardizedFileURL
        if standardizedURL.startAccessingSecurityScopedResource() {
            securityScopedDirectoryURL = standardizedURL
        } else {
            securityScopedDirectoryURL = nil
        }
        workspaceDirectoryURL = standardizedURL

        if persistBookmark,
           let data = try? standardizedURL.bookmarkData(
               options: [.withSecurityScope],
               includingResourceValuesForKeys: nil,
               relativeTo: nil
           ) {
            UserDefaults.standard.set(data, forKey: bookmarkDefaultsKey)
        }
        startMonitoring(directory: standardizedURL)
    }

    private func restoreWorkspaceBookmark() {
        guard let data = UserDefaults.standard.data(forKey: bookmarkDefaultsKey) else { return }
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else { return }
        setWorkspaceDirectory(url, persistBookmark: isStale)
    }

    private func startMonitoring(directory: URL?) {
        guard let directory else { return }
        directoryRefreshWorkItem?.cancel()
        directoryRefreshWorkItem = nil
        directoryMonitor?.cancel()
        directoryMonitor = nil

        let descriptor = open(directory.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor,
            eventMask: [.write, .extend, .attrib, .rename, .delete],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.scheduleDirectoryRefresh()
        }
        source.setCancelHandler {
            close(descriptor)
        }
        directoryMonitor = source
        source.resume()
    }

    private func scheduleDirectoryRefresh() {
        directoryRefreshWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.refreshFiles()
        }
        directoryRefreshWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: workItem)
    }

    private func detectExternalChangeIfNeeded() {
        guard !isPresentingExternalChangeAlert,
              let activeURL,
              FileManager.default.fileExists(atPath: activeURL.path),
              let diskText = try? readText(at: activeURL),
              let savedText = savedTexts[activeURL],
              diskText != savedText
        else { return }

        let draftText = draftTexts[activeURL] ?? savedText
        if dirtyURLs.contains(activeURL), draftText != savedText {
            isPresentingExternalChangeAlert = true
            defer { isPresentingExternalChangeAlert = false }

            autosaveWorkItems[activeURL]?.cancel()
            let alert = NSAlert()
            alert.alertStyle = .warning
            alert.messageText = AppSettings.currentLanguage == AppLanguage.english
                ? "File changed on disk"
                : "文件已在磁盘上被修改"
            alert.informativeText = activeURL.lastPathComponent
            alert.addButton(withTitle: AppSettings.currentLanguage == AppLanguage.english ? "Keep Mine" : "保留我的版本")
            alert.addButton(withTitle: AppSettings.currentLanguage == AppLanguage.english ? "Use Disk Version" : "载入磁盘版本")
            if alert.runModal() == .alertSecondButtonReturn {
                savedTexts[activeURL] = diskText
                draftTexts[activeURL] = diskText
                dirtyURLs.remove(activeURL)
                removeRecoveryDraft(for: activeURL)
                externalUpdate = WorkspaceExternalUpdate(url: activeURL, text: diskText)
            } else {
                savedTexts[activeURL] = diskText
                dirtyURLs.insert(activeURL)
                if activeURL != openedFileURL { scheduleAutosave(for: activeURL, text: draftText) }
            }
        } else {
            savedTexts[activeURL] = diskText
            draftTexts[activeURL] = diskText
            externalUpdate = WorkspaceExternalUpdate(url: activeURL, text: diskText)
        }
    }

    private func requestFilename(
        title: String,
        message: String,
        defaultName: String
    ) -> String? {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.addButton(withTitle: AppText.text(.confirm, language: AppSettings.currentLanguage))
        alert.addButton(withTitle: AppText.text(.cancel, language: AppSettings.currentLanguage))

        let textField = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        textField.stringValue = defaultName
        textField.selectText(nil)
        alert.accessoryView = textField

        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return textField.stringValue
    }

    private func normalizedMarkdownFilename(
        _ rawName: String,
        fallbackExtension: String
    ) -> String? {
        let trimmed = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.hasPrefix("."),
              !trimmed.contains("/"),
              !trimmed.contains(":")
        else {
            return nil
        }

        let fallback = markdownExtensions.contains(fallbackExtension.lowercased())
            ? fallbackExtension
            : "md"
        let enteredExtension = (trimmed as NSString).pathExtension.lowercased()

        guard !enteredExtension.isEmpty else {
            return "\(trimmed).\(fallback)"
        }

        if markdownExtensions.contains(enteredExtension) {
            return trimmed
        }

        let basename = (trimmed as NSString).deletingPathExtension
        guard !basename.isEmpty else { return nil }
        return "\(basename).md"
    }

    private func confirmDelete(_ item: WorkspaceFileItem) -> Bool {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = AppText.text(.deleteDocumentQuestion, language: AppSettings.currentLanguage)

        if unsavedNewURLs.contains(item.url.standardizedFileURL) {
            alert.informativeText = AppText.unsavedDeleteWarning(item.displayName, language: AppSettings.currentLanguage)
        } else {
            alert.informativeText = AppText.savedDeleteWarning(item.displayName, language: AppSettings.currentLanguage)
        }

        alert.addButton(withTitle: AppText.text(.delete, language: AppSettings.currentLanguage))
        alert.addButton(withTitle: AppText.text(.cancel, language: AppSettings.currentLanguage))
        alert.buttons.first?.hasDestructiveAction = true

        return alert.runModal() == .alertFirstButtonReturn
    }

    private func moveTrackedState(from oldURL: URL, to newURL: URL) {
        let oldURL = oldURL.standardizedFileURL
        let newURL = newURL.standardizedFileURL

        if let draftText = draftTexts.removeValue(forKey: oldURL) {
            draftTexts[newURL] = draftText
        }

        if let savedText = savedTexts.removeValue(forKey: oldURL) {
            savedTexts[newURL] = savedText
        }

        if dirtyURLs.contains(oldURL) {
            dirtyURLs.remove(oldURL)
            dirtyURLs.insert(newURL)
        }

        if unsavedNewURLs.contains(oldURL) {
            unsavedNewURLs.remove(oldURL)
            unsavedNewURLs.insert(newURL)
        }

        if let tabIndex = openTabURLs.firstIndex(of: oldURL) {
            openTabURLs[tabIndex] = newURL
        }

        autosaveWorkItems[oldURL]?.cancel()
        autosaveWorkItems[oldURL] = nil
        recoveryWorkItems[oldURL]?.cancel()
        recoveryWorkItems[oldURL] = nil
        removeRecoveryDraft(for: oldURL)
        if dirtyURLs.contains(newURL), let text = draftTexts[newURL] {
            scheduleRecoveryDraft(for: newURL, text: text)
        }
    }

    private func removeTrackedState(for url: URL) {
        let url = url.standardizedFileURL
        dirtyURLs.remove(url)
        unsavedNewURLs.remove(url)
        draftTexts.removeValue(forKey: url)
        savedTexts.removeValue(forKey: url)
        cachedDiskTexts.removeValue(forKey: url)
        openTabURLs.removeAll { $0 == url }
        autosaveWorkItems[url]?.cancel()
        autosaveWorkItems[url] = nil
        removeRecoveryDraft(for: url)
        recentURLs.removeAll { $0 == url }
        UserDefaults.standard.set(recentURLs.map(\.path), forKey: recentDefaultsKey)

        if activeURL == url {
            activeURL = nil
        }
    }

    private func activateFallback(
        afterRemoving removedURL: URL,
        updateText: (String) -> Void
    ) {
        let removedURL = removedURL.standardizedFileURL
        let candidates = files
            .map(\.url)
            .filter { $0 != removedURL }

        for candidate in candidates {
            let candidateURL = candidate.standardizedFileURL
            if let text = draftTexts[candidateURL]
                ?? savedTexts[candidateURL]
                ?? (try? readText(at: candidateURL)) {
                activeURL = candidateURL
                draftTexts[candidateURL] = text
                savedTexts[candidateURL] = savedTexts[candidateURL] ?? text
                updateText(text)
                return
            }
        }

        activeURL = nil
        updateText("")
    }
}
