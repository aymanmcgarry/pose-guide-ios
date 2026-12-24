import SwiftUI

/// The colors of one card in the pose list.
struct Outfit {
    let card: Color, title: Color, skin: Color, top: Color, bottom: Color, top2: Color, bottom2: Color, shoes: Color, hair: Color

    static let all: [Outfit] = [
        Outfit(card: .cobalt, title: .white, skin: Color(hex: 0xF2C3A2), top: .vermilion, bottom: .white, top2: .gold, bottom2: .navy, shoes: .white, hair: Color(hex: 0x2A1712)),
        Outfit(card: .emerald, title: .white, skin: Color(hex: 0x8A4B2F), top: .lilac, bottom: .white, top2: .gold, bottom2: .navy, shoes: .white, hair: Color(hex: 0x140C0C)),
        Outfit(card: .blush, title: .navy, skin: Color(hex: 0xB9744C), top: .burgundy, bottom: .burgundy, top2: .cobalt, bottom2: .navy, shoes: .navy, hair: Color(hex: 0x3A2018)),
        Outfit(card: .gold, title: .navy, skin: Color(hex: 0x5B2F21), top: .navy, bottom: .cobalt, top2: .white, bottom2: .burgundy, shoes: .navy, hair: Color(hex: 0x0F0A0B)),
        Outfit(card: .burgundy, title: .white, skin: Color(hex: 0xE3A982), top: .vermilion, bottom: .lilac, top2: .white, bottom2: .cobalt, shoes: .white, hair: Color(hex: 0x1C0A0A)),
        Outfit(card: .lilac, title: .navy, skin: Color(hex: 0x8A4B2F), top: .cobalt, bottom: .navy, top2: .vermilion, bottom2: .white, shoes: .navy, hair: Color(hex: 0x140C0C)),
        Outfit(card: .vermilion, title: .navy, skin: Color(hex: 0x5B2F21), top: .white, bottom: .navy, top2: .lilac, bottom2: .cobalt, shoes: .navy, hair: Color(hex: 0x0F0A0B)),
    ]
    static func at(_ i: Int) -> Outfit { all[((i % all.count) + all.count) % all.count] }
}

/// A dressed, faceless figure for a built-in pose, or a solid shape for the user's own outline.
struct Figure: View {
    let pose: Pose
    let outfit: Outfit

    var body: some View {
        Canvas { context, size in
            let k = min(size.width / pose.w, size.height / pose.h)
            context.translateBy(x: (size.width - pose.w * k) / 2, y: (size.height - pose.h * k) / 2)
            context.scaleBy(x: k, y: k)
            let parts: [(String?, Color)] = pose.isOwn ? [(pose.outline, outfit.top)] : [
                (pose.outline, outfit.skin), (pose.top, outfit.top), (pose.bottom, outfit.bottom),
                (pose.top2, outfit.top2), (pose.bottom2, outfit.bottom2), (pose.shoes, outfit.shoes), (pose.hair, outfit.hair),
            ]
            for case let (text?, color) in parts {
                context.fill(PathCache.shared.path(text), with: .color(color), style: FillStyle(eoFill: true))
            }
        }
        .aspectRatio(pose.w / pose.h, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// The outline drawn over the camera.
struct OutlineView: View {
    let pose: Pose
    let placement: Placement
    let color: LineColor
    let thick: Bool

    var body: some View {
        Canvas { context, size in
            let move = OutlineLayout.transform(pose: pose.size, in: size, placement: placement, own: pose.isOwn, whole: pose.isSwap)
            let path = PathCache.shared.line(pose.outline).applying(move)
            let width: CGFloat = thick ? 6.5 : 3.5
            context.stroke(path, with: .color(color.edge), style: StrokeStyle(lineWidth: width + 5, lineCap: .round, lineJoin: .round))
            context.stroke(path, with: .color(color.color), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// One flat shape, as large as its frame allows, standing on the bottom edge.
struct SVGShape: Shape {
    let text: String
    let size: CGSize
    func path(in rect: CGRect) -> Path {
        let k = min(rect.width / size.width, rect.height / size.height)
        return SVGPath.parse(text).applying(CGAffineTransform(translationX: rect.midX - size.width * k / 2, y: rect.maxY - size.height * k).scaledBy(x: k, y: k))
    }
}
