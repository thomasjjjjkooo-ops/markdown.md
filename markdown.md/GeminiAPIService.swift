import AppKit
import Foundation
import Security

// MARK: - Models

enum GeminiTextModel: String, CaseIterable, Identifiable, Sendable {
    case hydrogen = "gemini-4-hydrogen"
    case argon = "gemini-4-argon"
    case neon = "gemini-4-neon"
    case carbon = "gemini-4-carbon"
    case flashLite = "gemini-3.5-flash-lite"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .hydrogen: return "Gemini 4 Hydrogen"
        case .argon: return "Gemini 4 Argon"
        case .neon: return "Gemini 4 Neon"
        case .carbon: return "Gemini 4 Carbon"
        case .flashLite: return "Gemini 3.5 Flash-Lite"
        }
    }

    func subtitle(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .hydrogen: return en ? "Fast & balanced (Default)" : "快速均衡（默认）"
        case .argon: return en ? "Efficient frontier reasoning" : "高效前沿推理"
        case .neon: return en ? "Frontier intelligence" : "旗舰智能与高速完成"
        case .carbon: return en ? "Strongest deep reasoning" : "最强深度推理"
        case .flashLite: return en ? "Ultra-fast, lowest cost" : "极速低成本"
        }
    }
}

enum GeminiImageModel: String, CaseIterable, Identifiable, Sendable {
    case nanoBanana21 = "gemini-nano-banana-2.1"
    case nanoBananaPro = "gemini-3-pro-image"
    case nanoBanana2Lite = "gemini-3.1-flash-lite-image"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .nanoBanana21: return "Nano Banana 2.1"
        case .nanoBananaPro: return "Nano Banana Pro"
        case .nanoBanana2Lite: return "Nano Banana 2 Lite"
        }
    }

    func subtitle(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .nanoBanana21: return en ? "High-efficiency default" : "高效默认生图"
        case .nanoBananaPro: return en ? "Highest visual quality" : "高质量精绘"
        case .nanoBanana2Lite: return en ? "Ultra-fast drafts" : "极速草图生成"
        }
    }
}

// MARK: - Writing Presets

enum GeminiWritingAction: String, CaseIterable, Identifiable, Sendable {
    case continueWriting
    case polish
    case summarize
    case fixGrammar
    case translate
    case generateOutline
    case mermaidDiagram
    case markdownTable
    case custom

    var id: String { rawValue }

    static var quickActions: [GeminiWritingAction] {
        [
            .continueWriting,
            .polish,
            .summarize,
            .fixGrammar,
            .translate,
            .generateOutline,
            .mermaidDiagram,
            .markdownTable,
        ]
    }

    func title(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .continueWriting: return en ? "Continue" : "续写"
        case .polish: return en ? "Polish" : "润色优化"
        case .summarize: return en ? "Summarize" : "生成摘要"
        case .fixGrammar: return en ? "Fix Grammar" : "纠错校对"
        case .translate: return en ? "EN ↔ 中文" : "中英互译"
        case .generateOutline: return en ? "Outline" : "生成大纲"
        case .mermaidDiagram: return en ? "Mermaid" : "Mermaid 图表"
        case .markdownTable: return en ? "Table" : "转为表格"
        case .custom: return en ? "Custom" : "自定义"
        }
    }

    var systemImage: String {
        switch self {
        case .continueWriting: return "text.append"
        case .polish: return "wand.and.stars"
        case .summarize: return "text.quote"
        case .fixGrammar: return "checkmark.seal"
        case .translate: return "globe"
        case .generateOutline: return "list.bullet.indent"
        case .mermaidDiagram: return "point.3.connected.trianglepath.dotted"
        case .markdownTable: return "tablecells"
        case .custom: return "sparkles"
        }
    }

    func defaultInstruction(language: String) -> String {
        let en = language == AppLanguage.english
        switch self {
        case .continueWriting:
            return en
                ? "Continue writing naturally from where the text ends, matching its tone, structure, and Markdown style."
                : "顺着当前内容的语气、结构和 Markdown 风格自然续写下去，不要重复已有段落。"
        case .polish:
            return en
                ? "Polish and improve clarity, flow, and phrasing while preserving the original meaning and all Markdown syntax."
                : "润色并优化表达的清晰度、流畅度与专业度，保持原意和所有 Markdown 语法结构不变。"
        case .summarize:
            return en
                ? "Write a concise Markdown summary capturing the key points and takeaways."
                : "提炼核心观点与要点，输出结构清晰的 Markdown 摘要。"
        case .fixGrammar:
            return en
                ? "Fix grammar, spelling, punctuation, and awkward phrasing with minimal stylistic changes. Preserve Markdown formatting."
                : "修正错别字、语法、标点与不通顺的表述，尽量保持原有风格与 Markdown 格式不变。"
        case .translate:
            return en
                ? "Translate the Markdown content between English and Simplified Chinese (English -> Simplified Chinese, Chinese -> English). Preserve all Markdown formatting, code blocks, formulas, and links."
                : "在简体中文与英文之间互译（中文译为英文，英文译为简体中文），完整保留所有 Markdown 语法、代码块、公式与链接。"
        case .generateOutline:
            return en
                ? "Create a structured Markdown outline with clear headings and bullet points based on the context."
                : "根据上下文整理或生成层次清晰的 Markdown 文档大纲（含标题与要点列表）。"
        case .mermaidDiagram:
            return en
                ? "Create a clean, valid Mermaid diagram inside a ```mermaid fenced code block that visualizes the concepts or workflow in the text."
                : "根据文本中的概念或流程，生成一个规范且可直接渲染的 ```mermaid 代码块图表。"
        case .markdownTable:
            return en
                ? "Organize the key information from the text into a clean GitHub Flavored Markdown (GFM) table."
                : "将文本中的关键信息整理为一个规范的 GFM Markdown 表格。"
        case .custom:
            return ""
        }
    }
}

// MARK: - Keychain API Key Store

enum GeminiAPIKeyStore {
    private static let service = "com.markdown-md.gemini-api"
    private static let account = "gemini_api_key"

    enum Source: Equatable {
        case keychain
        case environment
        case missing
    }

    static func loadKey() -> String? {
        if let stored = loadKeychainKey(), !stored.isEmpty {
            return stored
        }
        if let env = ProcessInfo.processInfo.environment["GEMINI_API_KEY"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return env
        }
        return nil
    }

    static func keySource() -> Source {
        if let stored = loadKeychainKey(), !stored.isEmpty {
            return .keychain
        }
        if let env = ProcessInfo.processInfo.environment["GEMINI_API_KEY"]?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !env.isEmpty {
            return .environment
        }
        return .missing
    }

    static func loadKeychainKey() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess,
              let data = result as? Data,
              let key = String(data: data, encoding: .utf8)
        else {
            return nil
        }
        return key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    @discardableResult
    static func saveKey(_ rawKey: String) -> Bool {
        let key = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            return clearKey()
        }
        guard let data = key.data(using: .utf8) else { return false }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]

        let updateAttrs: [String: Any] = [
            kSecValueData as String: data,
        ]

        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttrs as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            return SecItemAdd(addQuery as CFDictionary, nil) == errSecSuccess
        }

        return false
    }

    @discardableResult
    static func clearKey() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        let status = SecItemDelete(query as CFDictionary)
        return status == errSecSuccess || status == errSecItemNotFound
    }
}

// MARK: - API Models & Errors

struct GeminiUsage: Equatable, Codable, Sendable {
    let totalInputTokens: Int?
    let totalOutputTokens: Int?
    let totalTokens: Int?

    enum CodingKeys: String, CodingKey {
        case totalInputTokens = "total_input_tokens"
        case totalOutputTokens = "total_output_tokens"
        case totalTokens = "total_tokens"
    }
}

enum GeminiStreamEvent: Equatable, Sendable {
    case created(interactionID: String)
    case textDelta(String)
    case thoughtSummaryDelta(String)
    case completed(interactionID: String?, usage: GeminiUsage?)
    case error(message: String, code: String?)
    case done
}

struct GeminiGeneratedImage: Equatable, Sendable {
    let data: Data
    let mimeType: String
    let interactionID: String?
    let caption: String?

    var fileExtension: String {
        switch mimeType.lowercased() {
        case "image/jpeg", "image/jpg": return "jpg"
        case "image/webp": return "webp"
        default: return "png"
        }
    }
}

enum GeminiAPIError: LocalizedError, Equatable {
    case missingAPIKey
    case invalidEndpoint
    case httpError(statusCode: Int, message: String)
    case streamError(message: String, code: String?)
    case emptyImageResponse
    case decodingFailed(String)

    var errorDescription: String? {
        let en = AppSettings.currentLanguage == AppLanguage.english
        switch self {
        case .missingAPIKey:
            return en
                ? "No Gemini API key configured. Add your key above or in Settings (⌘,)."
                : "尚未配置 Gemini API Key。请在上方或「设置 (⌘,)」中填写。"
        case .invalidEndpoint:
            return en ? "Invalid Gemini API endpoint URL." : "无效的 Gemini API 请求地址。"
        case let .httpError(statusCode, message):
            return en
                ? "Gemini API error (\(statusCode)): \(message)"
                : "Gemini API 请求失败（\(statusCode)）：\(message)"
        case let .streamError(message, code):
            if let code, !code.isEmpty {
                return en ? "Stream error (\(code)): \(message)" : "流式输出错误（\(code)）：\(message)"
            }
            return en ? "Stream error: \(message)" : "流式输出错误：\(message)"
        case .emptyImageResponse:
            return en
                ? "Gemini did not return an image for this prompt. Try describing the scene more concretely."
                : "Gemini 未能返回图片，请尝试更具体地描述画面内容。"
        case let .decodingFailed(detail):
            return en ? "Failed to parse Gemini response: \(detail)" : "解析 Gemini 响应失败：\(detail)"
        }
    }
}

// MARK: - Request & Response Payloads

struct GeminiInteractionRequestBody: Encodable, Sendable {
    let model: String
    let input: String
    let systemInstruction: String?
    let previousInteractionID: String?
    let stream: Bool?
    let store: Bool

    enum CodingKeys: String, CodingKey {
        case model
        case input
        case systemInstruction = "system_instruction"
        case previousInteractionID = "previous_interaction_id"
        case stream
        case store
    }
}

private struct GeminiSSEEnvelope: Decodable {
    let eventType: String?
    let interaction: InteractionPayload?
    let delta: DeltaPayload?
    let error: ErrorPayload?

    enum CodingKeys: String, CodingKey {
        case eventType = "event_type"
        case interaction
        case delta
        case error
    }

    struct InteractionPayload: Decodable {
        let id: String?
        let status: String?
        let usage: GeminiUsage?
    }

    struct DeltaPayload: Decodable {
        let type: String?
        let text: String?
        let content: ThoughtContentPayload?
    }

    struct ThoughtContentPayload: Decodable {
        let type: String?
        let text: String?
    }

    struct ErrorPayload: Decodable {
        let message: String?
        let code: String?
    }
}

private struct GeminiUnaryInteractionResponse: Decodable {
    let id: String?
    let status: String?
    let steps: [StepPayload]?
    let usage: GeminiUsage?

    struct StepPayload: Decodable {
        let type: String?
        let content: [ContentBlock]?
    }

    struct ContentBlock: Decodable {
        let type: String?
        let text: String?
        let data: String?
        let mimeType: String?

        enum CodingKeys: String, CodingKey {
            case type
            case text
            case data
            case mimeType = "mime_type"
        }
    }
}

private struct GeminiHTTPErrorEnvelope: Decodable {
    let error: InnerError?

    struct InnerError: Decodable {
        let message: String?
        let status: String?
        let code: Int?
    }
}

// MARK: - SSE Parser

enum GeminiSSEParser {
    /// Parses a single `data:` line payload from the Gemini Interactions API SSE stream.
    nonisolated static func parseDataPayload(_ rawPayload: String) -> GeminiStreamEvent? {
        let payload = rawPayload.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else { return nil }
        if payload == "[DONE]" {
            return .done
        }
        guard let data = payload.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(GeminiSSEEnvelope.self, from: data)
        else {
            return nil
        }

        switch envelope.eventType {
        case "interaction.created":
            if let id = envelope.interaction?.id, !id.isEmpty {
                return .created(interactionID: id)
            }
            return nil

        case "step.delta":
            guard let delta = envelope.delta else { return nil }
            switch delta.type {
            case "text":
                if let text = delta.text, !text.isEmpty {
                    return .textDelta(text)
                }
                return nil
            case "thought_summary":
                if let text = delta.content?.text, !text.isEmpty {
                    return .thoughtSummaryDelta(text)
                }
                return nil
            default:
                return nil
            }

        case "interaction.completed":
            return .completed(
                interactionID: envelope.interaction?.id,
                usage: envelope.interaction?.usage
            )

        case "error":
            let message = envelope.error?.message ?? "Unknown Gemini stream error"
            return .error(message: message, code: envelope.error?.code)

        default:
            return nil
        }
    }

    /// Parses a single SSE line (e.g. `data: {...}`). Returns `nil` for comments, `event:` headers, and blank lines.
    nonisolated static func parseLine(_ line: String) -> GeminiStreamEvent? {
        let trimmed = line.trimmingCharacters(in: .newlines)
        guard trimmed.hasPrefix("data:") else { return nil }
        let payload = String(trimmed.dropFirst(5))
        return parseDataPayload(payload)
    }
}

// MARK: - Interactions API Client

struct GeminiInteractionsClient: Sendable {
    static let defaultEndpoint = URL(string: "https://generativelanguage.googleapis.com/v1/interactions")!

    let endpoint: URL
    private let session: URLSession

    init(endpoint: URL = defaultEndpoint, session: URLSession = .shared) {
        self.endpoint = endpoint
        self.session = session
    }

    func buildRequest(
        apiKey: String,
        body: GeminiInteractionRequestBody
    ) throws -> URLRequest {
        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedKey.isEmpty else {
            throw GeminiAPIError.missingAPIKey
        }

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 180
        request.setValue(trimmedKey, forHTTPHeaderField: "x-goog-api-key")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if body.stream == true {
            request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        }

        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(body)
        return request
    }

    func streamInteraction(
        apiKey: String,
        model: GeminiTextModel,
        input: String,
        systemInstruction: String?,
        previousInteractionID: String? = nil
    ) -> AsyncThrowingStream<GeminiStreamEvent, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let payload = GeminiInteractionRequestBody(
                        model: model.rawValue,
                        input: input,
                        systemInstruction: systemInstruction,
                        previousInteractionID: previousInteractionID,
                        stream: true,
                        store: true
                    )
                    let request = try buildRequest(apiKey: apiKey, body: payload)
                    let (bytes, response) = try await session.bytes(for: request)

                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw GeminiAPIError.decodingFailed("Missing HTTP response")
                    }

                    guard (200...299).contains(httpResponse.statusCode) else {
                        var errorData = Data()
                        for try await byte in bytes {
                            errorData.append(byte)
                            if errorData.count > 16_384 { break }
                        }
                        let message = Self.extractErrorMessage(from: errorData, statusCode: httpResponse.statusCode)
                        throw GeminiAPIError.httpError(statusCode: httpResponse.statusCode, message: message)
                    }

                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        guard let event = GeminiSSEParser.parseLine(line) else { continue }
                        switch event {
                        case let .error(message, code):
                            throw GeminiAPIError.streamError(message: message, code: code)
                        case .done:
                            continuation.yield(.done)
                            continuation.finish()
                            return
                        default:
                            continuation.yield(event)
                        }
                    }

                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    func generateImage(
        apiKey: String,
        model: GeminiImageModel,
        prompt: String
    ) async throws -> GeminiGeneratedImage {
        let payload = GeminiInteractionRequestBody(
            model: model.rawValue,
            input: prompt,
            systemInstruction: nil,
            previousInteractionID: nil,
            stream: nil,
            store: true
        )
        let request = try buildRequest(apiKey: apiKey, body: payload)
        let (data, response) = try await session.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw GeminiAPIError.decodingFailed("Missing HTTP response")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = Self.extractErrorMessage(from: data, statusCode: httpResponse.statusCode)
            throw GeminiAPIError.httpError(statusCode: httpResponse.statusCode, message: message)
        }

        return try Self.decodeGeneratedImage(from: data)
    }

    nonisolated static func decodeGeneratedImage(from data: Data) throws -> GeminiGeneratedImage {
        let decoded: GeminiUnaryInteractionResponse
        do {
            decoded = try JSONDecoder().decode(GeminiUnaryInteractionResponse.self, from: data)
        } catch {
            throw GeminiAPIError.decodingFailed(error.localizedDescription)
        }

        var latestImage: (Data, String)?
        var captions: [String] = []

        for step in decoded.steps ?? [] where step.type == "model_output" {
            for block in step.content ?? [] {
                if block.type == "image",
                   let base64 = block.data,
                   let imageData = Data(base64Encoded: base64, options: .ignoreUnknownCharacters) {
                    latestImage = (imageData, block.mimeType ?? "image/png")
                } else if block.type == "text",
                          let text = block.text?.trimmingCharacters(in: .whitespacesAndNewlines),
                          !text.isEmpty {
                    captions.append(text)
                }
            }
        }

        guard let (imageData, mimeType) = latestImage else {
            throw GeminiAPIError.emptyImageResponse
        }

        return GeminiGeneratedImage(
            data: imageData,
            mimeType: mimeType,
            interactionID: decoded.id,
            caption: captions.isEmpty ? nil : captions.joined(separator: "\n")
        )
    }

    nonisolated static func extractErrorMessage(from data: Data, statusCode: Int) -> String {
        if let envelope = try? JSONDecoder().decode(GeminiHTTPErrorEnvelope.self, from: data),
           let message = envelope.error?.message,
           !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return message
        }
        if let rawText = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !rawText.isEmpty {
            return String(rawText.prefix(280))
        }
        return HTTPURLResponse.localizedString(forStatusCode: statusCode)
    }
}

// MARK: - Document Context, Prompting & Asset Utilities

enum GeminiDocumentEditUtilities {
    struct EditResult: Equatable {
        let updatedMarkdown: String
        let insertedRange: NSRange
    }

    static let writingSystemInstruction = """
    You are an expert Markdown writing assistant built into a native macOS Markdown editor (markdown.md).
    Return clean, well-structured GitHub Flavored Markdown ready to be inserted directly into the user's document.
    Do not wrap your entire answer in outer ```markdown fences unless the user explicitly asks for raw Markdown code.
    Preserve existing links, inline code, KaTeX math ($...$ / $$...$$), and YAML front matter when editing existing text.
    Respond in the same language as the document or user instruction unless translation is requested.
    """

    nonisolated static func clampedSelectionRange(for status: EditorStatus, in markdown: String) -> NSRange {
        let totalLength = (markdown as NSString).length
        let location = min(max(status.cursorLocation, 0), totalLength)
        let length = min(max(status.selectedLength, 0), max(totalLength - location, 0))
        return NSRange(location: location, length: length)
    }

    nonisolated static func selectedText(for status: EditorStatus, in markdown: String) -> String {
        let range = clampedSelectionRange(for: status, in: markdown)
        guard range.length > 0 else { return "" }
        return (markdown as NSString).substring(with: range)
    }

    nonisolated static func buildPrompt(
        instruction: String,
        selectedText: String,
        documentText: String,
        isFollowUp: Bool
    ) -> String {
        let cleanInstruction = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if isFollowUp {
            return cleanInstruction
        }

        let trimmedSelection = selectedText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedDocument = documentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if !trimmedSelection.isEmpty {
            let truncatedContext = String(trimmedDocument.prefix(6_000))
            return """
            Task: \(cleanInstruction)

            Selected text to operate on:
            <selection>
            \(trimmedSelection)
            </selection>

            Surrounding document context (for tone and consistency):
            <document>
            \(truncatedContext)
            </document>

            Output only the resulting Markdown for the selected text or requested artifact.
            """
        }

        if !trimmedDocument.isEmpty {
            let truncatedDocument = String(trimmedDocument.prefix(24_000))
            return """
            Task: \(cleanInstruction)

            Current Markdown document:
            <document>
            \(truncatedDocument)
            </document>

            Output clean Markdown ready to insert into the document.
            """
        }

        return cleanInstruction
    }

    nonisolated static func suggestedIllustrationPrompt(
        selectedText: String,
        documentText: String,
        language: String
    ) -> String {
        let source = selectedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? documentText
            : selectedText
        let plain = MarkdownTextUtilities.plainText(from: source)
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .prefix(4)
            .joined(separator: " ")

        let snippet = String(plain.prefix(220))
        if snippet.isEmpty {
            return language == AppLanguage.english
                ? "Minimalist editorial illustration with soft studio lighting, crisp geometry, 16:9 composition"
                : "极简编辑风插画，柔和工作室光线，构图精致清晰，16:9 画面比例"
        }
        return language == AppLanguage.english
            ? "Clean editorial header illustration for an article about: \(snippet). Crisp composition, harmonious colors, no embedded text."
            : "为以下主题绘制一张精致的编辑风配图：\(snippet)。构图简洁、色彩和谐、不包含文字水印。"
    }

    nonisolated static func replacingSelection(
        in markdown: String,
        status: EditorStatus,
        with replacement: String
    ) -> EditResult {
        let range = clampedSelectionRange(for: status, in: markdown)
        let mutable = NSMutableString(string: markdown)
        mutable.replaceCharacters(in: range, with: replacement)
        return EditResult(
            updatedMarkdown: mutable as String,
            insertedRange: NSRange(location: range.location, length: (replacement as NSString).length)
        )
    }

    nonisolated static func insertingAtCursor(
        in markdown: String,
        status: EditorStatus,
        text insertion: String
    ) -> EditResult {
        let range = clampedSelectionRange(for: status, in: markdown)
        let insertLocation = NSMaxRange(range)
        let mutable = NSMutableString(string: markdown)
        mutable.insert(insertion, at: insertLocation)
        return EditResult(
            updatedMarkdown: mutable as String,
            insertedRange: NSRange(location: insertLocation, length: (insertion as NSString).length)
        )
    }

    nonisolated static func appending(
        to markdown: String,
        text addition: String
    ) -> EditResult {
        let nsOriginal = markdown as NSString
        let prefixSeparator: String
        if markdown.isEmpty {
            prefixSeparator = ""
        } else if markdown.hasSuffix("\n\n") {
            prefixSeparator = ""
        } else if markdown.hasSuffix("\n") {
            prefixSeparator = "\n"
        } else {
            prefixSeparator = "\n\n"
        }
        let updated = markdown + prefixSeparator + addition
        let startLocation = nsOriginal.length + (prefixSeparator as NSString).length
        return EditResult(
            updatedMarkdown: updated,
            insertedRange: NSRange(location: startLocation, length: (addition as NSString).length)
        )
    }

    nonisolated static func relativeAssetFolder(
        imageAssetFolderMode: String,
        documentName: String?
    ) -> String {
        if imageAssetFolderMode == AppSettings.ImageAssetFolderMode.perDocument,
           let docName = documentName?.trimmingCharacters(in: .whitespacesAndNewlines),
           !docName.isEmpty {
            let safeDocFolder = docName
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
            return "Assets/\(safeDocFolder)"
        }
        return "Assets"
    }

    static func saveGeneratedImageToAssets(
        _ image: GeminiGeneratedImage,
        altText: String,
        baseURL: URL,
        documentName: String?,
        imageAssetFolderMode: String
    ) throws -> String {
        let relativeFolder = relativeAssetFolder(
            imageAssetFolderMode: imageAssetFolderMode,
            documentName: documentName
        )
        let assetsURL = baseURL.appendingPathComponent(relativeFolder, isDirectory: true)
        try FileManager.default.createDirectory(at: assetsURL, withIntermediateDirectories: true)

        let filename = "gemini-\(Int(Date().timeIntervalSince1970 * 1000))-\(UUID().uuidString.prefix(6)).\(image.fileExtension)"
        let destination = assetsURL.appendingPathComponent(filename)
        try image.data.write(to: destination, options: .atomic)

        let encodedFolder = relativeFolder.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? relativeFolder
        let sanitizedAlt = altText
            .replacingOccurrences(of: "[", with: "")
            .replacingOccurrences(of: "]", with: "")
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let finalAlt = sanitizedAlt.isEmpty ? "Gemini Illustration" : String(sanitizedAlt.prefix(60))
        return "![\(finalAlt)](\(encodedFolder)/\(filename))"
    }
}
