@testable import ShareFeature

import Foundation
import PDFKit
import Testing
import UIKit

struct PhotosToPDFUseCaseTests {

    @Test
    func combine_keepsEveryPageInOrderAndRemovesTheSinglePageFiles() throws {
        let colors: [UIColor] = [.red, .green, .blue]
        let pages = try colors.enumerated().map { index, color in
            try #require(try PhotosToPDFUseCase.write(PDFDocument(images: [image(color)]), named: "IMG_000\(index + 1)"))
        }

        let combined = try #require(try PhotosToPDFUseCase.combine(pages))
        defer { try? FileManager.default.removeItem(at: combined.deletingLastPathComponent()) }

        // Read back from disk: the single-page files are gone by now, so this only passes if the
        // pages were really written into the combined file.
        let document = try #require(PDFDocument(url: combined))
        #expect(document.pageCount == 3)
        #expect(combined.lastPathComponent == "IMG_0001.pdf")
        #expect(pages.allSatisfy { !FileManager.default.fileExists(atPath: $0.path) })
    }

    private func image(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 20, height: 30)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 20, height: 30))
        }
    }
}
