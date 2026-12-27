@_exported import CoreGraphics
@_exported import Foundation
@_exported import Observation

public struct Color: Equatable, Sendable {
    let name: String
    public static let vermilion = Color(name: "vermilion"), gold = Color(name: "gold"), cobalt = Color(name: "cobalt"), white = Color(name: "white"), navy = Color(name: "navy")
}

public enum ScenePhase { case background, inactive, active }

public final class UIImage: @unchecked Sendable {
    public let size: CGSize
    public init(size: CGSize = .zero) { self.size = size }
}

@MainActor public enum UIAccessibility {
    public enum Notification { case announcement }
    public static var said: [String] = []
    public static func post(notification: Notification, argument: Any?) { said.append("\(argument ?? "")") }
}

/// Texts come back in English, with their blanks filled in.
public struct EnglishText: ExpressibleByStringInterpolation, Sendable {
    let text: String
    public init(stringLiteral value: String) { text = value }
}
extension String {
    public init(localized: EnglishText) { self = localized.text }
    public var local: String { self }
}

public struct Path: Equatable, Sendable {
    public enum Element: Equatable, Sendable {
        case move(to: CGPoint), line(to: CGPoint), quadCurve(to: CGPoint, control: CGPoint)
        case curve(to: CGPoint, control1: CGPoint, control2: CGPoint), closeSubpath
    }
    public var elements: [Element] = []
    public init() {}
    public init(_ r: CGRect) {
        move(to: CGPoint(x: r.minX, y: r.minY)); addLine(to: CGPoint(x: r.maxX, y: r.minY))
        addLine(to: CGPoint(x: r.maxX, y: r.maxY)); addLine(to: CGPoint(x: r.minX, y: r.maxY)); closeSubpath()
    }
    public mutating func move(to p: CGPoint) { elements.append(.move(to: p)) }
    public mutating func addLine(to p: CGPoint) { elements.append(.line(to: p)) }
    public mutating func addQuadCurve(to p: CGPoint, control: CGPoint) { elements.append(.quadCurve(to: p, control: control)) }
    public mutating func addCurve(to p: CGPoint, control1: CGPoint, control2: CGPoint) { elements.append(.curve(to: p, control1: control1, control2: control2)) }
    public mutating func closeSubpath() { elements.append(.closeSubpath) }
    public mutating func addPath(_ other: Path) { elements += other.elements }
    public func forEach(_ body: (Element) -> Void) { elements.forEach(body) }

    public func applying(_ t: CGAffineTransform) -> Path {
        var out = Path()
        out.elements = elements.map {
            switch $0 {
            case .move(let p): .move(to: p.applying(t))
            case .line(let p): .line(to: p.applying(t))
            case .quadCurve(let p, let c): .quadCurve(to: p.applying(t), control: c.applying(t))
            case .curve(let p, let a, let b): .curve(to: p.applying(t), control1: a.applying(t), control2: b.applying(t))
            case .closeSubpath: .closeSubpath
            }
        }
        return out
    }

    /// The path as short straight lines, one list for each loop.
    public var loops: [[CGPoint]] {
        var out: [[CGPoint]] = []
        for e in elements {
            switch e {
            case .move(let p): out.append([p])
            case .line(let p), .quadCurve(let p, _): out[out.count - 1].append(p)
            case .curve(let p, let a, let b):
                let from = out.last!.last!
                for i in 1...16 {
                    let t = CGFloat(i) / 16, u = 1 - t
                    let w = [u * u * u, 3 * u * u * t, 3 * u * t * t, t * t * t]
                    out[out.count - 1].append(CGPoint(x: w[0] * from.x + w[1] * a.x + w[2] * b.x + w[3] * p.x, y: w[0] * from.y + w[1] * a.y + w[2] * b.y + w[3] * p.y))
                }
            case .closeSubpath: break
            }
        }
        return out
    }
    public var boundingRect: CGRect {
        let p = loops.flatMap { $0 }
        guard let x = p.map(\.x).min(), let y = p.map(\.y).min() else { return .null }
        return CGRect(x: x, y: y, width: p.map(\.x).max()! - x, height: p.map(\.y).max()! - y)
    }
    public func contains(_ q: CGPoint) -> Bool {
        var turns = 0
        for loop in loops {
            for i in loop.indices {
                let a = loop[i], b = loop[(i + 1) % loop.count]
                if (a.y > q.y) != (b.y > q.y), q.x < (b.x - a.x) * (q.y - a.y) / (b.y - a.y) + a.x { turns += b.y > a.y ? 1 : -1 }
            }
        }
        return turns != 0
    }
    public struct Core { public let currentPoint: CGPoint }
    /// After closing a loop, the pen is back at its start.
    public var cgPath: Core { Core(currentPoint: elements.last == .closeSubpath ? loops.last?.first ?? .zero : loops.last?.last ?? .zero) }
}
