//
//  PreferencesDashboardView.swift
//  RClick
//
//  Main Preferences page matching the iMenuX layout:
//  Permission & Scope, Extension Status, Right-Click Menu Grid, and General Preferences.
//

import AppKit
import FinderSync
import SwiftUI
import UniformTypeIdentifiers

struct PreferencesDashboardView: View {
    @EnvironmentObject var appState: AppState

    @AppStorage(Key.showMenuBarExtra, store: .group) private var showMenuBarExtra: Bool = true
    @State private var launchAtLogin: Bool = LaunchAtLogin.isEnabled
    @State private var extensionEnabled: Bool = FIFinderSyncController.isExtensionEnabled
    @State private var showCustomFolderPicker = false

    private let gridColumns = [
        GridItem(.flexible(), alignment: .leading),
        GridItem(.flexible(), alignment: .leading),
        GridItem(.flexible(), alignment: .leading),
    ]

    private var coreMenuItems: [TopLevelMenuItemID] {
        TopLevelMenuItemID.allCases.filter { !$0.isAdvancedGroup }
    }

    private var advancedMenuItems: [TopLevelMenuItemID] {
        TopLevelMenuItemID.allCases.filter { $0.isAdvancedGroup }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                scopeSection
                extensionStatusSection
                contextMenuSection
                generalPreferencesSection
            }
            .padding(24)
        }
        .onAppear {
            refreshStatus()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refreshStatus()
        }
        .fileImporter(
            isPresented: $showCustomFolderPicker,
            allowedContentTypes: [.directory],
            allowsMultipleSelection: false
        ) { result in
            if case .success(let urls) = result, let url = urls.first {
                appState.bookmarkManager.saveBookmark(for: url)
                appState.customScopePath = url.path
                appState.menuScopeMode = .customFolder
            }
        }
    }

    // MARK: - 权限与生效范围

    private var scopeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(AppLanguageHelper.text(zh: "权限与生效范围", en: "Permissions & Scope"))

            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    Picker("", selection: Binding(
                        get: { appState.menuScopeMode },
                        set: { appState.menuScopeMode = $0 }
                    )) {
                        ForEach(MenuScopeMode.allCases) { mode in
                            Text(mode.localizedTitle).tag(mode)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 220)

                    Text(appState.menuScopeMode.localizedSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "folder.fill")
                            .foregroundStyle(.blue)
                        Text(displayedScopePath)
                            .font(.body)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Button(AppLanguageHelper.text(zh: "更改授权文件夹…", en: "Change Authorized Folder…")) {
                        showCustomFolderPicker = true
                    }
                    .controlSize(.small)
                }
                Spacer()
            }
        }
    }

    private var displayedScopePath: String {
        switch appState.menuScopeMode {
        case .homeOnly:
            return Utils.getRealHomeDir()
        case .customFolder:
            return appState.customScopePath
        case .allVolumes:
            return AppLanguageHelper.text(zh: "/ (所有磁盘与外置卷)", en: "/ (All Volumes)")
        }
    }

    // MARK: - 扩展状态

    private var extensionStatusSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(AppLanguageHelper.text(zh: "扩展状态", en: "Extension Status"))

            HStack(spacing: 12) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(extensionEnabled ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    Text(extensionEnabled
                         ? AppLanguageHelper.text(zh: "已授权", en: "Authorized")
                         : AppLanguageHelper.text(zh: "未启用", en: "Not Enabled"))
                        .font(.subheadline.weight(.medium))
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill((extensionEnabled ? Color.green : Color.orange).opacity(0.15))
                )

                Button(AppLanguageHelper.text(zh: "重新授权", en: "Manage Extension")) {
                    FIFinderSyncController.showExtensionManagementInterface()
                }
                .controlSize(.regular)

                Spacer()

                Button {
                    refreshStatus()
                    appState.notifyMenuConfigChanged()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help(AppLanguageHelper.text(zh: "刷新状态", en: "Refresh Status"))
            }
        }
    }

    // MARK: - 右键菜单

    private var contextMenuSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle(AppLanguageHelper.text(zh: "右键菜单", en: "Context Menu"))

            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 12) {
                ForEach(coreMenuItems) { item in
                    menuCheckbox(item)
                }
            }

            Divider()
                .padding(.vertical, 4)

            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(AppLanguageHelper.text(zh: "增强工具", en: "Enhanced Tools"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }

            LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 12) {
                ForEach(advancedMenuItems) { item in
                    menuCheckbox(item)
                }
            }
        }
    }

    private func menuCheckbox(_ item: TopLevelMenuItemID) -> some View {
        Toggle(isOn: Binding(
            get: { appState.isTopLevelEnabled(item) },
            set: { appState.setTopLevelEnabled(item, enabled: $0) }
        )) {
            Text(item.localizedTitle)
                .lineLimit(1)
        }
        .toggleStyle(.checkbox)
    }

    // MARK: - 偏好设置

    private var generalPreferencesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle(AppLanguageHelper.text(zh: "偏好设置", en: "Preferences"))

            Grid(alignment: .leading, horizontalSpacing: 28, verticalSpacing: 14) {
                GridRow {
                    HStack {
                        Text(AppLanguageHelper.text(zh: "界面语言", en: "Language"))
                        Spacer()
                        Picker("", selection: $appState.appLanguage) {
                            Text(AppLanguageHelper.text(zh: "跟随系统", en: "Follow System")).tag("system")
                            Text("简体中文").tag("zh-Hans")
                            Text("English").tag("en")
                        }
                        .labelsHidden()
                        .frame(width: 130)
                        .onChange(of: appState.appLanguage) {
                            appState.notifyMenuConfigChanged()
                        }
                    }

                    HStack {
                        Text(AppLanguageHelper.text(zh: "终端类型", en: "Terminal"))
                        Spacer()
                        Picker("", selection: Binding(
                            get: { appState.preferredTerminal },
                            set: { appState.preferredTerminal = $0 }
                        )) {
                            ForEach(TerminalOption.allCases) { terminal in
                                Text(terminal.displayName).tag(terminal)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 130)
                    }
                }

                GridRow {
                    HStack {
                        Text(AppLanguageHelper.text(zh: "开机自启动", en: "Launch at Login"))
                        Spacer()
                        Toggle("", isOn: $launchAtLogin)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            .onChange(of: launchAtLogin) { _, newValue in
                                LaunchAtLogin.isEnabled = newValue
                                launchAtLogin = LaunchAtLogin.isEnabled
                            }
                    }

                    HStack {
                        Text(AppLanguageHelper.text(zh: "播放成功音效", en: "Play Success Sound"))
                        Spacer()
                        Toggle("", isOn: $appState.playSuccessSound)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }

                GridRow {
                    HStack {
                        Text(AppLanguageHelper.text(zh: "创建后自动打开文件", en: "Auto-Open Created File"))
                        Spacer()
                        Toggle("", isOn: $appState.autoOpenCreatedFile)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }

                    HStack {
                        Text(AppLanguageHelper.text(zh: "显示状态栏图标", en: "Show Menu Bar Icon"))
                        Spacer()
                        Toggle("", isOn: $showMenuBarExtra)
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    }
                }
            }
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.secondary)
    }

    private func refreshStatus() {
        extensionEnabled = FIFinderSyncController.isExtensionEnabled
        launchAtLogin = LaunchAtLogin.isEnabled
    }
}
