//
//  RCBase.swift
//  RClick
//
//  Created by 李旭 on 2024/9/26.
//
import AppKit
import Foundation

protocol RCBase: Hashable, Identifiable, Codable {
    var id: String { get }
}

struct OpenWithApp: @MainActor RCBase {
    var id: String

    init(id: String = UUID().uuidString, appURL url: URL) {
        self.id = id
        self.url = url
        itemName = url.deletingPathExtension().lastPathComponent
    }

    var url: URL
    var itemName: String
    var inheritFromGlobalArguments = true
    var inheritFromGlobalEnvironment = true
    var arguments: [String] = []
    var environment: [String: String] = [:]
    /// 是否以新实例（新窗口）打开（对应 NSWorkspace.OpenConfiguration.createsNewApplicationInstance）
    var opensNewInstance = false
    /// 是否在 Finder 自定义工具栏菜单中显示
    var showInToolbar = true
    /// 是否在右键菜单中显示
    var showInContextMenu = true
    /// 选中文件交给该应用时是否改为打开所在目录（终端类行为）
    /// `nil` = 未手动设置，运行时按预设终端分类（AppPresets.terminalBundleIDs）兜底
    var opensContainingDir: Bool? = nil

    nonisolated var appName: String {
        FileManager.default.displayName(atPath: url.path)
    }

    nonisolated var name: String {
        itemName.isEmpty ? appName : itemName
    }
}

@MainActor
extension OpenWithApp {
    init?(bundleIdentifier identifier: String) {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: identifier) else {
            return nil
        }
        self.init(appURL: url)
    }

    static var vscode: OpenWithApp? {
        // 尝试多个 VS Code 变体的 bundle identifier
        let identifiers = [
            "com.microsoft.VSCode",
            "com.microsoft.VSCodeInsiders",
        ]
        if let id = identifiers.first(where: { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) != nil }),
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
            return OpenWithApp(appURL: url)
        }
        // 回退：搜索常见路径
        let commonPaths = [
            "/Applications/Visual Studio Code.app",
            "/Applications/Visual Studio Code - Insiders.app",
            NSHomeDirectory() + "/Applications/Visual Studio Code.app",
        ]
        for path in commonPaths {
            if FileManager.default.fileExists(atPath: path) {
                return OpenWithApp(appURL: URL(fileURLWithPath: path))
            }
        }
        return nil
    }
    static let terminal = OpenWithApp(bundleIdentifier: "com.apple.Terminal")
    static var defaultApps: [OpenWithApp] {
        [
            .terminal,
            vscode,
        ].compactMap { $0 }
    }
}


// MARK: - Common Directory Icon Resolution

/// 根据目录路径返回对应的 SF Symbol 图标名称
/// 优先使用直接的路径拼接比较（不受 iCloud 重定向影响），FileManager API 作为补充
nonisolated func iconForDirectory(url: URL) -> String {
    let resolvedPath = url.resolvingSymlinksInPath().path
    let fm = FileManager.default
    let home = fm.homeDirectoryForCurrentUser

    // 第一优先级：用户主目录下的标准子目录（直接路径拼接，不受 iCloud 影响）
    let userDirs: [(String, String)] = [
        ("Desktop", "desktopcomputer"),
        ("Documents", "doc"),
        ("Downloads", "arrow.down.circle"),
        ("Pictures", "photo"),
        ("Music", "music.note"),
        ("Movies", "film"),
        ("Library", "books.vertical"),
        ("Public", "person.2"),
        ("Sites", "globe"),
        ("Applications", "square.grid.2x2"),
    ]

    for (subPath, icon) in userDirs {
        if home.appendingPathComponent(subPath).resolvingSymlinksInPath().path == resolvedPath {
            return icon
        }
    }

    // 用户主目录
    if resolvedPath == home.resolvingSymlinksInPath().path {
        return "house.fill"
    }

    // 第二优先级：FileManager 标准目录（可能被 iCloud 重定向）
    let standardDirs: [(FileManager.SearchPathDirectory, String)] = [
        (.desktopDirectory, "desktopcomputer"),
        (.documentDirectory, "doc"),
        (.downloadsDirectory, "arrow.down.circle"),
        (.musicDirectory, "music.note"),
        (.moviesDirectory, "film"),
        (.picturesDirectory, "photo"),
        (.libraryDirectory, "books.vertical"),
    ]

    for (dir, icon) in standardDirs {
        if let standardURL = fm.urls(for: dir, in: .userDomainMask).first,
           standardURL.resolvingSymlinksInPath().path == resolvedPath {
            return icon
        }
    }

    // 系统级目录
    let systemPaths: [(String, String)] = [
        ("/Applications", "square.grid.2x2"),
        ("/System", "gearshape.2"),
        ("/Library", "building.columns"),
        ("/Users", "person.3"),
        ("/usr", "terminal"),
        ("/tmp", "clock"),
        ("/opt", "externaldrive"),
        ("/Volumes", "externaldrive"),
    ]

    for (sysPath, icon) in systemPaths {
        if URL(fileURLWithPath: sysPath).resolvingSymlinksInPath().path == resolvedPath {
            return icon
        }
    }

    // 默认图标
    return "folder"
}

// 常用目录
struct CommonDir: @MainActor RCBase {
    var id: String
    var name: String
    var url: URL
    var icon: String
    init(id: String, name: String, url: URL, icon: String) {
        self.id = id
        self.name = name
        self.url = url
        self.icon = icon
    }

    var displayName: String {
        switch id {
        case "desktop": return AppLocalization.localized("Desktop")
        case "documents": return AppLocalization.localized("Documents")
        case "downloads": return AppLocalization.localized("Downloads")
        case "applications": return AppLocalization.localized("Applications")
        case "home": return AppLocalization.localized("Home")
        default: return name
        }
    }
}

struct RCAction: @MainActor RCBase {
    static func == (lhs: RCAction, rhs: RCAction) -> Bool {
        lhs.id == rhs.id
    }

    var id: String

    var name: String
    var enabled = true
    var idx: Int
    var icon: String

    init(id: String, name: String, enabled: Bool = true, idx: Int, icon: String) {
        self.id = id
        self.name = name
        self.enabled = enabled
        self.idx = idx
        self.icon = icon
    }
}


extension RCAction {

    static let copyPath = RCAction(id: "copy-path", name: "Copy Path", enabled: true, idx: 0, icon: "doc.on.doc")
    static let copyFileName = RCAction(id: "copy-file-name", name: "Copy File Name", enabled: true, idx: 1, icon: "doc.text")
    static let deleteDirect = RCAction(id: "delete-direct", name: "Delete Direct", enabled: true, idx: 2, icon: "trash")
    static let hideFileDir = RCAction(id: "hide", name: "Hide", enabled: false, idx: 3, icon: "eye.slash")
    static let unhideFileDir = RCAction(id: "unhide", name: "Unhide", enabled: false, idx: 4, icon: "eye")
    static let airdrop = RCAction(id: "airdrop", name: "AirDrop", enabled: false, idx: 5, icon: "paperplane")

    static let all: [RCAction] = [.copyPath, .copyFileName, .deleteDirect, .airdrop, .hideFileDir, .unhideFileDir]
}

// New File Type
struct NewFile: @MainActor RCBase {
    static func == (lhs: NewFile, rhs: NewFile) -> Bool {
        lhs.id == rhs.id
    }

    var ext: String
    var name: String
    var enabled = true
    var idx: Int
    var icon: String
    var id: String
    var openApp: URL?
    var template: URL?

    init(ext: String, name: String, enabled: Bool = true, idx: Int, icon: String = "document", id: String = UUID().uuidString) {
        self.ext = ext
        self.name = name
        self.enabled = enabled
        self.idx = idx
        self.icon = icon
        self.id = id
    }
}


extension NewFile {
    static let all: [NewFile] = [
        // 办公文档 (matches iMenuX Screenshot 2 defaults)
        .docx, .xlsx, .pptx, .pages, .numbers, .key, .wps, .et, .dps,
        // 文本文档 (matches iMenuX Screenshot 3 defaults)
        .txt, .md, .rtf,
        // 编程语言
        .py, .swift, .js, .ts, .c, .cpp, .java, .go, .rs, .sh,
        // Web 开发
        .html, .css, .vue, .jsx, .tsx,
        // 数据配置
        .json, .yaml, .toml, .xml, .csv, .ini, .env,
    ]

    // Office
    static let docx = NewFile(ext: ".docx", name: "Word 文档", enabled: true, idx: 0, icon: "doc.richtext", id: "docx")
    static let xlsx = NewFile(ext: ".xlsx", name: "Excel 表格", enabled: true, idx: 1, icon: "tablecells", id: "xlsx")
    static let pptx = NewFile(ext: ".pptx", name: "PowerPoint 演示", enabled: true, idx: 2, icon: "rectangle.on.rectangle", id: "pptx")
    static let pages = NewFile(ext: ".pages", name: "Pages 文稿", enabled: false, idx: 3, icon: "doc.richtext", id: "pages")
    static let numbers = NewFile(ext: ".numbers", name: "Numbers 表格", enabled: false, idx: 4, icon: "tablecells", id: "numbers")
    static let key = NewFile(ext: ".key", name: "Keynote 演示", enabled: false, idx: 5, icon: "rectangle.on.rectangle", id: "key")
    static let wps = NewFile(ext: ".wps", name: "WPS 文字", enabled: true, idx: 6, icon: "doc.text", id: "wps")
    static let et = NewFile(ext: ".et", name: "WPS 表格", enabled: true, idx: 7, icon: "tablecells", id: "et")
    static let dps = NewFile(ext: ".dps", name: "WPS 演示", enabled: true, idx: 8, icon: "rectangle.on.rectangle", id: "dps")

    // Text
    static let txt = NewFile(ext: ".txt", name: "纯文本", enabled: true, idx: 9, icon: "doc.text", id: "txt")
    static let md = NewFile(ext: ".md", name: "Markdown", enabled: true, idx: 10, icon: "doc.richtext", id: "md")
    static let rtf = NewFile(ext: ".rtf", name: "富文本", enabled: false, idx: 11, icon: "doc.plaintext", id: "rtf")

    // Programming
    static let py = NewFile(ext: ".py", name: "Python", enabled: false, idx: 12, icon: "chevron.left.forwardslash.chevron.right", id: "py")
    static let swift = NewFile(ext: ".swift", name: "Swift", enabled: false, idx: 13, icon: "swift", id: "swift")
    static let js = NewFile(ext: ".js", name: "JavaScript", enabled: false, idx: 14, icon: "chevron.left.forwardslash.chevron.right", id: "js")
    static let ts = NewFile(ext: ".ts", name: "TypeScript", enabled: false, idx: 15, icon: "chevron.left.forwardslash.chevron.right", id: "ts")
    static let c = NewFile(ext: ".c", name: "C", enabled: false, idx: 16, icon: "chevron.left.forwardslash.chevron.right", id: "c")
    static let cpp = NewFile(ext: ".cpp", name: "C++", enabled: false, idx: 17, icon: "chevron.left.forwardslash.chevron.right", id: "cpp")
    static let java = NewFile(ext: ".java", name: "Java", enabled: false, idx: 18, icon: "chevron.left.forwardslash.chevron.right", id: "java")
    static let go = NewFile(ext: ".go", name: "Go", enabled: false, idx: 19, icon: "chevron.left.forwardslash.chevron.right", id: "go")
    static let rs = NewFile(ext: ".rs", name: "Rust", enabled: false, idx: 20, icon: "chevron.left.forwardslash.chevron.right", id: "rs")
    static let sh = NewFile(ext: ".sh", name: "Shell Script", enabled: false, idx: 21, icon: "terminal", id: "sh")

    // Web
    static let html = NewFile(ext: ".html", name: "HTML", enabled: false, idx: 22, icon: "globe", id: "html")
    static let css = NewFile(ext: ".css", name: "CSS", enabled: false, idx: 23, icon: "paintbrush", id: "css")
    static let vue = NewFile(ext: ".vue", name: "Vue", enabled: false, idx: 24, icon: "globe", id: "vue")
    static let jsx = NewFile(ext: ".jsx", name: "JSX", enabled: false, idx: 25, icon: "globe", id: "jsx")
    static let tsx = NewFile(ext: ".tsx", name: "TSX", enabled: false, idx: 26, icon: "globe", id: "tsx")

    // Data & Config
    static let json = NewFile(ext: ".json", name: "JSON", enabled: false, idx: 27, icon: "curlybraces", id: "json")
    static let yaml = NewFile(ext: ".yaml", name: "YAML", enabled: false, idx: 28, icon: "list.bullet.indent", id: "yaml")
    static let toml = NewFile(ext: ".toml", name: "TOML", enabled: false, idx: 29, icon: "gearshape", id: "toml")
    static let xml = NewFile(ext: ".xml", name: "XML", enabled: false, idx: 30, icon: "chevron.left.forwardslash.chevron.right", id: "xml")
    static let csv = NewFile(ext: ".csv", name: "CSV", enabled: false, idx: 31, icon: "tablecells", id: "csv")
    static let ini = NewFile(ext: ".ini", name: "INI", enabled: false, idx: 32, icon: "slider.horizontal.3", id: "ini")
    static let env = NewFile(ext: ".env", name: "ENV", enabled: false, idx: 33, icon: "key", id: "env")
}

extension NewFile {
    var displayName: String {
        switch id {
        case "docx": return AppLanguageHelper.text(zh: "Word 文档", en: "Word Document")
        case "xlsx": return AppLanguageHelper.text(zh: "Excel 表格", en: "Excel Spreadsheet")
        case "pptx": return AppLanguageHelper.text(zh: "PowerPoint 演示", en: "PowerPoint Presentation")
        case "pages": return AppLanguageHelper.text(zh: "Pages 文稿", en: "Pages Document")
        case "numbers": return AppLanguageHelper.text(zh: "Numbers 表格", en: "Numbers Spreadsheet")
        case "key": return AppLanguageHelper.text(zh: "Keynote 演示", en: "Keynote Presentation")
        case "wps": return AppLanguageHelper.text(zh: "WPS 文字", en: "WPS Writer")
        case "et": return AppLanguageHelper.text(zh: "WPS 表格", en: "WPS Spreadsheets")
        case "dps": return AppLanguageHelper.text(zh: "WPS 演示", en: "WPS Presentation")
        case "txt": return AppLanguageHelper.text(zh: "纯文本", en: "Plain Text")
        case "md": return "Markdown"
        case "rtf": return AppLanguageHelper.text(zh: "富文本", en: "Rich Text")
        default: return name
        }
    }
}

// MARK: - Menu Item Models for Extension Communication

/// Menu item for opening files with external applications
struct AppMenuItem: Codable {
    let id: String
    let name: String
    let icon: String
    let tag: Int
    let appURL: String?  // 应用路径，用于获取应用图标
    /// 是否以新实例打开（浏览器类 app 新开窗口而非新 tab）。
    /// 扩展端快链路直接打开 App 时需要这个字段。
    let opensNewInstance: Bool
    /// 是否在 Finder 自定义工具栏菜单中显示
    let showInToolbar: Bool
    /// 是否在右键菜单中显示
    let showInContextMenu: Bool
    /// 「选中文件时打开所在目录」显式开关；nil = 未手动设置（跟随预设终端分类）
    let opensContainingDir: Bool?

    init(id: String, name: String, icon: String, tag: Int, appURL: String? = nil, opensNewInstance: Bool = false,
         showInToolbar: Bool = true, showInContextMenu: Bool = true, opensContainingDir: Bool? = nil) {
        self.id = id
        self.name = name
        self.icon = icon
        self.tag = tag
        self.appURL = appURL
        self.opensNewInstance = opensNewInstance
        self.showInToolbar = showInToolbar
        self.showInContextMenu = showInContextMenu
        self.opensContainingDir = opensContainingDir
    }

    func isVisible(for trigger: MenuTrigger) -> Bool {
        trigger == .toolbar ? showInToolbar : showInContextMenu
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, icon, tag, appURL, opensNewInstance
        case showInToolbar, showInContextMenu, opensContainingDir
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        icon = try values.decode(String.self, forKey: .icon)
        tag = try values.decode(Int.self, forKey: .tag)
        appURL = try values.decodeIfPresent(String.self, forKey: .appURL)
        opensNewInstance = try values.decodeIfPresent(Bool.self, forKey: .opensNewInstance) ?? false
        showInToolbar = try values.decodeIfPresent(Bool.self, forKey: .showInToolbar) ?? true
        showInContextMenu = try values.decodeIfPresent(Bool.self, forKey: .showInContextMenu) ?? true
        opensContainingDir = try values.decodeIfPresent(Bool.self, forKey: .opensContainingDir)
    }

}

/// Menu item for custom actions (copy path, delete, etc.)
struct ActionMenuItem: Codable {
    let id: String
    let name: String
    let icon: String
    let tag: Int

    init(id: String, name: String, icon: String, tag: Int) {
        self.id = id
        self.name = name
        self.icon = icon
        self.tag = tag
    }
}

/// Menu item for creating new files
struct NewFileMenuItem: Codable {
    static let customFileId = "__rclick_custom_new_file"

    let id: String
    let name: String
    let ext: String
    let icon: String

    init(id: String, name: String, ext: String, icon: String) {
        self.id = id
        self.name = name
        self.ext = ext
        self.icon = icon
    }
}

/// Menu item for common directories
struct CommonDirMenuItem: Codable {
    let id: String
    let name: String
    let icon: String
    let url: String?  // 文件夹路径，用于获取文件夹图标

    init(id: String, name: String, icon: String, url: String? = nil) {
        self.id = id
        self.name = name
        self.icon = icon
        self.url = url
    }
}

// MARK: - Conversion Extensions

extension RCAction {
    /// 本地化显示名称
    var displayName: String {
        switch id {
        case "copy-path": return AppLocalization.localized("Copy Path")
        case "copy-file-name": return AppLocalization.localized("Copy File Name")
        case "delete-direct": return AppLocalization.localized("Delete Direct")
        case "hide": return AppLocalization.localized("Hide")
        case "unhide": return AppLocalization.localized("Unhide")
        case "airdrop": return AppLocalization.localized("AirDrop")
        default: return name
        }
    }

    /// Convert RCAction to ActionMenuItem for the extension
    func toActionMenuItem() -> ActionMenuItem {
        return ActionMenuItem(
            id: id,
            name: displayName,
            icon: icon,
            tag: idx
        )
    }
}

extension OpenWithApp {
    /// Convert OpenWithApp to AppMenuItem for the extension
    func toAppMenuItem() -> AppMenuItem {
        return AppMenuItem(
            id: id,
            name: name,
            icon: "app",
            tag: 0,
            appURL: url.path,
            opensNewInstance: opensNewInstance,
            showInToolbar: showInToolbar,
            showInContextMenu: showInContextMenu,
            opensContainingDir: opensContainingDir
        )
    }
}
