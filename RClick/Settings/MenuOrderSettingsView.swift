//
//  MenuOrderSettingsView.swift
//  RClick
//
//  Drag-to-reorder & toggle top-level Finder right-click menu items.
//

import SwiftUI

struct MenuOrderSettingsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(AppLanguageHelper.text(zh: "菜单顺序", en: "Menu Order"))
                        .font(.title2.weight(.semibold))
                    Text(AppLanguageHelper.text(zh: "拖动调整右键菜单项的显示顺序，使用开关控制显示或隐藏。", en: "Drag to reorder Finder context menu items and toggle visibility."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text(AppLanguageHelper.text(zh: "按文件类型的显示规则请在「按类型显示」中设置。", en: "Configure per-file-type visibility rules in 'Show by Type'."))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Spacer()
                Button(AppLanguageHelper.text(zh: "恢复默认", en: "Reset Default")) {
                    appState.resetTopLevelMenu()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Divider()

            List {
                ForEach(appState.topLevelMenu) { entry in
                    HStack(spacing: 12) {
                        Image(systemName: "line.3.horizontal")
                            .foregroundStyle(.tertiary)
                            .font(.system(size: 13))

                        Image(systemName: entry.id.symbolName)
                            .font(.system(size: 15))
                            .foregroundStyle(entry.enabled ? Color.accentColor : Color.secondary)
                            .frame(width: 24, height: 24)

                        Text(AppLanguageHelper.text(
                            zh: "显示 '\(entry.id.defaultTitle)'",
                            en: "Show '\(entry.id.englishTitle)'"
                        ))
                        .foregroundStyle(entry.enabled ? .primary : .secondary)

                        Spacer()

                        Toggle("", isOn: Binding(
                            get: { entry.enabled },
                            set: { appState.setTopLevelEnabled(entry.id, enabled: $0) }
                        ))
                        .labelsHidden()
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                }
                .onMove { source, destination in
                    appState.moveTopLevelMenu(from: source, to: destination)
                }
            }
            .listStyle(.inset)
        }
    }
}
