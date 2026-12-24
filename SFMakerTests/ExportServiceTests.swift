import SwiftUI
import XCTest
@testable import SF_Image_Maker

@MainActor
final class ExportServiceTests: XCTestCase {
    private let size = 200
    private var directory: URL!
    private var suiteName: String!
    private var config: SymbolConfig!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        suiteName = "SFMakerTests.\(UUID().uuidString)"
        config = SymbolConfig(defaults: try XCTUnwrap(UserDefaults(suiteName: suiteName)))
        config.exportPreset = .custom
        config.customSize = size
        config.primaryColor = Color(red: 1, green: 0, blue: 0)
        config.secondaryColor = Color(red: 0, green: 0.6, blue: 0)
        config.tertiaryColor = Color(red: 0, green: 0, blue: 1)
    }

    override func tearDown() async throws {
        config = nil
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try FileManager.default.removeItem(at: directory)
    }

    // MARK: - Raster

    func testRasterExportsHaveExactPixelSize() throws {
        for (format, type) in [(SymbolConfig.ExportFormat.png, "public.png"), (.jpeg, "public.jpeg"), (.tiff, "public.tiff")] {
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(try export(format) as CFURL, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            XCTAssertEqual(CGImageSourceGetType(source) as String?, type)
            XCTAssertEqual([image.width, image.height], [size, size], format.rawValue)
        }
    }

    func testTransparentBackground() throws {
        XCTAssertEqual(try pixels(.png)[0, 0].alpha, 0)
        XCTAssertEqual(try pixels(.pdf)[0, 0].alpha, 0)

        let jpegCorner = try pixels(.jpeg)[0, 0]
        XCTAssertEqual(jpegCorner.alpha, 255)
        XCTAssertGreaterThan(min(jpegCorner.red, jpegCorner.green, jpegCorner.blue), 250, "JPEG should be white")
    }

    // MARK: - PDF

    func testPDFPageSize() throws {
        let page = try pdfPage()
        XCTAssertEqual(page.getBoxRect(.mediaBox), CGRect(x: 0, y: 0, width: size, height: size))
    }

    func testSymbolPDFsAreVector() throws {
        for symbol in ["star.fill", "heart.slash", "cloud.sun.rain.fill"] {
            config.symbolName = symbol
            for mode in SymbolConfig.RenderingMode.allCases {
                config.renderingMode = mode
                XCTAssertFalse(containsImage(try pdfPage()), "\(symbol) \(mode.rawValue) contains a bitmap")
            }
        }
    }

    /// The app tells people that emoji PDFs contain a bitmap. If this fails, that note is out of date.
    func testEmojiPDFContainsBitmap() throws {
        config.imageSource = .emoji
        config.emojiText = "😀"
        XCTAssertTrue(containsImage(try pdfPage()))
    }

    /// Issue #1: a colored symbol exported to PDF as a solid square of that color.
    func testColoredSymbolIsNotASolidSquare() throws {
        config.symbolName = "star.fill"
        config.renderingMode = .palette
        let image = try pixels(.pdf)

        let center = image[size / 2, size / 2]
        XCTAssertEqual(center.alpha, 255)
        XCTAssertGreaterThan(center.red, 200)
        XCTAssertLessThan(max(center.green, center.blue), 80)

        // Just inside the padded area, where a square would be filled but a star is empty.
        let inset = size / 10
        for (x, y) in [(inset, inset), (size - inset, inset), (inset, size - inset), (size - inset, size - inset)] {
            XCTAssertEqual(image[x, y].alpha, 0, "corner \(x),\(y) is filled")
        }
    }

    /// `VectorSymbolView` and `NSImage.SymbolConfiguration.make(from:)` have to describe the same symbol.
    func testPDFMatchesPNG() throws {
        for symbol in ["cloud.sun.rain.fill", "chevron.right"] {
            config.symbolName = symbol
            for mode in SymbolConfig.RenderingMode.allCases {
                config.renderingMode = mode
                try assertPDFMatchesPNG("\(symbol) \(mode.rawValue)")
            }
            config.renderingMode = .monochrome
            for weight in SymbolConfig.SymbolWeight.allCases {
                config.weight = weight
                try assertPDFMatchesPNG("\(symbol) \(weight.rawValue)")
            }
            config.weight = .regular
            for scale in SymbolConfig.SymbolScale.allCases {
                config.scale = scale
                try assertPDFMatchesPNG("\(symbol) \(scale.rawValue)")
            }
            config.scale = .medium
        }
    }

    // MARK: - Rendering modes

    func testHierarchicalLayersUseDifferentOpacities() throws {
        config.symbolName = "cloud.sun.rain.fill"
        config.renderingMode = .hierarchical
        for format in [SymbolConfig.ExportFormat.png, .pdf] {
            let image = try pixels(format)
            let filled = image.all.filter { $0.alpha > 0 }
            let translucent = filled.filter { (40...215).contains($0.alpha) }
            // Edge smoothing alone is far below this share.
            XCTAssertGreaterThan(Double(translucent.count) / Double(filled.count), 0.2, format.rawValue)
        }
    }

    // MARK: - Errors

    func testUnknownSymbolThrows() {
        config.symbolName = "not.a.real.symbol"
        for format in SymbolConfig.ExportFormat.allCases {
            XCTAssertThrowsError(try export(format)) { error in
                guard case ExportError.symbolNotFound("not.a.real.symbol") = error else {
                    return XCTFail("unexpected error \(error)")
                }
            }
        }
    }

    // MARK: - Helpers

    private struct Pixel {
        let red, green, blue, alpha: Int
    }

    /// 8-bit premultiplied sRGB pixels, with the origin at the top left.
    private struct Pixels {
        let width: Int
        let all: [Pixel]
        subscript(x: Int, y: Int) -> Pixel { all[y * width + x] }
    }

    private func export(_ format: SymbolConfig.ExportFormat) throws -> URL {
        let url = directory.appendingPathComponent("\(UUID().uuidString).\(format.fileExtension)")
        config.exportFormat = format
        try ExportService.export(config: config, to: url)
        return url
    }

    private func pdfPage() throws -> CGPDFPage {
        try XCTUnwrap(CGPDFDocument(try export(.pdf) as CFURL)?.page(at: 1))
    }

    private func pixels(_ format: SymbolConfig.ExportFormat) throws -> Pixels {
        let context = try XCTUnwrap(CGContext(
            data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
            space: try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB)),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))

        if format == .pdf {
            context.drawPDFPage(try pdfPage())
        } else {
            let source = try XCTUnwrap(CGImageSourceCreateWithURL(try export(format) as CFURL, nil))
            let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
            context.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
        }

        let bytes = try XCTUnwrap(context.data).assumingMemoryBound(to: UInt8.self)
        return Pixels(width: size, all: stride(from: 0, to: size * size * 4, by: 4).map {
            Pixel(red: Int(bytes[$0]), green: Int(bytes[$0 + 1]), blue: Int(bytes[$0 + 2]), alpha: Int(bytes[$0 + 3]))
        })
    }

    private func assertPDFMatchesPNG(_ label: String, file: StaticString = #filePath, line: UInt = #line) throws {
        let png = try pixels(.png).all
        let pdf = try pixels(.pdf).all
        // Edges are smoothed differently and colors shift slightly, so only count clear differences.
        let differing = zip(png, pdf).filter { a, b in
            max(abs(a.red - b.red), abs(a.green - b.green), abs(a.blue - b.blue), abs(a.alpha - b.alpha)) > 64
        }.count
        XCTAssertLessThan(Double(differing) / Double(png.count), 0.04, label, file: file, line: line)
    }

    /// Whether the page embeds a bitmap, including inside nested forms and soft masks.
    private func containsImage(_ page: CGPDFPage) -> Bool {
        func dictionary(_ key: String, in parent: CGPDFDictionaryRef) -> CGPDFDictionaryRef? {
            var value: CGPDFDictionaryRef?
            return CGPDFDictionaryGetDictionary(parent, key, &value) ? value : nil
        }

        func search(_ owner: CGPDFDictionaryRef, depth: Int) -> Bool {
            guard depth < 8, let resources = dictionary("Resources", in: owner) else { return false }
            var found = false

            if let objects = dictionary("XObject", in: resources) {
                CGPDFDictionaryApplyBlock(objects, { _, object, _ in
                    var stream: CGPDFStreamRef?
                    guard CGPDFObjectGetValue(object, .stream, &stream), let stream,
                          let info = CGPDFStreamGetDictionary(stream) else { return true }
                    var subtype: UnsafePointer<CChar>?
                    if CGPDFDictionaryGetName(info, "Subtype", &subtype), let subtype, String(cString: subtype) == "Image" {
                        found = true
                    }
                    found = found || search(info, depth: depth + 1)
                    return true
                }, nil)
            }

            if let states = dictionary("ExtGState", in: resources) {
                CGPDFDictionaryApplyBlock(states, { _, object, _ in
                    var state: CGPDFDictionaryRef?
                    var group: CGPDFStreamRef?
                    guard CGPDFObjectGetValue(object, .dictionary, &state), let state,
                          let mask = dictionary("SMask", in: state),
                          CGPDFDictionaryGetStream(mask, "G", &group), let group,
                          let info = CGPDFStreamGetDictionary(group) else { return true }
                    found = found || search(info, depth: depth + 1)
                    return true
                }, nil)
            }
            return found
        }

        return page.dictionary.map { search($0, depth: 0) } ?? false
    }
}
