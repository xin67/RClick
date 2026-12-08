//
//  ActionService+ExtendedActions.swift
//  RClick
//
//  iMenuX-parity Finder context menu actions:
//  Move To, Copy To, Compress/Extract, Send Alias to Desktop, Set Wallpaper,
//  Open in Terminal, Cut/Paste, Image Format Conversion, and Developer Tools.
//

import AppKit
import Foundation
import ImageIO
import os.log
import UniformTypeIdentifiers

extension ActionService {

    // MARK: - Sound Feedback

    func playSuccessSoundIfEnabled() {
        let enabled = UserDefaults.group.object(forKey: "playSuccessSound") as? Bool ?? true
        guard enabled else { return }
        NSSound(named: NSSound.Name("Pop"))?.play()
    }

    // MARK: - Move To / Copy To

    func moveItems(_ target: [String], destinationPath: String?) async {
        guard !target.isEmpty else { return }
        guard let destDir = resolveDestinationDirectory(destinationPath) else { return }
        let fm = FileManager.default
        var movedAny = false

        for raw in target {
            let srcPath = raw.removingPercentEncoding ?? raw
            let srcURL = URL(fileURLWithPath: srcPath)
            guard fm.fileExists(atPath: srcURL.path) else { continue }
            if srcURL.deletingLastPathComponent().standardizedFileURL == destDir.standardizedFileURL {
                continue
            }
            let destURL = uniqueDestinationURL(in: destDir, fileName: srcURL.lastPathComponent)
            do {
                try fm.moveItem(at: srcURL, to: destURL)
                movedAny = true
            } catch {
                logger.error("moveItem failed \(srcURL.path) -> \(destURL.path): \(error.localizedDescription)")
            }
        }
        if movedAny {
            playSuccessSoundIfEnabled()
        }
    }

    func copyItems(_ target: [String], destinationPath: String?) async {
        guard !target.isEmpty else { return }
        guard let destDir = resolveDestinationDirectory(destinationPath) else { return }
        let fm = FileManager.default
        var copiedAny = false

        for raw in target {
            let srcPath = raw.removingPercentEncoding ?? raw
            let srcURL = URL(fileURLWithPath: srcPath)
            guard fm.fileExists(atPath: srcURL.path) else { continue }
            let destURL = uniqueDestinationURL(in: destDir, fileName: srcURL.lastPathComponent)
            do {
                try fm.copyItem(at: srcURL, to: destURL)
                copiedAny = true
            } catch {
                logger.error("copyItem failed \(srcURL.path) -> \(destURL.path): \(error.localizedDescription)")
            }
        }
        if copiedAny {
            playSuccessSoundIfEnabled()
        }
    }

    private func resolveDestinationDirectory(_ destinationPath: String?) -> URL? {
        if let destinationPath, !destinationPath.isEmpty, destinationPath != "__pick__" {
            let decoded = destinationPath.removingPercentEncoding ?? destinationPath
            return URL(fileURLWithPath: decoded, isDirectory: true)
        }
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = true
        panel.prompt = AppLanguageHelper.text(zh: "选择此目录", en: "Choose Folder")
        guard panel.runModal() == .OK else { return nil }
        return panel.url
    }

    // MARK: - Compress / Extract (ZIP via /usr/bin/ditto)

    func archiveOrExtract(_ target: [String], mode: String?) async {
        let paths = target.map { $0.removingPercentEncoding ?? $0 }.filter { FileManager.default.fileExists(atPath: $0) }
        guard !paths.isEmpty else { return }

        let shouldExtract = mode == "extract" || paths.allSatisfy { ImageConvertFormat.isArchiveFile(path: $0) }
        if shouldExtract {
            var extractedAny = false
            for zipPath in paths {
                let zipURL = URL(fileURLWithPath: zipPath)
                let parentDir = zipURL.deletingLastPathComponent()
                let stem = zipURL.deletingPathExtension().lastPathComponent
                let extractDir = uniqueDestinationURL(in: parentDir, fileName: stem)
                do {
                    try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
                    let ok = try await runDitto(arguments: ["-x", "-k", zipURL.path, extractDir.path])
                    if ok { extractedAny = true }
                } catch {
                    logger.error("Extract failed for \(zipURL.path): \(error.localizedDescription)")
                }
            }
            if extractedAny { playSuccessSoundIfEnabled() }
        } else {
            let firstURL = URL(fileURLWithPath: paths[0])
            let parentDir = firstURL.deletingLastPathComponent()
            let baseName = paths.count == 1
                ? firstURL.deletingPathExtension().lastPathComponent
                : AppLanguageHelper.text(zh: "归档", en: "Archive")
            let zipURL = uniqueDestinationURL(in: parentDir, fileName: "\(baseName).zip")

            do {
                if paths.count == 1 {
                    var isDir: ObjCBool = false
                    FileManager.default.fileExists(atPath: firstURL.path, isDirectory: &isDir)
                    let args = isDir.boolValue
                        ? ["-c", "-k", "--sequesterRsrc", "--keepParent", firstURL.path, zipURL.path]
                        : ["-c", "-k", "--sequesterRsrc", firstURL.path, zipURL.path]
                    let ok = try await runDitto(arguments: args)
                    if ok { playSuccessSoundIfEnabled() }
                } else {
                    // Stage multiple items via symlinks/copies in a temp dir so ditto bundles them cleanly.
                    let fm = FileManager.default
                    let stagingDir = fm.temporaryDirectory.appendingPathComponent("rclick-zip-\(UUID().uuidString)", isDirectory: true)
                    try fm.createDirectory(at: stagingDir, withIntermediateDirectories: true)
                    defer { try? fm.removeItem(at: stagingDir) }
                    for p in paths {
                        let u = URL(fileURLWithPath: p)
                        let staged = uniqueDestinationURL(in: stagingDir, fileName: u.lastPathComponent)
                        try fm.copyItem(at: u, to: staged)
                    }
                    let ok = try await runDitto(arguments: ["-c", "-k", "--sequesterRsrc", stagingDir.path, zipURL.path])
                    if ok { playSuccessSoundIfEnabled() }
                }
            } catch {
                logger.error("Compress failed: \(error.localizedDescription)")
            }
        }
    }

    private func runDitto(arguments: [String]) async throws -> Bool {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = arguments
            process.terminationHandler = { proc in
                continuation.resume(returning: proc.terminationStatus == 0)
            }
            do {
                try process.run()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    // MARK: - Send Alias to Desktop

    func sendAliasToDesktop(_ target: [String]) async {
        let desktopDir = URL(fileURLWithPath: Utils.getRealHomeDir(), isDirectory: true)
            .appendingPathComponent("Desktop", isDirectory: true)
        var createdAny = false

        for raw in target {
            let path = raw.removingPercentEncoding ?? raw
            let srcURL = URL(fileURLWithPath: path)
            guard FileManager.default.fileExists(atPath: srcURL.path) else { continue }
            let aliasName = srcURL.lastPathComponent
            let destURL = uniqueDestinationURL(in: desktopDir, fileName: aliasName)
            do {
                let bookmarkData = try srcURL.bookmarkData(
                    options: .suitableForBookmarkFile,
                    includingResourceValuesForKeys: nil,
                    relativeTo: nil
                )
                try URL.writeBookmarkData(bookmarkData, to: destURL)
                createdAny = true
            } catch {
                logger.error("Failed to create Finder alias for \(srcURL.path): \(error.localizedDescription)")
            }
        }
        if createdAny {
            playSuccessSoundIfEnabled()
        }
    }

    // MARK: - Set as Desktop Wallpaper

    func setDesktopWallpaper(_ target: [String]) async {
        guard let raw = target.first else { return }
        let path = raw.removingPercentEncoding ?? raw
        let imageURL = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: imageURL.path) else { return }

        var succeeded = false
        for screen in NSScreen.screens {
            do {
                try NSWorkspace.shared.setDesktopImageURL(imageURL, for: screen, options: [:])
                succeeded = true
            } catch {
                logger.error("setDesktopImageURL failed: \(error.localizedDescription)")
            }
        }
        if succeeded {
            playSuccessSoundIfEnabled()
        }
    }

    // MARK: - Open in Terminal

    func openInTerminal(_ target: [String], preferredBundleID: String?) async {
        guard let dirPath = resolveDirectoryPath(from: target) else { return }
        let dirURL = URL(fileURLWithPath: dirPath, isDirectory: true)
        let bundleID = preferredBundleID ?? UserDefaults.group.string(forKey: "preferredTerminal") ?? TerminalOption.terminal.bundleIdentifier

        let terminalURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
            ?? NSWorkspace.shared.urlForApplication(withBundleIdentifier: TerminalOption.terminal.bundleIdentifier)
        guard let terminalURL else {
            logger.error("Could not find terminal application for \(bundleID)")
            return
        }

        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([dirURL], withApplicationAt: terminalURL, configuration: config) { [weak self] _, error in
            if let error {
                self?.logger.error("Failed to open terminal: \(error.localizedDescription)")
            } else {
                Task { @MainActor in
                    self?.playSuccessSoundIfEnabled()
                }
            }
        }
    }

    // MARK: - Cut / Paste

    func pasteCutItems(into target: [String]) async {
        let cutPaths = CutClipboard.getPaths()
        guard !cutPaths.isEmpty else { return }
        guard let destPath = resolveDirectoryPath(from: target) else { return }
        let destDir = URL(fileURLWithPath: destPath, isDirectory: true)
        let fm = FileManager.default
        var movedAny = false

        for srcPath in cutPaths {
            let srcURL = URL(fileURLWithPath: srcPath)
            guard fm.fileExists(atPath: srcURL.path) else { continue }
            if srcURL.deletingLastPathComponent().standardizedFileURL == destDir.standardizedFileURL {
                continue
            }
            let destURL = uniqueDestinationURL(in: destDir, fileName: srcURL.lastPathComponent)
            do {
                try fm.moveItem(at: srcURL, to: destURL)
                movedAny = true
            } catch {
                logger.error("Paste move failed \(srcURL.path) -> \(destURL.path): \(error.localizedDescription)")
            }
        }

        CutClipboard.clear()
        if movedAny {
            playSuccessSoundIfEnabled()
        }
    }

    // MARK: - Image Format Conversion (ImageIO)

    func convertImages(_ target: [String], formatRaw: String?) async {
        guard let formatRaw, let format = ImageConvertFormat(rawValue: formatRaw) else { return }
        let utType: UTType
        switch format {
        case .png: utType = .png
        case .jpeg: utType = .jpeg
        case .heic: utType = .heic
        case .tiff: utType = .tiff
        case .webp: utType = .webP
        case .bmp: utType = .bmp
        }

        var convertedAny = false
        for raw in target {
            let path = raw.removingPercentEncoding ?? raw
            guard ImageConvertFormat.isImageFile(path: path) else { continue }
            let srcURL = URL(fileURLWithPath: path)
            let parentDir = srcURL.deletingLastPathComponent()
            let stem = srcURL.deletingPathExtension().lastPathComponent
            let destURL = uniqueDestinationURL(in: parentDir, fileName: "\(stem).\(format.fileExtension)")

            if convertSingleImage(from: srcURL, to: destURL, utType: utType) {
                convertedAny = true
            }
        }

        if convertedAny {
            playSuccessSoundIfEnabled()
        }
    }

    func convertSingleImage(from srcURL: URL, to destURL: URL, utType: UTType) -> Bool {
        guard let source = CGImageSourceCreateWithURL(srcURL as CFURL, nil),
              let cgImage = CGImageSourceCreateImageAtIndex(source, 0, nil),
              let destination = CGImageDestinationCreateWithURL(destURL as CFURL, utType.identifier as CFString, 1, nil)
        else {
            logger.error("Failed to create image source/destination for \(srcURL.path) -> \(utType.identifier)")
            return false
        }
        var options: [CFString: Any] = [:]
        if utType == .jpeg || utType == .heic || utType == .webP {
            options[kCGImageDestinationLossyCompressionQuality] = 0.92
        }
        CGImageDestinationAddImage(destination, cgImage, options as CFDictionary)
        return CGImageDestinationFinalize(destination)
    }

    // MARK: - Developer Tools

    func openDevTool(toolId: String, target: [String]) async {
        guard let preset = DevToolsCatalog.preset(id: toolId) else {
            logger.warning("Unknown dev tool id: \(toolId)")
            return
        }

        let paths = target.map { $0.removingPercentEncoding ?? $0 }.filter { !$0.isEmpty }
        guard !paths.isEmpty else { return }

        if preset.isObsidian {
            openInObsidian(paths: paths)
            return
        }

        guard let appURL = preset.installedAppURL() else {
            let alert = NSAlert.finderAlert()
            alert.messageText = AppLanguageHelper.text(zh: "未安装应用", en: "Application Not Installed")
            alert.informativeText = AppLanguageHelper.text(
                zh: "未在本机找到 \(preset.name)，请确认已安装后重试。",
                en: "\(preset.name) could not be found on this Mac."
            )
            alert.addButton(withTitle: AppLanguageHelper.text(zh: "好", en: "OK"))
            alert.runModal()
            return
        }

        let urls = paths.map { URL(fileURLWithPath: $0) }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: appURL, configuration: config) { [weak self] _, error in
            if let error {
                self?.logger.error("Failed to open in \(preset.name): \(error.localizedDescription)")
            } else {
                Task { @MainActor in
                    self?.playSuccessSoundIfEnabled()
                }
            }
        }
    }

    private func openInObsidian(paths: [String]) {
        guard let firstPath = paths.first else { return }
        guard DevToolsCatalog.isInsideObsidianVault(path: firstPath) else {
            NSApp.activate(ignoringOtherApps: true)
            let alert = NSAlert.finderAlert()
            alert.messageText = AppLanguageHelper.text(zh: "无法在 Obsidian 中打开", en: "Cannot Open in Obsidian")
            alert.informativeText = AppLanguageHelper.text(
                zh: "所选路径不在任何已注册的 Obsidian 知识库（Vault）内：\n\(firstPath)\n\nObsidian 仅支持打开已添加的 Vault 内的文件或目录。",
                en: "The selected path is not inside any registered Obsidian vault:\n\(firstPath)\n\nObsidian can only open files or folders within an existing vault."
            )
            alert.alertStyle = .informational
            alert.addButton(withTitle: AppLanguageHelper.text(zh: "好", en: "OK"))
            alert.runModal()
            return
        }

        var components = URLComponents()
        components.scheme = "obsidian"
        components.host = "open"
        components.queryItems = [URLQueryItem(name: "path", value: firstPath)]
        if let url = components.url {
            NSWorkspace.shared.open(url)
            playSuccessSoundIfEnabled()
        }
    }

    // MARK: - Path Helpers

    func resolveDirectoryPath(from target: [String]) -> String? {
        guard let raw = target.first else { return nil }
        let path = raw.removingPercentEncoding ?? raw
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: path, isDirectory: &isDir) {
            return isDir.boolValue ? path : URL(fileURLWithPath: path).deletingLastPathComponent().path
        }
        return path
    }

    func uniqueDestinationURL(in directory: URL, fileName: String) -> URL {
        let fm = FileManager.default
        var candidate = directory.appendingPathComponent(fileName)
        if !fm.fileExists(atPath: candidate.path) {
            return candidate
        }

        let nsName = fileName as NSString
        let ext = nsName.pathExtension
        let stem = ext.isEmpty ? fileName : nsName.deletingPathExtension
        var index = 1
        while fm.fileExists(atPath: candidate.path) {
            let numbered = ext.isEmpty ? "\(stem) \(index)" : "\(stem) \(index).\(ext)"
            candidate = directory.appendingPathComponent(numbered)
            index += 1
        }
        return candidate
    }
}
