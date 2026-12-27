import CoreImage
import ImageIO
import SwiftUI
import UIKit
import Vision

/// Turns a photo into an outline. Everything happens on the phone.
enum OutlineMaker {
    static func make(from data: Data) async throws -> Result {
        #if targetEnvironment(simulator)
        if let drawn = await SampleScene.found() { return drawn }
        #endif
        return try await Task.detached(priority: .userInitiated) {
            guard let photo = downsample(data, to: 1600), let cg = photo.cgImage else { throw OutlineError.unreadable }
            let mask = try personMask(cg)
            let path = try trace(mask, size: CGSize(width: cg.width, height: cg.height))
            return Result(photo: photo, path: path)
        }.value
    }

    /// Reads the photo small and the right way up.
    static func downsample(_ data: Data, to side: CGFloat) -> UIImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary).map(UIImage.init(cgImage:))
    }

    static func personMask(_ image: CGImage) throws -> CIImage {
        let request = VNGeneratePersonSegmentationRequest()
        request.qualityLevel = .accurate
        request.outputPixelFormat = kCVPixelFormatType_OneComponent8
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let buffer = request.results?.first?.pixelBuffer else { throw OutlineError.nobody }
        return CIImage(cvPixelBuffer: buffer)
    }

    /// Follows the edge of a white-on-black mask.
    static func trace(_ mask: CIImage, size: CGSize) throws -> Path { try trace(gray(mask), size: size) }

    /// Reads a white-on-black mask as gray pixels, at most `side` long, softened a little.
    static func gray(_ mask: CIImage, side: CGFloat = 640) -> ContourTracer {
        let k = min(1, side / max(mask.extent.width, mask.extent.height))
        let small = mask.transformed(by: CGAffineTransform(translationX: -mask.extent.minX, y: -mask.extent.minY))
            .transformed(by: CGAffineTransform(scaleX: k, y: k))
        let w = max(1, Int(mask.extent.width * k)), h = max(1, Int(mask.extent.height * k))
        let box = CGRect(x: 0, y: 0, width: w, height: h)
        let soft = small.clampedToExtent().applyingGaussianBlur(sigma: 1.5).cropped(to: box)
        var pixels = [UInt8](repeating: 0, count: w * h)
        CIContext(options: [.workingColorSpace: NSNull()])
            .render(soft, toBitmap: &pixels, rowBytes: w, bounds: box, format: .R8, colorSpace: nil)
        return ContourTracer(pixels: pixels, width: w, height: h)
    }
}
