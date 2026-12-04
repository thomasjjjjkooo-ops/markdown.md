import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct GeminiAssistantRequest: Identifiable, Equatable {
    enum Tab: String, CaseIterable, Identifiable {
        case write
        case illustrate

        var id: String { rawValue }
    }

    let id = UUID()
    let initialTab: Tab
    let initialAction: GeminiWritingAction?

    init(initialTab: Tab = .write, initialAction: GeminiWritingAction? = nil) {
        self.initialTab = initialTab
        self.initialAction = initialAction
    }
}

struct GeminiAssistantSheet: View {
    @Binding var markdown: String
    let editorStatus: EditorStatus
    let baseURL: URL?
    let documentName: String?
    let imageAssetFolderMode: String
    let initialTab: GeminiAssistantRequest.Tab
    let initialAction: GeminiWritingAction?
    let onApplyResult: (String, NSRange) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(AppSettings.Keys.appLanguage)
    private var language = AppSettings.defaultAppLanguage
    @AppStorage(AppSettings.Keys.geminiModel)
    private var storedTextModel = AppSettings.defaultGeminiModel
    @AppStorage(AppSettings.Keys.geminiImageModel)
    private var storedImageModel = AppSettings.defaultGeminiImageModel

    @State private var selectedTab: GeminiAssistantRequest.Tab = .write
    @State private var apiKeyDraft = ""
    @State private var keySource: GeminiAPIKeyStore.Source = .missing
    @State private var showKeySavedNotice = false

    // Writing state
    @State private var promptInput = ""
    @State private var streamedOutput = ""
    @State private var thoughtSummary = ""
    @State private var showThoughtSummary = false
    @State private var isStreaming = false
    @State private var activeTask: Task<Void, Never>?
    @State private var lastInteractionID: String?
    @State private var lastUsage: GeminiUsage?
    @State private var turnCount = 0
    @State private var writingError: String?
    @State private var copiedTextFeedback = false

    // Image state
    @State private var imagePrompt = ""
    @State private var isGeneratingImage = false
    @State private var imageTask: Task<Void, Never>?
    @State private var generatedImage: GeminiGeneratedImage?
    @State private var previewNSImage: NSImage?
    @State private var imageError: String?
    @State private var imageStatusNotice: String?

    private let client = GeminiInteractionsClient()

    private var isEnglish: Bool {
        language == AppLanguage.english
    }

    private var selectedText: String {
        GeminiDocumentEditUtilities.selectedText(for: editorStatus, in: markdown)
    }

    private var hasSelection: Bool {
        !selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var activeTextModel: GeminiTextModel {
        GeminiTextModel(rawValue: storedTextModel) ?? .hydrogen
    }

    private var activeImageModel: GeminiImageModel {
        GeminiImageModel(rawValue: storedImageModel) ?? .nanoBanana21
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()

            if keySource == .missing {
                apiKeySetupBanner
                Divider()
            }

            if selectedTab == .write {
                writingWorkspace
            } else {
                illustrationWorkspace
            }
        }
        .frame(width: 740, height: 610)
        .onAppear {
            selectedTab = initialTab
            refreshKeySource()
            if selectedTab == .illustrate && imagePrompt.isEmpty {
                imagePrompt = GeminiDocumentEditUtilities.suggestedIllustrationPrompt(
                    selectedText: selectedText,
                    documentText: markdown,
                    language: language
                )
            }
            if selectedTab == .write, let action = initialAction, action != .custom {
                let instruction = action.defaultInstruction(language: language)
                if keySource != .missing {
                    runWritingPrompt(instruction: instruction)
                } else {
                    promptInput = instruction
                }
            }
        }
        .onDisappear {
            activeTask?.cancel()
            imageTask?.cancel()
        }
        .accessibilityIdentifier("markdown.geminiAssistant")
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: "sparkles")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("Gemini AI")
                    .font(.headline)
            }

            Picker("", selection: $selectedTab) {
                Label(isEnglish ? "Write" : "写作助手", systemImage: "text.badge.star")
                    .tag(GeminiAssistantRequest.Tab.write)
                Label(isEnglish ? "Illustrate" : "AI 配图", systemImage: "photo.badge.plus")
                    .tag(GeminiAssistantRequest.Tab.illustrate)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 220)

            Spacer()

            if selectedTab == .write {
                Picker("", selection: $storedTextModel) {
                    ForEach(GeminiTextModel.allCases) { model in
                        Text(model.displayName).tag(model.rawValue)
                    }
                }
                .labelsHidden()
                .frame(width: 176)
                .help(activeTextModel.subtitle(language: language))
            } else {
                Picker("", selection: $storedImageModel) {
                    ForEach(GeminiImageModel.allCases) { model in
                        Text(model.displayName).tag(model.rawValue)
                    }
                }
                .labelsHidden()
                .frame(width: 176)
                .help(activeImageModel.subtitle(language: language))
            }

            Button(isEnglish ? "Done" : "关闭") {
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(.bar)
    }

    // MARK: - Inline API Key Setup

    private var apiKeySetupBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "key.fill")
                    .foregroundStyle(.orange)
                Text(
                    isEnglish
                        ? "Configure your Gemini API key (stored securely in macOS Keychain, or set GEMINI_API_KEY)"
                        : "请先配置 Gemini API Key（将安全保存在 macOS 钥匙串中，或自动读取 GEMINI_API_KEY 环境变量）"
                )
                .font(.subheadline.weight(.medium))

                Spacer()

                if let url = URL(string: "https://aistudio.google.com/apikey") {
                    Link(isEnglish ? "Get Key ↗" : "获取 Key ↗", destination: url)
                        .font(.caption.weight(.medium))
                }
            }

            HStack(spacing: 8) {
                SecureField(
                    isEnglish ? "Paste your Gemini API key…" : "粘贴 Gemini API Key…",
                    text: $apiKeyDraft
                )
                .textFieldStyle(.roundedBorder)

                Button(isEnglish ? "Save Key" : "保存 Key") {
                    if GeminiAPIKeyStore.saveKey(apiKeyDraft) {
                        apiKeyDraft = ""
                        refreshKeySource()
                        showKeySavedNotice = true
                        writingError = nil
                        imageError = nil
                    }
                }
                .buttonStyle(.borderedProminent)
                .disabled(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color.orange.opacity(0.08))
    }

    // MARK: - Writing Workspace

    private var writingWorkspace: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Context & Thread Bar
            HStack(spacing: 8) {
                Label {
                    if hasSelection {
                        let count = (selectedText as NSString).length
                        Text(isEnglish ? "Selection (\(count) chars)" : "当前选区（\(count) 字符）")
                    } else {
                        let words = MarkdownTextUtilities.statistics(for: markdown).words
                        Text(isEnglish ? "Full Document (\(words) words)" : "整篇文档（\(words) 词）")
                    }
                } icon: {
                    Image(systemName: hasSelection ? "selection.pin.in.out" : "doc.text")
                }
                .font(.caption.weight(.medium))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Color.accentColor.opacity(0.12), in: Capsule())
                .foregroundStyle(Color.accentColor)

                if let _ = lastInteractionID, turnCount > 0 {
                    Label(
                        isEnglish ? "Thread active (\(turnCount) turn\(turnCount == 1 ? "" : "s"))" : "多轮上下文（第 \(turnCount) 轮）",
                        systemImage: "bubble.left.and.bubble.right"
                    )
                    .font(.caption)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(.primary.opacity(0.07), in: Capsule())
                    .foregroundStyle(.secondary)

                    Button(isEnglish ? "New Thread" : "开启新对话") {
                        resetWritingThread()
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                }

                Spacer()

                if showKeySavedNotice {
                    Label(isEnglish ? "Key saved" : "Key 已保存", systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }
            }

            // Quick Action Chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(GeminiWritingAction.quickActions) { action in
                        Button {
                            let instruction = action.defaultInstruction(language: language)
                            runWritingPrompt(instruction: instruction)
                        } label: {
                            Label(action.title(language: language), systemImage: action.systemImage)
                                .font(.system(size: 12, weight: .medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.primary.opacity(0.06), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .disabled(isStreaming)
                    }
                }
            }

            // Prompt Input
            HStack(spacing: 8) {
                TextField(
                    lastInteractionID == nil
                        ? (isEnglish ? "Ask Gemini to write, edit, translate, or structure Markdown…" : "输入写作指令，或让 Gemini 润色、总结、翻译、生成图表…")
                        : (isEnglish ? "Refine the result (e.g. \"Make it shorter\" or \"Add a code example\")…" : "继续微调结果（例如「再精简一点」「补充一个代码示例」）…"),
                    text: $promptInput
                )
                .textFieldStyle(.roundedBorder)
                .onSubmit {
                    submitCustomPrompt()
                }
                .disabled(isStreaming)

                if isStreaming {
                    Button {
                        cancelStreaming()
                    } label: {
                        Label(isEnglish ? "Stop" : "停止", systemImage: "stop.fill")
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button {
                        submitCustomPrompt()
                    } label: {
                        Label(
                            lastInteractionID == nil
                                ? (isEnglish ? "Generate" : "生成")
                                : (isEnglish ? "Refine" : "继续优化"),
                            systemImage: "sparkles"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(promptInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            // Error notice
            if let writingError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(writingError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                    Spacer()
                }
                .padding(8)
                .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            // Optional collapsible thought summary
            if !thoughtSummary.isEmpty {
                DisclosureGroup(
                    isEnglish ? "Reasoning Summary" : "思考摘要",
                    isExpanded: $showThoughtSummary
                ) {
                    ScrollView {
                        Text(thoughtSummary)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(.top, 4)
                    }
                    .frame(maxHeight: 72)
                }
                .font(.caption.weight(.medium))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
            }

            // Output Area
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(.primary.opacity(0.12), lineWidth: 1)
                    }

                if streamedOutput.isEmpty && !isStreaming {
                    VStack(spacing: 8) {
                        Image(systemName: "sparkles.rectangle.stack")
                            .font(.system(size: 28))
                            .foregroundStyle(.secondary.opacity(0.65))
                        Text(
                            isEnglish
                                ? "Pick a quick action above or type a custom instruction."
                                : "点击上方快捷指令，或输入自定义提示词开始创作。"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        Text(
                            isEnglish
                                ? "Powered by Gemini Interactions API (v1) with streaming & multi-turn refinement."
                                : "基于 Gemini Interactions API (v1)，支持实时流式输出与多轮上下文微调。"
                        )
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        Text(streamedOutput)
                            .font(.system(size: 13.5, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                            .padding(12)
                    }
                }
            }
            .frame(maxHeight: .infinity)

            // Footer Action Bar
            HStack(spacing: 8) {
                if isStreaming {
                    ProgressView()
                        .controlSize(.small)
                    Text(isEnglish ? "Streaming from \(activeTextModel.displayName)…" : "正在从 \(activeTextModel.displayName) 流式生成…")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let usage = lastUsage, let total = usage.totalTokens {
                    let inputTokens = usage.totalInputTokens ?? 0
                    let outputTokens = usage.totalOutputTokens ?? 0
                    Text(
                        isEnglish
                            ? "Tokens: \(total) (in \(inputTokens) · out \(outputTokens))"
                            : "Token 用量：\(total)（输入 \(inputTokens) · 输出 \(outputTokens)）"
                    )
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(streamedOutput, forType: .string)
                    copiedTextFeedback = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copiedTextFeedback = false
                    }
                } label: {
                    Label(
                        copiedTextFeedback
                            ? (isEnglish ? "Copied" : "已复制")
                            : (isEnglish ? "Copy" : "复制"),
                        systemImage: copiedTextFeedback ? "checkmark" : "doc.on.doc"
                    )
                }
                .disabled(streamedOutput.isEmpty)

                Button(isEnglish ? "Append" : "追加到文末") {
                    let edit = GeminiDocumentEditUtilities.appending(to: markdown, text: streamedOutput)
                    applyEdit(edit)
                }
                .disabled(streamedOutput.isEmpty || isStreaming)

                Button(isEnglish ? "Insert at Cursor" : "插入光标处") {
                    let edit = GeminiDocumentEditUtilities.insertingAtCursor(
                        in: markdown,
                        status: editorStatus,
                        text: streamedOutput
                    )
                    applyEdit(edit)
                }
                .disabled(streamedOutput.isEmpty || isStreaming)

                if hasSelection {
                    Button(isEnglish ? "Replace Selection" : "替换选区") {
                        let edit = GeminiDocumentEditUtilities.replacingSelection(
                            in: markdown,
                            status: editorStatus,
                            with: streamedOutput
                        )
                        applyEdit(edit)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(streamedOutput.isEmpty || isStreaming)
                }
            }
        }
        .padding(16)
    }

    // MARK: - Illustration Workspace

    private var illustrationWorkspace: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(
                    isEnglish
                        ? "Generate a cover image or inline illustration with \(activeImageModel.displayName)"
                        : "使用 \(activeImageModel.displayName) 为文档生成封面图或插画"
                )
                .font(.subheadline)
                .foregroundStyle(.secondary)

                Spacer()

                Button {
                    imagePrompt = GeminiDocumentEditUtilities.suggestedIllustrationPrompt(
                        selectedText: selectedText,
                        documentText: markdown,
                        language: language
                    )
                } label: {
                    Label(
                        isEnglish ? "Suggest from Document" : "根据文档推荐提示词",
                        systemImage: "wand.and.rays"
                    )
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }

            HStack(alignment: .top, spacing: 8) {
                TextEditor(text: $imagePrompt)
                    .font(.system(size: 13))
                    .frame(height: 68)
                    .padding(6)
                    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(.primary.opacity(0.14), lineWidth: 1)
                    }

                VStack(spacing: 6) {
                    if isGeneratingImage {
                        Button {
                            imageTask?.cancel()
                            isGeneratingImage = false
                        } label: {
                            Label(isEnglish ? "Cancel" : "取消", systemImage: "stop.fill")
                                .frame(width: 96)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        Button {
                            generateIllustration()
                        } label: {
                            Label(isEnglish ? "Generate" : "生成图片", systemImage: "sparkles")
                                .frame(width: 96)
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(imagePrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            }

            if let imageError {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.red)
                    Text(imageError)
                        .font(.caption)
                        .foregroundStyle(.red)
                        .textSelection(.enabled)
                    Spacer()
                }
                .padding(8)
                .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            }

            if let imageStatusNotice {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(imageStatusNotice)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
            }

            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Color(nsColor: .textBackgroundColor))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(.primary.opacity(0.12), lineWidth: 1)
                    }

                if isGeneratingImage {
                    VStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.regular)
                        Text(
                            isEnglish
                                ? "Rendering illustration with \(activeImageModel.displayName)…"
                                : "正在通过 \(activeImageModel.displayName) 生成插画…"
                        )
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                } else if let previewNSImage {
                    Image(nsImage: previewNSImage)
                        .resizable()
                        .scaledToFit()
                        .padding(12)
                } else {
                    VStack(spacing: 8) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 32))
                            .foregroundStyle(.secondary.opacity(0.6))
                        Text(
                            isEnglish
                                ? "Generated images can be saved directly to your document's Assets/ folder and embedded as Markdown."
                                : "生成的配图可直接保存到文档旁的 Assets/ 目录，并自动插入 Markdown 图片语法。"
                        )
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                    }
                }
            }
            .frame(maxHeight: .infinity)

            HStack(spacing: 8) {
                if baseURL == nil && generatedImage != nil {
                    Text(
                        isEnglish
                            ? "Save document first to auto-embed into Assets/, or use Save As…"
                            : "保存文档后可自动写入 Assets/ 目录，或使用「另存为…」"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }

                Spacer()

                Button(isEnglish ? "Copy Image" : "复制图片") {
                    guard let previewNSImage else { return }
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.writeObjects([previewNSImage])
                    imageStatusNotice = isEnglish ? "Image copied to clipboard." : "图片已复制到剪贴板。"
                }
                .disabled(previewNSImage == nil)

                Button(isEnglish ? "Save As…" : "另存为…") {
                    saveGeneratedImageViaPanel()
                }
                .disabled(generatedImage == nil)

                if let baseURL {
                    Button {
                        insertGeneratedImageIntoDocument(baseURL: baseURL)
                    } label: {
                        Label(
                            isEnglish ? "Save to Assets & Insert" : "保存到 Assets 并插入",
                            systemImage: "arrow.down.doc"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(generatedImage == nil)
                }
            }
        }
        .padding(16)
    }

    // MARK: - Actions

    private func refreshKeySource() {
        keySource = GeminiAPIKeyStore.keySource()
    }

    private func submitCustomPrompt() {
        let trimmed = promptInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        promptInput = ""
        runWritingPrompt(instruction: trimmed)
    }

    private func runWritingPrompt(instruction: String) {
        guard let apiKey = GeminiAPIKeyStore.loadKey() else {
            writingError = GeminiAPIError.missingAPIKey.localizedDescription
            refreshKeySource()
            return
        }

        activeTask?.cancel()
        writingError = nil
        streamedOutput = ""
        thoughtSummary = ""
        lastUsage = nil
        isStreaming = true

        let previousID = lastInteractionID
        let isFollowUp = previousID != nil
        let prompt = GeminiDocumentEditUtilities.buildPrompt(
            instruction: instruction,
            selectedText: selectedText,
            documentText: markdown,
            isFollowUp: isFollowUp
        )
        let model = activeTextModel

        activeTask = Task { @MainActor in
            do {
                let stream = client.streamInteraction(
                    apiKey: apiKey,
                    model: model,
                    input: prompt,
                    systemInstruction: GeminiDocumentEditUtilities.writingSystemInstruction,
                    previousInteractionID: previousID
                )

                for try await event in stream {
                    switch event {
                    case let .created(id):
                        lastInteractionID = id
                    case let .textDelta(chunk):
                        streamedOutput += chunk
                    case let .thoughtSummaryDelta(chunk):
                        thoughtSummary += chunk
                    case let .completed(id, usage):
                        if let id, !id.isEmpty {
                            lastInteractionID = id
                        }
                        lastUsage = usage
                    case let .error(message, code):
                        writingError = GeminiAPIError.streamError(message: message, code: code).localizedDescription
                    case .done:
                        break
                    }
                }

                if !streamedOutput.isEmpty {
                    turnCount += 1
                }
            } catch is CancellationError {
                // User cancelled
            } catch {
                writingError = error.localizedDescription
            }
            isStreaming = false
        }
    }

    private func cancelStreaming() {
        activeTask?.cancel()
        activeTask = nil
        isStreaming = false
    }

    private func resetWritingThread() {
        cancelStreaming()
        lastInteractionID = nil
        lastUsage = nil
        turnCount = 0
        streamedOutput = ""
        thoughtSummary = ""
        writingError = nil
    }

    private func applyEdit(_ edit: GeminiDocumentEditUtilities.EditResult) {
        markdown = edit.updatedMarkdown
        onApplyResult(edit.updatedMarkdown, edit.insertedRange)
        dismiss()
    }

    private func generateIllustration() {
        guard let apiKey = GeminiAPIKeyStore.loadKey() else {
            imageError = GeminiAPIError.missingAPIKey.localizedDescription
            refreshKeySource()
            return
        }

        let trimmedPrompt = imagePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else { return }

        imageTask?.cancel()
        imageError = nil
        imageStatusNotice = nil
        isGeneratingImage = true
        let model = activeImageModel

        imageTask = Task { @MainActor in
            do {
                let result = try await client.generateImage(
                    apiKey: apiKey,
                    model: model,
                    prompt: trimmedPrompt
                )
                generatedImage = result
                previewNSImage = NSImage(data: result.data)
            } catch is CancellationError {
                // User cancelled
            } catch {
                imageError = error.localizedDescription
            }
            isGeneratingImage = false
        }
    }

    private func insertGeneratedImageIntoDocument(baseURL: URL) {
        guard let generatedImage else { return }
        do {
            let snippet = try GeminiDocumentEditUtilities.saveGeneratedImageToAssets(
                generatedImage,
                altText: imagePrompt,
                baseURL: baseURL,
                documentName: documentName,
                imageAssetFolderMode: imageAssetFolderMode
            )
            let edit = GeminiDocumentEditUtilities.insertingAtCursor(
                in: markdown,
                status: editorStatus,
                text: "\n\(snippet)\n"
            )
            applyEdit(edit)
        } catch {
            imageError = error.localizedDescription
        }
    }

    private func saveGeneratedImageViaPanel() {
        guard let generatedImage else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "gemini-illustration.\(generatedImage.fileExtension)"
        panel.allowedContentTypes = [
            generatedImage.fileExtension == "jpg" ? .jpeg : .png
        ]
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        do {
            try generatedImage.data.write(to: destination, options: .atomic)
            imageStatusNotice = isEnglish
                ? "Saved to \(destination.lastPathComponent)."
                : "已保存到 \(destination.lastPathComponent)。"
        } catch {
            imageError = error.localizedDescription
        }
    }
}
