import CoreTransferable
import Dependencies
import DependenciesMacros
import Foundation
import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

@DependencyClient
struct PhotosToPDFUseCase: Sendable {

    var execute: @Sendable (
        _ items: [PhotosPickerItem],
        _ combine: Bool
    ) async throws -> [URL]
}

extension PhotosToPDFUseCase: TestDependencyKey {

    static let previewValue = Self()

    static let testValue = Self()
}

extension DependencyValues {
    var photosToPDF: PhotosToPDFUseCase {
        get { self[PhotosToPDFUseCase.self] }
        set { self[PhotosToPDFUseCase.self] = newValue }
    }
}

extension PhotosToPDFUseCase: DependencyKey {
    static let liveValue = Self(
        execute: execute(items:combine:)
    )
}

private extension PhotosToPDFUseCase {

    // Plenty for OCR — an A4 page at 300 dpi is 3508 pixels on its long side — while keeping a
    // 48 MP photo from turning into a 200 MB bitmap and a PDF the server takes minutes to consume.
    static let maximumPixelLength: CGFloat = 4000

    static func execute(
        items: [PhotosPickerItem],
        combine: Bool
    ) async throws -> [URL] {
        var urls: [URL] = []
        for item in items {
            guard let photo = try await item.loadTransferable(type: PickedPhoto.self) else {
                continue
            }
            defer { try? FileManager.default.removeItem(at: photo.url.deletingLastPathComponent()) }

            // Drained per photo: the decoded and redrawn bitmaps are autoreleased, and would
            // otherwise all stay alive until the loop ends.
            let url = try autoreleasepool { () throws -> URL? in
                guard let image = UIImage(contentsOfFile: photo.url.path) else {
                    return nil
                }
                let name = photo.url.deletingPathExtension().lastPathComponent
                return try write(PDFDocument(images: [upright(image)]), named: name)
            }
            if let url {
                urls.append(url)
            }
        }

        guard combine, urls.count > 1 else {
            return urls
        }
        return try [self.combine(urls)].compactMap(\.self)
    }

    // Redrawn rather than handed to PDFKit as is: a camera photo is stored sideways with an EXIF
    // orientation, and the page would otherwise come out rotated.
    static func upright(_ image: UIImage) -> UIImage {
        let longSide = max(image.size.width, image.size.height)
        let scale = min(1, maximumPixelLength / longSide)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

extension PhotosToPDFUseCase {

    // Merged from the one-page files rather than built from the images directly: PDFKit reads a
    // page from disk when it is needed, where ten decoded photos held at once would run to
    // hundreds of megabytes.
    static func combine(_ urls: [URL]) throws -> URL? {
        defer { urls.forEach { try? FileManager.default.removeItem(at: $0.deletingLastPathComponent()) } }

        let combined = PDFDocument()
        for url in urls {
            guard let page = PDFDocument(url: url)?.page(at: 0) else {
                continue
            }
            combined.insert(page, at: combined.pageCount)
        }
        // Named after the first photo, as each separate document is named after its own.
        return try write(combined, named: urls[0].deletingPathExtension().lastPathComponent)
    }

    static func write(_ document: PDFDocument, named name: String) throws -> URL? {
        // A directory of its own per document: two picks from different albums can both be called
        // IMG_0001, and the file name is what the share form offers as the title.
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory
            .appendingPathComponent(name)
            .appendingPathExtension("pdf")
        return document.write(to: url) ? url : nil
    }
}

// Imported as a file rather than as Data so the photo's own name survives: IMG_1234 is a better
// starting title than anything made up here.
private struct PickedPhoto: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .image) { received in
            // The received file is only valid inside this closure.
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent(received.file.lastPathComponent)
            try FileManager.default.copyItem(at: received.file, to: url)
            return Self(url: url)
        }
    }
}
