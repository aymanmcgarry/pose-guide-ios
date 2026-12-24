import CoreGraphics

/// Where the outline sits over the camera picture.
struct Placement: Equatable {
    var offset: CGSize = .zero
    var scale: CGFloat = 1
    var flipped = false

    static let scaleRange: ClosedRange<CGFloat> = 0.35...2.2

    mutating func setScale(_ value: CGFloat) {
        scale = min(max(value, Self.scaleRange.lowerBound), Self.scaleRange.upperBound)
    }
}

enum OutlineLayout {
    /// A standing person is about this tall in the pose files.
    static let standingHeight: CGFloat = 1180

    /// Poses share one real-world scale, so a person sitting on the floor starts smaller than one standing.
    static func startScale(pose: CGSize, in frame: CGSize, own: Bool, whole: Bool = false) -> CGFloat {
        guard pose.width > 0, pose.height > 0 else { return 1 }
        if whole { return min(frame.width / pose.width, frame.height / pose.height) }
        let fit = min(frame.width * 0.86 / pose.width, frame.height * 0.84 / pose.height)
        if own { return fit }
        return min(fit, frame.height * 0.84 / standingHeight * 1.12)
    }

    /// Moves the pose from its own coordinates to the camera frame, feet near the bottom.
    /// A `whole` pose is as big as the photo it came from, so it lands exactly where the person stood.
    static func transform(pose: CGSize, in frame: CGSize, placement: Placement, own: Bool, whole: Bool = false) -> CGAffineTransform {
        let s = startScale(pose: pose, in: frame, own: own, whole: whole)
        let height = pose.height * s
        let center = CGPoint(x: frame.width / 2 + placement.offset.width,
                             y: (whole ? frame.height / 2 : frame.height * 0.95 - height / 2) + placement.offset.height)
        let k = s * placement.scale
        return CGAffineTransform(translationX: center.x, y: center.y)
            .scaledBy(x: placement.flipped ? -k : k, y: k)
            .translatedBy(x: -pose.width / 2, y: -pose.height / 2)
    }

    /// Keeps the outline from being dragged out of sight.
    static func clamp(_ offset: CGSize, in frame: CGSize) -> CGSize {
        CGSize(width: min(max(offset.width, -frame.width * 0.6), frame.width * 0.6),
               height: min(max(offset.height, -frame.height * 0.75), frame.height * 0.6))
    }
}
