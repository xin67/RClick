//
//  SettingsView.swift
//  RClick
//
//  Sidebar-driven settings UI matching the iMenuX layout while keeping RClick's architecture.
//

import AppKit
import SwiftUI

enum SidebarTab: String, CaseIterable, Identifiable {
    case preferences
    case templatesOffice
    case templatesText
    case templatesProgramming
    case templatesWeb
    case templatesDataConfig
    case commonDirs
    case goTo
    case openApps
    case devTools
    case menuOrder
    case contextRules
    case help
    case about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .preferences: return AppLanguageHelper.text(zh: "偏好设置", en: "Preferences")
        case .templatesOffice: return FileTemplateCategory.office.localizedTitle
        case .templatesText: return FileTemplateCategory.text.localizedTitle
        case .templatesProgramming: return FileTemplateCategory.programming.localizedTitle
        case .templatesWeb: return FileTemplateCategory.web.localizedTitle
        case .templatesDataConfig: return FileTemplateCategory.dataConfig.localizedTitle
        case .commonDirs: return AppLanguageHelper.text(zh: "常用目录", en: "Common Folders")
        case .goTo: return AppLanguageHelper.text(zh: "前往", en: "Go To")
        case .openApps: return AppLanguageHelper.text(zh: "打开应用", en: "Open With")
        case .devTools: return AppLanguageHelper.text(zh: "开发者工具", en: "Developer Tools")
        case .menuOrder: return AppLanguageHelper.text(zh: "菜单顺序", en: "Menu Order")
        case .contextRules: return AppLanguageHelper.text(zh: "按类型显示", en: "Show by Type")
        case .help: return AppLanguageHelper.text(zh: "使用说明", en: "Help")
        case .about: return AppLanguageHelper.text(zh: "关于", en: "About")
        }
    }

    var icon: String {
        switch self {
        case .preferences: return "gearshape"
        case .templatesOffice: return FileTemplateCategory.office.symbolName
        case .templatesText: return FileTemplateCategory.text.symbolName
        case .templatesProgramming: return FileTemplateCategory.programming.symbolName
        case .templatesWeb: return FileTemplateCategory.web.symbolName
        case .templatesDataConfig: return FileTemplateCategory.dataConfig.symbolName
        case .commonDirs: return "folder"
        case .goTo: return "arrow.right.circle"
        case .openApps: return "app.badge.checkmark"
        case .devTools: return "hammer"
        case .menuOrder: return "list.bullet"
        case .contextRules: return "line.3.horizontal.decrease.circle"
        case .help: return "doc.text"
        case .about: return "info.circle"
        }
    }

    static let templateTabs: [SidebarTab] = [
        .templatesOffice, .templatesText, .templatesProgramming, .templatesWeb, .templatesDataConfig
    ]

    static let toolTabs: [SidebarTab] = [
        .commonDirs, .goTo, .openApps, .devTools, .menuOrder, .contextRules
    ]

    static let helpTabs: [SidebarTab] = [
        .help, .about
    ]
}

struct SettingsView: View {
    @State private var selectedTab: SidebarTab = .preferences
    @EnvironmentObject var appState: AppState

    @ViewBuilder
    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                // Header
                HStack(spacing: 12) {
                    Image("Logo")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 42, height: 42)
                        .clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 2) {
                        Text("RClick")
                            .font(.headline)
                        Text(AppLanguageHelper.text(zh: "版本 \(getAppVersion())", en: "Version \(getAppVersion())"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.top, 14)
                .padding(.bottom, 10)

                sidebarRow(.preferences)

                sidebarSectionHeader(AppLanguageHelper.text(zh: "文件模板", en: "File Templates"))
                ForEach(SidebarTab.templateTabs) { tab in
                    sidebarRow(tab)
                }

                sidebarSectionHeader(AppLanguageHelper.text(zh: "工具", en: "Tools"))
                ForEach(SidebarTab.toolTabs) { tab in
                    sidebarRow(tab)
                }

                sidebarSectionHeader(AppLanguageHelper.text(zh: "帮助与支持", en: "Help & Support"))
                ForEach(SidebarTab.helpTabs) { tab in
                    sidebarRow(tab)
                }

                Spacer(minLength: 16)
            }
            .padding(.horizontal, 10)
        }
        .navigationSplitViewColumnWidth(min: 195, ideal: 210, max: 240)
    }

    private func sidebarSectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.top, 10)
            .padding(.bottom, 2)
    }

    private func sidebarRow(_ tab: SidebarTab) -> some View {
        let isSelected = selectedTab == tab
        return Button {
            selectedTab = tab
        } label: {
            HStack(spacing: 9) {
                Image(systemName: tab.icon)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(isSelected ? .white : .secondary)
                    .frame(width: 20)

                Text(tab.title)
                    .font(.system(size: 13.5, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(isSelected ? .white : .primary)

                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(isSelected ? Color.accentColor : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var detailView: some View {
        Group {
            switch selectedTab {
            case .preferences:
                PreferencesDashboardView()
            case .templatesOffice:
                CategorizedTemplatesView(category: .office)
            case .templatesText:
                CategorizedTemplatesView(category: .text)
            case .templatesProgramming:
                CategorizedTemplatesView(category: .programming)
            case .templatesWeb:
                CategorizedTemplatesView(category: .web)
            case .templatesDataConfig:
                CategorizedTemplatesView(category: .dataConfig)
            case .commonDirs, .goTo:
                CommonDirsSettingTabView()
            case .openApps:
                AppsSettingsTabView()
            case .devTools:
                DevToolsSettingsView()
            case .menuOrder:
                MenuOrderSettingsView()
            case .contextRules:
                MenuContextRulesView()
            case .help:
                HelpAndMaintenanceView()
            case .about:
                AboutSettingsTabView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .frame(minWidth: 520)
    }

    var body: some View {
        NavigationSplitView {
            sidebar
        } detail: {
            detailView
        }
        .navigationTitle(selectedTab.title)
        .background(Color(NSColor.windowBackgroundColor))
        .alert(
            Text(appLocalized: "Settings could not be saved"),
            isPresented: Binding(
                get: { appState.lastSaveError != nil },
                set: { if !$0 { appState.clearSaveError() } }
            )
        ) {
            Button(AppLocalization.localized("OK"), role: .cancel) { appState.clearSaveError() }
        } message: {
            Text(appState.lastSaveError ?? "")
        }
    }

    func getAppVersion() -> String {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            return version
        }
        return "2.7"
    }
}
