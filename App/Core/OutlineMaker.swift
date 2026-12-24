import CoreImage
import ImageIO
import SwiftUI
import UIKit
import Vision

enum OutlineError: LocalizedError {
    case unreadable, nobody
    var errorDescription: String? {
        switch self {
        case .unreadable: String(localized: "That photo could not be opened. Try another one.")
        case .nobody: String(localized: "No person was found. Try a photo that shows the whole body.")
        }
    }
}

/// Turns a photo into an outline. Everything happens on the phone.
enum OutlineMaker {
    struct Result {
        let photo: UIImage
        /// In the photo's own pixels.
        let path: Path
    }

    static func make(from data: Data) async throws -> Result {
        try await Task.detached(priority: .userInitiated) {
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

    /// Follows the edge of a white-on-black mask.
    static func trace(_ mask: CIImage, size: CGSize) throws -> Path {
        let tracer = gray(mask)
        let loops = tracer.loops()
        let whole = CGFloat(tracer.width * tracer.height)
        guard let largest = loops.first, largest.area > whole * 0.015 else { throw OutlineError.nobody }
        let scale = CGAffineTransform(scaleX: size.width / CGFloat(tracer.width), y: size.height / CGFloat(tracer.height))
            .translatedBy(x: 0.5, y: 0.5)
        var path = Path()
        // Everyone who is big enough, plus the gaps between arms and bodies, which help people match the pose.
        for loop in loops where loop.area > max(whole * 0.01, largest.area * 0.25) || loop.area < -whole * 0.0012 {
            path.addPath(smooth(ContourTracer.calm(loop.points, step: 4)).applying(scale))
        }
        return path
    }

    /// A closed curve through every point.
    static func smooth(_ p: [CGPoint]) -> Path {
        var path = Path()
        let n = p.count
        guard n > 3 else { return path }
        path.move(to: p[0])
        for i in 0..<n {
            let a = p[(i + n - 1) % n], b = p[i], c = p[(i + 1) % n], d = p[(i + 2) % n]
            path.addCurve(to: c,
                          control1: CGPoint(x: b.x + (c.x - a.x) / 6, y: b.y + (c.y - a.y) / 6),
                          control2: CGPoint(x: c.x - (d.x - b.x) / 6, y: c.y - (d.y - b.y) / 6))
        }
        path.closeSubpath()
        return path
    }

    /// The person in a photo, still in the same place in the picture.
    static func swapPose(from result: Result) -> Pose {
        Pose(id: "swap", title: "Your turn", group: nil, free: true,
             w: result.photo.size.width, h: result.photo.size.height, outline: SVGPath.write(result.path))
    }

    /// Saved outlines start at zero and are about as tall as the built-in ones.
    static func pose(from result: Result, number: Int) -> Pose {
        let box = result.path.boundingRect
        let k = OutlineLayout.standingHeight / max(box.height, 1)
        let moved = result.path.applying(CGAffineTransform(scaleX: k, y: k).translatedBy(x: -box.minX, y: -box.minY))
        return Pose(id: "own-" + UUID().uuidString, title: String(localized: "My outline \(number)"), group: nil, free: false,
                    w: box.width * k, h: box.height * k, outline: SVGPath.write(moved))
    }
}
