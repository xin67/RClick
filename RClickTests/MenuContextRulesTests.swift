//
//  MenuContextRulesTests.swift
//  RClickTests
//
//  Unit tests for per-file-type context classification, default visibility rules,
//  applicable-context clamping, and backwards-compatible Codable persistence.
//

import Foundation
import Testing
@testable import RClick

@MainActor
struct MenuContextRulesTests {

    @Test func classifyURLsByExtensionAndDirectory() throws {
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.png")) == .image)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.svg")) == .image)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.docx")) == .document)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.pdf")) == .document)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.md")) == .text)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.py")) == .code)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.json")) == .code)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.vue")) == .code)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.zip")) == .archive)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/a.mp4")) == .media)

        // Package bundles should match by extension rather than folder
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/Applications/Safari.app", isDirectory: true)) == .application)
        #expect(MenuContextKind.classify(URL(fileURLWithPath: "/tmp/x.pages", isDirectory: true)) == .document)

        // Real directory
        #expect(MenuContextKind.classify(URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)) == .folder)

        // Real existing file with unknown extension -> .other
        let tempFile = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("rclick_ctx_test_\(UUID().uuidString).xyz")
        try Data("hello".utf8).write(to: tempFile)
        defer { try? FileManager.default.removeItem(at: tempFile) }
        #expect(MenuContextKind.classify(tempFile) == .other)

        // Empty selection -> [.blank]
        #expect(MenuContextKind.kinds(for: []) == [.blank])
    }

    @Test func defaultVisibilityRulesByContext() {
        let entryById = Dictionary(uniqueKeysWithValues: TopLevelMenuEntry.defaults.map { ($0.id, $0) })

        // Image context
        let image: Set<MenuContextKind> = [.image]
        #expect(entryById[.setWallpaper]!.isVisible(in: image))
        #expect(entryById[.convertImage]!.isVisible(in: image))
        #expect(entryById[.moveTo]!.isVisible(in: image))
        #expect(entryById[.copyPath]!.isVisible(in: image))
        #expect(!entryById[.newFile]!.isVisible(in: image))
        #expect(!entryById[.goTo]!.isVisible(in: image))
        #expect(!entryById[.devTools]!.isVisible(in: image))
        #expect(!entryById[.openTerminal]!.isVisible(in: image))

        // Blank space context
        let blank: Set<MenuContextKind> = [.blank]
        #expect(entryById[.newFile]!.isVisible(in: blank))
        #expect(entryById[.goTo]!.isVisible(in: blank))
        #expect(entryById[.openTerminal]!.isVisible(in: blank))
        #expect(entryById[.copyPath]!.isVisible(in: blank))
        #expect(!entryById[.moveTo]!.isVisible(in: blank))
        #expect(!entryById[.deleteDirect]!.isVisible(in: blank))

        // Mixed selection (image + folder): intersection semantics
        let mixed: Set<MenuContextKind> = [.image, .folder]
        #expect(!entryById[.setWallpaper]!.isVisible(in: mixed))
        #expect(entryById[.moveTo]!.isVisible(in: mixed))

        // Code context
        let code: Set<MenuContextKind> = [.code]
        #expect(entryById[.devTools]!.isVisible(in: code))
        #expect(entryById[.openTerminal]!.isVisible(in: code))
    }

    @Test func legacyJSONDecodingPayloadRoundTripAndApplicableClamping() throws {
        // Legacy JSON without `contexts` field decodes with contexts == nil
        let legacyJSON = #"[{"id":"new-file","enabled":true}]"#
        let decodedLegacy = try JSONDecoder().decode([TopLevelMenuEntry].self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.count == 1)
        #expect(decodedLegacy[0].id == .newFile)
        #expect(decodedLegacy[0].enabled == true)
        #expect(decodedLegacy[0].contexts == nil)

        // Explicit contexts round-trip through MenuConfigPayload
        let customEntries: [TopLevelMenuEntry] = [
            TopLevelMenuEntry(id: .newFile, enabled: true, contexts: [.blank]),
            TopLevelMenuEntry(id: .openTerminal, enabled: true, contexts: [.blank, .folder, .code, .text]),
        ]
        let payload = MenuConfigPayload(version: 42, topLevelMenu: customEntries)
        let encoded = try JSONEncoder().encode(payload)
        let decodedPayload = try JSONDecoder().decode(MenuConfigPayload.self, from: encoded)
        #expect(decodedPayload.topLevelMenu == customEntries)

        // effectiveContexts clamps to applicableContexts
        let wallpaperWithFolder = TopLevelMenuEntry(
            id: .setWallpaper,
            enabled: true,
            contexts: [.image, .folder, .blank]
        )
        #expect(wallpaperWithFolder.effectiveContexts == [.image])
        #expect(!wallpaperWithFolder.isVisible(in: [.folder]))
        #expect(wallpaperWithFolder.isVisible(in: [.image]))
    }
}
