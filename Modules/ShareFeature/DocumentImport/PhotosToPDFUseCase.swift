import CoreTransferable
import Dependencies
import DependenciesMacros
import Foundation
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

    static func execute(
        items: [PhotosPickerItem],
        combine: Bool
    ) async throws -> [URL] {
        // Held as compressed JPEGs, a few hundred kilobytes a page, so a combined document can be
        // written in one pass without decoded photos piling up.
        var pages: [(name: String, page: PhotoScanner.Page)] = []
        for item in items {
            guard let photo = try await item.loadTransferable(type: PickedPhoto.self) else {
                continue
            }
            defer { try? FileManager.default.removeItem(at: photo.url.deletingLastPathComponent()) }

            // Drained per photo: Core Image's intermediate buffers are autoreleased, and would
            // otherwise all stay alive until the loop ends.
            let page = autoreleasepool { PhotoScanner.page(fromFileAt: photo.url) }
            if let page {
                pages.append((photo.url.deletingPathExtension().lastPathComponent, page))
            }
        }

        // Named after the first photo, as each separate document is named after its own.
        if combine, let first = pages.first {
            return try [write(pages.map(\.page), named: first.name)]
        }
        return try pages.map { try write([$0.page], named: $0.name) }
    }
}

extension PhotosToPDFUseCase {

    static func write(_ pages: [PhotoScanner.Page], named name: String) throws -> URL {
        // A directory of its own per document: two picks from different albums can both be called
        // IMG_0001, and the file name is what the share form offers as the title.
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory
            .appendingPathComponent(name)
            .appendingPathExtension("pdf")

        try UIGraphicsPDFRenderer(bounds: .zero).writePDF(to: url) { context in
            for page in pages {
                // A CGImage made straight from JPEG data is embedded in the PDF as that JPEG. A
                // UIImage, or PDFPage(image:), re-encodes it, which is where the old pages' bulk
                // came from.
                guard let provider = CGDataProvider(data: page.jpeg as CFData),
                      let image = CGImage(
                          jpegDataProviderSource: provider,
                          decode: nil,
                          shouldInterpolate: true,
                          intent: .defaultIntent
                      )
                else {
                    continue
                }
                let bounds = CGRect(origin: .zero, size: page.pointSize)
                context.beginPage(withBounds: bounds, pageInfo: [:])
                // UIKit's PDF context is flipped; Core Graphics draws images bottom up.
                context.cgContext.translateBy(x: 0, y: bounds.height)
                context.cgContext.scaleBy(x: 1, y: -1)
                context.cgContext.draw(image, in: bounds)
            }
        }
        return url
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
