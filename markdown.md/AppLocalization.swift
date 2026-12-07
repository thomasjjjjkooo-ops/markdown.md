import Foundation

enum AppLanguage {
    static let chinese = "zh-Hans"
    static let english = "en"

    static func syncSystemPreference(_ language: String) {
        // Avoid mutating persistent AppleLanguages during unit/UI test runs.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil {
            return
        }
        let normalized = language == english ? english : chinese
        let current = UserDefaults.standard.stringArray(forKey: "AppleLanguages") ?? []
        if current.first != normalized {
            UserDefaults.standard.set([normalized], forKey: "AppleLanguages")
        }
    }
}

enum AppTextKey {
    case appLanguage
    case chinese
    case english
    case interfaceStyle
    case simpleMode
    case functionalMode
    case linkedSelectionHighlight
    case interfaceStyleNote
    case editorArea
    case previewArea
    case backgroundColor
    case font
    case fontSize
    case preserveMarkdownSoftBreaks
    case preserveMarkdownSoftBreaksNote
    case functionalBackground
    case backgroundTransparency
    case functionalBackgroundNote
    case defaultWindowSize
    case defaultWidth
    case defaultHeight
    case defaultWindowSizeNote
    case resetDefaults
    case systemSans
    case systemSerif
    case systemMonospaced
    case workspaceTabs
    case home
    case insert
    case view
    case headings
    case text
    case paragraph
    case link
    case code
    case structure
    case preview
    case keepLineBreaks
    case linkedHighlight
    case interface
    case documents
    case newMarkdownDocument
    case chooseFolder
    case refresh
    case untitledDocument
    case currentWindow
    case rename
    case delete
    case heading1
    case heading2
    case heading3
    case bold
    case italic
    case strikethrough
    case inlineCode
    case quote
    case unorderedList
    case orderedList
    case taskList
    case codeBlock
    case table
    case divider
    case placeholderText
    case linkText
    case tableHeader
    case tableContent
    case tableItem
    case tableDescription
    case renameDocument
    case renameDocumentMessage
    case confirm
    case cancel
    case deleteDocumentQuestion
    case menuMarkdown
    case menuGeminiAssistant
    case menuCommandPalette
    case menuQuickOpen
    case menuVisualTableEditor
    case menuFormatTable
    case menuFrontMatter
    case menuThemePreset
    case menuLanguage
    case menuImportTxt
    case menuExportHTML
    case menuExportPDF
    case menuCopyRenderedHTML
    case menuPrint
}

enum AppText {
    static func text(_ key: AppTextKey, language: String) -> String {
        if language == AppLanguage.english {
            return englishText(key)
        }
        return chineseText(key)
    }

    static func cannotReadFolder(language: String) -> String {
        language == AppLanguage.english ? "Unable to read folder" : "无法读取文件夹"
    }

    static func chooseFolderFirst(language: String) -> String {
        language == AppLanguage.english ? "Choose a folder first" : "请先选择文件夹"
    }

    static func cannotOpen(_ name: String, language: String) -> String {
        language == AppLanguage.english ? "Unable to open \(name)" : "无法打开 \(name)"
    }

    static func noSaveLocation(language: String) -> String {
        language == AppLanguage.english
            ? "The current document does not have a save location"
            : "当前文档还没有保存位置"
    }

    static func cannotSave(_ name: String, language: String) -> String {
        language == AppLanguage.english ? "Unable to save \(name)" : "无法保存 \(name)"
    }

    static func invalidFilename(language: String) -> String {
        language == AppLanguage.english ? "Invalid file name" : "文件名不可用"
    }

    static func duplicateFilename(language: String) -> String {
        language == AppLanguage.english
            ? "A document with that name already exists"
            : "已存在同名文档"
    }

    static func cannotRename(_ name: String, language: String) -> String {
        language == AppLanguage.english ? "Unable to rename \(name)" : "无法重命名 \(name)"
    }

    static func cannotDelete(_ name: String, language: String) -> String {
        language == AppLanguage.english ? "Unable to delete \(name)" : "无法删除 \(name)"
    }

    static func unsavedDeleteWarning(_ name: String, language: String) -> String {
        language == AppLanguage.english
            ? "\"\(name)\" has not been written to disk. Deleting it will remove the draft."
            : "“\(name)”还没有写入磁盘，删除后会直接移除。"
    }

    static func savedDeleteWarning(_ name: String, language: String) -> String {
        language == AppLanguage.english
            ? "\"\(name)\" will be moved to the Trash."
            : "“\(name)”会被移到废纸篓。"
    }

    static func newDocumentDefaultText(language: String) -> String {
        language == AppLanguage.english
            ? "# Untitled\n\nStart writing markdown here.\n"
            : "# 未命名\n\n在这里开始写 Markdown。\n"
    }

    private static func chineseText(_ key: AppTextKey) -> String {
        switch key {
        case .appLanguage: return "软件语言"
        case .chinese: return "中文"
        case .english: return "English"
        case .interfaceStyle: return "界面风格"
        case .simpleMode: return "简洁模式"
        case .functionalMode: return "功能模式"
        case .linkedSelectionHighlight: return "选中内容联动高亮"
        case .interfaceStyleNote: return "功能模式会增加文件管理栏和 Markdown 格式工具栏；简洁模式保留现有双栏样式。"
        case .editorArea: return "左侧编辑区"
        case .previewArea: return "右侧预览区"
        case .backgroundColor: return "背景色"
        case .font: return "字体"
        case .fontSize: return "字号"
        case .preserveMarkdownSoftBreaks: return "保留 Markdown 单换行"
        case .preserveMarkdownSoftBreaksNote: return "开启后，预览区会把段落内的单次换行显示为实际换行。关闭时保持标准 Markdown 折叠行为。"
        case .functionalBackground: return "功能模式背景"
        case .backgroundTransparency: return "背景透明度"
        case .functionalBackgroundNote: return "只影响功能模式的磨砂背景；数值越高，背景越透明。"
        case .defaultWindowSize: return "默认窗口尺寸"
        case .defaultWidth: return "默认宽度"
        case .defaultHeight: return "默认高度"
        case .defaultWindowSizeNote: return "新打开的文档窗口会优先使用这里设定的默认尺寸。"
        case .resetDefaults: return "恢复默认设置"
        case .systemSans: return "系统无衬线"
        case .systemSerif: return "系统衬线"
        case .systemMonospaced: return "系统等宽"
        case .workspaceTabs: return "工具区"
        case .home: return "主页"
        case .insert: return "插入"
        case .view: return "视图"
        case .headings: return "标题"
        case .text: return "文字"
        case .paragraph: return "段落"
        case .link: return "链接"
        case .code: return "代码"
        case .structure: return "结构"
        case .preview: return "预览"
        case .keepLineBreaks: return "保留换行"
        case .linkedHighlight: return "联动高亮"
        case .interface: return "界面"
        case .documents: return "文档"
        case .newMarkdownDocument: return "新建 Markdown 文档"
        case .chooseFolder: return "选择文件夹"
        case .refresh: return "刷新"
        case .untitledDocument: return "未命名文档"
        case .currentWindow: return "当前窗口"
        case .rename: return "重命名"
        case .delete: return "删除"
        case .heading1: return "H1"
        case .heading2: return "H2"
        case .heading3: return "H3"
        case .bold: return "加粗"
        case .italic: return "斜体"
        case .strikethrough: return "删除线"
        case .inlineCode: return "行内代码"
        case .quote: return "引用"
        case .unorderedList: return "项目列表"
        case .orderedList: return "编号列表"
        case .taskList: return "任务列表"
        case .codeBlock: return "代码块"
        case .table: return "表格"
        case .divider: return "分割线"
        case .placeholderText: return "文本"
        case .linkText: return "链接文字"
        case .tableHeader: return "标题"
        case .tableContent: return "内容"
        case .tableItem: return "项目"
        case .tableDescription: return "说明"
        case .renameDocument: return "重命名文档"
        case .renameDocumentMessage: return "请输入新的 Markdown 文件名。"
        case .confirm: return "确定"
        case .cancel: return "取消"
        case .deleteDocumentQuestion: return "删除文档？"
        case .menuMarkdown: return "Markdown"
        case .menuGeminiAssistant: return "Gemini AI 助手…"
        case .menuCommandPalette: return "命令面板…"
        case .menuQuickOpen: return "快速跳转文件…"
        case .menuVisualTableEditor: return "可视化表格编辑…"
        case .menuFormatTable: return "格式化当前表格"
        case .menuFrontMatter: return "Front Matter…"
        case .menuThemePreset: return "主题预设"
        case .menuLanguage: return "语言"
        case .menuImportTxt: return "从 TXT 转换并打开…"
        case .menuExportHTML: return "导出 HTML…"
        case .menuExportPDF: return "导出 PDF…"
        case .menuCopyRenderedHTML: return "复制渲染后的 HTML"
        case .menuPrint: return "打印…"
        }
    }

    private static func englishText(_ key: AppTextKey) -> String {
        switch key {
        case .appLanguage: return "Language"
        case .chinese: return "Chinese"
        case .english: return "English"
        case .interfaceStyle: return "Interface Style"
        case .simpleMode: return "Simple"
        case .functionalMode: return "Functional"
        case .linkedSelectionHighlight: return "Linked selection highlight"
        case .interfaceStyleNote: return "Functional mode adds a file manager and Markdown toolbar; Simple mode keeps the existing two-pane layout."
        case .editorArea: return "Editor"
        case .previewArea: return "Preview"
        case .backgroundColor: return "Background"
        case .font: return "Font"
        case .fontSize: return "Font size"
        case .preserveMarkdownSoftBreaks: return "Preserve Markdown soft breaks"
        case .preserveMarkdownSoftBreaksNote: return "When enabled, single line breaks inside paragraphs are shown as actual line breaks in the preview."
        case .functionalBackground: return "Functional Background"
        case .backgroundTransparency: return "Background transparency"
        case .functionalBackgroundNote: return "Only affects the frosted background in Functional mode. Higher values make the background more transparent."
        case .defaultWindowSize: return "Default Window Size"
        case .defaultWidth: return "Default width"
        case .defaultHeight: return "Default height"
        case .defaultWindowSizeNote: return "New document windows prefer the default size set here."
        case .resetDefaults: return "Reset Defaults"
        case .systemSans: return "System Sans"
        case .systemSerif: return "System Serif"
        case .systemMonospaced: return "System Monospaced"
        case .workspaceTabs: return "Toolbar"
        case .home: return "Home"
        case .insert: return "Insert"
        case .view: return "View"
        case .headings: return "Headings"
        case .text: return "Text"
        case .paragraph: return "Paragraph"
        case .link: return "Link"
        case .code: return "Code"
        case .structure: return "Structure"
        case .preview: return "Preview"
        case .keepLineBreaks: return "Line breaks"
        case .linkedHighlight: return "Linked highlight"
        case .interface: return "Interface"
        case .documents: return "Documents"
        case .newMarkdownDocument: return "New Markdown Document"
        case .chooseFolder: return "Choose Folder"
        case .refresh: return "Refresh"
        case .untitledDocument: return "Untitled Document"
        case .currentWindow: return "Current Window"
        case .rename: return "Rename"
        case .delete: return "Delete"
        case .heading1: return "H1"
        case .heading2: return "H2"
        case .heading3: return "H3"
        case .bold: return "Bold"
        case .italic: return "Italic"
        case .strikethrough: return "Strike"
        case .inlineCode: return "Inline Code"
        case .quote: return "Quote"
        case .unorderedList: return "Bullets"
        case .orderedList: return "Numbers"
        case .taskList: return "Tasks"
        case .codeBlock: return "Code Block"
        case .table: return "Table"
        case .divider: return "Divider"
        case .placeholderText: return "Text"
        case .linkText: return "Link text"
        case .tableHeader: return "Header"
        case .tableContent: return "Content"
        case .tableItem: return "Item"
        case .tableDescription: return "Description"
        case .renameDocument: return "Rename Document"
        case .renameDocumentMessage: return "Enter a new Markdown file name."
        case .confirm: return "OK"
        case .cancel: return "Cancel"
        case .deleteDocumentQuestion: return "Delete document?"
        case .menuMarkdown: return "Markdown"
        case .menuGeminiAssistant: return "Gemini AI Assistant…"
        case .menuCommandPalette: return "Command Palette…"
        case .menuQuickOpen: return "Quick Open…"
        case .menuVisualTableEditor: return "Visual Table Editor…"
        case .menuFormatTable: return "Format Table"
        case .menuFrontMatter: return "Front Matter…"
        case .menuThemePreset: return "Theme Preset"
        case .menuLanguage: return "Language"
        case .menuImportTxt: return "Import TXT to Markdown…"
        case .menuExportHTML: return "Export HTML…"
        case .menuExportPDF: return "Export PDF…"
        case .menuCopyRenderedHTML: return "Copy Rendered HTML"
        case .menuPrint: return "Print…"
        }
    }
}
