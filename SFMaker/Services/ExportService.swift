import AppKit
import CoreGraphics
import SwiftUI

@MainActor
enum ExportService {
    static func export(config: SymbolConfig, to url: URL) throws {
        switch config.exportFormat {
        case .png:  try exportRaster(config: config, to: url, using: .png)
        case .jpeg: try exportRaster(config: config, to: url, using: .jpeg)
        case .tiff: try exportRaster(config: config, to: url, using: .tiff)
        case .pdf:  try exportPDF(config: config, to: url)
        }
    }

    // MARK: - Raster

    private static func exportRaster(
        config: SymbolConfig,
        to url: URL,
        using fileType: NSBitmapImageRep.FileType
    ) throws {
        let rep = try makeBitmapRepresentation(config: config, prefillWhite: fileType == .jpeg)

        guard let data = rep.representation(using: fileType, properties: jpegProperties(fileType))
        else { throw ExportError.renderFailed }

        try data.write(to: url)
    }

    private static func jpegProperties(_ fileType: NSBitmapImageRep.FileType) -> [NSBitmapImageRep.PropertyKey: Any] {
        guard fileType == .jpeg else { return [:] }
        return [.compressionFactor: 0.9]
    }

    // MARK: - PDF

    private static func exportPDF(config: SymbolConfig, to url: URL) throws {
        let px = CGFloat(config.exportPixelSize)
        // Resolve the symbol before opening a graphics context so failures are clean.
        let symbolImage = try config.imageSource == .sfSymbol ? configuredSymbolImage(config: config) : nil

        let pdfData = NSMutableData()
        var mediaBox = CGRect(x: 0, y: 0, width: px, height: px)
        guard let consumer = CGDataConsumer(data: pdfData as CFMutableData),
              let ctx = CGContext(consumer: consumer, mediaBox: &mediaBox, nil)
        else { throw ExportError.renderFailed }

        ctx.beginPDFPage(nil)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)

        if config.backgroundOpacity > 0 {
            NSColor(config.backgroundColor).withAlphaComponent(config.backgroundOpacity).setFill()
            mediaBox.fill()
        }

        let available = mediaBox.insetBy(dx: px * 0.08, dy: px * 0.08)
        if let symbolImage {
            drawVectorSymbol(config: config, matching: symbolImage, in: available, context: ctx)
        } else {
            drawEmoji(config.emojiText, in: available)
        }

        NSGraphicsContext.restoreGraphicsState()
        ctx.endPDFPage()
        ctx.closePDF()

        try (pdfData as Data).write(to: url)
    }

    /// Draws the symbol as vector paths. AppKit rasterizes symbol images when they are drawn into a
    /// PDF context, so this goes through SwiftUI's ImageRenderer, placed to line up with the raster exports.
    private static func drawVectorSymbol(
        config: SymbolConfig,
        matching image: NSImage,
        in available: CGRect,
        context: CGContext
    ) {
        let isDark = NSAppearance.currentDrawing().bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let renderer = ImageRenderer(content: VectorSymbolView(config: config)
            .environment(\.colorScheme, isDark ? .dark : .light))

        renderer.render { size, draw in
            let fitRect = aspectFitRect(imageSize: image.size, in: available)
            let scale = fitRect.width / image.size.width
            context.saveGState()
            context.translateBy(x: fitRect.minX, y: fitRect.minY)
            context.scaleBy(x: scale, y: scale)
            // SwiftUI's layout width leaves out side overhang that NSImage.size includes.
            context.translateBy(x: image.alignmentRect.minX, y: (image.size.height - size.height) / 2)
            draw(context)
            context.restoreGState()
        }
    }

    private static func configuredSymbolImage(config: SymbolConfig) throws -> NSImage {
        guard let base = NSImage(systemSymbolName: config.symbolName, accessibilityDescription: nil),
              let configured = base.withSymbolConfiguration(.make(from: config))
        else { throw ExportError.symbolNotFound(config.symbolName) }
        return configured
    }

    // MARK: - Bitmap

    private static func makeBitmapRepresentation(config: SymbolConfig, prefillWhite: Bool) throws -> NSBitmapImageRep {
        let px = config.exportPixelSize

        let symbolImage = try config.imageSource == .sfSymbol ? configuredSymbolImage(config: config) : nil

        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: px, pixelsHigh: px,
            bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false,
            colorSpaceName: .calibratedRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { throw ExportError.renderFailed }
        rep.size = NSSize(width: px, height: px)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

        let bounds = NSRect(origin: .zero, size: NSSize(width: px, height: px))

        if prefillWhite {
            NSColor.white.setFill()
            bounds.fill()
        }
        NSColor(config.backgroundColor).withAlphaComponent(config.backgroundOpacity).setFill()
        bounds.fill()

        let padding = CGFloat(px) * 0.08
        let available = NSRect(x: padding, y: padding,
                               width: CGFloat(px) - padding * 2,
                               height: CGFloat(px) - padding * 2)

        if let sym = symbolImage {
            let fitRect = aspectFitRect(imageSize: sym.size, in: available)
            sym.draw(in: fitRect, from: .zero, operation: .sourceOver, fraction: 1.0)
        } else {
            drawEmoji(config.emojiText, in: available)
        }

        NSGraphicsContext.restoreGraphicsState()
        return rep
    }
}

// MARK: - Vector symbol

/// SwiftUI equivalent of `NSImage.SymbolConfiguration.make(from:)`. Keep the two in step.
private struct VectorSymbolView: View {
    let config: SymbolConfig

    var body: some View {
        let symbol = Image(systemName: config.symbolName)
            .font(.system(size: 200, weight: config.weight.fontWeight))
            .imageScale(config.scale.imageScale)

        switch config.renderingMode {
        case .monochrome:
            symbol.symbolRenderingMode(.monochrome).foregroundStyle(.black)
        case .hierarchical:
            // A one-color palette, which is what the preview and raster exports draw.
            symbol.symbolRenderingMode(.palette)
                .foregroundStyle(config.primaryColor, config.primaryColor, config.primaryColor)
        case .palette:
            symbol.symbolRenderingMode(.palette)
                .foregroundStyle(config.primaryColor, config.secondaryColor, config.tertiaryColor)
        case .multicolor:
            symbol.symbolRenderingMode(.multicolor).foregroundStyle(.black)
        }
    }
}

private extension SymbolConfig.SymbolWeight {
    var fontWeight: Font.Weight {
        switch self {
        case .ultraLight: return .ultraLight
        case .thin:       return .thin
        case .light:      return .light
        case .regular:    return .regular
        case .medium:     return .medium
        case .semibold:   return .semibold
        case .bold:       return .bold
        case .heavy:      return .heavy
        case .black:      return .black
        }
    }
}

private extension SymbolConfig.SymbolScale {
    var imageScale: Image.Scale {
        switch self {
        case .small:  return .small
        case .medium: return .medium
        case .large:  return .large
        }
    }
}

// MARK: - Emoji rendering

func drawEmoji(_ text: String, in rect: NSRect) {
    let trimmed = text.trimmingCharacters(in: .whitespaces)
    guard !trimmed.isEmpty else { return }
    let refFontSize: CGFloat = 1000
    let refAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: refFontSize)]
    let refStr = NSAttributedString(string: trimmed, attributes: refAttrs)
    let refMeasured = refStr.size()
    guard refMeasured.width > 0, refMeasured.height > 0 else { return }
    let scale = min(rect.width / refMeasured.width, rect.height / refMeasured.height)
    let font = NSFont.systemFont(ofSize: refFontSize * scale)
    let attrs: [NSAttributedString.Key: Any] = [.font: font]
    let str = NSAttributedString(string: trimmed, attributes: attrs)
    let size = str.size()
    str.draw(in: NSRect(
        x: rect.midX - size.width / 2,
        y: rect.midY - size.height / 2,
        width: size.width,
        height: size.height
    ))
}

// MARK: - Geometry

func aspectFitRect(imageSize: NSSize, in rect: NSRect) -> NSRect {
    guard imageSize.width > 0, imageSize.height > 0 else { return rect }
    let scale = min(rect.width / imageSize.width, rect.height / imageSize.height)
    let w = imageSize.width * scale
    let h = imageSize.height * scale
    return NSRect(
        x: rect.minX + (rect.width - w) / 2,
        y: rect.minY + (rect.height - h) / 2,
        width: w, height: h
    )
}

// MARK: - Errors

enum ExportError: LocalizedError {
    case symbolNotFound(String)
    case renderFailed

    var errorDescription: String? {
        switch self {
        case .symbolNotFound(let name): return "Symbol \"\(name)\" could not be rendered."
        case .renderFailed:             return "Export failed \u{2014} could not render image data."
        }
    }
}
