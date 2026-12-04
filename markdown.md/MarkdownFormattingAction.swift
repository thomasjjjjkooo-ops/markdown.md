import Foundation

enum MarkdownFormattingAction: String, CaseIterable, Identifiable {
    case heading1
    case heading2
    case heading3
    case bold
    case italic
    case strikethrough
    case inlineCode
    case link
    case quote
    case unorderedList
    case orderedList
    case taskList
    case codeBlock
    case table
    case divider

    var id: String { rawValue }

    var title: String {
        title(language: AppSettings.currentLanguage)
    }

    func title(language: String) -> String {
        switch self {
        case .heading1:
            return AppText.text(.heading1, language: language)
        case .heading2:
            return AppText.text(.heading2, language: language)
        case .heading3:
            return AppText.text(.heading3, language: language)
        case .bold:
            return AppText.text(.bold, language: language)
        case .italic:
            return AppText.text(.italic, language: language)
        case .strikethrough:
            return AppText.text(.strikethrough, language: language)
        case .inlineCode:
            return AppText.text(.inlineCode, language: language)
        case .link:
            return AppText.text(.link, language: language)
        case .quote:
            return AppText.text(.quote, language: language)
        case .unorderedList:
            return AppText.text(.unorderedList, language: language)
        case .orderedList:
            return AppText.text(.orderedList, language: language)
        case .taskList:
            return AppText.text(.taskList, language: language)
        case .codeBlock:
            return AppText.text(.codeBlock, language: language)
        case .table:
            return AppText.text(.table, language: language)
        case .divider:
            return AppText.text(.divider, language: language)
        }
    }

    var systemImage: String {
        switch self {
        case .heading1, .heading2, .heading3:
            return "textformat.size"
        case .bold:
            return "bold"
        case .italic:
            return "italic"
        case .strikethrough:
            return "strikethrough"
        case .inlineCode:
            return "chevron.left.forwardslash.chevron.right"
        case .link:
            return "link"
        case .quote:
            return "quote.opening"
        case .unorderedList:
            return "list.bullet"
        case .orderedList:
            return "list.number"
        case .taskList:
            return "checklist"
        case .codeBlock:
            return "curlybraces"
        case .table:
            return "tablecells"
        case .divider:
            return "minus"
        }
    }
}
