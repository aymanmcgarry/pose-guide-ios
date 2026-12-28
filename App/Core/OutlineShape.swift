import SwiftUI

enum OutlineError: LocalizedError {
    case unreadable, nobody
    var errorDescription: String? {
        switch self {
        case .unreadable: String(localized: "That photo could not be opened. Try another one.")
        case .nobody: String(localized: "No person was found. Try a photo that shows the whole body.")
        }
    }
}

/// From the edge of a person to a pose. The part of `OutlineMaker` that needs no camera and no picture tools.
extension OutlineMaker {
    struct Result {
        let photo: UIImage
        /// In the photo's own pixels.
        let path: Path
    }

    /// Follows the edge of a white-on-black mask.
    static func trace(_ tracer: ContourTracer, size: CGSize) throws -> Path {
        let loops = tracer.loops()
        let whole = CGFloat(tracer.width * tracer.height)
        guard let largest = loops.first, largest.area > whole * 0.015, isBody(largest) else { throw OutlineError.nobody }
        let scale = CGAffineTransform(scaleX: size.width / CGFloat(tracer.width), y: size.height / CGFloat(tracer.height))
            .translatedBy(x: 0.5, y: 0.5)
        var path = Path()
        // Everyone who is big enough, plus the gaps between arms and bodies, which help people match the pose.
        for loop in loops where loop.area > max(whole * 0.01, largest.area * 0.25) || loop.area < -whole * 0.0012 {
            path.addPath(smooth(ContourTracer.calm(loop.points, step: 4)).applying(scale))
        }
        return path
    }

    /// In a photo of flowers or a room Apple's person finder can mark a thin strip along the edge. No body is that thin:
    /// of our 160 poses an arabesque fills the least of the box around it, 16 percent.
    static func isBody(_ loop: ContourTracer.Loop) -> Bool {
        let x = loop.points.map(\.x), y = loop.points.map(\.y)
        guard let left = x.min(), let right = x.max(), let top = y.min(), let bottom = y.max() else { return false }
        let w = right - left, h = bottom - top
        return loop.area > w * h * 0.1 && min(w, h) > max(w, h) * 0.1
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
