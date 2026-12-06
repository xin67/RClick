//
//  FileTypeIconProvider.swift
//  RClick
//
//  Created by Claude on 2026/06/27.
//

import AppKit
import UniformTypeIdentifiers
import OSLog

/// 文件类型图标提供者 - 优先使用系统 App 图标，失败则回退到 SF Symbol
/// 带内存缓存，避免每次生成菜单都查询 NSWorkspace
final class FileTypeIconProvider: @unchecked Sendable {
    static let shared = FileTypeIconProvider()

    /// 菜单项图标尺寸
    private let iconSize: CGFloat = 18

    /// 内存缓存: [扩展名: NSImage]
    private var cache: [String: NSImage] = [:]

    private init() {}

    // MARK: - Public API

    /// 根据文件扩展名获取图标（三级降级策略）
    /// - Parameters:
    ///   - ext: 文件扩展名（可能带点，如 ".txt"）
    ///   - fallbackSymbol: 图标名称，可能是旧 PNG 名("icon-file-txt")或新 SF Symbol 名("doc.text")
    /// - Returns: 图标 NSImage
    func icon(for ext: String, fallbackSymbol: String = "doc") -> NSImage? {
        // 0. 内存缓存命中
        if let cached = cache[ext] {
            return cached
        }

        // 去掉可能的前导点，后续统一使用无点版本
        let cleanExt = ext.hasPrefix(".") ? String(ext.dropFirst()) : ext

        // 1. 系统 App 图标（优先）
        if let icon = workspaceIcon(for: cleanExt) {
            cache[ext] = icon
            return icon
        }

        // 2. 用户 PNG 图标 — 先按约定命名查，再用传入的名称兜底
        //    约定命名: "icon-file-{ext}" 如 icon-file-txt, icon-file-json
        let legacyPngName = "icon-file-\(cleanExt)"
        if let icon = pngIcon(for: legacyPngName) {
            cache[ext] = icon
            return icon
        }
        //    传入名称兜底（兼容数据库中仍存有旧 PNG 名的数据）
        if let icon = pngIcon(for: fallbackSymbol) {
            cache[ext] = icon
            return icon
        }

        // 3. SF Symbol 回退：先解析旧 PNG 图标名映射，再尝试直接匹配。
        //    MenuSymbolIcon caches separately for each system appearance.
        let resolvedSymbol = iconFallbackMap[fallbackSymbol] ?? fallbackSymbol
        return MenuSymbolIcon.image(named: resolvedSymbol, pointSize: iconSize)
            ?? MenuSymbolIcon.image(named: "doc", pointSize: iconSize)
    }

    /// 清除缓存（菜单配置更新时调用）
    func clearCache() {
        cache.removeAll()
    }

    /// 后台预热：批量计算扩展名对应的工作区图标（UTType + NSWorkspace 查询，首次很贵）。
    /// 只做 icon(for:) 的第 1 级（系统图标）；无专属图标的扩展名留给 png/symbol 兜底。
    /// 返回结果经主线程 mergeWarmedIcons 合并，避免与菜单构建竞争 cache。
    func computeWorkspaceIcons(forExts exts: [String]) -> [String: NSImage] {
        var result: [String: NSImage] = [:]
        for ext in exts {
            let cleanExt = ext.hasPrefix(".") ? String(ext.dropFirst()) : ext
            guard !cleanExt.isEmpty else { continue }
            let contentType = UTType(filenameExtension: cleanExt) ?? .data
            let icon = NSWorkspace.shared.icon(for: contentType)
            // 与 workspaceIcon 相同的判定：拿不到专属图标（通用灰图标）就跳过
            guard icon !== NSWorkspace.shared.icon(for: .data) else { continue }
            // Return the workspace image untouched; resizing/drawing happens on main.
            result[ext] = icon
        }
        return result
    }

    /// 合并后台预热结果（主线程调用）；已有缓存不覆盖
    func mergeWarmedIcons(_ icons: [String: NSImage]) {
        for (ext, icon) in icons where cache[ext] == nil {
            cache[ext] = icon.resized(to: NSSize(width: iconSize, height: iconSize))
        }
    }

    // MARK: - Private

    private let logger = Logger(subsystem: "RClick.Shared", category: "FileTypeIconProvider")

    /// 旧版 PNG 图标名 → SF Symbol 映射（兼容升级用户数据库中的旧数据）
    private let iconFallbackMap: [String: String] = [
        "icon-file-json": "curlybraces",
        "icon-file-txt": "doc.text",
        "icon-file-md": "doc.richtext",
        "icon-file-docx": "doc.richtext.fill",
        "icon-file-pptx": "rectangle.on.rectangle.fill",
        "icon-file-xlsx": "tablecells",
        "document": "doc",
    ]

    /// 通过 NSWorkspace 获取文件类型对应的默认应用图标
    /// 主线程安全：主 App 在 @MainActor 调用，Extension 在 main thread 调用
    private func workspaceIcon(for ext: String) -> NSImage? {
        let contentType = UTType(filenameExtension: ext) ?? .data
        let icon = NSWorkspace.shared.icon(for: contentType)
        let genericIcon = NSWorkspace.shared.icon(for: .data)

        if icon === genericIcon {
            logger.debug("workspaceIcon '\(ext)': no specific app (generic icon)")
            return nil
        }

        logger.debug("workspaceIcon '\(ext)': got app icon")
        return icon.resized(to: NSSize(width: iconSize, height: iconSize))
    }

    /// 从主 App Bundle 加载 PNG 图标（用户自定义图标）
    private func pngIcon(for name: String) -> NSImage? {
        guard let appBundle = Bundle(identifier: "cn.starxin.RClick"),
              let image = appBundle.image(forResource: name) else {
            return nil
        }
        return image.resized(to: NSSize(width: iconSize, height: iconSize))
    }

}

// MARK: - Menu Symbol Icon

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
    func resized(to newSize: NSSize) -> NSImage {
        let img = NSImage(size: newSize)
        img.lockFocus()
        draw(in: NSRect(origin: .zero, size: newSize),
             from: .zero,
             operation: .copy,
             fraction: 1)
        img.unlockFocus()
        img.isTemplate = self.isTemplate
        return img
    }
}
