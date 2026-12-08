//
//  ActionServiceTests.swift
//  RClickTests
//
//  ActionService 单测：验证原生 Finder ⌘⌥⌫ 删除桥接、新建文件「未命名/未命名1/未命名2」
//  顺序命名与原地选中、压缩位图缓存，以及 SwiftData 持久化。
//

import AppKit
import Foundation
import SwiftData
import Testing
@testable import RClick

@MainActor
final class ActionServiceTests {

    @MainActor
    private final class MockPermission: PermissionProviding {
        var hasAccessResult = true
        func hasAccess(to url: URL) -> Bool { hasAccessResult }
        func promptForPermission(for url: URL) async -> URL? { hasAccessResult ? url : nil }
        func saveBookmark(for url: URL) {}
    }

    @MainActor
    private final class MockFinder: FinderInteracting {
        var selectedCalls: [[URL]] = []
        var immediateDeleteCalls: [[URL]] = []

        func selectItems(at urls: [URL]) {
            selectedCalls.append(urls)
        }

        func triggerImmediateDelete(for urls: [URL]) {
            immediateDeleteCalls.append(urls)
        }
    }

    @MainActor
    private final class MockState: ActionStateProviding {
        var apps: [OpenWithApp] = []
        var actions: [RCAction] = []
        var newFiles: [NewFile] = [.txt, .docx]
        var cdirs: [CommonDir] = []
        var showCommonDirs = false

        func getAppItem(rid: String) -> OpenWithApp? { apps.first { $0.id == rid } }
        func getActionItem(rid: String) -> RCAction? { actions.first { $0.id == rid } }
        func getFileType(rid: String) -> NewFile? { newFiles.first { $0.id == rid } }
    }

    private func makeTempDir() throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("rclick-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func deleteDelegatesDirectlyToNativeFinderImmediateDelete() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("sample file.txt")
        try Data("x".utf8).write(to: file)

        let finder = MockFinder()
        let service = ActionService(state: MockState(), permission: MockPermission(), finder: finder)

        let encodedPath = file.path.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? file.path
        await service.deleteFoldorFile([encodedPath], "ctx-items")

        #expect(finder.immediateDeleteCalls == [[file]])
        // ActionService itself does not bypass Finder with FileManager.removeItem
        #expect(FileManager.default.fileExists(atPath: file.path))
    }

    @Test func deleteWithEmptyTargetDoesNothing() async {
        let finder = MockFinder()
        let service = ActionService(state: MockState(), permission: MockPermission(), finder: finder)

        await service.deleteFoldorFile([], "ctx-items")
        #expect(finder.immediateDeleteCalls.isEmpty)
    }

    @Test func createFileUsesSequentialUntitledNamesAndSelectsInPlace() async throws {
        let dir = try makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }

        let savedAutoOpen = UserDefaults.group.object(forKey: "autoOpenCreatedFile")
        UserDefaults.group.set(false, forKey: "autoOpenCreatedFile")
        defer {
            if let savedAutoOpen {
                UserDefaults.group.set(savedAutoOpen, forKey: "autoOpenCreatedFile")
            } else {
                UserDefaults.group.removeObject(forKey: "autoOpenCreatedFile")
            }
        }

        let finder = MockFinder()
        let service = ActionService(state: MockState(), permission: MockPermission(), finder: finder)

        await service.createFile(rid: "txt", target: [dir.path])
        await service.createFile(rid: "txt", target: [dir.path])
        await service.createFile(rid: "txt", target: [dir.path])

        let base = AppLanguageHelper.text(zh: "未命名", en: "Untitled")
        let expected = [
            dir.appendingPathComponent("\(base).txt"),
            dir.appendingPathComponent("\(base)1.txt"),
            dir.appendingPathComponent("\(base)2.txt"),
        ]
        for url in expected {
            #expect(FileManager.default.fileExists(atPath: url.path))
        }
        #expect(finder.selectedCalls == expected.map { [$0] })
    }

    @Test func downscaledBitmapProducesCompactSingle2xRepresentation() throws {
        let finderIcon = try #require(FinderAppIcon.image)
        let compact = finderIcon.downscaledBitmap(to: 18, scale: 2.0)
        #expect(compact.representations.count == 1)
        let rep = try #require(compact.representations.first as? NSBitmapImageRep)
        #expect(rep.pixelsWide == 36)
        #expect(rep.pixelsHigh == 36)
    }

    @Test func appEntityPersistsOpensNewInstance() throws {
        let container = try ModelContainer(
            for: AppEntity.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let context = container.mainContext

        var app = OpenWithApp(appURL: URL(fileURLWithPath: "/Applications/Safari.app"))
        app.opensNewInstance = true
        context.insert(AppEntity(from: app, sortOrder: 0))
        try context.save()

        let fetched = try context.fetch(FetchDescriptor<AppEntity>())
        #expect(fetched.first?.opensNewInstance == true)
    }

    @Test func fileTemplateSurvivesSaveAndReload() throws {
        let container = try ModelContainer(
            for: AppEntity.self, ActionEntity.self, NewFileTypeEntity.self, CommonDirEntity.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
        let service = ConfigService(modelContext: container.mainContext)
        var file = NewFile(ext: ".txt", name: "Template", idx: 0, id: "stable-template-id")
        file.template = URL(fileURLWithPath: "/tmp/template with spaces.txt")
        file.openApp = URL(fileURLWithPath: "/Applications/TextEdit.app")
        try service.save(AppConfigData(newFiles: [file]))

        for _ in 0..<2 {
            let loaded = try #require(service.load().newFiles.first)
            #expect(loaded.id == file.id)
            #expect(loaded.template == file.template)
            #expect(loaded.openApp == file.openApp)
            try service.save(AppConfigData(newFiles: [loaded]))
        }
    }
}
