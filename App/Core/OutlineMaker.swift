import CoreImage
import ImageIO
import SwiftUI
import UIKit
import Vision

enum OutlineError: LocalizedError {
    case unreadable, nobody
    var errorDescription: String? {
        switch self {
        case .unreadable: "That photo could not be opened. Try another one."
        case .nobody: "No person was found. Try a photo that shows the whole body."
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
        #if targetEnvironment(simulator)
        request.usesCPUOnly = true
        #endif
        try VNImageRequestHandler(cgImage: image).perform([request])
        guard let buffer = request.results?.first?.pixelBuffer else { throw OutlineError.nobody }
        return CIImage(cvPixelBuffer: buffer)
    }

    /// Follows the edge of a white-on-black mask.
    static func trace(_ mask: CIImage, size: CGSize) throws -> Path {
        let blurred = mask.clampedToExtent().applyingGaussianBlur(sigma: 3).cropped(to: mask.extent)
        let request = VNDetectContoursRequest()
        request.detectsDarkOnLight = false
        request.contrastAdjustment = 1
        request.maximumImageDimension = 1024
        try VNImageRequestHandler(ciImage: blurred).perform([request])
        guard let found = request.results?.first else { throw OutlineError.nobody }

        func area(_ c: VNContour) -> Double {
            var value = 0.0
            try? VNGeometryUtils.calculateArea(&value, for: c, orientedArea: false)
            return value
        }
        let people = found.topLevelContours.map { ($0, area($0)) }.sorted { $0.1 > $1.1 }
        guard let largest = people.first, largest.1 > 0.015 else { throw OutlineError.nobody }

        var path = Path()
        for (contour, size_) in people where size_ > max(0.01, largest.1 * 0.25) {
            add(contour, to: &path, size: size)
            // The gap between an arm and the body helps people match the pose.
            for hole in contour.childContours where area(hole) > 0.002 { add(hole, to: &path, size: size) }
        }
        return path
    }

    private static func add(_ contour: VNContour, to path: inout Path, size: CGSize) {
        let simple = (try? contour.polygonApproximation(epsilon: 0.0025)) ?? contour
        let points = simple.normalizedPoints.map {
            CGPoint(x: CGFloat($0.x) * size.width, y: (1 - CGFloat($0.y)) * size.height)
        }
        path.addPath(smooth(points))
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

    /// Saved outlines start at zero and are about as tall as the built-in ones.
    static func pose(from result: Result, number: Int) -> Pose {
        let box = result.path.boundingRect
        let k = OutlineLayout.standingHeight / max(box.height, 1)
        let moved = result.path.applying(CGAffineTransform(scaleX: k, y: k).translatedBy(x: -box.minX, y: -box.minY))
        return Pose(id: "own-" + UUID().uuidString, title: "My outline \(number)", group: nil, free: false,
                    w: box.width * k, h: box.height * k, outline: SVGPath.write(moved))
    }
}
