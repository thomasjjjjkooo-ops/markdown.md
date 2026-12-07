import AppKit
import Foundation
import SwiftUI
import UniformTypeIdentifiers

enum MarkdownFilenameUtilities {
    static let maxCharacterCount = 80
    static let maxUTF8ByteCount = 200

    private static let markdownExtensions: Set<String> = [
        "md", "markdown", "mdown", "mkd", "mkdn",
    ]

    private static let windowsReservedNames: Set<String> = [
        "CON", "PRN", "AUX", "NUL",
        "COM1", "COM2", "COM3", "COM4", "COM5", "COM6", "COM7", "COM8", "COM9",
        "LPT1", "LPT2", "LPT3", "LPT4", "LPT5", "LPT6", "LPT7", "LPT8", "LPT9",
    ]

    private static let openingHeadingRegex = try? NSRegularExpression(
        pattern: #"^[ ]{0,3}(#{1,6})[ \t]+(.+)$"#
    )

    private static let trailingClosingHashesRegex = try? NSRegularExpression(
        pattern: #"[ \t]+#+[ \t]*$"#
    )

    /// Extracts the opening ATX heading (`#` ... `######`) from the first non-empty content line
    /// (after optional UTF-8 BOM and YAML front matter) and optimizes it into a clean, safe filename stem.
    nonisolated static func suggestedFilenameStem(from markdown: String) -> String? {
        guard let rawHeading = openingHeadingText(from: markdown) else {
            return nil
        }
        return optimizeFilenameStem(rawHeading)
    }

    /// Returns a full filename (e.g. `"Coaching Overview & Date Note.md"`) derived from the opening heading.
    nonisolated static func suggestedFilename(
        from markdown: String,
        fileExtension: String = "md"
    ) -> String? {
        guard let stem = suggestedFilenameStem(from: markdown) else {
            return nil
        }
        let cleanedExt = fileExtension.trimmingCharacters(in: CharacterSet(charactersIn: ". \t\r\n"))
        guard !cleanedExt.isEmpty else { return stem }
        return "\(stem).\(cleanedExt)"
    }

    /// Extracts the raw heading content if the first non-empty line at the beginning of the document
    /// (skipping optional UTF-8 BOM and YAML front matter) is an ATX Markdown heading (`#`..`######`).
    nonisolated static func openingHeadingText(from markdown: String) -> String? {
        guard !markdown.isEmpty else { return nil }

        var working = markdown
        if working.hasPrefix("\u{FEFF}") {
            working.removeFirst()
        }

        let nsMarkdown = working as NSString
        let totalLength = nsMarkdown.length
        guard totalLength > 0, let regex = openingHeadingRegex else { return nil }

        var location = MarkdownTextUtilities.frontMatterRange(in: working).map(NSMaxRange) ?? 0

        while location < totalLength {
            let lineRange = nsMarkdown.lineRange(for: NSRange(location: location, length: 0))
            let rawLine = nsMarkdown.substring(with: lineRange)
                .trimmingCharacters(in: .newlines)

            if rawLine.trimmingCharacters(in: .whitespaces).isEmpty {
                let next = NSMaxRange(lineRange)
                if next <= location { break }
                location = next
                continue
            }

            let nsLine = rawLine as NSString
            guard let match = regex.firstMatch(
                in: rawLine,
                range: NSRange(location: 0, length: nsLine.length)
            ), match.numberOfRanges >= 3 else {
                // First non-empty line is not a #/## heading.
                return nil
            }

            var content = nsLine.substring(with: match.range(at: 2))
                .trimmingCharacters(in: .whitespaces)

            // Strip optional CommonMark closing hash sequence preceded by whitespace (e.g. "## Title ##")
            if let closingRegex = trailingClosingHashesRegex {
                let nsContent = content as NSString
                content = closingRegex.stringByReplacingMatches(
                    in: content,
                    range: NSRange(location: 0, length: nsContent.length),
                    withTemplate: ""
                )
            }

            content = content.trimmingCharacters(in: .whitespaces)
            // Reject lines like "# ###" where content is solely hashes
            if content.isEmpty || content.allSatisfy({ $0 == "#" }) {
                return nil
            }

            return content
        }

        return nil
    }

    /// Strips inline Markdown markup and sanitizes characters, whitespace, extensions, and length
    /// to produce a clean cross-platform filename stem.
    nonisolated static func optimizeFilenameStem(_ rawTitle: String) -> String? {
        var text = stripInlineMarkdown(from: rawTitle)

        // Replace control characters, newlines, and tabs with spaces
        text = text.unicodeScalars.map { scalar -> String in
            if CharacterSet.controlCharacters.contains(scalar) || CharacterSet.newlines.contains(scalar) {
                return " "
            }
            return String(scalar)
        }.joined()

        // Preserve compact date/time/ratio separators such as 2026/12/07, 14:30, CI/CD
        text = replacing(pattern: #"(?<=\S)[/\\](?=\S)"#, in: text, with: "-")
        text = replacing(pattern: #"(?<=\d):(?=\d)"#, in: text, with: "-")

        // Convert remaining path/title separator illegal characters to spaced dash
        text = replacing(pattern: #"[ \t]*[/\\:|][ \t]*"#, in: text, with: " - ")

        // Remove remaining filesystem-illegal characters (* ? " < >)
        text = replacing(pattern: #"[*?"<>]+"#, in: text, with: " ")

        // Normalize whitespace (including NBSP -> single ASCII space)
        text = replacing(pattern: #"[\s\u00A0]+"#, in: text, with: " ")

        // Collapse duplicate separator runs like " - - "
        text = replacing(pattern: #"(?:[ ]*-[ ]*){2,}"#, in: text, with: " - ")

        text = trimFilenameEdges(text)

        // Avoid double extensions like "README.md.md"
        if let dotIndex = text.lastIndex(of: ".") {
            let ext = String(text[text.index(after: dotIndex)...]).lowercased()
            let beforeDot = String(text[..<dotIndex])
            if markdownExtensions.contains(ext),
               !beforeDot.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                text = trimFilenameEdges(beforeDot)
            }
        }

        text = truncateCleanly(text, maxCharacters: maxCharacterCount, maxUTF8Bytes: maxUTF8ByteCount)
        text = trimFilenameEdges(text)

        guard !text.isEmpty, text != ".", text != ".." else {
            return nil
        }

        let upperBase = text.split(separator: ".").first.map { String($0).uppercased() } ?? text.uppercased()
        if windowsReservedNames.contains(upperBase) {
            return nil
        }

        return text
    }

    private nonisolated static func stripInlineMarkdown(from raw: String) -> String {
        var text = raw

        let patterns: [(String, String)] = [
            // Footnote references: [^1]
            (#"\[\^[^\]]+\]"#, ""),
            // WikiLinks with alias: [[Target|Display]] -> Display
            (#"\[\[[^|\]]+\|([^\]]+)\]\]"#, "$1"),
            // WikiLinks: [[Target]] -> Target
            (#"\[\[([^\]]+)\]\]"#, "$1"),
            // Images: ![alt](url) -> alt
            (#"!\[([^\]]*)\]\([^)]*\)"#, "$1"),
            // Links: [label](url) -> label
            (#"\[([^\]]+)\]\([^)]*\)"#, "$1"),
            // Reference links: [label][ref] -> label
            (#"\[([^\]]+)\]\[[^\]]*\]"#, "$1"),
            // Inline HTML tags
            (#"</?[A-Za-z][^>]*>"#, ""),
            // Inline code spans
            (#"`+([^`]+)`+"#, "$1"),
            // Strikethrough
            (#"~~([^~]+)~~"#, "$1"),
            // Bold + italic / bold / italic with *
            (#"\*\*\*([^*]+)\*\*\*"#, "$1"),
            (#"\*\*([^*]+)\*\*"#, "$1"),
            (#"\*([^*]+)\*"#, "$1"),
            // Bold + italic / bold / italic with _ (preserving snake_case identifiers)
            (#"___([^_]+)___"#, "$1"),
            (#"__([^_]+)__"#, "$1"),
            (#"(?<![A-Za-z0-9])_([^_]+)_(?![A-Za-z0-9])"#, "$1"),
            // Inline math $expr$ (unescaped)
            (#"(?<!\\)\$([^$]+)\$"#, "$1"),
            // Unescape Markdown backslash escapes
            (#"\\([\\`*_{}\[\]()#+\-.!~|>$&])"#, "$1"),
        ]

        for (pattern, template) in patterns {
            text = replacing(pattern: pattern, in: text, with: template)
        }

        return text
    }

    private nonisolated static func trimFilenameEdges(_ input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)

        // Strip leading dots (avoid hidden dotfiles on macOS) and dangling hyphens/spaces
        while let first = text.first, first == "." || first == " " || first == "-" {
            text.removeFirst()
        }

        // Strip trailing dots, spaces, and dangling hyphens left by sanitization
        while let last = text.last, last == "." || last == " " || last == "-" {
            text.removeLast()
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private nonisolated static func truncateCleanly(
        _ input: String,
        maxCharacters: Int,
        maxUTF8Bytes: Int
    ) -> String {
        guard input.count > maxCharacters || input.utf8.count > maxUTF8Bytes else {
            return input
        }

        var result = ""
        result.reserveCapacity(min(input.count, maxCharacters))
        var byteCount = 0

        for character in input {
            let charBytes = character.utf8.count
            if result.count + 1 > maxCharacters || byteCount + charBytes > maxUTF8Bytes {
                break
            }
            result.append(character)
            byteCount += charBytes
        }

        // If truncated inside an English/Latin word, try backing up to the last space within the final 25%
        if let lastSpace = result.lastIndex(of: " ") {
            let prefixCount = result.distance(from: result.startIndex, to: lastSpace)
            if prefixCount >= Int(Double(result.count) * 0.72) {
                result = String(result[..<lastSpace])
            }
        }

        while let last = result.last,
              last == " " || last == "-" || last == "." || last == "," || last == "、" || last == "&" {
            result.removeLast()
        }

        return result
    }

    private nonisolated static func replacing(
        pattern: String,
        in text: String,
        with template: String
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let ns = text as NSString
        return regex.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: ns.length),
            withTemplate: template
        )
    }
}

/// Synchronizes an unsaved `NSDocument`'s `displayName` and Save Panel default filename
/// with the document's opening Markdown heading (`#` / `##` / ...).
struct DocumentSaveFilenameSynchronizer: NSViewRepresentable {
    let documentText: String
    let fileURL: URL?

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> FilenameSyncObserverView {
        let view = FilenameSyncObserverView()
        view.coordinator = context.coordinator
        context.coordinator.update(documentText: documentText, fileURL: fileURL, window: view.window)
        return view
    }

    func updateNSView(_ nsView: FilenameSyncObserverView, context: Context) {
        nsView.coordinator = context.coordinator
        context.coordinator.update(documentText: documentText, fileURL: fileURL, window: nsView.window)
    }

    static func dismantleNSView(_ nsView: FilenameSyncObserverView, coordinator: Coordinator) {
        coordinator.stopObserving()
    }

    @MainActor
    final class Coordinator: NSObject {
        private var documentText = ""
        private var fileURL: URL?
        private weak var observedWindow: NSWindow?
        private var sheetObserver: NSObjectProtocol?
        private var didOverrideUntitledDisplayName = false

        func update(documentText: String, fileURL: URL?, window: NSWindow?) {
            self.documentText = documentText
            self.fileURL = fileURL
            attachWindowIfNeeded(window)
            applySuggestedDocumentName()
        }

        func attachWindowIfNeeded(_ window: NSWindow?) {
            guard window !== observedWindow else { return }
            stopObserving()
            observedWindow = window
            guard let window else { return }

            sheetObserver = NotificationCenter.default.addObserver(
                forName: NSWindow.willBeginSheetNotification,
                object: window,
                queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.applySuggestedNameToSaveSheetIfNeeded()
                }
            }
            applySuggestedDocumentName()
        }

        func stopObserving() {
            if let sheetObserver {
                NotificationCenter.default.removeObserver(sheetObserver)
                self.sheetObserver = nil
            }
            observedWindow = nil
        }

        private func applySuggestedDocumentName() {
            guard let window = observedWindow,
                  let document = window.windowController?.document as? NSDocument
            else { return }

            // Never override the name of an already-saved document on disk.
            if fileURL != nil || document.fileURL != nil {
                if didOverrideUntitledDisplayName {
                    document.displayName = nil
                    didOverrideUntitledDisplayName = false
                }
                return
            }

            if let suggestedStem = MarkdownFilenameUtilities.suggestedFilenameStem(from: documentText) {
                if document.displayName != suggestedStem {
                    document.displayName = suggestedStem
                }
                didOverrideUntitledDisplayName = true
            } else if didOverrideUntitledDisplayName {
                document.displayName = nil
                didOverrideUntitledDisplayName = false
            }
        }

        private func applySuggestedNameToSaveSheetIfNeeded() {
            guard fileURL == nil,
                  let window = observedWindow,
                  let document = window.windowController?.document as? NSDocument,
                  document.fileURL == nil,
                  let suggestedFilename = MarkdownFilenameUtilities.suggestedFilename(
                      from: documentText,
                      fileExtension: "md"
                  )
            else { return }

            guard let savePanel = (window.attachedSheet ?? window.sheets.last) as? NSSavePanel,
                  !(savePanel is NSOpenPanel)
            else { return }

            // Only update markdown save panels (do not interfere with HTML/PDF export panels).
            let allowsMarkdown = savePanel.allowedContentTypes.isEmpty
                || savePanel.allowedContentTypes.contains(.markdownText)
                || savePanel.allowedContentTypes.contains(where: { $0.preferredFilenameExtension == "md" })
            guard allowsMarkdown else { return }

            let currentName = savePanel.nameFieldStringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if Self.isGenericUntitledFilename(currentName) {
                savePanel.nameFieldStringValue = suggestedFilename
            }
        }

        static func isGenericUntitledFilename(_ filename: String) -> Bool {
            if filename.isEmpty { return true }
            let base = (filename as NSString).deletingPathExtension
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = base.lowercased()
            if normalized == "untitled" || base == "未命名" {
                return true
            }
            if normalized.range(of: #"^untitled[ \-_]*\d*$"#, options: .regularExpression) != nil {
                return true
            }
            if base.range(of: #"^未命名[ \-_]*\d*$"#, options: .regularExpression) != nil {
                return true
            }
            return false
        }
    }
}

final class FilenameSyncObserverView: NSView {
    weak var coordinator: DocumentSaveFilenameSynchronizer.Coordinator?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.coordinator?.attachWindowIfNeeded(self.window)
        }
    }
}
