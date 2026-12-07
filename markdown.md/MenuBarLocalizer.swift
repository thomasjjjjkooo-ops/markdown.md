import AppKit
import Foundation

@MainActor
final class MenuBarLocalizer {
    static let shared = MenuBarLocalizer()

    private var observers: [NSObjectProtocol] = []
    private var isInstalled = false
    private var isApplying = false

    private struct BilingualTitle {
        let english: String
        let chinese: String
        let extraEnglishAliases: [String]
        let extraChineseAliases: [String]

        init(
            en: String,
            zh: String,
            enAliases: [String] = [],
            zhAliases: [String] = []
        ) {
            self.english = en
            self.chinese = zh
            self.extraEnglishAliases = enAliases
            self.extraChineseAliases = zhAliases
        }
    }

    private static let entries: [BilingualTitle] = [
        // Top-level menus
        .init(en: "File", zh: "文件"),
        .init(en: "Edit", zh: "编辑"),
        .init(en: "Format", zh: "格式"),
        .init(en: "View", zh: "显示"),
        .init(en: "Window", zh: "窗口"),
        .init(en: "Help", zh: "帮助"),

        // Application menu
        .init(en: "Settings…", zh: "设置…", enAliases: ["Settings...", "Preferences…", "Preferences..."], zhAliases: ["设置...", "偏好设置…", "偏好设置..."]),
        .init(en: "Services", zh: "服务"),
        .init(en: "Hide Others", zh: "隐藏其他"),
        .init(en: "Show All", zh: "全部显示"),

        // File menu
        .init(en: "New", zh: "新建"),
        .init(en: "New Window", zh: "新建窗口"),
        .init(en: "New Tab", zh: "新建标签页"),
        .init(en: "Open…", zh: "打开…", enAliases: ["Open..."], zhAliases: ["打开..."]),
        .init(en: "Open Recent", zh: "打开最近使用的文件"),
        .init(en: "Clear Menu", zh: "清除菜单"),
        .init(en: "Close", zh: "关闭"),
        .init(en: "Close Window", zh: "关闭窗口"),
        .init(en: "Close Tab", zh: "关闭标签页"),
        .init(en: "Close All", zh: "全部关闭"),
        .init(en: "Save", zh: "保存", zhAliases: ["存储"]),
        .init(en: "Save…", zh: "保存…", enAliases: ["Save..."], zhAliases: ["保存...", "存储…", "存储..."]),
        .init(en: "Save As…", zh: "另存为…", enAliases: ["Save As..."], zhAliases: ["另存为...", "存储为…", "存储为..."]),
        .init(en: "Save All", zh: "全部保存", zhAliases: ["全部存储"]),
        .init(en: "Duplicate", zh: "创建副本", zhAliases: ["复制"]),
        .init(en: "Rename…", zh: "重命名…", enAliases: ["Rename..."], zhAliases: ["重命名...", "重新命名…", "重新命名..."]),
        .init(en: "Move To…", zh: "移到…", enAliases: ["Move To..."], zhAliases: ["移到..."]),
        .init(en: "Revert To", zh: "复原到"),
        .init(en: "Last Saved", zh: "上次保存的版本", zhAliases: ["上次存储的版本"]),
        .init(en: "Last Opened", zh: "上次打开的版本"),
        .init(en: "Browse All Versions…", zh: "浏览所有版本…", enAliases: ["Browse All Versions..."], zhAliases: ["浏览所有版本..."]),
        .init(en: "Share", zh: "共享"),
        .init(en: "Page Setup…", zh: "页面设置…", enAliases: ["Page Setup..."], zhAliases: ["页面设置..."]),
        .init(en: "Print…", zh: "打印…", enAliases: ["Print..."], zhAliases: ["打印..."]),

        // Edit menu
        .init(en: "Undo", zh: "撤销"),
        .init(en: "Redo", zh: "重做"),
        .init(en: "Cut", zh: "剪切"),
        .init(en: "Copy", zh: "拷贝"),
        .init(en: "Paste", zh: "粘贴"),
        .init(en: "Paste and Match Style", zh: "粘贴并匹配样式"),
        .init(en: "Delete", zh: "删除"),
        .init(en: "Select All", zh: "全选"),
        .init(en: "Find", zh: "查找"),
        .init(en: "Find…", zh: "查找…", enAliases: ["Find..."], zhAliases: ["查找..."]),
        .init(en: "Find and Replace…", zh: "查找和替换…", enAliases: ["Find and Replace..."], zhAliases: ["查找和替换..."]),
        .init(en: "Find Next", zh: "查找下一个"),
        .init(en: "Find Previous", zh: "查找上一个"),
        .init(en: "Use Selection for Find", zh: "查找所选内容"),
        .init(en: "Jump to Selection", zh: "跳到所选内容"),
        .init(en: "Spelling and Grammar", zh: "拼写和语法"),
        .init(en: "Show Spelling and Grammar", zh: "显示拼写和语法"),
        .init(en: "Check Document Now", zh: "立即检查文稿"),
        .init(en: "Check Spelling While Typing", zh: "键入时检查拼写"),
        .init(en: "Check Grammar With Spelling", zh: "检查拼写和语法"),
        .init(en: "Correct Spelling Automatically", zh: "自动纠正拼写"),
        .init(en: "Substitutions", zh: "替换"),
        .init(en: "Show Substitutions", zh: "显示替换"),
        .init(en: "Smart Copy/Paste", zh: "智能拷贝/粘贴"),
        .init(en: "Smart Quotes", zh: "智能引号"),
        .init(en: "Smart Dashes", zh: "智能破折号"),
        .init(en: "Smart Links", zh: "智能链接"),
        .init(en: "Data Detectors", zh: "数据检测器"),
        .init(en: "Text Replacement", zh: "文本替换"),
        .init(en: "Transformations", zh: "转换"),
        .init(en: "Make Upper Case", zh: "变为大写"),
        .init(en: "Make Lower Case", zh: "变为小写"),
        .init(en: "Capitalize", zh: "首字母大写"),
        .init(en: "Speech", zh: "语音"),
        .init(en: "Start Speaking", zh: "开始朗读"),
        .init(en: "Stop Speaking", zh: "停止朗读"),
        .init(en: "Writing Tools", zh: "写作工具"),
        .init(en: "Show Writing Tools", zh: "显示写作工具"),
        .init(en: "Proofread", zh: "校对"),
        .init(en: "Rewrite", zh: "重写"),
        .init(en: "AutoFill", zh: "自动填充"),
        .init(en: "Contact…", zh: "联系人…", enAliases: ["Contact..."], zhAliases: ["联系人..."]),
        .init(en: "Passwords…", zh: "密码…", enAliases: ["Passwords..."], zhAliases: ["密码..."]),
        .init(en: "Credit Card…", zh: "信用卡…", enAliases: ["Credit Card..."], zhAliases: ["信用卡..."]),
        .init(en: "Start Dictation…", zh: "开始听写…", enAliases: ["Start Dictation..."], zhAliases: ["开始听写..."]),
        .init(en: "Emoji & Symbols", zh: "表情与符号"),

        // View menu
        .init(en: "Show Toolbar", zh: "显示工具栏"),
        .init(en: "Hide Toolbar", zh: "隐藏工具栏"),
        .init(en: "Customize Toolbar…", zh: "自定义工具栏…", enAliases: ["Customize Toolbar..."], zhAliases: ["自定义工具栏..."]),
        .init(en: "Show Sidebar", zh: "显示边栏"),
        .init(en: "Hide Sidebar", zh: "隐藏边栏"),
        .init(en: "Show Tab Bar", zh: "显示标签页栏"),
        .init(en: "Hide Tab Bar", zh: "隐藏标签页栏"),
        .init(en: "Show All Tabs", zh: "显示所有标签页"),
        .init(en: "Enter Full Screen", zh: "进入全屏幕"),
        .init(en: "Exit Full Screen", zh: "退出全屏幕"),

        // Window menu
        .init(en: "Minimize", zh: "最小化"),
        .init(en: "Minimize All", zh: "全部最小化"),
        .init(en: "Zoom", zh: "缩放"),
        .init(en: "Fill", zh: "填充"),
        .init(en: "Center", zh: "居中"),
        .init(en: "Move & Resize", zh: "移动与调整大小"),
        .init(en: "Left", zh: "左侧"),
        .init(en: "Right", zh: "右侧"),
        .init(en: "Top", zh: "顶部"),
        .init(en: "Bottom", zh: "底部"),
        .init(en: "Left & Right", zh: "左侧与右侧"),
        .init(en: "Right & Left", zh: "右侧与左侧"),
        .init(en: "Top & Bottom", zh: "顶部与底部"),
        .init(en: "Bottom & Top", zh: "底部与顶部"),
        .init(en: "Quarters", zh: "四分之一"),
        .init(en: "Arrange", zh: "排列"),
        .init(en: "Return to Previous Size", zh: "恢复为之前的大小"),
        .init(en: "Full Screen Tile", zh: "全屏平铺"),
        .init(en: "Left of Screen", zh: "屏幕左侧"),
        .init(en: "Right of Screen", zh: "屏幕右侧"),
        .init(en: "Tile Window to Left of Screen", zh: "将窗口拼贴到屏幕左侧"),
        .init(en: "Tile Window to Right of Screen", zh: "将窗口拼贴到屏幕右侧"),
        .init(en: "Move Window to Left Side of Screen", zh: "将窗口移到屏幕左侧"),
        .init(en: "Move Window to Right Side of Screen", zh: "将窗口移到屏幕右侧"),
        .init(en: "Replace Tiled Window", zh: "替换拼贴窗口"),
        .init(en: "Remove Window from Set", zh: "从组中移除窗口"),
        .init(en: "Show Previous Tab", zh: "显示上一个标签页"),
        .init(en: "Show Next Tab", zh: "显示下一个标签页"),
        .init(en: "Move Tab to New Window", zh: "将标签页移到新窗口"),
        .init(en: "Merge All Windows", zh: "合并所有窗口"),
        .init(en: "Bring All to Front", zh: "前置全部窗口"),
        .init(en: "Arrange in Front", zh: "前置全部窗口"),

        // Help menu
        .init(en: "Search", zh: "搜索"),
    ]

    private static let undoActionPairs: [(en: String, zh: String)] = [
        ("Typing", "键入"),
        ("Paste", "粘贴"),
        ("Cut", "剪切"),
        ("Delete", "删除"),
        ("Drag", "拖移"),
        ("Formatting", "格式化"),
        ("Replace", "替换"),
    ]

    private static let lookupTable: [String: BilingualTitle] = {
        var map: [String: BilingualTitle] = [:]
        for entry in entries {
            map[entry.english] = entry
            map[entry.chinese] = entry
            for alias in entry.extraEnglishAliases {
                map[alias] = entry
            }
            for alias in entry.extraChineseAliases {
                map[alias] = entry
            }
        }
        return map
    }()

    /// Submenus populated dynamically by macOS with third-party extensions/items that should not be rewritten.
    private static let skippedSubmenuTitles: Set<String> = [
        "Services", "服务",
        "Share", "共享",
    ]

    private static let openRecentSubmenuTitles: Set<String> = [
        "Open Recent", "打开最近使用的文件",
    ]

    func install() {
        guard !isInstalled else { return }
        isInstalled = true

        let center = NotificationCenter.default

        observers.append(
            center.addObserver(
                forName: NSApplication.didFinishLaunchingNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.applyCurrentLanguage()
                    // Re-apply once more after SwiftUI finishes building its menu bar
                    DispatchQueue.main.async {
                        self?.applyCurrentLanguage()
                    }
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: NSApplication.didBecomeActiveNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.applyCurrentLanguage()
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: UserDefaults.didChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in
                    self?.applyCurrentLanguage()
                }
            }
        )

        observers.append(
            center.addObserver(
                forName: NSMenu.didBeginTrackingNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    let language = AppSettings.currentLanguage
                    if let menu = notification.object as? NSMenu {
                        self.localize(menu: menu, language: language)
                    } else if let mainMenu = NSApp.mainMenu {
                        self.localizeMenuBar(mainMenu, language: language)
                    }
                }
            }
        )

        DispatchQueue.main.async { [weak self] in
            self?.applyCurrentLanguage()
        }
    }

    func applyCurrentLanguage() {
        apply(language: AppSettings.currentLanguage)
    }

    func apply(language: String) {
        guard let mainMenu = NSApp?.mainMenu else { return }
        localizeMenuBar(mainMenu, language: language)
    }

    func localizeMenuBar(_ mainMenu: NSMenu, language: String) {
        guard !isApplying else { return }
        isApplying = true
        defer { isApplying = false }

        let appName = resolvedAppName()

        for topItem in mainMenu.items {
            if let translatedTop = Self.translatedTitle(
                for: topItem.title,
                language: language,
                appName: appName
            ), topItem.title != translatedTop {
                topItem.title = translatedTop
            }

            if let submenu = topItem.submenu {
                if let translatedSubmenuTitle = Self.translatedTitle(
                    for: submenu.title,
                    language: language,
                    appName: appName
                ), submenu.title != translatedSubmenuTitle {
                    submenu.title = translatedSubmenuTitle
                }
                localize(menu: submenu, language: language, appName: appName)
            }
        }
    }

    private func localize(menu: NSMenu, language: String, appName: String? = nil) {
        let resolvedName = appName ?? resolvedAppName()

        if Self.skippedSubmenuTitles.contains(menu.title) {
            return
        }

        let isOpenRecent = Self.openRecentSubmenuTitles.contains(menu.title)

        for item in menu.items {
            if item.isSeparatorItem { continue }

            if isOpenRecent {
                // Only localize "Clear Menu" inside Open Recent; never touch recent file paths.
                if item.title == "Clear Menu" || item.title == "清除菜单" {
                    let target = language == AppLanguage.english ? "Clear Menu" : "清除菜单"
                    if item.title != target {
                        item.title = target
                    }
                }
                continue
            }

            if let translated = Self.translatedTitle(
                for: item.title,
                language: language,
                appName: resolvedName
            ), item.title != translated {
                item.title = translated
            }

            if let submenu = item.submenu {
                if let translatedSubTitle = Self.translatedTitle(
                    for: submenu.title,
                    language: language,
                    appName: resolvedName
                ), submenu.title != translatedSubTitle {
                    submenu.title = translatedSubTitle
                }
                localize(menu: submenu, language: language, appName: resolvedName)
            }
        }
    }

    nonisolated static func translatedTitle(
        for title: String,
        language: String,
        appName: String = "markdown.md"
    ) -> String? {
        let isEnglish = language == AppLanguage.english

        if let entry = lookupTable[title] {
            return isEnglish ? entry.english : entry.chinese
        }

        // Dynamic app-name menu items (About / Hide / Quit / Help)
        if title == "About \(appName)" || title == "关于 \(appName)" || title == "关于\(appName)" {
            return isEnglish ? "About \(appName)" : "关于 \(appName)"
        }
        if title == "Hide \(appName)" || title == "隐藏 \(appName)" || title == "隐藏\(appName)" {
            return isEnglish ? "Hide \(appName)" : "隐藏 \(appName)"
        }
        if title == "Quit \(appName)" || title == "退出 \(appName)" || title == "退出\(appName)" {
            return isEnglish ? "Quit \(appName)" : "退出 \(appName)"
        }
        if title == "\(appName) Help" || title == "\(appName) 帮助" || title == "\(appName)帮助" {
            return isEnglish ? "\(appName) Help" : "\(appName) 帮助"
        }

        // Dynamic Undo / Redo action titles (e.g. "Undo Typing" <-> "撤销键入")
        if let undoTranslated = translateUndoRedoTitle(title, isEnglish: isEnglish) {
            return undoTranslated
        }

        return nil
    }

    private nonisolated static func translateUndoRedoTitle(_ title: String, isEnglish: Bool) -> String? {
        if title.hasPrefix("Undo ") {
            let action = String(title.dropFirst("Undo ".count))
            if isEnglish { return title }
            if let pair = undoActionPairs.first(where: { $0.en == action }) {
                return "撤销\(pair.zh)"
            }
            return "撤销 \(action)"
        }
        if title.hasPrefix("撤销") && title.count > 2 {
            let rawAction = String(title.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if !isEnglish { return title }
            if let pair = undoActionPairs.first(where: { $0.zh == rawAction }) {
                return "Undo \(pair.en)"
            }
            return "Undo \(rawAction)"
        }
        if title.hasPrefix("Redo ") {
            let action = String(title.dropFirst("Redo ".count))
            if isEnglish { return title }
            if let pair = undoActionPairs.first(where: { $0.en == action }) {
                return "重做\(pair.zh)"
            }
            return "重做 \(action)"
        }
        if title.hasPrefix("重做") && title.count > 2 {
            let rawAction = String(title.dropFirst(2)).trimmingCharacters(in: .whitespaces)
            if !isEnglish { return title }
            if let pair = undoActionPairs.first(where: { $0.zh == rawAction }) {
                return "Redo \(pair.en)"
            }
            return "Redo \(rawAction)"
        }
        return nil
    }

    private func resolvedAppName() -> String {
        if let displayName = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String,
           !displayName.isEmpty {
            return displayName
        }
        if let bundleName = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String,
           !bundleName.isEmpty {
            return bundleName
        }
        return "markdown.md"
    }
}
