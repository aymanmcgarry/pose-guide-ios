import SwiftUI
import XCTest
@testable import PoseStencil

/// Files, poses and the arithmetic of the outline.
@MainActor final class FileTests: XCTestCase {
    private func poses(_ count: Int) -> [Pose] {
        (0..<count).map { Pose(id: "own-\($0)", title: "My \"outline\" {\($0)}", group: nil, free: false, w: 300, h: 1180, outline: "M0 0L1 \($0)Z") }
    }

    func testOutlinesAreKept() async throws {
        let phone = Phone(), file = phone.outlines
        XCTAssertEqual(file.load(), [])
        try file.save(poses(3))
        XCTAssertEqual(file.load().map(\.title), poses(3).map(\.title))
        XCTAssertEqual(file.load().map(\.outline), poses(3).map(\.outline))
        let text = try String(contentsOf: file.file, encoding: .utf8)
        XCTAssertTrue(text.contains("\"version\":1"))
        XCTAssertTrue(text.hasPrefix("{\"outlines\":[{\"free\":false,\"h\":1180"), "The same order every time")
        // The plain list from before the first release.
        try JSONEncoder().encode(poses(2)).write(to: file.file)
        XCTAssertEqual(file.load().map(\.id), ["own-0", "own-1"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.file.path + ".damaged"))
    }

    func testADamagedFileKeepsWhatStillReads() async throws {
        let phone = Phone(), file = phone.outlines
        try file.save(poses(5))
        let whole = try Data(contentsOf: file.file)
        let cut = whole.prefix(whole.count - 40)
        try cut.write(to: file.file)
        XCTAssertEqual(file.load().map(\.id), ["own-0", "own-1", "own-2", "own-3"])
        XCTAssertEqual(try Data(contentsOf: file.file.appendingPathExtension("damaged")), cut)
        let broken = String(decoding: whole, as: UTF8.self).replacingOccurrences(of: "\"own-1\"", with: "17")
        try Data(broken.utf8).write(to: file.file)
        XCTAssertEqual(file.load().map(\.id), ["own-0", "own-2", "own-3", "own-4"])
        // Names with quotes, brackets and slashes in them, the way a person may type them.
        XCTAssertEqual(OwnOutlines().file.lastPathComponent, "outlines.json")
        let odd = ["a } b", "a { b", "a \" } b", "a \\", "\\\" {", "plain"].map { Pose(id: $0, title: $0, group: nil, free: false, w: 1, h: 1, outline: "") }
        try file.save(odd)
        let half = try Data(contentsOf: file.file)
        try half.dropLast(2).write(to: file.file)
        XCTAssertEqual(file.load().map(\.title), odd.map(\.title))
        for text in ["", "null", "}{", "[{\"id\":", "{}", "\u{0}\u{1}", "\"\\", "}}}"] {
            try Data(text.utf8).write(to: file.file)
            XCTAssertEqual(file.load(), [], text)
        }
    }

    func testTheWaitingPhoto() async throws {
        XCTAssertEqual(WaitingPhoto().folder.lastPathComponent, "Waiting")
        let phone = Phone(), place = phone.waiting, jpeg = Data([0xFF, 0xD8, 1, 2]), heic = Data([1, 2, 3])
        XCTAssertNil(place.find())
        var file = try XCTUnwrap(place.keep(heic))
        XCTAssertEqual(file.lastPathComponent, "Photo.heic")
        XCTAssertEqual(place.find()?.data, heic)
        file = try XCTUnwrap(place.keep(jpeg))
        XCTAssertEqual(file.lastPathComponent, "Photo.jpg")
        XCTAssertEqual(place.find()?.data, jpeg, "Only the last one waits")
        XCTAssertEqual(place.find()?.file, file)
        let moved = place.release(file)
        XCTAssertNotEqual(moved, file)
        XCTAssertEqual(moved.lastPathComponent, "Photo.jpg", "The name others see when it is shared")
        XCTAssertEqual(try Data(contentsOf: moved), jpeg)
        XCTAssertNil(place.find())
        // The next photo with the same name takes its place there.
        file = try XCTUnwrap(place.keep(Data([0xFF, 0xD8, 9])))
        XCTAssertEqual(try Data(contentsOf: place.release(file)), Data([0xFF, 0xD8, 9]))
        let gone = place.folder.appending(path: "gone.jpg")
        XCTAssertEqual(place.release(gone), gone)
        _ = place.keep(heic)
        place.drop()
        XCTAssertNil(place.find())
        XCTAssertNil(WaitingPhoto(folder: URL(filePath: "/dev/null/x")).keep(jpeg))
    }

    func testSentOutline() async {
        let pose = Pose(id: "own-1", title: "My outline 1", group: nil, free: false, w: 299.2, h: 1179.5, outline: "M0 0L1 1Z")
        let file = OutlineFile(pose: pose)
        XCTAssertEqual(file.id, "own-1")
        XCTAssertEqual(file.svg, "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"-12 -12 324 1204\" width=\"324\" height=\"1204\">"
            + "<path d=\"M0 0L1 1Z\" fill=\"none\" stroke=\"black\" stroke-width=\"10\" stroke-linejoin=\"round\"/></svg>")
    }

    // MARK: Poses

    func testPoses() async throws {
        let all = PoseCatalog.shared
        XCTAssertEqual(all.first.count, 100)
        XCTAssertEqual(all.sets.count, 0)
        XCTAssertEqual(all.poses.prefix(10).filter(\.free).count, 10)
        let set = try JSONDecoder().decode(PoseSet.self, from: Data(#"{"theme":"Beach","poses":[]}"#.utf8))
        XCTAssertEqual(set.id, "Beach")
        let more = PoseCatalog(first: all.first, sets: [PoseSet(theme: "A", poses: poses(2)), PoseSet(theme: "B", poses: poses(3))])
        XCTAssertEqual(more.poses.count, 105)
        XCTAssertEqual(more.poses[100...].map(\.id), ["own-0", "own-1", "own-0", "own-1", "own-2"], "Set after set")
        XCTAssertEqual(PoseGroup.allCases.map(\.title), ["Standing", "Sitting", "Moving", "Two"])
        XCTAssertEqual(PoseGroup.allCases.map(\.id), ["standing", "sitting", "moving", "two"])
        XCTAssertEqual(Tip.allCases.map(\.text) + PoseGroup.allCases.map(\.photographer), [
            "Put your weight on one leg.",
            "Drop your shoulders.",
            "Leave a gap between arm and body.",
            "Keep your fingers loose.",
            "Lift your chin a little.",
            "Look past the camera.",
            "Look into the camera.",
            "Cross one ankle in front of the other.",
            "Move slowly and keep moving.",
            "Do it three or four times.",
            "Stretch as tall as you can.",
            "Bend the front knee a little.",
            "Sit near the front of the seat.",
            "Keep your back straight.",
            "Lean forward a little.",
            "Turn your head over your shoulder.",
            "Touch lightly, without pressing.",
            "Breathe out just before the photo.",
            "Say something silly and laugh.",
            "Stand closer than feels normal.",
            "Look at each other.",
            "Count to three and go together.",
            "Take a long, slow step.",
            "Look down and smile.",
            "Hold still for a moment.",
            "Hold the phone at waist height and keep the feet in the picture.",
            "Crouch down until the phone is level with their chest.",
            "Keep the phone still and take several photos.",
            "Step back until both of them fit, feet included.",
        ])
        let hip = all.first[0]
        XCTAssertFalse(hip.isOwn || hip.isSwap)
        XCTAssertEqual(hip.size, CGSize(width: hip.w, height: hip.h))
        XCTAssertTrue(poses(1)[0].isOwn && !poses(1)[0].isSwap)
        XCTAssertEqual(Set([hip, hip, all.first[1]]).count, 2)
        for pose in all.first { XCTAssertEqual(pose.tips?.count, 2) }
    }

    /// The first update brings `added.json`. Its poses come after the first hundred, the latest theme last.
    func testPosesAfterAnUpdate() async throws {
        let folder = Phone().folder.appending(path: "app")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(poses(2)).write(to: folder.appending(path: "poses.json"))
        XCTAssertEqual(PoseCatalog.inside(Bundle(folder: folder)).poses, poses(2))
        try Data(#"[{"theme":"City walk","poses":[]},{"theme":"By the sea","poses":[]}]"#.utf8).write(to: folder.appending(path: "added.json"))
        XCTAssertEqual(PoseCatalog.inside(Bundle(folder: folder)).sets.map(\.theme), ["City walk", "By the sea"])
        XCTAssertEqual(PoseCatalog.inside(Bundle(folder: folder)).first, poses(2))
        try? FileManager.default.removeItem(at: folder.deletingLastPathComponent())
    }

    func testPathText() async {
        XCTAssertEqual(SVGPath.write(SVGPath.parse("M0 0C1 1 2 2 3 3 4 4 5 5 6 6Z")), "M0 0C1 1 2 2 3 3C4 4 5 5 6 6Z", "One letter for two curves")
        for text in ["M10 20C30 -40 50 60 70 80L5 6Z", "M0 0L1 1L2 2Z", "M0 0C1 1 2 2 3 3C4 4 5 5 6 6ZM7 7L8 8Z"] { XCTAssertEqual(SVGPath.write(SVGPath.parse(text)), text) }
        XCTAssertEqual(SVGPath.write(SVGPath.parse("M1.4,1.6 L2-3 4 5Z")), "M1 2L2 -3L4 5Z")
        for text in ["", "Z", "M1", "L", "M1 2L3", "C1 2 3", "x"] { _ = SVGPath.write(SVGPath.parse(text)) }
        XCTAssertEqual(SVGPath.parse("M1"), Path())
        XCTAssertEqual(SVGPath.parse("M0 0L1 2 3").elements.count, 2, "Half a point is left out")
        XCTAssertEqual(SVGPath.parse("M0 0C1 2 3 4 5").elements.count, 1)
        var quad = Path(); quad.move(to: .zero); quad.addQuadCurve(to: CGPoint(x: 4, y: 4), control: CGPoint(x: 2, y: 0))
        XCTAssertEqual(SVGPath.write(quad), "M0 0C2 0 2 0 4 4")
    }

    func testSmallGapsAreLeftOut() async {
        func square(_ x: Int, _ y: Int, _ s: Int) -> String { "M\(x) \(y)L\(x + s) \(y)L\(x + s) \(y + s)L\(x) \(y + s)Z" }
        let cache = PathCache.shared, body = square(0, 0, 1000)
        let count = { (text: String) in cache.line(text).elements.filter { $0 == .closeSubpath }.count }
        XCTAssertEqual(count(body + square(100, 100, 120)), 1, "A small gap")
        XCTAssertEqual(count(square(100, 100, 120) + body), 1, "Whichever comes first")
        XCTAssertEqual(count(body + square(850, 100, 120)), 1, "Also near the right edge")
        XCTAssertEqual(count(body + square(100, 100, 140)), 2, "A useful gap")
        XCTAssertEqual(count(body + square(100, 100, 130)), 1)
        XCTAssertEqual(count(body + "M100 100L230.5 100L230.5 230.5L100 230.5Z"), 2)
        XCTAssertEqual(count(body + "M100 100L300 100L300 110L100 110Z"), 2, "A long gap is a useful one")
        XCTAssertEqual(count(body + square(2000, 100, 50)), 2, "A foot on its own")
        XCTAssertEqual(count(body + square(100, 100, 120)), 1, "The same from memory")
        XCTAssertEqual(cache.path(body), SVGPath.parse(body))
        XCTAssertEqual(cache.path(body + square(100, 100, 120)).elements.count, 10, "The drawing itself keeps every gap")
        XCTAssertEqual(cache.path(body), SVGPath.parse(body))
    }

    // MARK: Where the outline lies

    private let frame = CGSize(width: 390, height: 520)

    func testWhereTheOutlineStarts() async {
        let tall = CGSize(width: 400, height: 1180), floor = CGSize(width: 700, height: 500), wide = CGSize(width: 3000, height: 500)
        let full = 520 * 0.84 / 1180
        XCTAssertEqual(OutlineLayout.startScale(pose: tall, in: frame, own: false), full, accuracy: 1e-9)
        XCTAssertEqual(OutlineLayout.startScale(pose: floor, in: frame, own: false), full * 1.12, accuracy: 1e-9, "Smaller than its frame allows")
        XCTAssertEqual(OutlineLayout.startScale(pose: floor, in: frame, own: true), 390 * 0.86 / 700, accuracy: 1e-9)
        XCTAssertEqual(OutlineLayout.startScale(pose: wide, in: frame, own: false), 390 * 0.86 / 3000, accuracy: 1e-9)
        XCTAssertEqual(OutlineLayout.startScale(pose: CGSize(width: 780, height: 1000), in: frame, own: true, whole: true), 0.5, accuracy: 1e-9)
        XCTAssertEqual(OutlineLayout.startScale(pose: CGSize(width: 390, height: 1040), in: frame, own: true, whole: true), 0.5, accuracy: 1e-9)
        XCTAssertEqual(OutlineLayout.startScale(pose: CGSize(width: 1, height: 1), in: frame, own: true), 390 * 0.86, accuracy: 1e-9)
        for none in [CGSize(width: 0, height: 5), CGSize(width: 5, height: 0)] { XCTAssertEqual(OutlineLayout.startScale(pose: none, in: frame, own: false), 1) }
    }

    func testMovingTheOutline() async {
        let size = CGSize(width: 400, height: 1180), whole = CGRect(origin: .zero, size: size)
        let lies = { (p: Placement) in whole.applying(OutlineLayout.transform(pose: size, in: self.frame, placement: p, own: false)) }
        let start = lies(Placement())
        XCTAssertEqual(start.midX, 195, accuracy: 1e-6)
        XCTAssertEqual(start.maxY, 520 * 0.95, accuracy: 1e-6, "Feet near the bottom")
        XCTAssertEqual(start.height, 520 * 0.84, accuracy: 1e-6)
        let moved = lies(Placement(offset: CGSize(width: 30, height: -20)))
        XCTAssertEqual(moved.midX - start.midX, 30, accuracy: 1e-6)
        XCTAssertEqual(moved.midY - start.midY, -20, accuracy: 1e-6)
        let big = lies(Placement(scale: 2))
        XCTAssertEqual(big.width, start.width * 2, accuracy: 1e-6)
        XCTAssertEqual(big.midY, start.midY, accuracy: 1e-6)
        let corner = { (p: Placement) in CGPoint(x: 0, y: 0).applying(OutlineLayout.transform(pose: size, in: self.frame, placement: p, own: false)) }
        XCTAssertEqual(corner(Placement()).x, start.minX, accuracy: 1e-6)
        XCTAssertEqual(corner(Placement(flipped: true)).x, start.maxX, accuracy: 1e-6)
        XCTAssertEqual(corner(Placement(flipped: true)).y, start.minY, accuracy: 1e-6)
        let broad = CGSize(width: 1200, height: 400)
        XCTAssertEqual(CGRect(origin: .zero, size: broad).applying(OutlineLayout.transform(pose: broad, in: frame, placement: Placement(), own: true)).width, 390 * 0.86, accuracy: 1e-6, "A broad one fits between the sides")
        let same = CGRect(x: 0, y: 0, width: 1200, height: 1600).applying(OutlineLayout.transform(pose: CGSize(width: 1200, height: 1600), in: CGSize(width: 300, height: 400), placement: Placement(), own: true, whole: true))
        XCTAssertEqual(same, CGRect(x: 0, y: 0, width: 300, height: 400), "Swap places: exactly where the person stood")
    }

    func testLimits() async {
        var p = Placement()
        XCTAssertEqual(p.scale, 1)
        p.setScale(99); XCTAssertEqual(p.scale, 2.2)
        p.setScale(0); XCTAssertEqual(p.scale, 0.35)
        p.setScale(1.5); XCTAssertEqual(p.scale, 1.5)
        let c = { (w: CGFloat, h: CGFloat) in OutlineLayout.clamp(CGSize(width: w, height: h), in: CGSize(width: 100, height: 100)) }
        XCTAssertEqual(c(10, -10), CGSize(width: 10, height: -10))
        XCTAssertEqual(c(999, 999), CGSize(width: 60, height: 60))
        XCTAssertEqual(c(-999, -999), CGSize(width: -60, height: -75))
    }

    // MARK: From a photo to a pose

    func testOwnPose() async {
        let pose = OutlineMaker.pose(from: outline(), number: 4)
        XCTAssertEqual(pose.title, "My outline 4")
        XCTAssertTrue(pose.isOwn && !pose.free && !pose.isSwap && pose.id.hasPrefix("own-"))
        XCTAssertNotEqual(pose.id, OutlineMaker.pose(from: outline(), number: 4).id)
        XCTAssertEqual(pose.h, 1180, accuracy: 0.01)
        XCTAssertEqual(pose.w, 1180.0 / 3, accuracy: 0.01)
        XCTAssertEqual(pose.outline, "M0 0L393 0L393 1180L0 1180Z", "It starts at zero")
        // An outline that is only a line still gives numbers the camera can use.
        let flat = OutlineMaker.pose(from: outline(Path(CGRect(x: 0, y: 0, width: 5, height: 0))), number: 1)
        XCTAssertEqual(flat.w, 5900, accuracy: 0.01); XCTAssertEqual(flat.h, 0)
        XCTAssertEqual(OutlineMaker.pose(from: outline(Path(CGRect(x: 0, y: 0, width: 5, height: 1.5))), number: 1).h, 1180, accuracy: 0.01)
        let swap = OutlineMaker.swapPose(from: outline())
        XCTAssertTrue(swap.isSwap && swap.isOwn && swap.free)
        XCTAssertEqual(swap.title, "Your turn")
        XCTAssertEqual(swap.size, CGSize(width: 1200, height: 1600))
        XCTAssertEqual(swap.outline, "M100 50L300 50L300 650L100 650Z", "In the same place in the picture")
        XCTAssertEqual(OutlineError.nobody.errorDescription, "No person was found. Try a photo that shows the whole body.")
        XCTAssertEqual(OutlineError.unreadable.errorDescription, "That photo could not be opened. Try another one.")
    }

    /// A picture with white boxes and black holes.
    private func picture(_ w: Int, _ h: Int, white: [CGRect], black: [CGRect] = []) -> ContourTracer {
        var pixels = [UInt8](repeating: 0, count: w * h)
        for (rects, value) in [(white, UInt8(255)), (black, 0)] { for r in rects { for y in Int(r.minY)..<Int(r.maxY) { for x in Int(r.minX)..<Int(r.maxX) { pixels[y * w + x] = value } } } }
        return ContourTracer(pixels: pixels, width: w, height: h)
    }

    func testFollowingTheEdge() async {
        let one = picture(40, 60, white: [CGRect(x: 10, y: 20, width: 20, height: 30)], black: [CGRect(x: 15, y: 25, width: 5, height: 6)])
        let loops = one.loops()
        XCTAssertEqual(loops.count, 2)
        XCTAssertEqual(loops[0].area, 600, accuracy: 2)
        XCTAssertEqual(loops[1].area, -30, accuracy: 1)
        let x = loops[0].points.map(\.x), y = loops[0].points.map(\.y)
        XCTAssertEqual([x.min()!, x.max()!, y.min()!, y.max()!], [9.5, 29.5, 19.5, 49.5])
        // A person at the very edge of the picture, and two people who touch at a corner.
        let edge = picture(20, 20, white: [CGRect(x: 0, y: 0, width: 20, height: 20)]).loops()
        XCTAssertEqual(edge.count, 1)
        XCTAssertEqual(edge[0].area, 400, accuracy: 2)
        XCTAssertEqual(picture(20, 20, white: []).loops().count, 0)
        XCTAssertEqual(picture(20, 20, white: [CGRect(x: 2, y: 2, width: 5, height: 5), CGRect(x: 7, y: 7, width: 5, height: 5)]).loops().map { ($0.area).rounded() }, [25, 25], "Two white areas that touch at a corner stay two")
        for loop in loops { XCTAssertEqual(loop.area, -ContourTracer.area(loop.points), accuracy: 1e-9, "The area is that of the whole line") }
        // Half gray lies between the pixels.
        let soft = ContourTracer(pixels: [0, 0, 0, 0, 0, 255, 64, 0, 0, 0, 0, 0], width: 4, height: 3).loops()[0].points.map(\.x)
        XCTAssertEqual(soft.min()!, 0.5, accuracy: 0.001)
        XCTAssertEqual(soft.max()!, 1 + (255 - 127.5) / (255 - 64), accuracy: 0.001)
        XCTAssertEqual(ContourTracer.area([.zero, CGPoint(x: 1, y: 1)]), 0)
        XCTAssertEqual(ContourTracer.area([.zero, CGPoint(x: 2, y: 0), CGPoint(x: 2, y: 2), CGPoint(x: 0, y: 2)]), 4)
    }

    func testCalmLine() async {
        // Two rounds of "the middle of five" are the same as these nine weights, all the way round.
        let odd = (0..<23).map { CGPoint(x: CGFloat($0 * $0 % 17), y: CGFloat($0 * 7 % 23)) }, weights: [CGFloat] = [1, 2, 3, 4, 5, 4, 3, 2, 1]
        let want = [0, 4, 8, 12, 16, 20].map { i in
            weights.enumerated().reduce(into: CGPoint.zero) { p, w in p.x += odd[(i + w.offset + 19) % 23].x * w.element / 25; p.y += odd[(i + w.offset + 19) % 23].y * w.element / 25 }
        }
        let got = ContourTracer.calm(odd, step: 4)
        XCTAssertEqual(got.count, want.count)
        for (a, b) in zip(got, want) { XCTAssertEqual(a.x, b.x, accuracy: 1e-9); XCTAssertEqual(a.y, b.y, accuracy: 1e-9) }
        let steps = (0..<40).map { CGPoint(x: CGFloat($0), y: $0 % 2 == 0 ? 0 : 1) }
        let calm = ContourTracer.calm(steps, step: 4)
        XCTAssertEqual(calm.count, 10)
        XCTAssertEqual(calm[5].x, 20, accuracy: 0.001)
        for p in calm[2...7] { XCTAssertEqual(p.y, 0.5, accuracy: 0.03) }
        XCTAssertEqual(ContourTracer.calm(Array(steps.prefix(16)), step: 4), Array(steps.prefix(16)), "Too short to thin out")
        XCTAssertEqual(ContourTracer.calm(Array(steps.prefix(17)), step: 4).count, 4)
        XCTAssertEqual(ContourTracer.calm(Array(steps.prefix(18)), step: 4).count, 4)
        XCTAssertEqual(ContourTracer.calm(Array(steps.prefix(19)), step: 4).count, 5)
    }

    func testPeopleInAPicture() async throws {
        let size = CGSize(width: 400, height: 600)
        let trace = { (w: [CGRect], b: [CGRect]) in try OutlineMaker.trace(self.picture(200, 300, white: w, black: b), size: size).elements.filter { $0 == .closeSubpath }.count }
        let person = CGRect(x: 50, y: 50, width: 80, height: 200)
        XCTAssertEqual(try trace([person], []), 1)
        XCTAssertEqual(try trace([person], [CGRect(x: 80, y: 100, width: 10, height: 10)]), 2, "The gap between arm and body")
        XCTAssertEqual(try trace([person], [CGRect(x: 80, y: 100, width: 7, height: 7)]), 1, "Too small a gap")
        XCTAssertEqual(try trace([person], [CGRect(x: 80, y: 100, width: 9, height: 9)]), 2, "Just big enough")
        XCTAssertEqual(try trace([person, CGRect(x: 140, y: 50, width: 40, height: 110)], []), 2, "A second person")
        XCTAssertEqual(try trace([person, CGRect(x: 140, y: 50, width: 30, height: 100)], []), 1, "Somebody far away")
        XCTAssertEqual(try trace([CGRect(x: 0, y: 0, width: 32, height: 32), CGRect(x: 100, y: 0, width: 24, height: 24)], []), 1, "Under one percent of the picture")
        XCTAssertEqual(try trace([CGRect(x: 0, y: 0, width: 32, height: 32), CGRect(x: 100, y: 0, width: 26, height: 25)], []), 2, "Just over it")
        XCTAssertEqual(try trace([person, CGRect(x: 140, y: 50, width: 40, height: 99)], []), 1, "Just under a quarter of the biggest")
        XCTAssertEqual(try trace([person, CGRect(x: 140, y: 50, width: 40, height: 101)], []), 2, "Just over a quarter")
        XCTAssertThrowsError(try trace([], [])) { XCTAssertEqual($0 as? OutlineError, .nobody) }
        XCTAssertThrowsError(try trace([CGRect(x: 0, y: 0, width: 29, height: 30)], []))
        XCTAssertNoThrow(try trace([CGRect(x: 0, y: 0, width: 31, height: 30)], []))
        let box = try OutlineMaker.trace(picture(200, 300, white: [person]), size: size).boundingRect
        XCTAssertEqual(box.minX, 100, accuracy: 3); XCTAssertEqual(box.maxX, 260, accuracy: 3)
        XCTAssertEqual(box.minY, 100, accuracy: 3); XCTAssertEqual(box.maxY, 500, accuracy: 3)
        XCTAssertEqual(box.midX, 180, accuracy: 0.6); XCTAssertEqual(box.midY, 300, accuracy: 0.6)
        // Exactly the calm line of the edge, at the size of the photo. A pixel's middle is half a pixel in.
        let mask = picture(200, 300, white: [person])
        let line = ContourTracer.calm(mask.loops()[0].points, step: 4).map { CGPoint(x: ($0.x + 0.5) * 2, y: ($0.y + 0.5) * 2) }
        let ends = try OutlineMaker.trace(mask, size: size).elements.compactMap { if case .curve(let to, _, _) = $0 { to } else { nil } }
        XCTAssertEqual(ends.count, line.count)
        for (a, b) in zip(ends, line.dropFirst() + [line[0]]) { XCTAssertEqual(a.x, b.x, accuracy: 1e-6); XCTAssertEqual(a.y, b.y, accuracy: 1e-6) }
    }

    /// Apple's person finder marked the edge of a photo of flowers, and the app called it an outline (seen in a picture, December 27).
    func testAStripAlongTheEdgeIsNobody() async throws {
        // The last point of the line counts too, sideways and downward.
        let corners = [CGPoint.zero, CGPoint(x: 5, y: 100), CGPoint(x: 100, y: 50)]
        XCTAssertTrue(OutlineMaker.isBody(.init(points: corners, area: 2000)))
        XCTAssertTrue(OutlineMaker.isBody(.init(points: corners.map { CGPoint(x: $0.y, y: $0.x) }, area: 2000)))
        let trace = { (w: [CGRect]) in try OutlineMaker.trace(self.picture(200, 200, white: w), size: CGSize(width: 200, height: 200)) }
        let corner = { (thick: CGFloat) in [CGRect(x: 0, y: 200 - thick, width: 200, height: thick), CGRect(x: 200 - thick, y: 0, width: thick, height: 200)] }
        XCTAssertThrowsError(try trace(corner(6))) { XCTAssertEqual($0 as? OutlineError, .nobody) }
        XCTAssertThrowsError(try trace(corner(9)))
        XCTAssertNoThrow(try trace(corner(12)), "An arm and a leg stretched out")
        XCTAssertThrowsError(try trace([CGRect(x: 0, y: 182, width: 200, height: 18)]), "Along the bottom")
        XCTAssertThrowsError(try trace([CGRect(x: 90, y: 0, width: 18, height: 200)]), "Or up the side")
        XCTAssertNoThrow(try trace([CGRect(x: 0, y: 170, width: 200, height: 23)]), "Somebody lying down")
        XCTAssertNoThrow(try trace([CGRect(x: 90, y: 0, width: 23, height: 200)]))
        XCTAssertNoThrow(try trace([CGRect(x: 168, y: 0, width: 32, height: 200)]), "Somebody at the edge")
        XCTAssertFalse(OutlineMaker.isBody(.init(points: [], area: 5)))
    }

    /// Any picture: the line goes once through every place where two neighbors lie on different sides of half gray, one cell at a time.
    func testEveryCrossingOnce() async {
        var seed: UInt64 = 7
        let random = { () -> Int in seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Int(seed >> 40) }
        for (w, h) in [(1, 1), (1, 6), (6, 1), (2, 2), (5, 4), (4, 7), (9, 9)] {
            for _ in 0..<20 {
                let pixels = (0..<w * h).map { _ in UInt8(random() % 256) }
                let at = { (x: Int, y: Int) -> CGFloat in (0..<w).contains(x) && (0..<h).contains(y) ? CGFloat(pixels[y * w + x]) : 0 }
                var want: [CGPoint] = []
                for y in -1...h { for x in -1...w { for (dx, dy) in [(1, 0), (0, 1)] {
                    let a = at(x, y), b = at(x + dx, y + dy)
                    guard (a > 127.5) != (b > 127.5) else { continue }
                    let t = (127.5 - a) / (b - a)
                    want.append(CGPoint(x: CGFloat(x) + CGFloat(dx) * t, y: CGFloat(y) + CGFloat(dy) * t))
                } } }
                let loops = ContourTracer(pixels: pixels, width: w, height: h).loops()
                let order = { (a: CGPoint, b: CGPoint) in abs(a.x - b.x) > 1e-6 ? a.x < b.x : a.y < b.y }
                let got = loops.flatMap(\.points).sorted(by: order)
                want.sort(by: order)
                XCTAssertEqual(got.count, want.count)
                for (a, b) in zip(got, want) { XCTAssertEqual(a.x, b.x, accuracy: 1e-6); XCTAssertEqual(a.y, b.y, accuracy: 1e-6) }
                for loop in loops { for (a, b) in zip(loop.points, loop.points.dropFirst() + [loop.points[0]]) {
                    XCTAssertLessThanOrEqual(ceil(max(a.x, b.x) - 1e-9) - floor(min(a.x, b.x) + 1e-9), 1)
                    XCTAssertLessThanOrEqual(ceil(max(a.y, b.y) - 1e-9) - floor(min(a.y, b.y) + 1e-9), 1)
                } }
            }
        }
    }

    func testSmoothLine() async {
        XCTAssertEqual(OutlineMaker.smooth([.zero, .zero, .zero]), Path())
        let p = [CGPoint(x: 0, y: 0), CGPoint(x: 6, y: 0), CGPoint(x: 6, y: 6), CGPoint(x: 0, y: 6)]
        XCTAssertEqual(OutlineMaker.smooth(p).elements, [
            .move(to: p[0]),
            .curve(to: p[1], control1: CGPoint(x: 1, y: -1), control2: CGPoint(x: 5, y: -1)),
            .curve(to: p[2], control1: CGPoint(x: 7, y: 1), control2: CGPoint(x: 7, y: 5)),
            .curve(to: p[3], control1: CGPoint(x: 5, y: 7), control2: CGPoint(x: 1, y: 7)),
            .curve(to: p[0], control1: CGPoint(x: -1, y: 5), control2: CGPoint(x: -1, y: 1)),
            .closeSubpath,
        ])
    }
}
