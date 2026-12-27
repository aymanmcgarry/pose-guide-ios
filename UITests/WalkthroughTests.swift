import StoreKitTest
import XCTest

/// Taps through the app the way a new user would, and takes a picture at each step.
final class WalkthroughTests: XCTestCase {
    private var step = 0

    private func picture(_ name: String) {
        step += 1
        Walk.picture(String(format: "%02d-%@", step, name))
    }

    @MainActor func testFromFirstOpenToFullSet() throws {
        continueAfterFailure = false
        let session = Walk.purchases ? try SKTestSession(configurationFileNamed: "Store") : nil
        session?.resetToDefaultState()
        session?.clearTransactions()
        session?.disableDialogs = true

        let app = Walk.app(fresh: true)
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))

        // Choose another pose from the row, move it, flip it, set a timer.
        // Short screens have no row of poses, so there Next pose does it.
        app.buttons[app.buttons["Arms crossed"].exists ? "Arms crossed" : "Next pose"].tap()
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

        // The first photo is shown, then our own step, then Apple's question.
        if app.buttons["Continue"].waitForExistence(timeout: 12) {
            picture("before-saving")
            app.buttons["Continue"].doubleTap()
        }
        let allow = system.alerts.firstMatch
        if allow.waitForExistence(timeout: 12) {
            picture("save-question")
            allow.buttons.element(boundBy: allow.buttons.count - 1).tap()
        }
        XCTAssertTrue(app.buttons["Again"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Saved to Photos. No watermark."].exists)
        picture("result")
        app.buttons["Again"].tap()

        // The paid screen comes by itself once, after the first photo. Closing it goes back to the photo.
        if Walk.purchases {
            XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 5))
            picture("paywall-once")
            try app.top("Close").tap()
            XCTAssertTrue(app.buttons["Not now"].waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Saved to Photos. No watermark."].exists)
            app.buttons["Again"].tap()
        }
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 5))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.buttons["Again"].waitForExistence(timeout: 15))
        app.buttons["Again"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Not now"].exists)

        // A locked pose opens the sales screen. Not now goes back to the list.
        app.buttons["All poses"].tap()
        XCTAssertTrue(app.buttons["Hand on hip"].waitForExistence(timeout: 4))
        app.swipeUp()
        picture("list-scrolled")
        app.buttons["Sitting"].tap()
        let locked = app.scroll(to: "Elbows on knees, locked")
        XCTAssertTrue(locked.waitForExistence(timeout: 4))
        picture("list-sitting")
        locked.tap()
        XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 4))
        app.buttons["Not now"].tap()
        XCTAssertTrue(locked.waitForExistence(timeout: 4))

        guard Walk.purchases else {
            app.buttons["Settings"].tap()
            XCTAssertTrue(app.buttons["Restore purchase"].waitForExistence(timeout: 5))
            picture("settings")
            return
        }

        // Settings shows the same price.
        app.buttons["Settings"].tap()
        let banner = app.buttons.matching(NSPredicate(format: "label CONTAINS '$4.99 a month'")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 10))
        picture("settings")
        try app.top("Close").tap()
        XCTAssertTrue(locked.waitForExistence(timeout: 4))
        locked.tap()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS '$4.99' AND label CONTAINS 'a month' AND label CONTAINS 'Renews every month until you cancel.'")).firstMatch.exists)
        picture("paywall")
        buy.tap()

        // After paying, the same pose is open in the same list.
        let open = app.buttons["Elbows on knees"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Every pose is open"].exists)
        XCTAssertEqual(open.frame.midY, app.frame.midY, accuracy: app.frame.height * 0.3, "The pose they wanted is in the middle")
        XCTAssertTrue(open.pixel(3, 100).isWhite, "With a border around it")
        picture("paid")
        app.buttons["Two people"].tap()
        picture("list-two")
        app.buttons["Moving"].tap()
        picture("list-moving")
        app.buttons["Sitting"].tap()
        // The row behind the list has the same pose, so tap the one that can be reached.
        for _ in 0..<6 where (try? app.top("Elbows on knees")) == nil { app.swipeUp(velocity: .slow) }
        try app.top("Elbows on knees").tap()
        XCTAssertTrue(app.descendants(matching: .any)["Camera with the outline: Elbows on knees"].firstMatch.waitForExistence(timeout: 4))
        picture("camera-paid-pose")
    }
}
