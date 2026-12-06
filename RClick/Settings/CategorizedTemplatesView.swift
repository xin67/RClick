//
//  CategorizedTemplatesView.swift
//  RClick
//
//  Category-filtered file templates view (Office / Text / Programming / Web / Data & Config).
//

import SwiftUI

struct CategorizedTemplatesView: View {
    let category: FileTemplateCategory
    @EnvironmentObject var appState: AppState
    @State private var editingFile: NewFile?

    private var categoryIndices: [Int] {
        appState.newFiles.indices.filter { idx in
            FileTemplateCategory.category(forExtension: appState.newFiles[idx].ext) == category
        }
    }

    private static let builtInIDs: Set<String> = Set(NewFile.all.map(\.id))

    var body: some View {
        VStack(spacing: 0) {
            List {
                ForEach(categoryIndices, id: \.self) { index in
                    let item = appState.newFiles[index]
                    templateRow(index: index, item: item)
                }
            }
            .listStyle(.inset)

            Divider()

            HStack(spacing: 10) {
                Button {
                    editingFile = NewFile(ext: "", name: "", idx: appState.newFiles.count)
                } label: {
                    Label(AppLanguageHelper.text(zh: "添加自定义模板", en: "Add Custom Template"), systemImage: "plus")
                }

                Spacer()

                Button(AppLanguageHelper.text(zh: "全部启用", en: "Enable All")) {
                    setCategoryEnabled(true)
                }
                Button(AppLanguageHelper.text(zh: "全部禁用", en: "Disable All")) {
                    setCategoryEnabled(false)
                }
                Button(role: .destructive) {
                    resetCategoryDefaults()
                } label: {
                    Label(AppLanguageHelper.text(zh: "恢复默认", en: "Reset Default"), systemImage: "arrow.counterclockwise")
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .sheet(item: $editingFile) { file in
            EditFileTypeSheetView(file: file, appState: appState)
        }
    }

    private func templateRow(index: Int, item: NewFile) -> some View {
        let isCustom = item.template != nil || !Self.builtInIDs.contains(item.id)
        return HStack(spacing: 12) {
            Toggle("", isOn: Binding(
                get: { appState.newFiles[index].enabled },
                set: { newValue in
                    appState.newFiles[index].enabled = newValue
                    appState.sync()
                }
            ))
            .labelsHidden()
            .toggleStyle(.checkbox)

            RoundedRectangle(cornerRadius: 8)
                .fill(item.enabled ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.12))
                .frame(width: 34, height: 34)
                .overlay(
                    Image(systemName: resolvedSymbol(for: item))
                        .font(.system(size: 16))
                        .foregroundStyle(item.enabled ? Color.accentColor : Color.secondary)
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.body.weight(.medium))
                    .foregroundStyle(item.enabled ? .primary : .secondary)
                Text(isCustom
                     ? AppLanguageHelper.text(zh: "自定义", en: "Custom")
                     : AppLanguageHelper.text(zh: "默认", en: "Default"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text(item.ext.hasPrefix(".") ? item.ext : ".\(item.ext)")
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.secondary)

            Button {
                editingFile = item
            } label: {
                Image(systemName: "pencil")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.borderless)
            .help(AppLanguageHelper.text(zh: "编辑模板", en: "Edit Template"))

            if !Self.builtInIDs.contains(item.id) {
                Button(role: .destructive) {
                    appState.deleteNewFile(id: item.id)
                } label: {
                    Image(systemName: "trash")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
            }
        }
        .padding(.vertical, 5)
    }

    private func resolvedSymbol(for item: NewFile) -> String {
        if NSImage(systemSymbolName: item.icon, accessibilityDescription: nil) != nil {
            return item.icon
        }
        return "doc"
    }

    private func setCategoryEnabled(_ enabled: Bool) {
        for idx in categoryIndices {
            appState.newFiles[idx].enabled = enabled
        }
        appState.sync()
    }

    private func resetCategoryDefaults() {
        let defaultByID = Dictionary(uniqueKeysWithValues: NewFile.all.map { ($0.id, $0) })
        let categoryDefaults = NewFile.all.filter {
            FileTemplateCategory.category(forExtension: $0.ext) == category
        }
        // Remove custom items in this category and restore built-in defaults
        appState.newFiles.removeAll {
            FileTemplateCategory.category(forExtension: $0.ext) == category && defaultByID[$0.id] == nil
        }
        for def in categoryDefaults {
            if let existingIdx = appState.newFiles.firstIndex(where: { $0.id == def.id }) {
                appState.newFiles[existingIdx] = def
            } else {
                appState.newFiles.append(def)
            }
        }
        appState.sync()
    }
}
