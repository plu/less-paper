import CoreImage
import CoreImage.CIFilterBuiltins
import Foundation
import ImageIO

// A picked photo made into a PDF page: the whole photo, upright, at no more than 300 dpi, and held
// as a compact JPEG.
struct PhotoPage: Equatable {
    let jpeg: Data
    let pixelSize: CGSize

    // An A4 page's long side, so a page displays and prints at paper size rather than at one point
    // per pixel — which made a 4000 pixel photo a page well over a metre wide.
    var pointSize: CGSize {
        let scale = 842 / max(pixelSize.width, pixelSize.height)
        return CGSize(width: (pixelSize.width * scale).rounded(), height: (pixelSize.height * scale).rounded())
    }

    // An A4 page at 300 dpi, the resolution flatbed scanners default to and the one Tesseract, which
    // paperless OCRs with, is tuned for. Only ever a cap: a photo with less detail than that keeps
    // its own resolution, since enlarging it would add bytes and nothing to read.
    static let maximumPixelLength: CGFloat = 3508

    static let compressionQuality: CGFloat = 0.7

    init(jpeg: Data, pixelSize: CGSize) {
        self.jpeg = jpeg
        self.pixelSize = pixelSize
    }

    init?(contentsOf url: URL) {
        // Orientation applied on load: a camera photo is stored sideways with an EXIF orientation.
        guard let photo = CIImage(contentsOf: url, options: [.applyOrientationProperty: true]) else {
            return nil
        }
        let image = Self.scaledToFit(photo)
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let jpeg = CIContext().jpegRepresentation(
                  of: image,
                  colorSpace: colorSpace,
                  options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: Self.compressionQuality]
              )
        else {
            return nil
        }
        self.init(jpeg: jpeg, pixelSize: image.extent.size)
    }
}

private extension PhotoPage {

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

    // Scaling leaves a fractional extent behind; the JPEG is rendered from the extent, so a stray
    // half pixel would become a one pixel transparent — and in a JPEG, black — edge. Rounded
    // inwards, not with `integral`, which rounds outwards and keeps exactly that edge.
    static func atOrigin(_ image: CIImage) -> CIImage {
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
