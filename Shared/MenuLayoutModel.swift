//
//  MenuLayoutModel.swift
//  RClick
//
//  Unified top-level context menu order, scope, terminal, image conversion,
//  cut-paste buffer, and file template category models shared by main app
//  and FinderSync extension.
//

import Foundation

// MARK: - Top-Level Context Menu Items

nonisolated enum TopLevelMenuItemID: String, Codable, CaseIterable, Identifiable, Sendable {
    case newFile = "new-file"
    case moveTo = "move-to"
    case copyTo = "copy-to"
    case copyPath = "copy-path"
    case copyFileName = "copy-file-name"
    case goTo = "go-to"
    case openApp = "open-app"
    case archive = "archive"
    case airdrop = "airdrop"
    case sendAliasDesktop = "send-alias-desktop"
    case setWallpaper = "set-wallpaper"
    case deleteDirect = "delete-direct"
    case openTerminal = "open-terminal"
    case cutPaste = "cut-paste"
    case convertImage = "convert-image"
    case devTools = "dev-tools"

    var id: String { rawValue }

    var defaultTitle: String {
        switch self {
        case .newFile: return "新建文件"
        case .moveTo: return "移动到"
        case .copyTo: return "拷贝到"
        case .copyPath: return "复制路径"
        case .copyFileName: return "拷贝文件名称"
        case .goTo: return "前往"
        case .openApp: return "打开应用"
        case .archive: return "压缩/解压"
        case .airdrop: return "隔空传送"
        case .sendAliasDesktop: return "发送快捷方式到桌面"
        case .setWallpaper: return "设置为桌面壁纸"
        case .deleteDirect: return "彻底删除"
        case .openTerminal: return "在终端中打开"
        case .cutPaste: return "剪切/粘贴"
        case .convertImage: return "图片格式转换"
        case .devTools: return "开发者工具"
        }
    }

    var englishTitle: String {
        switch self {
        case .newFile: return "New File"
        case .moveTo: return "Move To"
        case .copyTo: return "Copy To"
        case .copyPath: return "Copy Path"
        case .copyFileName: return "Copy File Name"
        case .goTo: return "Go To"
        case .openApp: return "Open With"
        case .archive: return "Compress / Extract"
        case .airdrop: return "AirDrop"
        case .sendAliasDesktop: return "Send Alias to Desktop"
        case .setWallpaper: return "Set as Desktop Wallpaper"
        case .deleteDirect: return "Delete Permanently"
        case .openTerminal: return "Open in Terminal"
        case .cutPaste: return "Cut / Paste"
        case .convertImage: return "Convert Image"
        case .devTools: return "Developer Tools"
        }
    }

    var localizedTitle: String {
        if AppLanguageHelper.prefersChinese {
            return defaultTitle
        }
        return englishTitle
    }

    /// Pure monochrome SF Symbol name (always rendered with `isTemplate = true`).
    var symbolName: String {
        switch self {
        case .newFile: return "doc.badge.plus"
        case .moveTo: return "folder"
        case .copyTo: return "doc.on.doc"
        case .copyPath: return "link"
        case .copyFileName: return "doc.text"
        case .goTo: return "arrow.right.circle"
        case .openApp: return "app.badge.checkmark"
        case .archive: return "archivebox"
        case .airdrop: return "wifi"
        case .sendAliasDesktop: return "desktopcomputer"
        case .setWallpaper: return "photo"
        case .deleteDirect: return "trash"
        case .openTerminal: return "terminal"
        case .cutPaste: return "scissors"
        case .convertImage: return "photo.on.rectangle.angled"
        case .devTools: return "hammer"
        }
    }

    var defaultEnabled: Bool {
        switch self {
        case .openApp, .archive:
            return false
        default:
            return true
        }
    }

    /// Whether this item belongs to the "advanced / tools" section in Preferences.
    var isAdvancedGroup: Bool {
        switch self {
        case .openApp, .openTerminal, .convertImage, .cutPaste, .devTools:
            return true
        default:
            return false
        }
    }

    /// Context types where this action is structurally applicable.
    var applicableContexts: Set<MenuContextKind> {
        switch self {
        case .moveTo, .copyTo, .copyFileName, .archive, .airdrop, .sendAliasDesktop, .deleteDirect:
            return MenuContextKind.selectionKinds
        case .setWallpaper, .convertImage:
            return [.image]
        case .newFile, .copyPath, .goTo, .openApp, .openTerminal, .cutPaste, .devTools:
            return Set(MenuContextKind.allCases)
        }
    }

    /// Recommended default context types for this menu item.
    var defaultContexts: Set<MenuContextKind> {
        switch self {
        case .newFile:
            return [.blank, .folder]
        case .moveTo, .copyTo, .copyFileName, .archive, .deleteDirect:
            return MenuContextKind.selectionKinds
        case .copyPath, .cutPaste:
            return Set(MenuContextKind.allCases)
        case .goTo:
            return [.blank]
        case .openApp:
            return [.blank, .folder, .image, .document, .text, .code, .media, .other]
        case .airdrop:
            return MenuContextKind.selectionKinds.subtracting([.application])
        case .sendAliasDesktop:
            return [.folder, .application, .document]
        case .setWallpaper, .convertImage:
            return [.image]
        case .openTerminal:
            return [.blank, .folder, .code]
        case .devTools:
            return [.blank, .folder, .text, .code]
        }
    }
}

nonisolated struct TopLevelMenuEntry: Codable, Identifiable, Equatable, Sendable {
    var id: TopLevelMenuItemID
    var enabled: Bool
    var contexts: [MenuContextKind]? = nil

    var effectiveContexts: Set<MenuContextKind> {
        (contexts.map(Set.init) ?? id.defaultContexts).intersection(id.applicableContexts)
    }

    func isVisible(in kinds: Set<MenuContextKind>) -> Bool {
        !kinds.isEmpty && kinds.isSubset(of: effectiveContexts)
    }

    static let defaults: [TopLevelMenuEntry] = TopLevelMenuItemID.allCases.map {
        TopLevelMenuEntry(id: $0, enabled: $0.defaultEnabled)
    }

    /// Ensure any newly added built-in entries are appended while keeping existing order.
    static func normalized(_ entries: [TopLevelMenuEntry]) -> [TopLevelMenuEntry] {
        var seen = Set<TopLevelMenuItemID>()
        var result: [TopLevelMenuEntry] = []
        for entry in entries where !seen.contains(entry.id) {
            seen.insert(entry.id)
            result.append(entry)
        }
        for item in TopLevelMenuItemID.allCases where !seen.contains(item) {
            result.append(TopLevelMenuEntry(id: item, enabled: item.defaultEnabled))
        }
        return result
    }
}

// MARK: - Language Helper (Shared across Main App & FinderSyncExt)

nonisolated enum AppLanguageHelper {
    static var selectedLanguageCode: String {
        let suite = UserDefaults(suiteName: SharedAppGroup.identifier)
        return suite?.string(forKey: "appLanguage") ?? "system"
    }

    static var prefersChinese: Bool {
        let code = selectedLanguageCode
        if code == "zh-Hans" { return true }
        if code == "en" { return false }
        let preferred = Locale.preferredLanguages.first ?? "en"
        return preferred.hasPrefix("zh")
    }

    static func text(zh: String, en: String) -> String {
        prefersChinese ? zh : en
    }
}

// MARK: - Scope Mode

nonisolated enum MenuScopeMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case homeOnly = "home-only"
    case customFolder = "custom-folder"
    case allVolumes = "all-volumes"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .homeOnly:
            return AppLanguageHelper.text(zh: "仅用户主目录（推荐）", en: "Home Directory Only (Recommended)")
        case .customFolder:
            return AppLanguageHelper.text(zh: "自定义目录", en: "Custom Folder")
        case .allVolumes:
            return AppLanguageHelper.text(zh: "全盘及外置磁盘", en: "All Volumes & External Drives")
        }
    }

    var localizedSubtitle: String {
        switch self {
        case .homeOnly:
            return AppLanguageHelper.text(zh: "安全稳定，覆盖 99% 日常场景", en: "Safe and stable, covers 99% of daily workflows")
        case .customFolder:
            return AppLanguageHelper.text(zh: "仅在选定目录及其子目录中生效", en: "Active only inside the selected folder and subfolders")
        case .allVolumes:
            return AppLanguageHelper.text(zh: "在所有磁盘和外置卷中启用右键菜单", en: "Enable context menu across all local and external drives")
        }
    }
}

// MARK: - Terminal Options

nonisolated enum TerminalOption: String, Codable, CaseIterable, Identifiable, Sendable {
    case terminal = "com.apple.Terminal"
    case iterm2 = "com.googlecode.iterm2"
    case ghostty = "com.mitchellh.ghostty"
    case warp = "dev.warp.Warp-Stable"
    case kitty = "net.kovidgoyal.kitty"
    case alacritty = "org.alacritty"
    case wezterm = "com.github.wez.wezterm"

    var id: String { rawValue }

    var bundleIdentifier: String { rawValue }

    var displayName: String {
        switch self {
        case .terminal: return AppLanguageHelper.text(zh: "终端", en: "Terminal")
        case .iterm2: return "iTerm2"
        case .ghostty: return "Ghostty"
        case .warp: return "Warp"
        case .kitty: return "kitty"
        case .alacritty: return "Alacritty"
        case .wezterm: return "WezTerm"
        }
    }
}

// MARK: - Image Format Conversion

nonisolated enum ImageConvertFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case png = "png"
    case jpeg = "jpg"
    case heic = "heic"
    case tiff = "tiff"
    case webp = "webp"
    case bmp = "bmp"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .png: return "PNG (.png)"
        case .jpeg: return "JPEG (.jpg)"
        case .heic: return "HEIC (.heic)"
        case .tiff: return "TIFF (.tiff)"
        case .webp: return "WebP (.webp)"
        case .bmp: return "BMP (.bmp)"
        }
    }

    var fileExtension: String { rawValue }

    static let supportedInputExtensions: Set<String> = [
        "png", "jpg", "jpeg", "heic", "heif", "tiff", "tif", "webp", "bmp", "gif", "icns"
    ]

    static func isImageFile(path: String) -> Bool {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        return supportedInputExtensions.contains(ext)
    }

    static func isArchiveFile(path: String) -> Bool {
        let ext = URL(fileURLWithPath: path).pathExtension.lowercased()
        return ext == "zip"
    }
}

// MARK: - Shared Cut/Paste Clipboard (App Group File)

nonisolated enum CutClipboard {
    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedAppGroup.identifier)?
            .appendingPathComponent("cut_clipboard.json")
    }

    static func setPaths(_ paths: [String]) {
        guard let url = fileURL else { return }
        if paths.isEmpty {
            try? FileManager.default.removeItem(at: url)
            return
        }
        if let data = try? JSONEncoder().encode(paths) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func getPaths() -> [String] {
        guard let url = fileURL,
              let data = try? Data(contentsOf: url),
              let paths = try? JSONDecoder().decode([String].self, from: data)
        else { return [] }
        return paths
    }

    static func clear() {
        guard let url = fileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func hasItems() -> Bool {
        !getPaths().isEmpty
    }
}

// MARK: - File Template Categories

nonisolated enum FileTemplateCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case office = "office"
    case text = "text"
    case programming = "programming"
    case web = "web"
    case dataConfig = "data-config"

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .office: return AppLanguageHelper.text(zh: "办公文档", en: "Office Documents")
        case .text: return AppLanguageHelper.text(zh: "文本文档", en: "Text Documents")
        case .programming: return AppLanguageHelper.text(zh: "编程语言", en: "Programming")
        case .web: return AppLanguageHelper.text(zh: "Web 开发", en: "Web Development")
        case .dataConfig: return AppLanguageHelper.text(zh: "数据配置", en: "Data & Config")
        }
    }

    var symbolName: String {
        switch self {
        case .office: return "doc.richtext"
        case .text: return "doc.text"
        case .programming: return "chevron.left.forwardslash.chevron.right"
        case .web: return "globe"
        case .dataConfig: return "gearshape.2"
        }
    }

    private static let extensionToCategory: [String: FileTemplateCategory] = [
        // Office
        "docx": .office, "doc": .office,
        "xlsx": .office, "xls": .office,
        "pptx": .office, "ppt": .office,
        "pages": .office, "numbers": .office, "key": .office,
        "wps": .office, "et": .office, "dps": .office,
        // Text
        "txt": .text, "md": .text, "markdown": .text, "rtf": .text, "log": .text, "tex": .text,
        // Programming
        "py": .programming, "swift": .programming, "js": .programming, "ts": .programming,
        "c": .programming, "cpp": .programming, "cc": .programming, "h": .programming, "hpp": .programming,
        "java": .programming, "kt": .programming, "go": .programming, "rs": .programming,
        "rb": .programming, "php": .programming, "sh": .programming, "zsh": .programming,
        "sql": .programming, "r": .programming, "lua": .programming, "dart": .programming,
        // Web
        "html": .web, "htm": .web, "css": .web, "scss": .web, "less": .web,
        "vue": .web, "jsx": .web, "tsx": .web, "svelte": .web, "svg": .web,
        // Data & Config
        "json": .dataConfig, "yaml": .dataConfig, "yml": .dataConfig, "toml": .dataConfig,
        "xml": .dataConfig, "csv": .dataConfig, "tsv": .dataConfig, "ini": .dataConfig,
        "env": .dataConfig, "conf": .dataConfig, "plist": .dataConfig, "properties": .dataConfig,
    ]

    static func knownCategory(forExtension ext: String) -> FileTemplateCategory? {
        let clean = ext.hasPrefix(".") ? String(ext.dropFirst()).lowercased() : ext.lowercased()
        return extensionToCategory[clean]
    }

    static func category(forExtension ext: String) -> FileTemplateCategory {
        knownCategory(forExtension: ext) ?? .text
    }
}

// MARK: - Context-Aware File Type Classification

nonisolated enum MenuContextKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case blank
    case folder
    case image
    case document
    case text
    case code
    case archive
    case media
    case application
    case other

    var id: String { rawValue }

    var localizedTitle: String {
        switch self {
        case .blank: return AppLanguageHelper.text(zh: "空白处", en: "Blank")
        case .folder: return AppLanguageHelper.text(zh: "文件夹", en: "Folder")
        case .image: return AppLanguageHelper.text(zh: "图片", en: "Image")
        case .document: return AppLanguageHelper.text(zh: "文档", en: "Docs")
        case .text: return AppLanguageHelper.text(zh: "文本", en: "Text")
        case .code: return AppLanguageHelper.text(zh: "代码", en: "Code")
        case .archive: return AppLanguageHelper.text(zh: "压缩包", en: "Archive")
        case .media: return AppLanguageHelper.text(zh: "音视频", en: "Media")
        case .application: return AppLanguageHelper.text(zh: "应用", en: "App")
        case .other: return AppLanguageHelper.text(zh: "其他", en: "Other")
        }
    }

    var symbolName: String {
        switch self {
        case .blank: return "rectangle.dashed"
        case .folder: return "folder"
        case .image: return "photo"
        case .document: return "doc.richtext"
        case .text: return "doc.text"
        case .code: return "chevron.left.forwardslash.chevron.right"
        case .archive: return "archivebox"
        case .media: return "play.rectangle"
        case .application: return "app"
        case .other: return "doc"
        }
    }

    static let selectionKinds: Set<MenuContextKind> = Set(allCases).subtracting([.blank])

    private static let extraImageExtensions: Set<String> = [
        "svg", "psd", "dng", "raw", "cr2", "cr3", "nef", "arw", "avif"
    ]

    private static let archiveExtensions: Set<String> = [
        "zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "tbz",
        "xz", "txz", "zst", "lz4", "cab", "dmg", "iso"
    ]

    private static let mediaExtensions: Set<String> = [
        "mp3", "m4a", "aac", "wav", "aiff", "aif", "flac", "ogg", "opus", "wma",
        "mp4", "m4v", "mov", "mkv", "avi", "webm", "wmv", "flv", "3gp", "mpg", "mpeg"
    ]

    private static let extraDocumentExtensions: Set<String> = [
        "pdf", "epub", "odt", "ods", "odp"
    ]

    static func classify(_ url: URL) -> MenuContextKind {
        let ext = url.pathExtension.lowercased()

        // 1. Application bundles
        if ext == "app" {
            return .application
        }
        // 2. Images (checked before web/code so .svg is classified as image)
        if ImageConvertFormat.supportedInputExtensions.contains(ext) || extraImageExtensions.contains(ext) {
            return .image
        }
        // 3. Archives & disk images
        if archiveExtensions.contains(ext) {
            return .archive
        }
        // 4. Audio & video media
        if mediaExtensions.contains(ext) {
            return .media
        }
        // 5. Office & rich documents (including .pages/.numbers/.key package bundles)
        let knownCat = ext.isEmpty ? nil : FileTemplateCategory.knownCategory(forExtension: ext)
        if knownCat == .office || extraDocumentExtensions.contains(ext) {
            return .document
        }
        // 6. Plain/rich text (including .rtfd package bundles)
        if knownCat == .text || ext == "rtfd" {
            return .text
        }
        // 7. Code, web, data & config
        if let knownCat, knownCat == .programming || knownCat == .web || knownCat == .dataConfig {
            return .code
        }
        // 8. Directory fallback (sandbox-safe resource query)
        if url.hasDirectoryPath {
            return .folder
        }
        let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory
        if isDirectory == true {
            return .folder
        }
        if isDirectory == nil && ext.isEmpty {
            return .folder
        }
        return .other
    }

    static func kinds(for urls: [URL]) -> Set<MenuContextKind> {
        guard !urls.isEmpty else { return [.blank] }
        return Set(urls.map(classify))
    }
}
