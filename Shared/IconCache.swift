//
//  IconCache.swift
//  RClick
//
//  Compact, memory-bounded icon cache for Settings UI (downscaled 32pt @2x bitmaps).
//

import AppKit
import Foundation

/// 统一的图标缓存管理器：将多分辨率 .icns 压缩为单张 32pt @2x 位图，并用 NSCache 自动响应内存压力。
@MainActor
public final class IconCache {
    public static let shared = IconCache()

    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 48
        return c
    }()
    private let iconPointSize: CGFloat = 32

    private init() {}

    /// 获取并缓存压缩后的应用/文件图标
    public func icon(for url: URL) -> NSImage {
        let key = url.path as NSString
        if let cached = cache.object(forKey: key) {
            return cached
        }

        let raw = NSWorkspace.shared.icon(forFile: url.path)
        let compact = raw.downscaledBitmap(to: iconPointSize)
        cache.setObject(compact, forKey: key)
        return compact
    }

    /// 清除缓存（设置窗口关闭时释放内存）
    public func clearCache() {
        cache.removeAllObjects()
    }
}
