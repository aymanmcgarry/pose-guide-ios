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
