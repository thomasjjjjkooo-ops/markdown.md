import AppKit
import Foundation

enum MarkdownSelectionMapper {
    static func previewRange(
        forMarkdown markdown: String,
        selectedRange: NSRange,
        previewText: String
    ) -> NSRange? {
        let markdownLength = (markdown as NSString).length
        guard markdownLength > 0, !previewText.isEmpty else { return nil }
        let safeRange = clampedRange(selectedRange, length: markdownLength)

        if safeRange.length > 0 {
            let selectedMarkdown = (markdown as NSString).substring(with: safeRange)
            let candidates = [
                plainText(fromMarkdown: selectedMarkdown),
                strippedMarkdownText(selectedMarkdown),
                selectedMarkdown,
            ]

            if let match = firstMatchingRange(
                candidates,
                in: previewText,
                preferredRatio: Double(safeRange.location) / Double(max(markdownLength, 1))
            ) {
                return match
            }
        }

        let lineText = lineText(in: markdown, at: safeRange.location)
        let lineCandidates = [
            plainText(fromMarkdown: lineText),
            strippedMarkdownText(lineText),
            lineText,
        ]

        if let match = firstMatchingRange(
            lineCandidates,
            in: previewText,
            preferredRatio: Double(safeRange.location) / Double(max(markdownLength, 1))
        ) {
            return expandedLineRange(for: match, in: previewText)
        }

        return proportionalLineRange(
            sourceLocation: safeRange.location,
            sourceLength: markdownLength,
            targetText: previewText
        )
    }

    static func markdownRange(
        forMarkdown markdown: String,
        previewText: String,
        selectedRange: NSRange
    ) -> NSRange? {
        let markdownLength = (markdown as NSString).length
        let previewLength = (previewText as NSString).length
        guard markdownLength > 0, previewLength > 0 else { return nil }
        let safeRange = clampedRange(selectedRange, length: previewLength)

        if safeRange.length > 0 {
            let selectedPreview = (previewText as NSString).substring(with: safeRange)
            if let match = firstMatchingRange(
                [selectedPreview],
                in: markdown,
                preferredRatio: Double(safeRange.location) / Double(max(previewLength, 1))
            ) {
                return expandedLineRange(for: match, in: markdown)
            }
        }

        let lineText = lineText(in: previewText, at: safeRange.location)
        if let match = firstMatchingRange(
            [lineText],
            in: markdown,
            preferredRatio: Double(safeRange.location) / Double(max(previewLength, 1))
        ) {
            return expandedLineRange(for: match, in: markdown)
        }

        return proportionalLineRange(
            sourceLocation: safeRange.location,
            sourceLength: previewLength,
            targetText: markdown
        )
    }

    static func clampedRange(_ range: NSRange, length: Int) -> NSRange {
        guard length > 0 else { return NSRange(location: 0, length: 0) }
        let location = min(max(range.location, 0), length)
        let availableLength = max(length - location, 0)
        let safeLength = min(max(range.length, 0), availableLength)
        return NSRange(location: location, length: safeLength)
    }

    static func expandedLineRange(for range: NSRange, in text: String) -> NSRange {
        let nsText = text as NSString
        guard nsText.length > 0 else { return NSRange(location: 0, length: 0) }
        let location = min(range.location, max(nsText.length - 1, 0))
        return nsText.lineRange(for: NSRange(location: location, length: 0))
    }

    private static func firstMatchingRange(
        _ candidates: [String],
        in text: String,
        preferredRatio: Double
    ) -> NSRange? {
        for candidate in candidates {
            if let range = matchingRange(for: candidate, in: text, preferredRatio: preferredRatio) {
                return range
            }
        }

        return nil
    }

    private static func matchingRange(
        for candidate: String,
        in text: String,
        preferredRatio: Double
    ) -> NSRange? {
        let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let nsText = text as NSString
        if let directRange = nearestOccurrence(
            of: trimmed,
            in: nsText,
            preferredRatio: preferredRatio
        ) {
            return directRange
        }

        let tokens = trimmed
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { $0.count >= 3 }
            .sorted { $0.count > $1.count }

        for token in tokens.prefix(4) {
            if let tokenRange = nearestOccurrence(
                of: token,
                in: nsText,
                preferredRatio: preferredRatio
            ) {
                return tokenRange
            }
        }

        return nil
    }

    private static func nearestOccurrence(
        of candidate: String,
        in text: NSString,
        preferredRatio: Double
    ) -> NSRange? {
        var matches: [NSRange] = []
        var searchRange = NSRange(location: 0, length: text.length)
        while searchRange.length > 0 {
            let range = text.range(
                of: candidate,
                options: [.caseInsensitive, .diacriticInsensitive],
                range: searchRange
            )
            guard range.location != NSNotFound else { break }
            matches.append(range)
            let nextLocation = range.location + max(range.length, 1)
            searchRange = NSRange(
                location: nextLocation,
                length: max(text.length - nextLocation, 0)
            )
        }
        let target = Double(text.length) * min(max(preferredRatio, 0), 1)
        return matches.min {
            abs(Double($0.location) - target) < abs(Double($1.location) - target)
        }
    }

    private static func plainText(fromMarkdown markdown: String) -> String {
        MarkdownTextUtilities.plainText(from: markdown)
    }

    private static func strippedMarkdownText(_ markdown: String) -> String {
        var text = markdown
        let replacements: [(String, String)] = [
            (#"(?m)^#{1,6}\s+"#, ""),
            (#"(?m)^\s{0,3}>\s?"#, ""),
            (#"(?m)^\s*[-*+]\s+"#, ""),
            (#"(?m)^\s*\d+\.\s+"#, ""),
            (#"(?m)^\s*-\s+\[[ xX]\]\s+"#, ""),
            (#"\*\*([^*]+)\*\*"#, "$1"),
            (#"__([^_]+)__"#, "$1"),
            (#"\*([^*]+)\*"#, "$1"),
            (#"_([^_]+)_"#, "$1"),
            (#"~~([^~]+)~~"#, "$1"),
            (#"`([^`]+)`"#, "$1"),
            (#"\[([^\]]+)\]\([^)]+\)"#, "$1"),
            (#"!\[([^\]]*)\]\([^)]+\)"#, "$1"),
        ]

        for (pattern, template) in replacements {
            text = text.replacingOccurrences(
                of: pattern,
                with: template,
                options: .regularExpression
            )
        }

        return text
    }

    private static func lineText(in text: String, at location: Int) -> String {
        let nsText = text as NSString
        guard nsText.length > 0 else { return "" }
        let lineLocation = min(max(location, 0), nsText.length - 1)
        let lineRange = nsText.lineRange(for: NSRange(location: lineLocation, length: 0))
        return nsText.substring(with: lineRange)
    }

    private static func proportionalLineRange(
        sourceLocation: Int,
        sourceLength: Int,
        targetText: String
    ) -> NSRange? {
        let targetLength = (targetText as NSString).length
        guard sourceLength > 0, targetLength > 0 else { return nil }
        let ratio = Double(min(max(sourceLocation, 0), sourceLength)) / Double(sourceLength)
        let targetLocation = Int((Double(targetLength) * ratio).rounded(.down))
        let safeLocation = min(max(targetLocation, 0), targetLength - 1)
        return expandedLineRange(
            for: NSRange(location: safeLocation, length: 0),
            in: targetText
        )
    }
}
