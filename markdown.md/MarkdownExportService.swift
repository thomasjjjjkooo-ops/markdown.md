import AppKit
import UniformTypeIdentifiers
import WebKit

@MainActor
enum MarkdownExportService {
    private static var activeJobs: [UUID: MarkdownWebExportJob] = [:]

    static func copyHTML(markdown: String, preferences: AppAppearancePreferences) {
        let html = MarkdownHTMLDocumentBuilder.build(
            markdown: markdown,
            preferences: preferences,
            interactive: false
        )
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(html, forType: .html)
        pasteboard.setString(html, forType: .string)
    }

    static func exportHTML(
        markdown: String,
        suggestedURL: URL?,
        preferences: AppAppearancePreferences
    ) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = suggestedExportFilename(
            suggestedURL: suggestedURL,
            markdown: markdown,
            fileExtension: "html"
        )

        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let html = MarkdownHTMLDocumentBuilder.build(
                    markdown: markdown,
                    preferences: preferences,
                    interactive: false
                )
                try html.write(to: url, atomically: true, encoding: .utf8)
            } catch {
                presentError(
                    title: localized("Export Failed", "导出失败"),
                    message: error.localizedDescription
                )
            }
        }
    }

    static func exportPDF(
        markdown: String,
        baseURL: URL?,
        suggestedURL: URL?,
        preferences: AppAppearancePreferences
    ) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = suggestedExportFilename(
            suggestedURL: suggestedURL,
            markdown: markdown,
            fileExtension: "pdf"
        )

        panel.begin { response in
            guard response == .OK, let destinationURL = panel.url else { return }
            startWebJob(
                markdown: markdown,
                baseURL: baseURL,
                preferences: preferences,
                operation: .pdf(destinationURL)
            )
        }
    }

    static func printDocument(
        markdown: String,
        baseURL: URL?,
        preferences: AppAppearancePreferences
    ) {
        startWebJob(
            markdown: markdown,
            baseURL: baseURL,
            preferences: preferences,
            operation: .print
        )
    }

    private static func startWebJob(
        markdown: String,
        baseURL: URL?,
        preferences: AppAppearancePreferences,
        operation: MarkdownWebExportJob.Operation
    ) {
        let identifier = UUID()
        let job = MarkdownWebExportJob(
            identifier: identifier,
            html: MarkdownHTMLDocumentBuilder.build(
                markdown: markdown,
                preferences: preferences,
                interactive: false,
                useLocalAssets: LocalAssetSchemeHandler.hasBundledAssets
            ),
            baseURL: baseURL,
            operation: operation
        ) {
            activeJobs[identifier] = nil
        }
        activeJobs[identifier] = job
        job.start()
    }

    static func presentError(title: String, message: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        alert.runModal()
    }

    static func suggestedExportFilename(
        suggestedURL: URL?,
        markdown: String,
        fileExtension: String
    ) -> String {
        if let suggestedURL {
            let stem = suggestedURL.deletingPathExtension().lastPathComponent
            if !stem.isEmpty {
                return "\(stem).\(fileExtension)"
            }
        }
        if let headingFilename = MarkdownFilenameUtilities.suggestedFilename(
            from: markdown,
            fileExtension: fileExtension
        ) {
            return headingFilename
        }
        return "Document.\(fileExtension)"
    }

    private static func localized(_ english: String, _ chinese: String) -> String {
        AppSettings.currentLanguage == AppLanguage.english ? english : chinese
    }
}

@MainActor
private final class MarkdownWebExportJob: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
    enum Operation {
        case pdf(URL)
        case print
    }

    private let identifier: UUID
    private let html: String
    private let baseURL: URL?
    private let operation: Operation
    private let completion: () -> Void
    private let webView: WKWebView
    private let assetSchemeHandler: LocalAssetSchemeHandler
    private var messageProxy: ExportScriptMessageProxy?
    private var fallbackWorkItem: DispatchWorkItem?
    private var hasExecutedOperation = false

    init(
        identifier: UUID,
        html: String,
        baseURL: URL?,
        operation: Operation,
        completion: @escaping () -> Void
    ) {
        self.identifier = identifier
        self.html = html
        self.baseURL = baseURL
        self.operation = operation
        self.completion = completion
        self.assetSchemeHandler = LocalAssetSchemeHandler(baseDirectoryURL: baseURL)

        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        configuration.setURLSchemeHandler(assetSchemeHandler, forURLScheme: LocalAssetSchemeHandler.scheme)
        webView = WKWebView(frame: NSRect(x: 0, y: 0, width: 1024, height: 1320), configuration: configuration)
        super.init()

        let proxy = ExportScriptMessageProxy(target: self)
        self.messageProxy = proxy
        configuration.userContentController.add(proxy, name: "exportReady")
        webView.navigationDelegate = self
    }

    func start() {
        webView.loadHTMLString(html, baseURL: LocalAssetSchemeHandler.documentBaseURL)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        // Fallback timeout in case deferred CDN modules are slow or unavailable.
        fallbackWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            self?.performOperationIfNeeded()
        }
        fallbackWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "exportReady" else { return }
        // Let layout flush briefly after KaTeX/Mermaid DOM updates.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
            self?.performOperationIfNeeded()
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        finish(error: error)
    }

    func webView(
        _ webView: WKWebView,
        didFailProvisionalNavigation navigation: WKNavigation!,
        withError error: Error
    ) {
        finish(error: error)
    }

    private func performOperationIfNeeded() {
        guard !hasExecutedOperation else { return }
        hasExecutedOperation = true
        fallbackWorkItem?.cancel()
        fallbackWorkItem = nil

        switch operation {
        case .pdf(let destinationURL):
            let configuration = WKPDFConfiguration()
            webView.createPDF(configuration: configuration) { [weak self] result in
                guard let self else { return }
                do {
                    try result.get().write(to: destinationURL, options: .atomic)
                    self.finish()
                } catch {
                    self.finish(error: error)
                }
            }
        case .print:
            let printInfo = (NSPrintInfo.shared.copy() as? NSPrintInfo) ?? NSPrintInfo()
            printInfo.horizontalPagination = .fit
            printInfo.verticalPagination = .automatic
            let operation = NSPrintOperation(view: webView, printInfo: printInfo)
            operation.showsPrintPanel = true
            operation.showsProgressPanel = true
            operation.run()
            finish()
        }
    }

    private func finish(error: Error? = nil) {
        fallbackWorkItem?.cancel()
        fallbackWorkItem = nil
        if let error {
            MarkdownExportService.presentError(
                title: AppSettings.currentLanguage == AppLanguage.english ? "Export Failed" : "导出失败",
                message: error.localizedDescription
            )
        }
        webView.navigationDelegate = nil
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "exportReady")
        completion()
    }
}

private final class ExportScriptMessageProxy: NSObject, WKScriptMessageHandler {
    weak var target: MarkdownWebExportJob?

    init(target: MarkdownWebExportJob) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}
