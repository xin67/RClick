//
//  MenuContextRulesView.swift
//  RClick
//
//  Matrix view for configuring which top-level context menu items appear
//  for each right-clicked file/context type.
//

import SwiftUI

struct MenuContextRulesView: View {
    @EnvironmentObject var appState: AppState

    private let contextKinds = MenuContextKind.allCases

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(AppLanguageHelper.text(zh: "按文件类型显示", en: "Show by File Type"))
                        .font(.title2.weight(.semibold))
                    Text(AppLanguageHelper.text(
                        zh: "勾选菜单项在哪类对象上右键时显示。同时选中多种类型时，仅显示所有类型都勾选的项。",
                        en: "Choose which object types show each menu item. When multiple types are selected, only items enabled for all of them appear."
                    ))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Button(AppLanguageHelper.text(zh: "恢复推荐", en: "Reset to Recommended")) {
                    appState.resetTopLevelContexts()
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 20)
            .padding(.bottom, 12)

            Divider()

            ScrollView([.vertical, .horizontal]) {
                Grid(alignment: .center, horizontalSpacing: 4, verticalSpacing: 8) {
                    GridRow {
                        Text(AppLanguageHelper.text(zh: "菜单项", en: "Menu Item"))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 180, alignment: .leading)

                        ForEach(contextKinds) { kind in
                            VStack(spacing: 4) {
                                Image(systemName: kind.symbolName)
                                    .font(.system(size: 13))
                                    .foregroundStyle(.secondary)
                                Text(kind.localizedTitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 48)
                        }
                    }
                    .padding(.bottom, 4)

                    Divider()
                        .gridCellUnsizedAxes(.horizontal)

                    ForEach(appState.topLevelMenu) { entry in
                        let applicable = entry.id.applicableContexts
                        GridRow {
                            HStack(spacing: 8) {
                                Image(systemName: entry.id.symbolName)
                                    .font(.system(size: 14))
                                    .foregroundStyle(entry.enabled ? Color.accentColor : Color.secondary)
                                    .frame(width: 20, height: 20)

                                Text(entry.id.localizedTitle)
                                    .font(.system(size: 13))
                                    .lineLimit(1)

                                if !entry.enabled {
                                    Text(AppLanguageHelper.text(zh: "已关闭", en: "Off"))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(
                                            Capsule()
                                                .fill(Color.secondary.opacity(0.16))
                                        )
                                }

                                Spacer(minLength: 0)
                            }
                            .frame(width: 180, alignment: .leading)

                            ForEach(contextKinds) { kind in
                                if applicable.contains(kind) {
                                    Toggle("", isOn: Binding(
                                        get: { appState.isTopLevelContextEnabled(entry.id, kind) },
                                        set: { appState.setTopLevelContext(entry.id, kind, enabled: $0) }
                                    ))
                                    .toggleStyle(.checkbox)
                                    .labelsHidden()
                                    .frame(width: 48)
                                } else {
                                    Text("—")
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 48)
                                }
                            }
                        }
                        .opacity(entry.enabled ? 1.0 : 0.45)

                        Divider()
                            .gridCellUnsizedAxes(.horizontal)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 16)
            }
        }
    }
}
