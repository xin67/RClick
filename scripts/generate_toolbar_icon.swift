#!/usr/bin/env swift
//
//  generate_toolbar_icon.swift
//  Generates macOS 27-style SF Symbol template PNGs (1x/2x/3x) for the Finder toolbar
//  and a side-by-side light/dark comparison preview image.
//
//  Usage:
//    swift scripts/generate_toolbar_icon.swift [symbolName]
//

import AppKit
import Foundation

let symbolName = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "contextualmenu.and.cursorarrow"

let canvasPt: CGFloat = 32
let targetHeightPt: CGFloat = 18
let maxWidthPt: CGFloat = 28
let symbolWeight: NSFont.Weight = .regular

let scriptURL = URL(fileURLWithPath: #filePath).standardizedFileURL
let repoRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
let imagesetDir = repoRoot.appendingPathComponent("RClick/Assets.xcassets/toolbar.imageset", isDirectory: true)
let previewPath = "/Users/lijiaxin/.gemini/antigravity/brain/61513fb4-8ede-4889-a122-2911020003a0/scratch/toolbar_preview.png"

/// Measure tight alpha bounding box of a symbol rendered at a given pointSize (in pt).
func measureGlyphBounds(symbolName: String, pointSize: CGFloat, weight: NSFont.Weight) -> (size: NSSize, tightRect: NSRect, image: NSImage)? {
    guard let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) else {
        return nil
    }
    let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
    guard let configured = base.withSymbolConfiguration(config) else { return nil }
    let imgSize = configured.size
    let pad: CGFloat = 8
    let wPt = ceil(imgSize.width + pad * 2)
    let hPt = ceil(imgSize.height + pad * 2)
    let scale = 2
    let pxW = Int(wPt) * scale
    let pxH = Int(hPt) * scale
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pxW,
        pixelsHigh: pxH,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else { return nil }
    rep.size = NSSize(width: wPt, height: hPt)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    NSColor.clear.set()
    NSRect(x: 0, y: 0, width: wPt, height: hPt).fill()
    configured.draw(
        in: NSRect(x: pad, y: pad, width: imgSize.width, height: imgSize.height),
        from: .zero,
        operation: .sourceOver,
        fraction: 1.0
    )
    NSGraphicsContext.restoreGraphicsState()

    var minX = pxW
    var minY = pxH
    var maxX = -1
    var maxY = -1
    for y in 0..<pxH {
        for x in 0..<pxW {
            if let c = rep.colorAt(x: x, y: y), c.alphaComponent > 0.05 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
    }
    guard maxX >= minX, maxY >= minY else { return nil }
    let tightW = CGFloat(maxX - minX + 1) / CGFloat(scale)
    let tightH = CGFloat(maxY - minY + 1) / CGFloat(scale)
    // Convert top-down bitmap y to bottom-up draw y relative to image origin
    let drawMinX = CGFloat(minX) / CGFloat(scale) - pad
    let drawMinY = (hPt - CGFloat(maxY + 1) / CGFloat(scale)) - pad
    return (
        size: imgSize,
        tightRect: NSRect(x: drawMinX, y: drawMinY, width: tightW, height: tightH),
        image: configured
    )
}

func computePointSize(for symbol: String, targetH: CGFloat, maxW: CGFloat, weight: NSFont.Weight) -> CGFloat {
    guard let probe = measureGlyphBounds(symbolName: symbol, pointSize: 100, weight: weight) else {
        fatalError("SF Symbol not found: \(symbol)")
    }
    let scaleByH = targetH / probe.tightRect.height
    let scaleByW = maxW / probe.tightRect.width
    let chosenScale = min(scaleByH, scaleByW)
    var candidate = 100.0 * chosenScale
    // One refinement pass because SF Symbols adjust optical metrics slightly by pointSize
    if let second = measureGlyphBounds(symbolName: symbol, pointSize: candidate, weight: weight) {
        let sH = targetH / second.tightRect.height
        let sW = maxW / second.tightRect.width
        candidate *= min(sH, sW)
    }
    return (candidate * 2).rounded() / 2
}

func renderSymbolBitmap(
    symbolName: String,
    pointSize: CGFloat,
    weight: NSFont.Weight,
    canvasPt: CGFloat,
    scale: Int,
    tintColor: NSColor
) -> NSBitmapImageRep {
    guard let measured = measureGlyphBounds(symbolName: symbolName, pointSize: pointSize, weight: weight) else {
        fatalError("Failed to measure symbol: \(symbolName)")
    }
    let px = Int(canvasPt) * scale
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: px,
        pixelsHigh: px,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        fatalError("Failed to allocate bitmap")
    }
    rep.size = NSSize(width: canvasPt, height: canvasPt)

    // Center the tight glyph bounding box inside the canvas, pixel-aligned
    let tight = measured.tightRect
    let rawOriginX = (canvasPt - tight.width) / 2.0 - tight.minX
    let rawOriginY = (canvasPt - tight.height) / 2.0 - tight.minY
    let alignedX = (rawOriginX * CGFloat(scale)).rounded() / CGFloat(scale)
    let alignedY = (rawOriginY * CGFloat(scale)).rounded() / CGFloat(scale)

    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)
    ctx?.imageInterpolation = .high
    NSGraphicsContext.current = ctx

    let fullRect = NSRect(x: 0, y: 0, width: canvasPt, height: canvasPt)
    NSColor.clear.set()
    fullRect.fill()

    measured.image.draw(
        in: NSRect(x: alignedX, y: alignedY, width: measured.size.width, height: measured.size.height),
        from: .zero,
        operation: .sourceOver,
        fraction: 1.0
    )

    tintColor.set()
    fullRect.fill(using: .sourceAtop)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let pointSize = computePointSize(for: symbolName, targetH: targetHeightPt, maxW: maxWidthPt, weight: symbolWeight)
if let finalMeasure = measureGlyphBounds(symbolName: symbolName, pointSize: pointSize, weight: symbolWeight) {
    print(String(
        format: "Symbol: %@ | pointSize: %.1f pt | tight glyph: %.1f x %.1f pt",
        symbolName, pointSize, finalMeasure.tightRect.width, finalMeasure.tightRect.height
    ))
}

let outputs: [(scale: Int, filename: String)] = [
    (1, "toolbar.png"),
    (2, "toolbar@2x.png"),
    (3, "toolbar@3x.png"),
]

for output in outputs {
    let rep = renderSymbolBitmap(
        symbolName: symbolName,
        pointSize: pointSize,
        weight: symbolWeight,
        canvasPt: canvasPt,
        scale: output.scale,
        tintColor: .black
    )
    guard let png = rep.representation(using: .png, properties: [:]) else {
        fatalError("PNG encoding failed for \(output.filename)")
    }
    let dst = imagesetDir.appendingPathComponent(output.filename)
    try png.write(to: dst, options: .atomic)
    print("Wrote \(dst.path) (\(rep.pixelsWide)x\(rep.pixelsHigh)px)")
}

// Generate side-by-side light & dark comparison preview with Finder native toolbar symbols
let previewSymbols = ["square.and.arrow.up", "tag", "trash", symbolName]
let previewScale = 2
let tileSize: CGFloat = 56
let gap: CGFloat = 12
let padX: CGFloat = 20
let padY: CGFloat = 18
let rowWidth = padX * 2 + CGFloat(previewSymbols.count) * tileSize + CGFloat(previewSymbols.count - 1) * gap
let rowHeight = padY * 2 + tileSize
let totalWidth = rowWidth
let totalHeight = rowHeight * 2

guard let previewRep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(totalWidth) * previewScale,
    pixelsHigh: Int(totalHeight) * previewScale,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
) else {
    fatalError("Failed to create preview bitmap")
}
previewRep.size = NSSize(width: totalWidth, height: totalHeight)

NSGraphicsContext.saveGraphicsState()
let previewCtx = NSGraphicsContext(bitmapImageRep: previewRep)
previewCtx?.imageInterpolation = .high
NSGraphicsContext.current = previewCtx

// Top row: Light appearance
let lightRowRect = NSRect(x: 0, y: rowHeight, width: totalWidth, height: rowHeight)
NSColor(calibratedWhite: 0.97, alpha: 1.0).setFill()
lightRowRect.fill()

// Bottom row: Dark appearance (#2B2B2B)
let darkRowRect = NSRect(x: 0, y: 0, width: totalWidth, height: rowHeight)
NSColor(calibratedRed: 0x2B / 255.0, green: 0x2B / 255.0, blue: 0x2B / 255.0, alpha: 1.0).setFill()
darkRowRect.fill()

for (rowIdx, isDark) in [false, true].enumerated() {
    let baseY = isDark ? padY : (rowHeight + padY)
    let pillFill = isDark
        ? NSColor(calibratedWhite: 0.24, alpha: 1.0)
        : NSColor(calibratedWhite: 1.0, alpha: 1.0)
    let pillStroke = isDark
        ? NSColor(calibratedWhite: 0.35, alpha: 1.0)
        : NSColor(calibratedWhite: 0.88, alpha: 1.0)
    let glyphTint = isDark
        ? NSColor(calibratedWhite: 0.92, alpha: 1.0)
        : NSColor(calibratedWhite: 0.12, alpha: 1.0)

    for (idx, sym) in previewSymbols.enumerated() {
        let x = padX + CGFloat(idx) * (tileSize + gap)
        let pillRect = NSRect(x: x, y: baseY, width: tileSize, height: tileSize)
        let pillPath = NSBezierPath(roundedRect: pillRect, xRadius: tileSize / 2, yRadius: tileSize / 2)
        pillFill.setFill()
        pillPath.fill()
        pillStroke.setStroke()
        pillPath.lineWidth = 1.0
        pillPath.stroke()

        let symPointSize = computePointSize(for: sym, targetH: targetHeightPt, maxW: maxWidthPt, weight: symbolWeight)
        let glyphRep = renderSymbolBitmap(
            symbolName: sym,
            pointSize: symPointSize,
            weight: symbolWeight,
            canvasPt: canvasPt,
            scale: previewScale,
            tintColor: glyphTint
        )
        let glyphImg = NSImage(size: NSSize(width: canvasPt, height: canvasPt))
        glyphImg.addRepresentation(glyphRep)
        let drawX = x + (tileSize - canvasPt) / 2.0
        let drawY = baseY + (tileSize - canvasPt) / 2.0
        glyphImg.draw(
            in: NSRect(x: drawX, y: drawY, width: canvasPt, height: canvasPt),
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0
        )
    }
    _ = rowIdx
}

NSGraphicsContext.restoreGraphicsState()

let previewURL = URL(fileURLWithPath: previewPath)
try FileManager.default.createDirectory(at: previewURL.deletingLastPathComponent(), withIntermediateDirectories: true)
if let previewPNG = previewRep.representation(using: .png, properties: [:]) {
    try previewPNG.write(to: previewURL, options: .atomic)
    print("Wrote preview: \(previewURL.path)")
}
