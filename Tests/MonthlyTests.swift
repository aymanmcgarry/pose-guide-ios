import XCTest
@testable import PoseStencil

/// Ten new poses in an update each month. They wait in next-poses, outside the app, until their update.
@MainActor final class MonthlyTests: XCTestCase {
    private let waiting = PoseCatalog.sets(in: URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "next-poses"))

    func testWaitingSetsAreComplete() {
        XCTAssertGreaterThanOrEqual(waiting.count, 2)
        let all = PoseCatalog.shared.poses + waiting.flatMap(\.poses)
        for set in waiting {
            XCTAssertEqual(set.poses.count, 10, set.theme)
            XCTAssertTrue(set.poses.allSatisfy { !$0.free }, set.theme)
            for pose in set.poses {
                let box = SVGPath.parse(pose.outline).boundingRect
                XCTAssertGreaterThan(box.width, 0, pose.id)
                XCTAssertLessThanOrEqual(box.maxX, pose.w + 3, pose.id)
                XCTAssertLessThanOrEqual(box.maxY, pose.h + 3, pose.id)
            }
        }
        XCTAssertEqual(Set(all.map(\.id)).count, all.count)
        XCTAssertEqual(Set(all.map(\.title)).count, all.count)
        XCTAssertEqual(Set(all.map(\.outline)).count, all.count)
    }

    /// Everything inside the app can be used today, and nothing inside it waits for a date.
    func testNothingWaitsInsideTheApp() {
        XCTAssertEqual(PoseCatalog.shared.first.count, 100)
        let hidden = Set(waiting.flatMap(\.poses).map(\.id))
        XCTAssertTrue(PoseCatalog.shared.poses.allSatisfy { !hidden.contains($0.id) })
    }

    func testAnUpdateAddsItsPosesToTheList() {
        let after = PoseCatalog(first: PoseCatalog.shared.first, sets: Array(waiting.prefix(2)))
        XCTAssertEqual(after.poses.count, 120)
        XCTAssertEqual(after.poses.filter { Access(paid: false, ownOutlinesMade: 0).canUse($0) }.count, PoseCatalog.freeCount)
        XCTAssertEqual(after.poses.filter { Access(paid: true, ownOutlinesMade: 0).canUse($0) }.count, 120)
    }
}
