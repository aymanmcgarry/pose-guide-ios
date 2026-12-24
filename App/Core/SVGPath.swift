import SwiftUI

/// Reads and writes the small part of SVG path syntax our outlines use: absolute M, L, C and Z.
enum SVGPath {
    static func parse(_ text: String) -> Path {
        var path = Path()
        var numbers: [Double] = []
        var command: Character = "M"
        var token = ""

        func flushToken() {
            if let value = Double(token) { numbers.append(value) }
            token = ""
        }
        func point(_ i: Int) -> CGPoint { CGPoint(x: numbers[i], y: numbers[i + 1]) }
        func run() {
            flushToken()
            switch command {
            case "M" where numbers.count >= 2: path.move(to: point(0))
            case "L":
                for i in stride(from: 0, to: numbers.count - 1, by: 2) { path.addLine(to: point(i)) }
            case "C":
                for i in stride(from: 0, to: numbers.count - 5, by: 6) {
                    path.addCurve(to: point(i + 4), control1: point(i), control2: point(i + 2))
                }
            case "Z": path.closeSubpath()
            default: break
            }
            numbers.removeAll(keepingCapacity: true)
        }

        var started = false
        for ch in text {
            switch ch {
            case "M", "L", "C", "Z":
                if started { run() }
                command = ch
                started = true
            case " ", ",": flushToken()
            case "-":
                flushToken()
                token = "-"
            default: token.append(ch)
            }
        }
        if started { run() }
        return path
    }

    static func write(_ path: Path) -> String {
        func p(_ c: CGPoint) -> String { "\(Int(c.x.rounded())) \(Int(c.y.rounded()))" }
        var out = ""
        path.forEach { element in
            switch element {
            case .move(let to): out += "M" + p(to)
            case .line(let to): out += "L" + p(to)
            case .quadCurve(let to, let c): out += "C\(p(c)) \(p(c)) \(p(to))"
            case .curve(let to, let a, let b): out += "C\(p(a)) \(p(b)) \(p(to))"
            case .closeSubpath: out += "Z"
            }
        }
        return out
    }
}
