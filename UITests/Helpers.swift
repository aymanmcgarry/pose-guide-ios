import XCTest

enum Walk {
    static let folder = URL(fileURLWithPath: "/tmp/pose-walk")
    static var purchases: Bool { ProcessInfo.processInfo.environment["NO_PURCHASES"] != "1" }
    static let samples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Tests/Samples").path

    static func picture(_ name: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.8)?.write(to: folder.appendingPathComponent(name + ".jpg"))
    }

    static func write(_ name: String, _ text: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? text.write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
    }

    @MainActor static func app(fresh: Bool = false, _ more: [String] = [], updated: Bool = false, rating: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (fresh ? ["-fresh", "YES"] : []) + (rating ? [] : ["-askedRating", "YES"]) + more
        app.launchEnvironment["SAMPLES"] = samples
        if updated { app.launchEnvironment["NEXT_POSES"] = URL(fileURLWithPath: samples + "/../../next-poses").standardized.path }
        return app
    }
}

extension XCUIApplication {
    /// After the first photo: our own step, then Apple's question.
    @MainActor func answerPhotoQuestion(allow: Bool) {
        guard buttons["Continue"].waitForExistence(timeout: 12) else { return }
        Walk.picture("before-saving")
        buttons["Continue"].tap()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: 12) { ask.buttons.element(boundBy: allow ? ask.buttons.count - 1 : 0).tap() }
    }

    /// The list builds its cards as they come into view, so a card may need some scrolling.
    @MainActor func scroll(to name: String) -> XCUIElement {
        let card = buttons[name].firstMatch
        for _ in 0..<12 where !(card.exists && card.isHittable) { swipeUp(velocity: .slow) }
        return card
    }
    /// The button that can really be tapped, when a screen behind has one with the same name.
    @MainActor func top(_ name: String) throws -> XCUIElement {
        try XCTUnwrap(buttons.matching(identifier: name).allElementsBoundByIndex.last { $0.isHittable }, name)
    }
}

struct Pixel: CustomStringConvertible {
    let r: Int, g: Int, b: Int
    var isWhite: Bool { min(r, g, b) > 235 }
    /// Our dark blue, the color of ink and borders.
    var isNavy: Bool { max(r, g) < 45 && b < 90 }
    var description: String { "\(r) \(g) \(b)" }
}

/// One look at an element, for counting colors in it.
struct Look {
    let width: Int, height: Int, scale: CGFloat
    private var bytes: [UInt8]

    @MainActor init(_ element: XCUIElement) {
        let image = element.screenshot().image, cg = image.cgImage!
        width = cg.width; height = cg.height; scale = CGFloat(cg.width) / image.size.width
        bytes = [UInt8](repeating: 0, count: width * height * 4)
        CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
    }

    /// How much of a place in the element has this kind of color, from 0 to 1.
    func share(_ place: CGRect, _ fits: (Pixel) -> Bool) -> Double {
        var hits = 0, all = 0
        for y in stride(from: Int(place.minY * scale), to: min(Int(place.maxY * scale), height), by: 2) {
            for x in stride(from: Int(place.minX * scale), to: min(Int(place.maxX * scale), width), by: 2) {
                let i = (y * width + x) * 4
                all += 1
                if fits(Pixel(r: Int(bytes[i]), g: Int(bytes[i + 1]), b: Int(bytes[i + 2]))) { hits += 1 }
            }
        }
        return all == 0 ? 0 : Double(hits) / Double(all)
    }

    /// One color and nothing drawn on it.
    func isPlain(_ place: CGRect) -> Bool {
        var first: Pixel?
        return share(place) { p in
            let q = first ?? p
            first = q
            return abs(p.r - q.r) + abs(p.g - q.g) + abs(p.b - q.b) < 24
        } > 0.99
    }
}

extension XCUIElement {
    /// The color at a place in the element, in points. Below zero counts from the right or the bottom.
    @MainActor func pixel(_ x: CGFloat, _ y: CGFloat) -> Pixel {
        let image = screenshot().image, box = image.size
        let at = CGPoint(x: x < 0 ? box.width + x : x, y: y < 0 ? box.height + y : y)
        var out: [UInt8] = [0, 0, 0, 0]
        guard let cg = image.cgImage, let context = CGContext(data: &out, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return Pixel(r: -1, g: -1, b: -1) }
        let k = CGFloat(cg.width) / box.width
        context.draw(cg, in: CGRect(x: -at.x * k, y: at.y * k - CGFloat(cg.height) + 1, width: CGFloat(cg.width), height: CGFloat(cg.height)))
        return Pixel(r: Int(out[0]), g: Int(out[1]), b: Int(out[2]))
    }
}
