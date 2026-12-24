import CoreGraphics

/// Follows the edges of a gray picture where it passes half brightness.
struct ContourTracer {
    let pixels: [UInt8]
    let width: Int
    let height: Int

    struct Loop {
        var points: [CGPoint]
        /// Positive around white areas, negative around holes. In pixels.
        var area: CGFloat
    }

    // The picture is treated as if it had a black border, so every loop closes.
    private func value(_ x: Int, _ y: Int) -> CGFloat {
        guard x >= 0, y >= 0, x < width, y < height else { return 0 }
        return CGFloat(pixels[y * width + x])
    }

    func loops() -> [Loop] {
        let w = width + 2
        var next: [Int: Int] = [:]
        var place: [Int: CGPoint] = [:]
        let half: CGFloat = 127.5

        for y in -1..<height {
            for x in -1..<width {
                let corners = [(x, y), (x + 1, y), (x + 1, y + 1), (x, y + 1)]
                let v = corners.map { value($0.0, $0.1) }
                let inside = v.map { $0 > half }
                if inside.allSatisfy({ $0 == inside[0] }) { continue }
                let base = (y + 1) * w + x + 1
                // Each side of the cell has one number that its neighbor also uses.
                let ids = [base * 2, (base + 1) * 2 + 1, (base + w) * 2, base * 2 + 1]
                for i in 0..<4 where !inside[i] && inside[(i + 1) % 4] {
                    var j = (i + 1) % 4
                    while inside[(j + 1) % 4] { j = (j + 1) % 4 }
                    next[ids[i]] = ids[j]
                    for k in [i, j] {
                        let a = corners[k], b = corners[(k + 1) % 4]
                        let t = (half - v[k]) / (v[(k + 1) % 4] - v[k])
                        place[ids[k]] = CGPoint(x: CGFloat(a.0) + CGFloat(b.0 - a.0) * t, y: CGFloat(a.1) + CGFloat(b.1 - a.1) * t)
                    }
                }
            }
        }

        var out: [Loop] = []
        while let start = next.keys.first {
            var points: [CGPoint] = []
            var at = start
            while let to = next.removeValue(forKey: at) {
                if let p = place[at] { points.append(p) }
                at = to
            }
            out.append(Loop(points: points, area: Self.area(points)))
        }
        // Make white areas positive whichever way round they were followed.
        guard let biggest = out.max(by: { abs($0.area) < abs($1.area) }) else { return [] }
        if biggest.area < 0 { for i in out.indices { out[i].area = -out[i].area } }
        return out.sorted { $0.area > $1.area }
    }

    static func area(_ p: [CGPoint]) -> CGFloat {
        guard p.count > 2 else { return 0 }
        var sum: CGFloat = 0
        for i in p.indices {
            let a = p[i], b = p[(i + 1) % p.count]
            sum += a.x * b.y - b.x * a.y
        }
        return sum / 2
    }

    /// Takes the stair steps out, then keeps every few points.
    static func calm(_ p: [CGPoint], step: Int) -> [CGPoint] {
        let n = p.count
        guard n > step * 4 else { return p }
        var q = p
        for _ in 0..<2 {
            let r = q
            for i in 0..<n {
                var x: CGFloat = 0, y: CGFloat = 0
                for d in -2...2 {
                    let s = r[(i + d + n) % n]
                    x += s.x; y += s.y
                }
                q[i] = CGPoint(x: x / 5, y: y / 5)
            }
        }
        return stride(from: 0, to: n - step / 2, by: step).map { q[$0] }
    }
}
