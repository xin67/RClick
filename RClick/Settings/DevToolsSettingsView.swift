//
//  DevToolsSettingsView.swift
//  RClick
//
//  27-app Developer Tools configuration matching the installed/uninstalled layout.
//

import AppKit
import SwiftUI

struct DevToolsSettingsView: View {
    @EnvironmentObject var appState: AppState
    @State private var installedMap: [String: URL] = [:]

    private var installedTools: [DevToolPreset] {
        let orderedIDs = appState.devToolPreferences.map(\.id)
        return orderedIDs.compactMap { id in
            guard installedMap[id] != nil else { return nil }
            return DevToolsCatalog.preset(id: id)
        }
    }

    private var uninstalledTools: [DevToolPreset] {
        let orderedIDs = appState.devToolPreferences.map(\.id)
        return orderedIDs.compactMap { id in
            guard installedMap[id] == nil else { return nil }
            return DevToolsCatalog.preset(id: id)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            List {
                Section {
                    if installedTools.isEmpty {
                        Text(AppLanguageHelper.text(zh: "未检测到已安装的受支持开发工具", en: "No supported developer tools detected"))
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 8)
                    } else {
                        ForEach(installedTools) { tool in
                            installedRow(tool)
                        }
                        .onMove { source, destination in
                            appState.moveInstalledDevTools(
                                installedIDs: installedTools.map(\.id),
                                from: source,
                                to: destination
                            )
                        }
                    }
                } header: {
                    Text(AppLanguageHelper.text(zh: "已安装", en: "Installed"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }

                Section {
                    ForEach(uninstalledTools) { tool in
                        uninstalledRow(tool)
                    }
                } header: {
                    Text(AppLanguageHelper.text(zh: "支持但暂未安装", en: "Supported (Not Installed)"))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .listStyle(.inset)

            Divider()

            HStack(spacing: 12) {
                Button(AppLanguageHelper.text(zh: "重新扫描", en: "Rescan")) {
                    DevToolsCatalog.invalidateInstalledCache()
                    scanInstalledTools()
                    appState.notifyMenuConfigChanged()
                }
                Spacer()
                Button(AppLanguageHelper.text(zh: "全部启用", en: "Enable All")) {
                    appState.setAllDevToolsEnabled(true)
                }
                Button(AppLanguageHelper.text(zh: "全部禁用", en: "Disable All")) {
                    appState.setAllDevToolsEnabled(false)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .onAppear {
            scanInstalledTools()
        }
    }

    private func installedRow(_ tool: DevToolPreset) -> some View {
        let isEnabled = appState.isDevToolEnabled(tool.id)
        return HStack(spacing: 12) {
            Toggle("", isOn: Binding(
                get: { isEnabled },
                set: { appState.setDevToolEnabled(tool.id, enabled: $0) }
            ))
            .labelsHidden()
            .toggleStyle(.checkbox)

            if let appURL = installedMap[tool.id] {
                Image(nsImage: IconCache.shared.icon(for: appURL))
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 30, height: 30)
            } else {
                Image(systemName: "hammer")
                    .frame(width: 30, height: 30)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(tool.name)
                    .font(.body.weight(.medium))
                Text(isEnabled
                     ? AppLanguageHelper.text(zh: "已启用", en: "Enabled")
                     : AppLanguageHelper.text(zh: "已禁用", en: "Disabled"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Image(systemName: "equal")
                .font(.system(size: 13))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }

    private func uninstalledRow(_ tool: DevToolPreset) -> some View {
        HStack(spacing: 12) {
            Toggle("", isOn: .constant(false))
                .labelsHidden()
                .toggleStyle(.checkbox)
                .disabled(true)

            RoundedRectangle(cornerRadius: 7)
                .fill(Color.secondary.opacity(0.12))
                .frame(width: 30, height: 30)
                .overlay(
                    Image(systemName: "square.dashed")
                        .font(.system(size: 14))
                        .foregroundStyle(.tertiary)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(tool.name)
                    .font(.body)
                    .foregroundStyle(.secondary)
                Text(AppLanguageHelper.text(zh: "未安装", en: "Not Installed"))
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }

            Spacer()
        }
        .padding(.vertical, 4)
    }

    private func scanInstalledTools() {
        var found: [String: URL] = [:]
        for preset in DevToolsCatalog.all {
            if let url = DevToolsCatalog.cachedInstalledURL(for: preset) {
                found[preset.id] = url
            }
        }
        installedMap = found
    }
}
