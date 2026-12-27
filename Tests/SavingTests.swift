import AVFoundation
import SwiftUI
import XCTest
@testable import PoseStencil

final class SavingTests: XCTestCase {
    private var file: URL!
    override func setUp() { file = .temporaryDirectory.appending(path: UUID().uuidString + ".json") }

    private func poses(_ count: Int, points: Int = 40) -> [Pose] {
        let line = "M0 0" + (0..<points).map { "C\($0) 1 2 \($0) 300 \($0 * 3)" }.joined() + "Z"
        return (0..<count).map { Pose(id: "own-\($0)", title: "My outline \($0)", group: nil, free: false, w: 300, h: 1180, outline: line) }
    }

    func testFileCutShortKeepsTheGoodPart() throws {
        let store = OwnOutlines(file: file)
        try store.save(poses(5))
        let whole = try Data(contentsOf: file)
        try whole.prefix(whole.count - 60).write(to: file)
        XCTAssertEqual(store.load().map(\.id), ["own-0", "own-1", "own-2", "own-3"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path + ".damaged"))
    }

    func testOneBrokenOutlineDoesNotTakeTheOthers() throws {
        let store = OwnOutlines(file: file)
        try store.save(poses(3))
        let text = try String(contentsOf: file, encoding: .utf8).replacingOccurrences(of: "\"own-1\"", with: "17")
        try Data(text.utf8).write(to: file)
        XCTAssertEqual(store.load().map(\.id), ["own-0", "own-2"])
    }

    /// Files from before the version number, and from a later app, must still open.
    func testOlderAndNewerFilesOpen() throws {
        let store = OwnOutlines(file: file)
        try JSONEncoder().encode(poses(3)).write(to: file)
        XCTAssertEqual(store.load().count, 3)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path + ".damaged"))
        try store.save(store.load())
        let saved = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        XCTAssertEqual(saved["version"] as? Int, OwnOutlines.version)
        let later = try String(contentsOf: file, encoding: .utf8)
            .replacingOccurrences(of: "\"version\":1", with: "\"version\":9,\"folders\":[{\"name\":\"x\"}]")
        try Data(later.utf8).write(to: file)
        XCTAssertEqual(store.load().map(\.id), ["own-0", "own-1", "own-2"])
    }

    /// The exact file version 1 writes. Never change this text: an update has to open what people already have.
    func testFileFromVersionOneOpens() throws {
        let text = #"{"outlines":[{"free":false,"h":1180,"id":"own-A","outline":"M0 0C1 1 2 2 3 3Z","title":"My outline 1","w":300}],"version":1}"#
        try Data(text.utf8).write(to: file)
        let pose = try XCTUnwrap(OwnOutlines(file: file).load().first)
        XCTAssertEqual(pose.title, "My outline 1")
        XCTAssertEqual(pose.outline, "M0 0C1 1 2 2 3 3Z")
        XCTAssertTrue(pose.isOwn)
        try OwnOutlines(file: file).save([pose])
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), text)
    }

    /// The photo stays until it is in Photos, also when the app is closed in between.
    func testPhotoWaitsUntilItIsSaved() throws {
        let place = WaitingPhoto(folder: .temporaryDirectory.appending(path: UUID().uuidString))
        XCTAssertNil(place.find())
        let jpeg = Data([0xFF, 0xD8, 1, 2, 3])
        _ = try XCTUnwrap(place.keep(Data([1, 2, 3])))
        let file = try XCTUnwrap(place.keep(jpeg))
        XCTAssertEqual(WaitingPhoto(folder: place.folder).find()?.data, jpeg)
        XCTAssertEqual(file.pathExtension, "jpg")
        XCTAssertEqual(try place.folder.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true, "Not in the backup of the iPhone")
        let moved = place.release(file)
        XCTAssertEqual(try Data(contentsOf: moved), jpeg)
        XCTAssertNil(place.find(), "A saved photo must not come back")
        // No room, or a folder that cannot be made: no crash, and the photo on screen can still be shared.
        XCTAssertNil(WaitingPhoto(folder: URL(filePath: "/dev/null/x")).keep(jpeg))
    }

    func testSentOutlineIsAPicture() throws {
        let pose = poses(1)[0]
        let parser = XMLParser(data: Data(OutlineFile(pose: pose).svg.utf8))
        XCTAssertTrue(parser.parse())
        XCTAssertTrue(OutlineFile(pose: pose).svg.contains(pose.outline))
        XCTAssertTrue(OutlineFile(pose: pose).svg.contains("viewBox=\"-12 -12 324 1204\""))
    }

    @MainActor func testCallsAndHeatPauseTheCamera() {
        XCTAssertEqual(Camera.pause(for: .videoDeviceInUseByAnotherClient), .inUse)
        XCTAssertEqual(Camera.pause(for: .videoDeviceNotAvailableDueToSystemPressure), .tooWarm)
        XCTAssertNil(Camera.pause(for: .videoDeviceNotAvailableInBackground))
        let camera = Camera()
        NotificationCenter.default.post(name: AVCaptureSession.wasInterruptedNotification, object: camera.engine.session, userInfo:
            [AVCaptureSessionInterruptionReasonKey: AVCaptureSession.InterruptionReason.videoDeviceNotAvailableDueToSystemPressure.rawValue])
        XCTAssertEqual(camera.pause, .tooWarm)
        NotificationCenter.default.post(name: AVCaptureSession.interruptionEndedNotification, object: camera.engine.session)
        XCTAssertNil(camera.pause)
        XCTAssertTrue(CameraEngine.isEasy(lowPower: true, pressure: .nominal))
        XCTAssertTrue(CameraEngine.isEasy(lowPower: false, pressure: .serious))
        XCTAssertFalse(CameraEngine.isEasy(lowPower: false, pressure: .fair))
    }

    func testRubbishDoesNotCrash() throws {
        for text in ["", "null", "}{", "[{\"id\":", "{}", "\u{0}\u{1}"] {
            try Data(text.utf8).write(to: file)
            XCTAssertEqual(OwnOutlines(file: file).load().count, 0, text)
        }
    }

    /// A keen user might keep 30 outlines. This is ten times that.
    @MainActor func testThreeHundredOutlinesOpenFast() throws {
        let store = OwnOutlines(file: file)
        try store.save(poses(300, points: 400))
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let start = Date()
        let model = AppModel(defaults: defaults, ownFile: store)
        XCTAssertEqual(model.own.count, 300)
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }

    @MainActor func testChoicesAreRemembered() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let first = AppModel(defaults: defaults, ownFile: OwnOutlines(file: file))
        first.select(first.catalog.poses[4])
        first.timer = 10
        first.lineColor = .blue
        first.thickLine = false
        first.hintDone = true
        first.started = true
        let next = AppModel(defaults: defaults, ownFile: OwnOutlines(file: file))
        XCTAssertEqual(next.pose, first.catalog.poses[4])
        XCTAssertEqual(next.timer, 10)
        XCTAssertEqual(next.lineColor, .blue)
        XCTAssertFalse(next.thickLine)
        XCTAssertTrue(next.hintDone && next.started)
    }

    func testMessagesSayWhatToDo() {
        XCTAssertEqual(OutlineError.nobody.errorDescription, "No person was found. Try a photo that shows the whole body.")
        XCTAssertEqual(OutlineError.unreadable.errorDescription, "That photo could not be opened. Try another one.")
    }

    func testUnreadablePhotoIsRefused() async {
        do {
            _ = try await OutlineMaker.make(from: Data("not a photo".utf8))
            XCTFail("Should refuse")
        } catch { XCTAssertEqual(error as? OutlineError, .unreadable) }
    }
}
