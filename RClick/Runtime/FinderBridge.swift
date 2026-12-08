//
//  FinderBridge.swift
//  RClick
//
//  Lightweight bridge to native macOS Finder interactions:
//  - Selecting files in place (without opening a Desktop Finder window)
//  - Triggering Finder's native Command+Option+Delete (Immediate Delete)
//

import AppKit
import ApplicationServices
import Foundation
import OSLog

/// Abstracts native Finder selection and shortcut interactions so ActionService stays unit-testable.
@MainActor
protocol FinderInteracting: AnyObject {
    /// Selects file(s) in Finder without opening a Desktop folder window.
    func selectItems(at urls: [URL])
    /// Triggers Finder's native `Command + Option + Delete` (Immediate Delete) on the target URLs.
    func triggerImmediateDelete(for urls: [URL])
}

@MainActor
final class FinderBridge: FinderInteracting {
    static let shared = FinderBridge()

    private let logger = Logger(
        subsystem: Bundle.main.bundleIdentifier ?? "RClick",
        category: "FinderBridge"
    )

    private init() {}

    // MARK: - Select Items In Place

    func selectItems(at urls: [URL]) {
        guard !urls.isEmpty else { return }

        let allOnDesktop = urls.allSatisfy { isDesktopDirectory($0.deletingLastPathComponent()) }
        if executeSelectScript(for: urls, allOnDesktop: allOnDesktop) {
            return
        }

        // Only fall back to activateFileViewerSelecting for non-Desktop files;
        // calling it on Desktop files would pop open a Desktop Finder window.
        if !allOnDesktop {
            NSWorkspace.shared.activateFileViewerSelecting(urls)
        }
    }

    // MARK: - Native Command + Option + Delete

    func triggerImmediateDelete(for urls: [URL]) {
        guard !urls.isEmpty else { return }

        guard AXIsProcessTrusted() else {
            presentAccessibilityPromptForDelete()
            return
        }

        // Ensure Finder's selection matches the exact right-clicked item(s)
        // before posting Command+Option+Delete.
        selectItems(at: urls)

        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.finder" {
            NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.activate()
        }

        waitForFinderAndPostImmediateDelete(deadline: .now.addingTimeInterval(0.6))
    }

    // MARK: - Private Helpers

    private func waitForFinderAndPostImmediateDelete(deadline: Date) {
        if NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in
                self?.postCommandOptionDelete()
            }
            return
        }

        guard Date() < deadline else {
            logger.warning("Finder did not become frontmost in time; posting Command+Option+Delete anyway")
            postCommandOptionDelete()
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) { [weak self] in
            self?.waitForFinderAndPostImmediateDelete(deadline: deadline)
        }
    }

    private func postCommandOptionDelete() {
        let keyCodeDelete: CGKeyCode = 51 // Backspace / Delete
        let flags: CGEventFlags = [.maskCommand, .maskAlternate]
        let source = CGEventSource(stateID: .hidSystemState)
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCodeDelete, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCodeDelete, keyDown: false) else {
            logger.error("Failed to create CGEvent for Command+Option+Delete")
            return
        }
        keyDown.flags = flags
        keyUp.flags = flags
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private func presentAccessibilityPromptForDelete() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert.finderAlert()
        alert.alertStyle = .informational
        alert.messageText = AppLanguageHelper.text(
            zh: "需要辅助功能权限",
            en: "Accessibility Permission Required"
        )
        alert.informativeText = AppLanguageHelper.text(
            zh: "「彻底删除」通过触发访达原生快捷键 ⌘⌥⌫ 实现。请在「系统设置 → 隐私与安全性 → 辅助功能」中允许 RClick。",
            en: "\"Delete Permanently\" triggers Finder's native ⌘⌥⌫ shortcut. Please allow RClick in System Settings > Privacy & Security > Accessibility."
        )
        alert.addButton(withTitle: AppLanguageHelper.text(zh: "打开系统设置", en: "Open Settings"))
        alert.addButton(withTitle: AppLanguageHelper.text(zh: "取消", en: "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn {
            PermissionChecker.openAccessibilitySettings()
        }
    }

    private func executeSelectScript(for urls: [URL], allOnDesktop: Bool) -> Bool {
        let scriptSource: String
        if allOnDesktop {
            let itemSpecs = urls
                .map { "item \"\(appleScriptEscaped($0.lastPathComponent))\" of desktop" }
                .joined(separator: ", ")
            scriptSource = """
            tell application "Finder"
                update desktop
                select {\(itemSpecs)}
            end tell
            """
        } else {
            let parentPath = appleScriptEscaped(urls[0].deletingLastPathComponent().path)
            let fileSpecs = urls
                .map { "(POSIX file \"\(appleScriptEscaped($0.path))\" as alias)" }
                .joined(separator: ", ")
            scriptSource = """
            tell application "Finder"
                try
                    update folder (POSIX file "\(parentPath)" as alias)
                end try
                select {\(fileSpecs)}
            end tell
            """
        }

        guard let script = NSAppleScript(source: scriptSource) else { return false }
        var errorInfo: NSDictionary?
        script.executeAndReturnError(&errorInfo)
        if let errorInfo {
            logger.debug("Finder select AppleScript failed: \(errorInfo, privacy: .public)")
            return false
        }
        return true
    }

    private func isDesktopDirectory(_ url: URL) -> Bool {
        let desktopPath = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Desktop")
            .resolvingSymlinksInPath()
            .path
        return url.resolvingSymlinksInPath().path == desktopPath
    }

    private func appleScriptEscaped(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
    }
}
