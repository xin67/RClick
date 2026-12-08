//
//  DevToolsCatalog.swift
//  RClick
//
//  27-app Developer Tools catalog (editors & IDEs) with installation detection,
//  custom ordering, and Obsidian vault URI support.
//

import AppKit
import Foundation

nonisolated struct DevToolPreset: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let bundleIDs: [String]
    let fallbackAppNames: [String]
    let isObsidian: Bool

    init(
        id: String,
        name: String,
        bundleIDs: [String],
        fallbackAppNames: [String] = [],
        isObsidian: Bool = false
    ) {
        self.id = id
        self.name = name
        self.bundleIDs = bundleIDs
        self.fallbackAppNames = fallbackAppNames
        self.isObsidian = isObsidian
    }

    /// Resolve the installed application URL on this Mac, or nil if not installed.
    func installedAppURL() -> URL? {
        for bid in bundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bid) {
                return url
            }
        }
        let candidates = fallbackAppNames.isEmpty ? [name] : fallbackAppNames
        let searchDirs = [
            "/Applications",
            NSHomeDirectory() + "/Applications",
        ]
        for dir in searchDirs {
            for candidate in candidates {
                let appName = candidate.hasSuffix(".app") ? candidate : "\(candidate).app"
                let path = (dir as NSString).appendingPathComponent(appName)
                if FileManager.default.fileExists(atPath: path) {
                    return URL(fileURLWithPath: path)
                }
            }
        }
        return nil
    }
}

nonisolated struct DevToolPreference: Codable, Identifiable, Equatable, Sendable {
    let id: String
    var enabled: Bool
}

nonisolated enum DevToolsCatalog {
    static let all: [DevToolPreset] = [
        DevToolPreset(id: "vscode", name: "VSCode", bundleIDs: ["com.microsoft.VSCode"], fallbackAppNames: ["Visual Studio Code"]),
        DevToolPreset(id: "pycharm", name: "PyCharm", bundleIDs: ["com.jetbrains.pycharm"], fallbackAppNames: ["PyCharm", "PyCharm Professional"]),
        DevToolPreset(id: "obsidian", name: "Obsidian", bundleIDs: ["md.obsidian"], fallbackAppNames: ["Obsidian"], isObsidian: true),
        DevToolPreset(id: "vscode-insiders", name: "VSCode Insiders", bundleIDs: ["com.microsoft.VSCodeInsiders"], fallbackAppNames: ["Visual Studio Code - Insiders"]),
        DevToolPreset(id: "sublime-text", name: "Sublime Text", bundleIDs: ["com.sublimetext.4", "com.sublimetext.3"], fallbackAppNames: ["Sublime Text"]),
        DevToolPreset(id: "cursor", name: "Cursor", bundleIDs: ["com.todesktop.230313mzl4w4u92"], fallbackAppNames: ["Cursor"]),
        DevToolPreset(id: "trae", name: "Trae", bundleIDs: ["com.trae.app", "cn.trae.app"], fallbackAppNames: ["Trae"]),
        DevToolPreset(id: "windsurf", name: "Windsurf", bundleIDs: ["com.exafunction.windsurf"], fallbackAppNames: ["Windsurf"]),
        DevToolPreset(id: "zed", name: "Zed", bundleIDs: ["dev.zed.Zed"], fallbackAppNames: ["Zed"]),
        DevToolPreset(id: "nova", name: "Nova", bundleIDs: ["com.panic.Nova"], fallbackAppNames: ["Nova"]),
        DevToolPreset(id: "coteditor", name: "CotEditor", bundleIDs: ["com.coteditor.CotEditor"], fallbackAppNames: ["CotEditor"]),
        DevToolPreset(id: "intellij-idea", name: "IntelliJ IDEA", bundleIDs: ["com.jetbrains.intellij"], fallbackAppNames: ["IntelliJ IDEA"]),
        DevToolPreset(id: "intellij-idea-ce", name: "IntelliJ IDEA CE", bundleIDs: ["com.jetbrains.intellij.ce"], fallbackAppNames: ["IntelliJ IDEA CE"]),
        DevToolPreset(id: "webstorm", name: "WebStorm", bundleIDs: ["com.jetbrains.WebStorm"], fallbackAppNames: ["WebStorm"]),
        DevToolPreset(id: "pycharm-ce", name: "PyCharm CE", bundleIDs: ["com.jetbrains.pycharm.ce"], fallbackAppNames: ["PyCharm CE"]),
        DevToolPreset(id: "phpstorm", name: "PhpStorm", bundleIDs: ["com.jetbrains.PhpStorm"], fallbackAppNames: ["PhpStorm"]),
        DevToolPreset(id: "goland", name: "GoLand", bundleIDs: ["com.jetbrains.goland"], fallbackAppNames: ["GoLand"]),
        DevToolPreset(id: "clion", name: "CLion", bundleIDs: ["com.jetbrains.CLion"], fallbackAppNames: ["CLion"]),
        DevToolPreset(id: "rider", name: "Rider", bundleIDs: ["com.jetbrains.rider"], fallbackAppNames: ["Rider"]),
        DevToolPreset(id: "rubymine", name: "RubyMine", bundleIDs: ["com.jetbrains.rubymine"], fallbackAppNames: ["RubyMine"]),
        DevToolPreset(id: "datagrip", name: "DataGrip", bundleIDs: ["com.jetbrains.datagrip"], fallbackAppNames: ["DataGrip"]),
        DevToolPreset(id: "fleet", name: "Fleet", bundleIDs: ["Fleet.app", "com.jetbrains.fleet"], fallbackAppNames: ["Fleet"]),
        DevToolPreset(id: "hbuilderx", name: "HBuilderX", bundleIDs: ["io.dcloud.HBuilderX"], fallbackAppNames: ["HBuilderX"]),
        DevToolPreset(id: "visual-studio", name: "Visual Studio", bundleIDs: ["com.microsoft.visual-studio"], fallbackAppNames: ["Visual Studio"]),
        DevToolPreset(id: "emacs", name: "Emacs", bundleIDs: ["org.gnu.Emacs"], fallbackAppNames: ["Emacs"]),
        DevToolPreset(id: "typora", name: "Typora", bundleIDs: ["abnerworks.Typora"], fallbackAppNames: ["Typora"]),
        DevToolPreset(id: "marktext", name: "MarkText", bundleIDs: ["com.github.marktext.marktext"], fallbackAppNames: ["MarkText"]),
    ]

    private static let presetByID: [String: DevToolPreset] = {
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    }()

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var installedURLCache: [String: URL?] = [:]

    static func preset(id: String) -> DevToolPreset? {
        presetByID[id]
    }

    static func cachedInstalledURL(for preset: DevToolPreset) -> URL? {
        cacheLock.lock()
        if let hit = installedURLCache[preset.id] {
            cacheLock.unlock()
            return hit
        }
        cacheLock.unlock()

        let resolved = preset.installedAppURL()
        cacheLock.lock()
        installedURLCache[preset.id] = resolved
        cacheLock.unlock()
        return resolved
    }

    static func invalidateInstalledCache() {
        cacheLock.lock()
        installedURLCache.removeAll()
        cacheLock.unlock()
    }

    static func defaultPreferences() -> [DevToolPreference] {
        all.map { DevToolPreference(id: $0.id, enabled: true) }
    }

    static func normalized(_ prefs: [DevToolPreference]) -> [DevToolPreference] {
        var seen = Set<String>()
        var result: [DevToolPreference] = []
        for pref in prefs where presetByID[pref.id] != nil && !seen.contains(pref.id) {
            seen.insert(pref.id)
            result.append(pref)
        }
        for preset in all where !seen.contains(preset.id) {
            result.append(DevToolPreference(id: preset.id, enabled: true))
        }
        return result
    }

    /// Build AppMenuItem entries for enabled and installed developer tools.
    @MainActor
    static func menuItems(from prefs: [DevToolPreference]) -> [AppMenuItem] {
        let ordered = normalized(prefs)
        var items: [AppMenuItem] = []
        for pref in ordered where pref.enabled {
            guard let preset = presetByID[pref.id],
                  let url = cachedInstalledURL(for: preset) else { continue }
            items.append(AppMenuItem(
                id: preset.id,
                name: preset.name,
                icon: "hammer",
                tag: 0,
                appURL: url.path,
                opensNewInstance: false,
                showInToolbar: true,
                showInContextMenu: true,
                opensContainingDir: false
            ))
        }
        return items
    }

    /// Check whether a file/folder path is inside any registered Obsidian vault.
    static func isInsideObsidianVault(path: String) -> Bool {
        let obsidianConfigPath = NSHomeDirectory() + "/Library/Application Support/obsidian/obsidian.json"
        guard let data = try? Data(contentsOf: URL(fileURLWithPath: obsidianConfigPath)),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let vaults = json["vaults"] as? [String: [String: Any]]
        else { return false }

        let targetPath = URL(fileURLWithPath: path).standardizedFileURL.path
        for vault in vaults.values {
            guard let vaultPath = vault["path"] as? String else { continue }
            let normalizedVault = URL(fileURLWithPath: vaultPath).standardizedFileURL.path
            if targetPath == normalizedVault || targetPath.hasPrefix(normalizedVault + "/") {
                return true
            }
        }
        return false
    }
}
