//
//  HelpAndMaintenanceView.swift
//  RClick
//
//  Usage instructions + backup / restore / reset / diagnostics.
//

import FinderSync
import SwiftUI

struct HelpAndMaintenanceView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        Form {
            Section(AppLanguageHelper.text(zh: "快速上手", en: "Quick Start")) {
                Label(
                    AppLanguageHelper.text(
                        zh: "1. 在「偏好设置 → 扩展状态」中点击「重新授权」，勾选本应用的访达扩展。",
                        en: "1. Open Extension Management in Preferences and enable the Finder extension."
                    ),
                    systemImage: "1.circle"
                )
                Label(
                    AppLanguageHelper.text(
                        zh: "2. 若曾安装其他访达右键工具（如 iMenuX），建议在系统设置中关闭旧扩展避免菜单重复。",
                        en: "2. Disable other Finder right-click extensions in System Settings to avoid duplicates."
                    ),
                    systemImage: "2.circle"
                )
                Label(
                    AppLanguageHelper.text(
                        zh: "3. 在「菜单顺序」中拖动即可实时调整右键菜单顺序；按住 Option 点击「彻底删除」可跳过二次确认。",
                        en: "3. Drag items in Menu Order to reorder immediately; hold Option on Delete Permanently to skip confirmation."
                    ),
                    systemImage: "3.circle"
                )
                Label(
                    AppLanguageHelper.text(
                        zh: "4. 所有右键菜单图标均使用系统模板图标，自动随浅色/深色模式、液态玻璃菜单与悬停高亮反色。",
                        en: "4. All monochrome context-menu icons use native template symbols that adapt automatically to Light/Dark mode and hover highlights."
                    ),
                    systemImage: "4.circle"
                )
            }

            Section(AppLanguageHelper.text(zh: "高级维护", en: "Maintenance")) {
                HStack {
                    Button(AppLanguageHelper.text(zh: "打开系统扩展设置", en: "Open Extension Settings")) {
                        FIFinderSyncController.showExtensionManagementInterface()
                    }
                    Button(AppLanguageHelper.text(zh: "恢复默认菜单顺序", en: "Reset Menu Order")) {
                        appState.resetTopLevelMenu()
                    }
                    Button(AppLanguageHelper.text(zh: "恢复默认文件模板", en: "Reset Templates")) {
                        appState.resetFiletypeItems()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
