import XCTest
@testable import PoseStencil

/// Ten new poses on the first of each month, and never a promise the app cannot keep.
@MainActor final class MonthlyTests: XCTestCase {
    private let catalog = PoseCatalog.shared
    private func day(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        MonthlyDrop.calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    func testSixMonthsOfTen() {
        XCTAssertEqual(catalog.drops.map(\.month), ["2027-02", "2027-03", "2027-04", "2027-05", "2027-06", "2027-07"])
        for drop in catalog.drops {
            XCTAssertEqual(drop.poses.count, 10, drop.month)
            XCTAssertFalse(drop.theme.isEmpty)
            XCTAssertTrue(drop.poses.allSatisfy { !$0.free }, drop.month)
        }
        let all = catalog.poses + catalog.drops.flatMap(\.poses)
        XCTAssertEqual(Set(all.map(\.id)).count, 160)
        XCTAssertEqual(Set(all.map(\.title)).count, 160)
        XCTAssertEqual(Set(all.map(\.outline)).count, 160)
        for pose in all.dropFirst(100) {
            let box = SVGPath.parse(pose.outline).boundingRect
            XCTAssertGreaterThan(box.width, 0, pose.id)
            XCTAssertLessThanOrEqual(box.maxX, pose.w + 3, pose.id)
            XCTAssertLessThanOrEqual(box.maxY, pose.h + 3, pose.id)
        }
    }

    func testOpensAtMidnightOnTheFirst() {
        XCTAssertEqual(catalog.poses(on: day(2027, 1, 31, 23, 59)).count, 100)
        XCTAssertEqual(catalog.poses(on: day(2027, 2, 1, 0, 0)).count, 110)
        XCTAssertEqual(catalog.poses(on: day(2027, 7, 1, 0, 0)).count, 160)
        XCTAssertEqual(catalog.coming(after: day(2027, 3, 15)).map(\.month), ["2027-04", "2027-05", "2027-06", "2027-07"])
        XCTAssertEqual(catalog.drops[0].firstDay, "February 1")
    }

    func testNoPromiseOnceTheyHaveAllArrived() throws {
        func model(_ today: String) throws -> AppModel {
            UserDefaults.standard.set(today, forKey: "today")
            let name = UUID().uuidString
            return AppModel(defaults: try XCTUnwrap(UserDefaults(suiteName: name)), ownFile: OwnOutlines(file: .temporaryDirectory.appending(path: name)))
        }
        defer { UserDefaults.standard.removeObject(forKey: "today") }
        XCTAssertTrue(try model("2027-01-10").morePosesComing)
        XCTAssertTrue(try model("2027-06-30").morePosesComing)
        let last = try model("2027-07-02")
        XCTAssertFalse(last.morePosesComing)
        XCTAssertEqual(last.poses.count, 160)
        XCTAssertEqual(last.row.count, 10)
        // A month that starts while the app is open appears when the app comes forward.
        let open = try model("2027-01-31")
        XCTAssertEqual(open.poses.count, 100)
        UserDefaults.standard.set("2027-02-01", forKey: "today")
        open.readDate()
        XCTAssertEqual(open.poses.count, 110)
    }
}
