import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO
import Vision

// What VNDocumentCameraViewController does to a camera frame, done to a photo already in the
// library: find the sheet, cut it out straight, give it the scan look, and store it as a compact
// JPEG. Apple offers no way to hand a still image to the scanner itself, so the steps are assembled
// from Vision and Core Image.
enum PhotoScanner {

    struct Page: Equatable {
        let jpeg: Data
        let pixelSize: CGSize
        // Whether a sheet was found and cut out. When it was not, the page is the whole photo,
        // still downscaled and compressed, but neither cropped nor enhanced.
        let isDocument: Bool

        // An A4 page's long side, so a page displays and prints at paper size rather than at one
        // point per pixel — which made a 4000 pixel photo a page well over a metre wide.
        var pointSize: CGSize {
            let scale = 842 / max(pixelSize.width, pixelSize.height)
            return CGSize(width: (pixelSize.width * scale).rounded(), height: (pixelSize.height * scale).rounded())
        }
    }

    // An A4 page at 300 dpi, the resolution flatbed scanners default to and the one Tesseract, which
    // paperless OCRs with, is tuned for. Only ever a cap: a photo with less detail than that keeps
    // its own resolution, since enlarging it would add bytes and nothing to read.
    static let maximumPixelLength: CGFloat = 3508

    static let compressionQuality: CGFloat = 0.7

    static func page(fromFileAt url: URL) -> Page? {
        // Orientation applied on load: a camera photo is stored sideways with an EXIF orientation,
        // and both detection and the page itself need it upright.
        guard let photo = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            return nil
        }
        return page(from: photo)
    }

    static func page(from photo: CIImage) -> Page? {
        var image = photo
        let quad = detectDocument(in: photo)
        if let quad {
            image = enhanced(straightened(photo, to: quad))
        }
        image = scaledToFit(image)

        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = CIContext().jpegRepresentation(
                  of: image,
                  colorSpace: colorSpace,
                  options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: compressionQuality]
              )
        else {
            return nil
        }
        return Page(jpeg: jpeg, pixelSize: image.extent.size, isDocument: quad != nil)
    }
}

extension PhotoScanner {

    struct Quad: Equatable {
        let topLeft: CGPoint
        let topRight: CGPoint
        let bottomLeft: CGPoint
        let bottomRight: CGPoint
    }

    // Rectangle detection rather than VNDetectDocumentSegmentationRequest, the model behind the
    // camera scanner. Run on a still image, the model reported a full-width strip across the bottom
    // quarter with 95–99% confidence — for a photo of a sheet and for a plain grey photo alike —
    // and cropping to that throws the document away. Edge-based rectangle detection found the
    // sheet's real corners and nothing at all in the grey photo; a photo it finds nothing in still
    // makes a usable page, uncropped.
    static func detectDocument(in image: CIImage) -> Quad? {
        let request = VNDetectRectanglesRequest()
        request.maximumObservations = 1
        // Narrow enough for a till receipt; square enough for a letter photographed at an angle.
        request.minimumAspectRatio = 0.2
        request.quadratureTolerance = 20
        // A fifth of the photo at least: anything smaller is more likely a picture frame or a
        // screen in the background than the page someone photographed.
        request.minimumSize = 0.2
        request.minimumConfidence = 0.8
        // Failing to detect is not an error worth surfacing: the whole photo is a usable page.
        guard (try? VNImageRequestHandler(ciImage: image).perform([request])) != nil,
              let observation = request.results?.first
        else {
            return nil
        }

        let extent = image.extent
        // Vision's corners are normalised with the origin bottom left, as Core Image's are.
        func point(_ normalised: CGPoint) -> CGPoint {
            CGPoint(x: extent.minX + normalised.x * extent.width, y: extent.minY + normalised.y * extent.height)
        }
        return Quad(
            topLeft: point(observation.topLeft),
            topRight: point(observation.topRight),
            bottomLeft: point(observation.bottomLeft),
            bottomRight: point(observation.bottomRight)
        )
    }

    static func straightened(_ image: CIImage, to quad: Quad) -> CIImage {
        let filter = CIFilter.perspectiveCorrection()
        filter.inputImage = image
        filter.topLeft = quad.topLeft
        filter.topRight = quad.topRight
        filter.bottomLeft = quad.bottomLeft
        filter.bottomRight = quad.bottomRight
        return filter.outputImage.map(atOrigin) ?? image
    }

    // Only ever applied to a detected sheet: on a photo that is not one, whitening the background
    // and crushing the midtones would ruin it.
    static func enhanced(_ image: CIImage) -> CIImage {
        let filter = CIFilter.documentEnhancer()
        filter.inputImage = image
        return filter.outputImage.map { atOrigin($0.cropped(to: image.extent)) } ?? image
    }

    static func scaledToFit(_ image: CIImage) -> CIImage {
        let longSide = max(image.extent.width, image.extent.height)
        guard longSide > maximumPixelLength else {
            return atOrigin(image)
        }
        let filter = CIFilter.lanczosScaleTransform()
        filter.inputImage = image
        filter.scale = Float(maximumPixelLength / longSide)
        filter.aspectRatio = 1
        return filter.outputImage.map(atOrigin) ?? image
    }

    // Filters leave fractional, offset extents behind; the JPEG is rendered from the extent, so a
    // stray half pixel would become a one pixel transparent — and in a JPEG, black — edge.
    // Rounded inwards, not with `integral`, which rounds outwards and keeps exactly that edge.
    private static func atOrigin(_ image: CIImage) -> CIImage {
        let minX = image.extent.minX.rounded(.up)
        let minY = image.extent.minY.rounded(.up)
        let extent = CGRect(
            x: minX,
            y: minY,
            width: image.extent.maxX.rounded(.down) - minX,
            height: image.extent.maxY.rounded(.down) - minY
        )
        return image
            .cropped(to: extent)
            .transformed(by: CGAffineTransform(translationX: -extent.minX, y: -extent.minY))
    }
}
