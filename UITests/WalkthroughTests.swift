import StoreKitTest
import XCTest

/// Taps through the app the way a new user would, and takes a picture at each step.
final class WalkthroughTests: XCTestCase {
    private var step = 0
    private let folder = URL(fileURLWithPath: "/tmp/pose-walk")

    private func picture(_ name: String) {
        step += 1
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appendingPathComponent(String(format: "%02d-%@.jpg", step, name))
        try? XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.8)?.write(to: file)
    }

    @MainActor func testFromFirstOpenToFullSet() throws {
        continueAfterFailure = false
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true

        let app = XCUIApplication()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.launch()
        app.buttons["Open the camera"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))

        // Choose another pose from the row, move it, flip it, set a timer.
        app.buttons["Arms crossed"].tap()
        let view = app.descendants(matching: .any)["Camera with the outline: Arms crossed"].firstMatch
        XCTAssertTrue(view.waitForExistence(timeout: 4))
        view.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
            .press(forDuration: 0.1, thenDragTo: view.coordinate(withNormalizedOffset: .init(dx: 0.3, dy: 0.5)))
        view.pinch(withScale: 0.8, velocity: -1)
        app.buttons["Flip the outline"].tap()
        picture("moved")
        app.buttons["Timer, off"].tap()
        picture("timer")
        app.buttons["3 seconds"].tap()
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.buttons["Stop the timer"].waitForExistence(timeout: 2))
        picture("countdown")

        // The first photo asks for permission to save.
        let allow = system.alerts.firstMatch
        if allow.waitForExistence(timeout: 12) {
            picture("save-question")
            allow.buttons.element(boundBy: allow.buttons.count - 1).tap()
        }
        XCTAssertTrue(app.buttons["Again"].waitForExistence(timeout: 10))
        picture("result")
        app.buttons["Again"].tap()

        // A locked pose opens the sales screen. Not now goes back to the list.
        app.buttons["All poses"].tap()
        XCTAssertTrue(app.buttons["Hand on hip"].waitForExistence(timeout: 4))
        app.swipeUp()
        picture("list-scrolled")
        app.buttons["Sitting"].tap()
        let locked = app.buttons["Elbows on knees, locked"]
        XCTAssertTrue(locked.waitForExistence(timeout: 4))
        picture("list-sitting")
        locked.tap()
        XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 4))
        app.buttons["Not now"].tap()
        XCTAssertTrue(locked.waitForExistence(timeout: 4))

        // Settings shows the same price.
        app.buttons["Settings"].tap()
        let banner = app.buttons.matching(NSPredicate(format: "label CONTAINS '$14.99, paid once'")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        picture("settings")
        try XCTUnwrap(app.buttons.matching(identifier: "Close").allElementsBoundByIndex.last { $0.isHittable }).tap()
        XCTAssertTrue(locked.waitForExistence(timeout: 4))
        locked.tap()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Open all 100' AND label CONTAINS '14.99'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        picture("paywall")
        buy.tap()

        // After paying, the same pose is open in the same list.
        let open = app.buttons["Elbows on knees"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["All 100 poses are open"].exists)
        picture("paid")
        app.buttons["Two people"].tap()
        picture("list-two")
        app.buttons["Moving"].tap()
        picture("list-moving")
        app.buttons["Sitting"].tap()
        // The row behind the list has the same pose, so tap the one that can be reached.
        let reachable = app.buttons.matching(identifier: "Elbows on knees").allElementsBoundByIndex.last { $0.isHittable }
        try XCTUnwrap(reachable).tap()
        XCTAssertTrue(app.descendants(matching: .any)["Camera with the outline: Elbows on knees"].firstMatch.waitForExistence(timeout: 4))
        picture("camera-paid-pose")
    }
}
