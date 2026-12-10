@testable import ShareFeature

import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import PDFKit
import Testing
import UIKit
import UniformTypeIdentifiers

struct PhotoScannerTests {

    @Test
    func photoOfASheet_isCutOutStraight() throws {
        let url = try Photo.sheetOnATable()
        defer { try? FileManager.default.removeItem(at: url) }

        let page = try #require(PhotoScanner.page(fromFileAt: url))

        #expect(page.isDocument)
        // The sheet is drawn 1600 wide and 2260 tall, an A4 ratio of 1.41. Cut out of the
        // 3000 × 4000 photo it keeps that ratio rather than the photo's 1.33.
        let ratio = page.pixelSize.height / page.pixelSize.width
        #expect(abs(ratio - 1.41) < 0.08)
        #expect(max(page.pixelSize.width, page.pixelSize.height) <= PhotoScanner.maximumPixelLength)
    }

    @Test
    func photoWithoutASheet_isKeptWholeAndShrunkTo300Dpi() throws {
        let url = try Photo.write(Photo.draw(width: 5000, height: 3000) { context in
            context.setFillColor(gray: 0.4, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 5000, height: 3000))
        })
        defer { try? FileManager.default.removeItem(at: url) }

        let page = try #require(PhotoScanner.page(fromFileAt: url))

        #expect(!page.isDocument)
        // 3000 × 3508 / 5000 is 2104.8; the resize may round either way.
        #expect(page.pixelSize.width == 3508)
        #expect(abs(page.pixelSize.height - 2105) <= 1)
    }

    @Test
    func photoWithLessDetail_isNeverEnlarged() throws {
        let url = try Photo.write(Photo.draw(width: 1200, height: 900) { context in
            context.setFillColor(gray: 0.4, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        })
        defer { try? FileManager.default.removeItem(at: url) }

        let page = try #require(PhotoScanner.page(fromFileAt: url))

        #expect(page.pixelSize == CGSize(width: 1200, height: 900))
    }

    @Test
    func sidewaysPhoto_isTurnedUpright() throws {
        // Stored 4000 wide and 3000 tall with orientation 6, as an iPhone stores a portrait photo.
        let url = try Photo.write(
            Photo.draw(width: 4000, height: 3000) { context in
                context.setFillColor(gray: 0.4, alpha: 1)
                context.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
            },
            orientation: .right
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let page = try #require(PhotoScanner.page(fromFileAt: url))

        #expect(page.pixelSize.height > page.pixelSize.width)
    }

    @Test
    func page_isSizedLikePaper() {
        let page = PhotoScanner.Page(jpeg: Data(), pixelSize: CGSize(width: 2480, height: 3508), isDocument: true)

        #expect(page.pointSize == CGSize(width: 595, height: 842))
    }

    @Test
    func write_embedsTheJPEGAsIsAndCombinesPagesInOrder() throws {
        let url = try Photo.sheetOnATable()
        defer { try? FileManager.default.removeItem(at: url) }
        let page = try #require(PhotoScanner.page(fromFileAt: url))

        let single = try PhotosToPDFUseCase.write([page], named: "IMG_0001")
        let combined = try PhotosToPDFUseCase.write([page, page, page], named: "IMG_0001")
        defer {
            try? FileManager.default.removeItem(at: single.deletingLastPathComponent())
            try? FileManager.default.removeItem(at: combined.deletingLastPathComponent())
        }

        // Re-encoding would make the file larger than the JPEG it came from; embedding it as is
        // adds only the PDF's own few kilobytes.
        let size = try #require(try single.resourceValues(forKeys: [.fileSizeKey]).fileSize)
        #expect(size < page.jpeg.count + 20000)

        let document = try #require(PDFDocument(url: combined))
        #expect(document.pageCount == 3)
        #expect(document.page(at: 0)?.bounds(for: .mediaBox).size == page.pointSize)
        #expect(combined.lastPathComponent == "IMG_0001.pdf")
    }
}

private enum Photo {

    // A white A4-shaped sheet, slightly skewed, with lines of dark text, on a dark wooden-ish
    // table: what a photo of a letter on a desk looks like to Vision.
    static func sheetOnATable() throws -> URL {
        try write(draw(width: 3000, height: 4000) { context in
            context.setFillColor(red: 0.25, green: 0.18, blue: 0.12, alpha: 1)
            context.fill(CGRect(x: 0, y: 0, width: 3000, height: 4000))

            context.translateBy(x: 1500, y: 2000)
            context.rotate(by: 0.06)
            let sheet = CGRect(x: -800, y: -1130, width: 1600, height: 2260)
            context.setFillColor(gray: 0.97, alpha: 1)
            context.fill(sheet)

            context.setFillColor(gray: 0.1, alpha: 1)
            for line in 0 ..< 28 {
                let width = CGFloat([1300, 1150, 1250, 900][line % 4])
                context.fill(CGRect(x: -650, y: 950 - CGFloat(line) * 70, width: width, height: 26))
            }
        })
    }

    static func draw(width: Int, height: Int, _ body: (CGContext) -> Void) -> CGImage {
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )!
        body(context)
        return context.makeImage()!
    }

    static func write(_ image: CGImage, orientation: CGImagePropertyOrientation = .up) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("jpg")
        let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return url
    }
}
