@_exported import Foundation

/// Apple's own arithmetic, which Foundation on Linux does not have.
public struct CGAffineTransform: Equatable, Sendable {
    public var a: CGFloat = 1, b: CGFloat = 0, c: CGFloat = 0, d: CGFloat = 1, tx: CGFloat = 0, ty: CGFloat = 0
    public init() {}
    public init(translationX x: CGFloat, y: CGFloat) { tx = x; ty = y }
    public init(scaleX x: CGFloat, y: CGFloat) { a = x; d = y }
    /// First `t`, then this one.
    func after(_ t: CGAffineTransform) -> CGAffineTransform {
        var r = CGAffineTransform()
        r.a = t.a * a + t.b * c; r.b = t.a * b + t.b * d
        r.c = t.c * a + t.d * c; r.d = t.c * b + t.d * d
        r.tx = t.tx * a + t.ty * c + tx; r.ty = t.tx * b + t.ty * d + ty
        return r
    }
    public func scaledBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { after(.init(scaleX: x, y: y)) }
    public func translatedBy(x: CGFloat, y: CGFloat) -> CGAffineTransform { after(.init(translationX: x, y: y)) }
}
extension CGPoint {
    public func applying(_ t: CGAffineTransform) -> CGPoint { CGPoint(x: x * t.a + y * t.c + t.tx, y: x * t.b + y * t.d + t.ty) }
}
extension CGRect {
    public func applying(_ t: CGAffineTransform) -> CGRect {
        let p = [CGPoint(x: minX, y: minY), CGPoint(x: maxX, y: minY), CGPoint(x: minX, y: maxY), CGPoint(x: maxX, y: maxY)].map { $0.applying(t) }
        let x = p.map(\.x), y = p.map(\.y)
        return CGRect(x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!)
    }
}
extension URL {
    /// A folder of its own for each test run.
    public static let applicationSupportDirectory = temporaryDirectory.appending(path: "Support")
    public static let temporaryDirectory = FileManager.default.temporaryDirectory.appending(path: "pose-" + UUID().uuidString)
}
