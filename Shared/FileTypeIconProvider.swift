//
//  FileTypeIconProvider.swift
//  RClick
//
//  Created by Claude on 2026/06/27.
//

import AppKit
import OSLog

/// 文件类型图标提供者 - 统一使用 macOS 27 原生单色 SF Symbol，
/// 通过 `MenuSymbolIcon`（2x Retina RGBA 显式光栅化）实时适配系统浅色 / 深色与高对比度外观。
nonisolated final class FileTypeIconProvider: @unchecked Sendable {
    static let shared = FileTypeIconProvider()

    /// 菜单项图标尺寸（与顶级菜单 `MenuSymbolIcon` 保持完全一致的字号与视觉重量）
    private let menuSymbolPointSize: CGFloat = 14.5

    private init() {}

    // MARK: - Public API

    /// 解析文件扩展名对应的 macOS 原生 SF Symbol 名称。
    /// - Parameters:
    ///   - ext: 文件扩展名（可能带点，如 ".txt"）
    ///   - fallbackSymbol: 配置中记录的图标名称，可能是旧 PNG 名（"icon-file-txt"）或 SF Symbol 名（"doc.text"）
    /// - Returns: 可用的 SF Symbol 名称
    func resolvedSymbolName(for ext: String, fallbackSymbol: String = "doc") -> String {
        let cleanExt = ext.hasPrefix(".") ? String(ext.dropFirst()).lowercased() : ext.lowercased()
        let trimmed = fallbackSymbol.trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. 兼容旧版 PNG 名称或占位名 "document"
        if let mappedLegacy = legacySymbolMap[trimmed] {
            if NSImage(systemSymbolName: mappedLegacy, accessibilityDescription: nil) != nil {
                return mappedLegacy
            }
        }

        // 2. 有效且非空、非通用占位的自定义/配置 SF Symbol 优先使用
        if !trimmed.isEmpty,
           trimmed != "document",
           !trimmed.hasPrefix("icon-file-"),
           NSImage(systemSymbolName: trimmed, accessibilityDescription: nil) != nil {
            return trimmed
        }

        // 3. 按扩展名匹配默认 macOS 27 原生 SF Symbol
        if let byExt = extensionSymbolMap[cleanExt],
           NSImage(systemSymbolName: byExt, accessibilityDescription: nil) != nil {
            return byExt
        }

        return "doc"
    }

    /// 根据文件扩展名获取适配当前系统深浅色外观的 macOS 原生风格图标。
    /// - Parameters:
    ///   - ext: 文件扩展名（可能带点，如 ".txt"）
    ///   - fallbackSymbol: 图标名称，可能是旧 PNG 名或 SF Symbol 名
    ///   - isDark: 可选强制深浅色（nil 时自动读取实时系统外观 `SharedAppearanceState`）
    /// - Returns: 2x Retina RGBA 位图 `NSImage`
    func icon(for ext: String, fallbackSymbol: String = "doc", isDark: Bool? = nil) -> NSImage? {
        let symbol = resolvedSymbolName(for: ext, fallbackSymbol: fallbackSymbol)
        if let isDark {
            let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
            return MenuSymbolIcon.image(named: symbol, pointSize: menuSymbolPointSize, isDark: isDark, highContrast: highContrast)
                ?? MenuSymbolIcon.image(named: "doc", pointSize: menuSymbolPointSize, isDark: isDark, highContrast: highContrast)
        }
        return MenuSymbolIcon.image(named: symbol, pointSize: menuSymbolPointSize)
            ?? MenuSymbolIcon.image(named: "doc", pointSize: menuSymbolPointSize)
    }

    /// 清除缓存（外观或菜单配置更新时调用）
    func clearCache() {
        MenuSymbolIcon.clearCache()
    }

    // MARK: - Private

    /// 旧版 PNG 图标名 → SF Symbol 映射（兼容升级用户数据库中的旧数据）
    private let legacySymbolMap: [String: String] = [
        "icon-file-json": "curlybraces",
        "icon-file-txt": "doc.plaintext",
        "icon-file-md": "text.document",
        "icon-file-docx": "doc.richtext",
        "icon-file-pptx": "play.rectangle",
        "icon-file-xlsx": "tablecells",
    ]

    /// 常见扩展名 → macOS 27 原生 SF Symbol 默认映射
    private let extensionSymbolMap: [String: String] = [
        // Office & iWork & WPS
        "docx": "doc.richtext", "doc": "doc.richtext",
        "xlsx": "tablecells", "xls": "tablecells",
        "pptx": "play.rectangle", "ppt": "play.rectangle",
        "pages": "doc.text.image",
        "numbers": "chart.bar.doc.horizontal",
        "key": "play.rectangle",
        "wps": "doc.text",
        "et": "tablecells",
        "dps": "play.rectangle",
        // Text
        "txt": "doc.plaintext",
        "md": "text.document", "markdown": "text.document",
        "rtf": "richtext.page", "rtfd": "richtext.page",
        "log": "doc.plaintext", "tex": "doc.richtext",
        // Programming
        "py": "chevron.left.forwardslash.chevron.right",
        "swift": "swift",
        "js": "chevron.left.forwardslash.chevron.right",
        "ts": "chevron.left.forwardslash.chevron.right",
        "c": "chevron.left.forwardslash.chevron.right",
        "cpp": "chevron.left.forwardslash.chevron.right",
        "java": "chevron.left.forwardslash.chevron.right",
        "go": "chevron.left.forwardslash.chevron.right",
        "rs": "chevron.left.forwardslash.chevron.right",
        "sh": "terminal", "zsh": "terminal",
        // Web
        "html": "globe", "htm": "globe",
        "css": "paintbrush", "scss": "paintbrush",
        "vue": "globe", "jsx": "globe", "tsx": "globe",
        // Data & Config
        "json": "curlybraces",
        "yaml": "list.bullet.indent", "yml": "list.bullet.indent",
        "toml": "gearshape",
        "xml": "chevron.left.forwardslash.chevron.right",
        "csv": "tablecells", "tsv": "tablecells",
        "ini": "slider.horizontal.3",
        "env": "key",
    ]
}

// MARK: - Native macOS Finder App Icon for Alerts

/// Loads the system Finder application icon at runtime so alerts triggered from Finder
/// match native macOS 27 Finder dialogs instead of displaying RClick's mouse app icon.
nonisolated enum FinderAppIcon {
    static let bundleIdentifier = "com.apple.finder"
    static let fallbackPath = "/System/Library/CoreServices/Finder.app"

    @MainActor
    static var image: NSImage? {
        let path = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleIdentifier)?.path ?? fallbackPath
        let icon = NSWorkspace.shared.icon(forFile: path)
        guard icon.size.width > 0 else { return nil }
        return icon
    }
}

extension NSAlert {
    /// Creates an `NSAlert` styled with the native macOS Finder application icon.
    @MainActor
    static func finderAlert() -> NSAlert {
        let alert = NSAlert()
        if let finderIcon = FinderAppIcon.image {
            alert.icon = finderIcon
        }
        return alert
    }
}

// MARK: - Shared Live System Appearance (App Group File + CFPreferences Fallback)

/// Bridges live `NSApp.effectiveAppearance` from the unsandboxed main app to the
/// sandboxed FinderSync extension via an App Group file (zero cfprefsd cache lag),
/// falling back to synchronized `AppleInterfaceStyle` when the main app is offline.
nonisolated enum SharedAppearanceState {
    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: SharedAppGroup.identifier)?
            .appendingPathComponent("system_appearance.txt")
    }

    static func write(isDark: Bool) {
        guard let url = fileURL else { return }
        let value = isDark ? "dark" : "light"
        try? Data(value.utf8).write(to: url, options: .atomic)
    }

    static func clear() {
        guard let url = fileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    static func currentIsDark() -> Bool {
        if let url = fileURL,
           let raw = try? String(contentsOf: url, encoding: .utf8) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed == "dark" { return true }
            if trimmed == "light" { return false }
        }
        CFPreferencesAppSynchronize(kCFPreferencesAnyApplication)
        let style = CFPreferencesCopyAppValue("AppleInterfaceStyle" as CFString, kCFPreferencesAnyApplication) as? String
        return style == "Dark"
    }
}

// MARK: - Menu Symbol Icon (Strategy B: Explicit 2x Retina RGBA Rasterization)

/// FinderSync XPC rasterizes or strips `isTemplate` on `NSSymbolImageRep` in macOS 27,
/// causing template SF Symbols to render black on dark menus. We therefore rasterize
/// each SF Symbol into an explicit 2x Retina RGBA `NSBitmapImageRep` (`isTemplate = false`)
/// tinted to the live system appearance (Dark/Light + High Contrast), cached per appearance.
nonisolated enum MenuSymbolIcon {
    nonisolated private struct Key: Hashable {
        let name: String
        let pointSize: CGFloat?
        let isDark: Bool
        let highContrast: Bool
    }

    private static let lock = NSLock()
    nonisolated(unsafe) private static var cache: [Key: NSImage] = [:]

    static func image(named name: String, pointSize: CGFloat? = nil) -> NSImage? {
        let isDark = SharedAppearanceState.currentIsDark()
        let highContrast = NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
        return image(named: name, pointSize: pointSize, isDark: isDark, highContrast: highContrast)
    }

    static func image(named name: String, pointSize: CGFloat?, isDark: Bool, highContrast: Bool = false) -> NSImage? {
        let key = Key(name: name, pointSize: pointSize, isDark: isDark, highContrast: highContrast)
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let resolvedPointSize = pointSize ?? 14.5
        let tintColor: NSColor
        if isDark {
            tintColor = NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: highContrast ? 1.0 : 0.92)
        } else {
            tintColor = NSColor(srgbRed: 0.0, green: 0.0, blue: 0.0, alpha: highContrast ? 1.0 : 0.85)
        }

        guard let rendered = rasterizeSymbol(named: name, pointSize: resolvedPointSize, tintColor: tintColor) else {
            return nil
        }

        lock.lock()
        cache[key] = rendered
        lock.unlock()
        return rendered
    }

    private static func rasterizeSymbol(named name: String, pointSize: CGFloat, tintColor: NSColor) -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
            .withSymbolConfiguration(config) else { return nil }

        let canvasPt: CGFloat = max(16, ceil(pointSize + 2))
        let scale: CGFloat = 2.0
        let pixelSize = Int(canvasPt * scale)

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelSize,
            pixelsHigh: pixelSize,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return nil }
        rep.size = NSSize(width: canvasPt, height: canvasPt)

        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        defer { NSGraphicsContext.restoreGraphicsState() }

        ctx.cgContext.interpolationQuality = .high

        let symSize = symbol.size
        let maxDim = max(symSize.width, symSize.height, 1)
        let fitScale = min((canvasPt - 2) / maxDim, 1.0)
        let drawW = symSize.width * fitScale
        let drawH = symSize.height * fitScale
        let drawRect = NSRect(
            x: (canvasPt - drawW) / 2.0,
            y: (canvasPt - drawH) / 2.0,
            width: drawW,
            height: drawH
        )

        symbol.draw(in: drawRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        tintColor.setFill()
        NSRect(x: 0, y: 0, width: canvasPt, height: canvasPt).fill(using: .sourceAtop)

        let out = NSImage(size: NSSize(width: canvasPt, height: canvasPt))
        out.addRepresentation(rep)
        out.isTemplate = false
        return out
    }

    static func clearCache() {
        lock.lock()
        defer { lock.unlock() }
        cache.removeAll()
    }
}

// MARK: - NSImage Resize Helper

extension NSImage {
    /// Rasterizes a multi-representation image (e.g. 1024px .icns from NSWorkspace)
    /// into a single compact Retina RGBA bitmap representation, reducing per-icon RAM from MBs to KBs.
    nonisolated func downscaledBitmap(to pointSize: CGFloat, scale: CGFloat = 2.0) -> NSImage {
        let px = max(1, Int((pointSize * scale).rounded()))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: px,
            pixelsHigh: px,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return self
        }
        rep.size = NSSize(width: pointSize, height: pointSize)

        guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return self }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.cgContext.interpolationQuality = .high
        draw(
            in: NSRect(x: 0, y: 0, width: pointSize, height: pointSize),
            from: .zero,
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()

        let out = NSImage(size: NSSize(width: pointSize, height: pointSize))
        out.addRepresentation(rep)
        out.isTemplate = self.isTemplate
        return out
    }
}
