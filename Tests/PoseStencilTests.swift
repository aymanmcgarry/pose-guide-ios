import AVFoundation
import StoreKitTest
import SwiftUI
import XCTest
@testable import PoseStencil

final class CatalogTests: XCTestCase {
    /// After swapping places the outline lies exactly where the person stood in the photo.
    func testSwapOutlineStaysInPlace() {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let photo = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 1600), format: format).image { _ in }
        let person = CGRect(x: 300, y: 200, width: 400, height: 1300)
        let pose = OutlineMaker.swapPose(from: .init(photo: photo, path: Path(person)))
        let frame = CGSize(width: 375, height: 500)
        let move = OutlineLayout.transform(pose: pose.size, in: frame, placement: Placement(), own: pose.isOwn, whole: pose.isSwap)
        let shown = SVGPath.parse(pose.outline).applying(move).boundingRect
        XCTAssertEqual(shown.minX / frame.width, person.minX / 1200, accuracy: 0.005)
        XCTAssertEqual(shown.minY / frame.height, person.minY / 1600, accuracy: 0.005)
        XCTAssertEqual(shown.maxX / frame.width, person.maxX / 1200, accuracy: 0.005)
        XCTAssertEqual(shown.maxY / frame.height, person.maxY / 1600, accuracy: 0.005)
        XCTAssertTrue(Access(paid: false, ownOutlinesMade: 1).canUse(pose), "Swapping places is free")
    }

    @MainActor func testOnlyUprightSavedPhotosCanBeSwapped() {
        func shot(_ w: CGFloat, _ h: CGFloat, _ outcome: PhotoSaver.Outcome) -> Shot {
            Shot(image: UIGraphicsImageRenderer(size: CGSize(width: w, height: h)).image { _ in }, file: nil, outcome: outcome)
        }
        XCTAssertTrue(shot(30, 40, .saved).canSwap)
        XCTAssertFalse(shot(40, 30, .saved).canSwap)
        XCTAssertFalse(shot(30, 40, .failed).canSwap)
        XCTAssertFalse(shot(30, 40, .asking).canSwap)
    }

    func testEveryPoseHasTips() {
        for pose in PoseCatalog.shared.poses { XCTAssertEqual(pose.tips?.count, 2, pose.id) }
    }

    func testCountsMatchWhatWeSell() {
        let poses = PoseCatalog.shared.poses
        XCTAssertEqual(poses.count, 100)
        XCTAssertEqual(Set(poses.map(\.id)).count, 100)
        XCTAssertEqual(Set(poses.map(\.title)).count, 100)
        XCTAssertEqual(poses.prefix(10).filter(\.free).count, 10)
        XCTAssertEqual(poses.filter(\.free).count, 10)
        let count = { (g: PoseGroup) in poses.filter { $0.group == g }.count }
        XCTAssertEqual([count(.standing), count(.sitting), count(.moving), count(.two)], [46, 22, 20, 12])
        let free = { (g: PoseGroup) in poses.filter { $0.group == g && $0.free }.count }
        XCTAssertEqual([free(.standing), free(.sitting), free(.moving), free(.two)], [5, 2, 2, 1])
    }

    func testEveryPoseDraws() {
        for pose in PoseCatalog.shared.poses {
            let box = SVGPath.parse(pose.outline).boundingRect
            XCTAssertEqual(box.width, pose.w, accuracy: 25, pose.id)
            XCTAssertEqual(box.height, pose.h, accuracy: 25, pose.id)
            for part in [pose.top, pose.bottom, pose.shoes, pose.hair] { XCTAssertNotNil(part, pose.id) }
        }
    }

    @MainActor func testEveryPoseKeepsItsLine() {
        for pose in PoseCatalog.shared.poses {
            let box = PathCache.shared.line(pose.outline).boundingRect
            XCTAssertEqual(box.width, pose.w, accuracy: 25, pose.id)
            XCTAssertEqual(box.height, pose.h, accuracy: 25, pose.id)
        }
    }

    func testPathSurvivesSaving() {
        let text = "M10 20C30 -40 50 60 70 80L5 6Z"
        XCTAssertEqual(SVGPath.write(SVGPath.parse(text)), text)
    }
}

/// Apple's check measures a whole pose card, drawing included. This measures the words against their own background.
final class ContrastTests: XCTestCase {
    /// A misspelled typeface shows as a thin standard one without any error. Alexandria is not in version 1.
    func testEveryTypefaceExists() {
        for (language, names) in Font.others where language != "ar" {
            for name in names { XCTAssertNotNil(UIFont(name: name, size: 20), name) }
        }
    }

    private func light(_ color: Color) -> Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        let line = { (v: CGFloat) -> Double in v <= 0.03928 ? Double(v) / 12.92 : pow((Double(v) + 0.055) / 1.055, 2.4) }
        return 0.2126 * line(r) + 0.7152 * line(g) + 0.0722 * line(b)
    }

    func testWordsStandOut() {
        var pairs = Outfit.all.map { ($0.title, $0.card) }
        pairs += [(.navy, .vermilion), (.navy, .white), (.white, .navy), (.navy, .gold), (.navy, .blush), (.navy, .lilac), (.white, .emerald), (.white, .burgundy)]
        for (i, pair) in pairs.enumerated() {
            let a = light(pair.0), b = light(pair.1)
            XCTAssertGreaterThanOrEqual((max(a, b) + 0.05) / (min(a, b) + 0.05), 4.5, "pair \(i)")
        }
    }
}

final class LayoutTests: XCTestCase {
    let frame = CGSize(width: 390, height: 520)

    func testEveryPoseStartsInsideTheFrame() {
        // From the small iPhone to the largest one and an iPad. The picture is always 3:4.
        for width in [280.0, 375, 390, 402, 440, 620, 820] {
            let frame = CGSize(width: width, height: width * 4 / 3)
            for pose in PoseCatalog.shared.poses {
                for flipped in [false, true] {
                    let move = OutlineLayout.transform(pose: pose.size, in: frame, placement: Placement(flipped: flipped), own: false)
                    let box = CGRect(origin: .zero, size: pose.size).applying(move)
                    XCTAssertTrue(CGRect(origin: .zero, size: frame).contains(box), "\(pose.id) \(width) \(box)")
                }
            }
        }
    }

    func testFlipKeepsThePlace() {
        let size = CGSize(width: 400, height: 1100)
        let a = CGRect(origin: .zero, size: size).applying(OutlineLayout.transform(pose: size, in: frame, placement: Placement(), own: false))
        let b = CGRect(origin: .zero, size: size).applying(OutlineLayout.transform(pose: size, in: frame, placement: Placement(flipped: true), own: false))
        XCTAssertEqual(a.midX, b.midX, accuracy: 0.01)
        XCTAssertEqual(a.midY, b.midY, accuracy: 0.01)
    }

    func testPinchHasLimits() {
        var p = Placement()
        p.setScale(99); XCTAssertEqual(p.scale, Placement.scaleRange.upperBound)
        p.setScale(0); XCTAssertEqual(p.scale, Placement.scaleRange.lowerBound)
    }
}

final class AccessTests: XCTestCase {
    func testFreeAndPaid() {
        let poses = PoseCatalog.shared.poses
        let free = Access(paid: false, ownOutlinesMade: 0)
        XCTAssertEqual(poses.filter(free.canUse).count, 10)
        XCTAssertTrue(free.canMakeOwnOutline)
        XCTAssertFalse(Access(paid: false, ownOutlinesMade: 1).canMakeOwnOutline)
        let paid = Access(paid: true, ownOutlinesMade: 50)
        XCTAssertEqual(poses.filter(paid.canUse).count, 100)
        XCTAssertTrue(paid.canMakeOwnOutline)
    }
}

final class OutlineTests: XCTestCase {
    /// Draws a known pose as a white shape, traces it, and checks the trace covers the same area.
    @MainActor func testTraceFollowsAShape() throws {
        for id in ["hip", "star", "couple"] {
            let pose = try XCTUnwrap(PoseCatalog.shared.poses.first { $0.id == id })
            let size = CGSize(width: 1500, height: 1500)
            let shape = SVGPath.parse(pose.outline).applying(CGAffineTransform(translationX: 40, y: 40))
            let image = try Self.fill(shape, size: size)
            let path = try OutlineMaker.trace(CIImage(cgImage: image), size: size)
            // Both shapes are drawn the same way, then compared pixel by pixel.
            let a = Self.bytes(image), b = Self.bytes(try Self.fill(path, size: size))
            var same = 0, total = 0
            for i in stride(from: 0, to: min(a.count, b.count), by: 7) {
                let x = a[i] > 127, y = b[i] > 127
                if x || y { total += 1; if x && y { same += 1 } }
            }
            print("TRACE", id, shape.boundingRect, path.boundingRect, Double(same) / Double(total))
            XCTAssertGreaterThan(Double(same) / Double(total), 0.93, id)
        }
    }

    static func fill(_ path: Path, size: CGSize) throws -> CGImage {
        let c = try XCTUnwrap(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                        bytesPerRow: Int(size.width), space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0))
        c.setFillColor(gray: 0, alpha: 1)
        c.fill(CGRect(origin: .zero, size: size))
        c.translateBy(x: 0, y: size.height)
        c.scaleBy(x: 1, y: -1)
        c.setFillColor(gray: 1, alpha: 1)
        c.addPath(path.cgPath)
        c.fillPath(using: .evenOdd)
        return try XCTUnwrap(c.makeImage())
    }

    static func bytes(_ image: CGImage) -> [UInt8] { (image.dataProvider?.data as Data?).map([UInt8].init) ?? [] }

    /// Uses a mask made by Apple's person finder on a Mac, because the simulator cannot run it.
    func testRealPersonMask() throws {
        let url = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "person-mask", withExtension: "png"), "Run scripts/mask.swift first")
        let mask = try XCTUnwrap(CIImage(contentsOf: url))
        let size = CGSize(width: 1000, height: 1000 * mask.extent.height / mask.extent.width)
        let box = try OutlineMaker.trace(mask, size: size).boundingRect
        XCTAssertGreaterThan(box.height, size.height * 0.4)
        XCTAssertLessThan(box.width, size.width * 0.95)
    }

    func testEmptyPhotoIsRefused() {
        let black = CIImage(color: .black).cropped(to: CGRect(x: 0, y: 0, width: 400, height: 400))
        XCTAssertThrowsError(try OutlineMaker.trace(black, size: CGSize(width: 400, height: 400)))
    }
}

@MainActor final class ModelTests: XCTestCase {
    func testOwnOutlineIsKeptAndCounted() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let file = OwnOutlines(file: URL.temporaryDirectory.appending(path: name + ".json"))
        let model = AppModel(defaults: defaults, ownFile: file)
        XCTAssertTrue(model.access.canMakeOwnOutline)
        let path = Path(ellipseIn: CGRect(x: 100, y: 50, width: 200, height: 600))
        model.keep(.init(photo: UIImage(), path: path))
        XCTAssertFalse(model.access.canMakeOwnOutline)

        let again = AppModel(defaults: defaults, ownFile: file)
        XCTAssertEqual(again.own.count, 1)
        XCTAssertEqual(again.pose, again.own[0])
        XCTAssertEqual(again.row.count, 11)
        again.delete(again.own[0])
        XCTAssertEqual(again.pose, again.catalog.poses[0])
        XCTAssertFalse(again.access.canMakeOwnOutline, "Deleting must not give the free one back")
    }

    private func emptyModel() throws -> AppModel {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return AppModel(defaults: defaults, ownFile: OwnOutlines(file: .temporaryDirectory.appending(path: name + ".json")),
                        waiting: WaitingPhoto(folder: .temporaryDirectory.appending(path: name)))
    }

    /// Next pose, over and over, never reaches a paid pose.
    func testNextPoseStaysWithTheFreeOnes() throws {
        let model = try emptyModel()
        var seen: Set<String> = []
        for _ in 0..<25 {
            model.nextPose()
            XCTAssertTrue(model.pose.free, model.pose.title)
            seen.insert(model.pose.id)
        }
        XCTAssertEqual(seen.count, 10)
    }

    /// The seconds from the press to the photo, and every number on the way.
    func testTheTimerTakesThePhotoOnTime() async throws {
        for seconds in [3, 10] {
            let model = try emptyModel()
            model.timer = seconds
            let clock = ContinuousClock(), start = clock.now
            var shown: [Int] = []
            let press = Task { await model.press() }
            while model.countdown == nil, clock.now - start < .seconds(5) { try await Task.sleep(for: .milliseconds(10)) }
            while let left = model.countdown, clock.now - start < .seconds(20) {
                if shown.last != left { shown.append(left) }
                XCTAssertNil(model.shot)
                try await Task.sleep(for: .milliseconds(10))
            }
            let waited = clock.now - start
            print("RANDOM timer of \(seconds): \(waited)")
            XCTAssertEqual(shown, Array((1...seconds).reversed()))
            XCTAssertGreaterThan(waited, .seconds(seconds) - .milliseconds(50))
            XCTAssertLessThan(waited, .seconds(seconds) + .milliseconds(900))
            await press.value
            XCTAssertNotNil(model.shot)
        }
    }

    /// A call or heat takes the camera while the timer runs. No photo comes, not even later.
    func testACallStopsTheTimer() async throws {
        let model = try emptyModel()
        model.timer = 3
        let press = Task { await model.press() }
        for _ in 0..<100 where model.countdown == nil { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertNotNil(model.countdown)
        NotificationCenter.default.post(name: AVCaptureSession.wasInterruptedNotification, object: model.camera.engine.session, userInfo:
            [AVCaptureSessionInterruptionReasonKey: AVCaptureSession.InterruptionReason.videoDeviceInUseByAnotherClient.rawValue])
        XCTAssertNotNil(model.camera.pause)
        await press.value
        XCTAssertNil(model.countdown)
        XCTAssertNil(model.shot)
    }

    func testBuyingRestoringAndRefunding() async throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["NO_PURCHASES"] == "1", "Test purchases need iOS 26.2")
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        let store = Store()
        await store.refresh()
        XCTAssertFalse(store.paid)
        await store.loadProduct()
        XCTAssertEqual(store.product?.displayPrice, "$4.99")
        let outcome = await store.buy()
        XCTAssertEqual(outcome, .bought)
        XCTAssertTrue(store.paid)

        let nextLaunch = Store()
        await nextLaunch.refresh()
        XCTAssertTrue(nextLaunch.paid)

        let bought = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: UInt(bought.identifier))
        for _ in 0..<20 where nextLaunch.paid {
            try await Task.sleep(for: .milliseconds(250))
            await nextLaunch.refresh()
        }
        XCTAssertFalse(nextLaunch.paid)
    }
}
