//
//  ParityFeaturesTests.swift
//  RClickTests
//
//  Unit tests for template icon rendering, unified menu order, 27-app DevTools catalog,
//  categorized templates, move/copy/archive/cut-paste/image-convert actions.
//

import AppKit
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import RClick

@MainActor
struct ParityFeaturesTests {

    @MainActor
    private final class StubPermission: PermissionProviding {
        func hasAccess(to url: URL) -> Bool { true }
        func promptForPermission(for url: URL) async -> URL? { url }
        func saveBookmark(for url: URL) {}
    }

    @MainActor
    private final class StubFinder: FinderInteracting {
        func selectItems(at urls: [URL]) {}
        func triggerImmediateDelete(for urls: [URL]) {}
    }

    @MainActor
    private final class StubState: ActionStateProviding {
        var apps: [OpenWithApp] = []
        var actions: [RCAction] = []
        var newFiles: [NewFile] = []
        var cdirs: [CommonDir] = []
        var showCommonDirs = true
        func getAppItem(rid: String) -> OpenWithApp? { nil }
        func getActionItem(rid: String) -> RCAction? { nil }
        func getFileType(rid: String) -> NewFile? { nil }
    }

    private func makeActionService() -> ActionService {
        ActionService(state: StubState(), permission: StubPermission(), finder: StubFinder())
    }

    // MARK: - 1. Context Menu Icon Explicit Appearance Rasterization (Strategy B)

    @Test func allTopLevelMenuSymbolsRenderWhiteInDarkAndBlackInLight() throws {
        MenuSymbolIcon.clearCache()
        for item in TopLevelMenuItemID.allCases {
            let darkImg = try #require(MenuSymbolIcon.image(named: item.symbolName, pointSize: 15, isDark: true), "Missing dark symbol \(item.symbolName)")
            let lightImg = try #require(MenuSymbolIcon.image(named: item.symbolName, pointSize: 15, isDark: false), "Missing light symbol \(item.symbolName)")
            #expect(darkImg.isTemplate == false)
            #expect(lightImg.isTemplate == false)
            #expect(darkImg !== lightImg)

            let darkRep = try #require(darkImg.representations.first as? NSBitmapImageRep)
            let lightRep = try #require(lightImg.representations.first as? NSBitmapImageRep)
            let darkMax = maxRGB(in: darkRep)
            let lightMax = maxRGB(in: lightRep)
            #expect(darkMax > 0.85, "Dark icon \(item.symbolName) should have bright white pixels, got \(darkMax)")
            #expect(lightMax < 0.15, "Light icon \(item.symbolName) should have dark pixels, got \(lightMax)")
        }
    }

    @Test func allNewFileIconsRenderMonochromeNativeSymbolsInDarkAndLight() throws {
        FileTypeIconProvider.shared.clearCache()
        for template in NewFile.all {
            let symbol = FileTypeIconProvider.shared.resolvedSymbolName(for: template.ext, fallbackSymbol: template.icon)
            #expect(NSImage(systemSymbolName: symbol, accessibilityDescription: nil) != nil, "Invalid SF Symbol \(symbol) for \(template.ext)")

            let darkImg = try #require(FileTypeIconProvider.shared.icon(for: template.ext, fallbackSymbol: template.icon, isDark: true))
            let lightImg = try #require(FileTypeIconProvider.shared.icon(for: template.ext, fallbackSymbol: template.icon, isDark: false))
            #expect(darkImg !== lightImg)

            let darkRep = try #require(darkImg.representations.first as? NSBitmapImageRep)
            let lightRep = try #require(lightImg.representations.first as? NSBitmapImageRep)
            #expect(maxRGB(in: darkRep) > 0.85, "NewFile dark icon for \(template.ext) should be white")
            #expect(maxRGB(in: lightRep) < 0.15, "NewFile light icon for \(template.ext) should be black")
        }

        // Legacy PNG names & placeholder "document" resolve to native SF Symbols
        #expect(FileTypeIconProvider.shared.resolvedSymbolName(for: ".docx", fallbackSymbol: "icon-file-docx") == "doc.richtext")
        #expect(FileTypeIconProvider.shared.resolvedSymbolName(for: ".txt", fallbackSymbol: "icon-file-txt") == "doc.plaintext")
        #expect(FileTypeIconProvider.shared.resolvedSymbolName(for: ".pptx", fallbackSymbol: "document") == "play.rectangle")
    }

    @Test func finderAlertUsesNativeFinderAppIcon() throws {
        let finderIcon = try #require(FinderAppIcon.image)
        #expect(finderIcon.size.width > 0)
        #expect(finderIcon.size.height > 0)

        let alert = NSAlert.finderAlert()
        let alertIcon = try #require(alert.icon)
        #expect(alertIcon.size.width > 0)
    }

    private func maxRGB(in rep: NSBitmapImageRep) -> CGFloat {
        var best: CGFloat = 0
        for y in 0..<rep.pixelsHigh {
            for x in 0..<rep.pixelsWide {
                if let c = rep.colorAt(x: x, y: y), c.alphaComponent > 0.2 {
                    best = max(best, c.redComponent, c.greenComponent, c.blueComponent)
                }
            }
        }
        return best
    }

    // MARK: - 2. Top-Level Menu Order & IPC Round-Trip

    @Test func topLevelMenuNormalizationAndPayloadRoundTrip() throws {
        let partial: [TopLevelMenuEntry] = [
            TopLevelMenuEntry(id: .devTools, enabled: true),
            TopLevelMenuEntry(id: .newFile, enabled: false),
            TopLevelMenuEntry(id: .devTools, enabled: false), // duplicate should be dropped
        ]
        let normalized = TopLevelMenuEntry.normalized(partial)
        #expect(normalized.count == TopLevelMenuItemID.allCases.count)
        #expect(normalized[0] == TopLevelMenuEntry(id: .devTools, enabled: true))
        #expect(normalized[1] == TopLevelMenuEntry(id: .newFile, enabled: false))

        let payload = MenuConfigPayload(
            version: 7,
            topLevelMenu: normalized,
            devTools: DevToolsCatalog.menuItems(from: DevToolsCatalog.defaultPreferences()),
            preferredTerminal: TerminalOption.ghostty.rawValue,
            scopeMode: MenuScopeMode.homeOnly.rawValue
        )
        let data = try JSONEncoder().encode(payload)
        let decoded = try JSONDecoder().decode(MenuConfigPayload.self, from: data)
        #expect(decoded.topLevelMenu == normalized)
        #expect(decoded.preferredTerminal == TerminalOption.ghostty.rawValue)
        #expect(decoded.scopeMode == MenuScopeMode.homeOnly.rawValue)
    }

    // MARK: - 3. 27-App Developer Tools Catalog

    @Test func devToolsCatalogHas27UniqueEntries() {
        #expect(DevToolsCatalog.all.count == 27)
        #expect(Set(DevToolsCatalog.all.map(\.id)).count == 27)
        #expect(DevToolsCatalog.preset(id: "obsidian")?.isObsidian == true)
        #expect(DevToolsCatalog.preset(id: "vscode")?.isObsidian == false)
    }

    // MARK: - 4. Categorized File Templates

    @Test func fileTemplatesCoverAllFiveCategories() {
        for category in FileTemplateCategory.allCases {
            let matching = NewFile.all.filter { FileTemplateCategory.category(forExtension: $0.ext) == category }
            #expect(!matching.isEmpty, "Category \(category.rawValue) should not be empty")
        }
        #expect(FileTemplateCategory.category(forExtension: ".wps") == .office)
        #expect(FileTemplateCategory.category(forExtension: ".et") == .office)
        #expect(FileTemplateCategory.category(forExtension: ".dps") == .office)
        #expect(FileTemplateCategory.category(forExtension: ".rtf") == .text)
        #expect(FileTemplateCategory.category(forExtension: ".swift") == .programming)
        #expect(FileTemplateCategory.category(forExtension: ".vue") == .web)
        #expect(FileTemplateCategory.category(forExtension: ".yaml") == .dataConfig)
        #expect(BuiltInTemplateContent.defaultContent(forExtension: "rtf") != nil)
        #expect(BuiltInTemplateContent.defaultContent(forExtension: "json") != nil)
    }

    // MARK: - 5. Move To & Copy To (with collision deduplication)

    @Test func moveAndCopyItemsHandleCollisions() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rclick-parity-\(UUID().uuidString)", isDirectory: true)
        let srcDir = root.appendingPathComponent("src", isDirectory: true)
        let dstDir = root.appendingPathComponent("dst", isDirectory: true)
        try fm.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: dstDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let fileA = srcDir.appendingPathComponent("note.txt")
        let existing = dstDir.appendingPathComponent("note.txt")
        try Data("from-src".utf8).write(to: fileA)
        try Data("already-there".utf8).write(to: existing)

        let service = makeActionService()
        await service.copyItems([fileA.path], destinationPath: dstDir.path)
        let copyDest = dstDir.appendingPathComponent("note 1.txt")
        #expect(fm.fileExists(atPath: fileA.path))
        #expect(fm.fileExists(atPath: copyDest.path))
        #expect(try Data(contentsOf: existing) == Data("already-there".utf8))

        await service.moveItems([fileA.path], destinationPath: dstDir.path)
        let moveDest = dstDir.appendingPathComponent("note 2.txt")
        #expect(!fm.fileExists(atPath: fileA.path))
        #expect(fm.fileExists(atPath: moveDest.path))
        #expect(try Data(contentsOf: moveDest) == Data("from-src".utf8))
    }

    // MARK: - 6. Archive & Extract (ditto ZIP)

    @Test func compressAndExtractZipRoundTrip() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rclick-zip-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        let sample = root.appendingPathComponent("hello.txt")
        try Data("hello zip world".utf8).write(to: sample)

        let service = makeActionService()
        await service.archiveOrExtract([sample.path], mode: "compress")
        let zipURL = root.appendingPathComponent("hello.zip")
        #expect(fm.fileExists(atPath: zipURL.path))

        await service.archiveOrExtract([zipURL.path], mode: "extract")
        let extractedFile = root.appendingPathComponent("hello/hello.txt")
        #expect(fm.fileExists(atPath: extractedFile.path))
        #expect(try Data(contentsOf: extractedFile) == Data("hello zip world".utf8))
    }

    // MARK: - 7. Cut & Paste

    @Test func cutAndPasteMovesFileAndClearsClipboard() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rclick-cut-\(UUID().uuidString)", isDirectory: true)
        let srcDir = root.appendingPathComponent("src", isDirectory: true)
        let dstDir = root.appendingPathComponent("dst", isDirectory: true)
        try fm.createDirectory(at: srcDir, withIntermediateDirectories: true)
        try fm.createDirectory(at: dstDir, withIntermediateDirectories: true)
        defer {
            CutClipboard.clear()
            try? fm.removeItem(at: root)
        }

        let file = srcDir.appendingPathComponent("move-me.txt")
        try Data("cut-payload".utf8).write(to: file)
        CutClipboard.setPaths([file.path])
        #expect(CutClipboard.hasItems() == true)

        let service = makeActionService()
        await service.pasteCutItems(into: [dstDir.path])

        #expect(CutClipboard.hasItems() == false)
        #expect(!fm.fileExists(atPath: file.path))
        #expect(fm.fileExists(atPath: dstDir.appendingPathComponent("move-me.txt").path))
    }

    // MARK: - 8. Image Format Conversion (ImageIO)

    @Test func convertPngToJpegAndTiff() async throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent("rclick-img-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }

        // Create a valid 8x8 PNG using CoreGraphics + ImageIO
        let pngURL = root.appendingPathComponent("sample.png")
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let ctx = try #require(CGContext(
            data: nil,
            width: 8,
            height: 8,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        ctx.setFillColor(red: 0.2, green: 0.5, blue: 0.9, alpha: 1.0)
        ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        let cgImg = try #require(ctx.makeImage())
        let dest = try #require(CGImageDestinationCreateWithURL(pngURL as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(dest, cgImg, nil)
        #expect(CGImageDestinationFinalize(dest) == true)

        let service = makeActionService()
        await service.convertImages([pngURL.path], formatRaw: ImageConvertFormat.jpeg.rawValue)
        await service.convertImages([pngURL.path], formatRaw: ImageConvertFormat.tiff.rawValue)

        let jpgURL = root.appendingPathComponent("sample.jpg")
        let tiffURL = root.appendingPathComponent("sample.tiff")
        #expect(fm.fileExists(atPath: jpgURL.path))
        #expect(fm.fileExists(atPath: tiffURL.path))
        #expect(CGImageSourceCreateWithURL(jpgURL as CFURL, nil) != nil)
        #expect(CGImageSourceCreateWithURL(tiffURL as CFURL, nil) != nil)
    }
}
