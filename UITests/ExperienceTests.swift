import StoreKitTest
import XCTest

final class ExperienceTests: XCTestCase {
    /// A plan bought by an earlier test would open every pose here, so each test starts with an empty test store.
    /// The test store can add a purchase a moment later (a payment that is tried again), so look until it stays empty.
    override func setUp() {
        continueAfterFailure = false
        guard Walk.purchases, let session = try? SKTestSession(configurationFileNamed: "Store") else { return }
        session.resetToDefaultState()
        for _ in 0..<10 {
            session.clearTransactions()
            Thread.sleep(forTimeInterval: 0.3)
            if session.allTransactions().isEmpty { return }
        }
        XCTFail("The test store still holds a purchase")
    }

    @MainActor func testClosingTheAppKeepsThePlace() throws {
        let app = Walk.app(fresh: true)
        app.launch()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Next pose"].waitForExistence(timeout: 8))
        app.buttons["Next pose"].tap()
        app.buttons["Next pose"].tap()
        app.buttons["Timer, off"].tap()
        app.buttons["10 seconds"].tap()
        app.buttons["Use the front camera"].tap()
        XCTAssertTrue(app.buttons["Use the back camera"].waitForExistence(timeout: 3))
        app.terminate()

        let again = Walk.app()
        again.launch()
        // No welcome screen a second time, and the same pose and timer.
        XCTAssertTrue(again.buttons["Timer, 10 seconds"].waitForExistence(timeout: 8))
        XCTAssertFalse(again.buttons["Continue"].exists)
        XCTAssertTrue(again.descendants(matching: .any)["Camera with the outline: Walking"].firstMatch.exists)
    }

    @MainActor func testDoubleTapTakesOnePhotoAndKeepsTheTimer() throws {
        let app = Walk.app(fresh: true, ["-timer", "10"])
        app.launch()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Take photo"].pixel(18, 38).isWhite, "A round button")
        let view = app.descendants(matching: .any)["Camera with the outline: Hand on hip"].firstMatch, middle = CGRect(x: view.frame.width / 2 - 55, y: view.frame.height / 2 - 50, width: 110, height: 40)
        let before = Look(view).share(middle, \.isWhite)
        app.buttons["Take photo"].doubleTap()
        XCTAssertTrue(app.buttons["Stop the timer"].waitForExistence(timeout: 2))
        let during = Look(view).share(middle, \.isWhite)
        Walk.picture("numbers")
        XCTAssertGreaterThan(during, before + 0.08, "Large numbers on the picture")
        XCTAssertFalse(app.buttons["Stop the timer"].pixel(18, 38).isWhite, "A square")
        app.buttons["Stop the timer"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Again"].exists)
    }

    @MainActor func testRefusedCameraIsNotADeadEnd() throws {
        let app = Walk.app(fresh: true, ["-camera", "refused", "-started", "YES"])
        app.launch()
        XCTAssertTrue(app.staticTexts["The camera is turned off"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Turn it on in Settings"].exists)
        app.buttons["Browse poses instead"].tap()
        XCTAssertTrue(app.buttons["Hand on hip"].waitForExistence(timeout: 5))
        try app.top("Close").tap()
        XCTAssertTrue(app.staticTexts["The camera is turned off"].waitForExistence(timeout: 5))
    }

    @MainActor func testRefusingPhotosStillShowsAndShares() throws {
        let app = Walk.app(fresh: true)
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.staticTexts["Ready to save"].waitForExistence(timeout: 12), "Our own step comes before Apple's question")
        app.answerPhotoQuestion(allow: false)
        XCTAssertTrue(app.buttons["Turn it on in Settings"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Share"].exists)
        Walk.picture("not-saved")
        // Again asks first, and keeping the photo really keeps it.
        app.buttons["Again"].tap()
        XCTAssertTrue(app.buttons["Keep it"].waitForExistence(timeout: 5))
        Walk.picture("not-saved-leaving")
        app.buttons["Keep it"].tap()
        XCTAssertTrue(app.buttons["Keep it"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.images["Your photo"].exists)
        XCTAssertTrue(app.buttons["Share"].exists)
        app.buttons["Again"].tap()
        XCTAssertTrue(app.buttons["Delete photo"].waitForExistence(timeout: 5))
        app.buttons["Delete photo"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["This photo is not saved."].waitForNonExistence(timeout: 5))
        app.terminate()

        let again = Walk.app()
        again.launch()
        XCTAssertTrue(again.buttons["Take photo"].waitForExistence(timeout: 8))
        sleep(3)
        XCTAssertFalse(again.images["Your photo"].exists, "A deleted photo must not come back")
    }

    /// Rule 52: from the first open to a finished photo within two minutes.
    @MainActor func testFirstPhotoWithinTwoMinutes() throws {
        let app = Walk.app(fresh: true)
        app.resetAuthorizationStatus(for: .photos)
        let start = Date()
        app.launch()
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Next pose"].tap()
        app.buttons["Take photo"].tap()
        app.answerPhotoQuestion(allow: true)
        XCTAssertTrue(app.staticTexts["Saved to Photos. No watermark."].waitForExistence(timeout: 10))
        let seconds = Date().timeIntervalSince(start)
        print("RANDOM first photo after \(Int(seconds)) seconds")
        XCTAssertLessThan(seconds, 120)
    }

    /// The person in the photo takes the phone and gets an outline of themselves for the other person.
    @MainActor func testSwapPlaces() throws {
        let app = Walk.app(fresh: true, ["-started", "YES"])
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Take photo"].tap()
        app.answerPhotoQuestion(allow: true)
        XCTAssertTrue(app.buttons["Swap places"].waitForExistence(timeout: 12))
        app.buttons["Swap places"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["Camera with the outline: Your turn"].firstMatch.waitForExistence(timeout: 8))
        sleep(1)
        Walk.picture("swap")
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.staticTexts["Saved to Photos. No watermark."].waitForExistence(timeout: 12))
        app.terminate()

        // The swap is over after a restart, and the pose from before is back.
        let again = Walk.app(["-started", "YES"])
        again.launch()
        XCTAssertTrue(again.buttons["Take photo"].waitForExistence(timeout: 8))
        XCTAssertFalse(again.descendants(matching: .any)["Camera with the outline: Your turn"].firstMatch.exists)
    }

    /// The line at the bottom covers the feet, so it leaves by itself, and for good after the first photo.
    @MainActor func testTheHintGoesAway() throws {
        let app = Walk.app(fresh: true, ["-started", "YES"])
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        let camera = app.descendants(matching: .any)["Camera with the outline: Hand on hip"].firstMatch
        XCTAssertEqual(camera.value as? String, "Drag or pinch the outline")
        sleep(8)
        XCTAssertEqual(camera.value as? String ?? "", "", "It leaves by itself")
        Walk.picture("hint-gone")
        app.buttons["Take photo"].tap()
        app.answerPhotoQuestion(allow: true)
        XCTAssertTrue(app.staticTexts["Saved to Photos. No watermark."].waitForExistence(timeout: 12))
        app.terminate()

        let again = Walk.app(["-started", "YES"])
        again.launch()
        XCTAssertTrue(again.buttons["Take photo"].waitForExistence(timeout: 8))
        XCTAssertEqual(again.descendants(matching: .any)["Camera with the outline: Hand on hip"].firstMatch.value as? String ?? "", "")
        Walk.picture("hint-gone-next-start")
    }

    @MainActor func testSwapWithNobodyInThePhoto() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-nobody", "YES", "-slow", "YES"])
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Take photo"].tap()
        app.answerPhotoQuestion(allow: true)
        XCTAssertTrue(app.buttons["Swap places"].waitForExistence(timeout: 12))
        XCTAssertTrue(app.buttons["Swap places"].isEnabled)
        app.buttons["Swap places"].tap()
        XCTAssertFalse(app.buttons["Swap places"].isEnabled, "Only once")
        XCTAssertTrue(app.staticTexts["No person was found in this photo, so there is no outline to swap."].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Photo saved"].exists)
        XCTAssertFalse(app.staticTexts["Nothing to fix"].exists)
        XCTAssertFalse(app.buttons["Swap places"].exists)
        XCTAssertTrue(app.buttons["Again"].exists)
        Walk.picture("nobody")
    }

    @MainActor func testTipsFlashAndLens() throws {
        let app = Walk.app(fresh: true, ["-started", "YES"])
        app.launch()
        XCTAssertTrue(app.buttons["How to pose"].waitForExistence(timeout: 8))
        app.buttons["Flash, off"].tap()
        XCTAssertTrue(app.buttons["Flash, on"].waitForExistence(timeout: 3))
        app.buttons["Zoom, 1×"].tap()
        XCTAssertTrue(app.buttons["Zoom, 2×"].waitForExistence(timeout: 3))
        app.buttons["Zoom, 2×"].tap()
        XCTAssertTrue(app.buttons["Zoom, 0.5×"].waitForExistence(timeout: 3))
        app.buttons["How to pose"].tap()
        let tips = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Put your weight on one leg.'")).firstMatch
        XCTAssertTrue(tips.waitForExistence(timeout: 3))
        Walk.picture("tips")
        app.buttons["Next pose"].tap()
        XCTAssertTrue(app.buttons["How to pose"].waitForExistence(timeout: 3), "A new pose closes the tips")
    }

    /// Apple's rating question: not after the fourth saved photo, once after the fifth.
    @MainActor func testRatingQuestionComesOnceAfterTheFifthPhoto() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-sawPrice", "YES", "-savedPhotos", "3"], rating: true)
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        let question = XCUIApplication(bundleIdentifier: "com.apple.springboard").staticTexts.matching(NSPredicate(format: "label CONTAINS 'Enjoying'")).firstMatch
        let inside = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Enjoying'")).firstMatch
        for photo in 4...5 {
            XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
            app.buttons["Take photo"].tap()
            if photo == 4 { app.answerPhotoQuestion(allow: true) }
            XCTAssertTrue(app.staticTexts["Saved to Photos. No watermark."].waitForExistence(timeout: 12))
            sleep(5)
            Walk.picture("rating-\(photo)")
            // The iOS 27 simulator has no store and never shows Apple's question, so there only the fourth photo counts.
            if Walk.purchases || photo == 4 { XCTAssertEqual(question.exists || inside.exists, photo == 5) }
            if photo == 4 { app.buttons["Again"].tap() }
        }
        app.terminate()

        let again = Walk.app(["-started", "YES", "-sawPrice", "YES"], rating: true)
        again.launch()
        XCTAssertTrue(again.buttons["Take photo"].waitForExistence(timeout: 8))
        again.buttons["Take photo"].tap()
        XCTAssertTrue(again.staticTexts["Saved to Photos. No watermark."].waitForExistence(timeout: 12))
        sleep(5)
        XCTAssertFalse(question.exists || again.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Enjoying'")).firstMatch.exists, "Once only")
    }

    /// The phone is full, then the app is closed. The photo is still there at the next start, and saves once there is room.
    @MainActor func testFullPhoneAndClosingKeepThePhoto() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-saving", "full"])
        app.launch()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.staticTexts["The photo could not be saved. Check that your iPhone has free space."].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Share"].exists)
        Walk.picture("phone-full")
        app.buttons["Again"].tap()
        XCTAssertTrue(app.buttons["Delete photo"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Keep it"].exists)
        Walk.picture("phone-full-leaving")
        app.terminate()

        let again = Walk.app(["-started", "YES"])
        again.launch()
        again.answerPhotoQuestion(allow: true)
        XCTAssertTrue(again.staticTexts["Saved to Photos. No watermark."].waitForExistence(timeout: 10))
        again.terminate()

        let third = Walk.app(["-started", "YES"])
        third.launch()
        XCTAssertTrue(third.buttons["Take photo"].waitForExistence(timeout: 8))
        sleep(2)
        XCTAssertFalse(third.buttons["Again"].exists, "A saved photo must not come back")
    }

    /// Going to another app during the timer must not take a photo later.
    @MainActor func testLeavingStopsTheTimer() throws {
        // Ten seconds: on a slow Mac three were over before iOS had left the app.
        let app = Walk.app(fresh: true, ["-started", "YES", "-timer", "10"])
        app.launch()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.buttons["Stop the timer"].waitForExistence(timeout: 2))
        XCUIDevice.shared.press(.home)
        sleep(11)
        app.activate()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 5))
        sleep(2)
        XCTAssertFalse(app.buttons["Again"].exists)
    }

    @MainActor func testPausedCameraSaysWhy() throws {
        for (reason, words) in ["call": "Another app or a call", "warm": "Your iPhone is too warm"] {
            let app = Walk.app(fresh: true, ["-started", "YES", "-pause", reason])
            app.launch()
            let view = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
            XCTAssertTrue(view.waitForExistence(timeout: 8))
            XCTAssertFalse(app.buttons["Take photo"].isEnabled)
            XCTAssertTrue(view.pixel(6, 120).isNavy, "The picture is covered")
            Walk.picture("paused-" + reason)
        }
    }

    /// Own outlines can be sent and deleted without a plan.
    @MainActor func testOutlinesCanBeSentAndDeleted() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-screen", "outlines"])
        app.launch()
        XCTAssertTrue(app.staticTexts["My outline 3"].waitForExistence(timeout: 8))
        app.buttons["Send outline"].firstMatch.tap()
        let sheet = app.otherElements["ActivityListView"]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        Walk.picture("send-outline")
        app.terminate()

        let again = Walk.app(["-started", "YES", "-screen", "settings"])
        again.launch()
        XCTAssertTrue(again.buttons["My outlines"].waitForExistence(timeout: 8))
        XCTAssertTrue(again.descendants(matching: .any)["Send feedback"].firstMatch.exists)
        again.buttons["My outlines"].tap()
        XCTAssertTrue(again.staticTexts["My outline 3"].waitForExistence(timeout: 5))
        again.buttons["Delete outline"].firstMatch.tap()
        XCTAssertTrue(again.staticTexts["Delete this outline? It cannot be brought back."].waitForExistence(timeout: 5))
        try again.top("Delete outline").tap()
        XCTAssertTrue(again.staticTexts["My outline 3"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(again.staticTexts["My outline 2"].exists)
        again.terminate()

        let third = Walk.app(["-started", "YES", "-screen", "settings"])
        third.launch()
        XCTAssertTrue(third.buttons["My outlines"].waitForExistence(timeout: 8))
        third.buttons["My outlines"].tap()
        XCTAssertTrue(third.staticTexts["My outline 2"].waitForExistence(timeout: 5))
        XCTAssertTrue(third.staticTexts["My outline 1"].exists)
        XCTAssertFalse(third.staticTexts["My outline 3"].exists, "A deleted outline must not come back")
        try third.top("Close").tap()
        XCTAssertTrue(third.staticTexts["My outline 2"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(third.buttons["Restore purchase"].isHittable)
    }

    /// The color and width of the line are chosen in Settings and are still there after closing the app.
    @MainActor func testLineChoicesStayAfterClosing() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-screen", "settings"])
        app.launch()
        XCTAssertTrue(app.buttons["Blue"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Blue"].isSelected)
        app.buttons["Blue"].tap()
        let thick = app.switches["Thick outline"].firstMatch
        XCTAssertEqual(thick.value as? String, "1")
        // The switch itself is at the right end of the row.
        thick.coordinate(withNormalizedOffset: .init(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(thick.value as? String, "0")
        app.terminate()

        let again = Walk.app(["-started", "YES", "-screen", "settings"])
        again.launch()
        XCTAssertTrue(again.buttons["Blue"].waitForExistence(timeout: 8))
        XCTAssertTrue(again.buttons["Blue"].isSelected)
        XCTAssertEqual(again.switches["Thick outline"].firstMatch.value as? String, "0")
    }

    /// Hearts stay after closing the app, fill their own list, lead the row under the camera, and can be sent or removed.
    @MainActor func testHearts() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-screen", "list"])
        app.launch()
        XCTAssertTrue(app.buttons["Heart for Walking"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Hearts"].exists)
        XCTAssertFalse(app.buttons["Heart for Walking"].pixel(22, 23).isNavy)
        app.buttons["Heart for Walking"].tap()
        XCTAssertTrue(app.buttons["Hearts"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Heart for Walking"].pixel(22, 23).isNavy, "The heart is filled")
        XCTAssertFalse(app.buttons["Hearts"].pixel(18, 23).isWhite)
        XCTAssertTrue(app.buttons["Heart for Walking"].isSelected)
        Walk.picture("heart-in-list")
        app.terminate()

        let again = Walk.app(["-started", "YES", "-screen", "list"])
        again.launch()
        again.buttons["Hearts"].tap()
        XCTAssertTrue(again.buttons["Walking"].waitForExistence(timeout: 5))
        XCTAssertFalse(again.buttons["Hand on hip"].isHittable)
        XCTAssertTrue(again.buttons["Hearts"].pixel(18, 23).isWhite, "The heart of the open tab is filled")
        Walk.picture("hearts")
        again.buttons["Settings"].tap()
        XCTAssertTrue(again.buttons["Hearts, 1"].waitForExistence(timeout: 5))
        again.buttons["Hearts, 1"].tap()
        XCTAssertTrue(again.buttons["Send the list"].waitForExistence(timeout: 5))
        Walk.picture("hearts-menu")
        again.buttons["Remove all hearts"].tap()
        XCTAssertTrue(again.buttons["Keep them"].waitForExistence(timeout: 5))
        Walk.picture("hearts-remove")
        again.buttons["Keep them"].tap()
        XCTAssertTrue(again.buttons["Keep them"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(again.buttons["Hearts, 1"].exists, "Nothing goes before the person says so")
        again.buttons["Hearts, 1"].tap()
        XCTAssertTrue(again.buttons["Remove all hearts"].waitForExistence(timeout: 5))
        again.buttons["Remove all hearts"].tap()
        XCTAssertTrue(again.buttons["Keep them"].waitForExistence(timeout: 5))
        try again.top("Remove all hearts").tap()
        XCTAssertTrue(again.buttons["Hearts, 1"].waitForNonExistence(timeout: 5))
        again.terminate()

        let third = Walk.app(["-started", "YES", "-screen", "list"])
        third.launch()
        XCTAssertTrue(third.buttons["Heart for Walking"].waitForExistence(timeout: 8))
        XCTAssertFalse(third.buttons["Hearts"].exists, "Removed hearts must not come back")
    }

    /// One free outline from a photo. The next one opens the paid screen, and the first one stays.
    @MainActor func testFreeOutlineLimitAndDelete() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-screen", "own"])
        app.launch()
        XCTAssertTrue(app.buttons["Use it"].waitForExistence(timeout: 10))
        app.buttons["Use it"].doubleTap()
        app.terminate()

        let again = Walk.app(["-started", "YES"])
        again.launch()
        XCTAssertTrue(again.descendants(matching: .any)["Camera with the outline: My outline 1"].firstMatch.waitForExistence(timeout: 8))
        again.buttons["All poses"].tap()
        XCTAssertTrue(again.buttons["Copy a pose from my photo"].waitForExistence(timeout: 5))
        XCTAssertFalse(again.buttons["My outline 2"].exists)
        Walk.picture("own-in-list")
        // From another pose back to the own one.
        try again.top("Hand on hip").tap()
        XCTAssertTrue(again.descendants(matching: .any)["Camera with the outline: Hand on hip"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(again.buttons["Copy a pose from my photo"].waitForNonExistence(timeout: 5), "Choosing a pose closes the list")
        again.buttons["All poses"].tap()
        XCTAssertTrue(again.buttons["Copy a pose from my photo"].waitForExistence(timeout: 5))
        sleep(1)
        try again.top("My outline 1").tap()
        XCTAssertTrue(again.descendants(matching: .any)["Camera with the outline: My outline 1"].firstMatch.waitForExistence(timeout: 5))
        again.buttons["All poses"].tap()
        XCTAssertTrue(again.buttons["Copy a pose from my photo"].waitForExistence(timeout: 5))
        sleep(1)
        again.buttons["Copy a pose from my photo"].tap()
        XCTAssertTrue(again.buttons["Not now"].waitForExistence(timeout: 5))
        again.buttons["Not now"].tap()
        sleep(1)
        try again.top("My outline 1").press(forDuration: 1.2)
        XCTAssertTrue(again.buttons["Delete outline"].waitForExistence(timeout: 5))
        again.buttons["Delete outline"].tap()
        XCTAssertTrue(again.buttons["Hand on hip"].waitForExistence(timeout: 5))
        sleep(1)
        XCTAssertFalse(again.buttons["My outline 1"].exists)
        again.terminate()

        // The deleted outline stays away, and deleting it does not give the free one back.
        let third = Walk.app(["-started", "YES", "-screen", "list"])
        third.launch()
        XCTAssertTrue(third.buttons["Copy a pose from my photo"].waitForExistence(timeout: 8))
        XCTAssertFalse(third.buttons["My outline 1"].exists)
        third.buttons["Copy a pose from my photo"].tap()
        XCTAssertTrue(third.buttons["Not now"].waitForExistence(timeout: 5))
    }

    @MainActor func testStoreDownAndNothingToRestore() async throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let app = Walk.app(fresh: true, ["-started", "YES", "-screen", "paywall"])
        app.launch()
        let button = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Try again'")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 8))
        button.tap()
        XCTAssertTrue(app.staticTexts["The App Store could not be reached. Check your connection and try again."].waitForExistence(timeout: 8))
        Walk.picture("store-down")
        XCTAssertTrue(app.descendants(matching: .any)["The price did not load"].firstMatch.exists)
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        app.buttons["Restore"].tap()
        XCTAssertTrue(app.staticTexts["No running plan was found for this Apple Account."].waitForExistence(timeout: 20))
    }

    /// The app as it is now has no list of new poses. After an update it does, with the latest set on top.
    @MainActor func testNewPosesAfterAnUpdate() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-screen", "list"])
        app.launch()
        XCTAssertTrue(app.buttons["Standing"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["New each month"].exists)
        app.terminate()
        let later = Walk.app(fresh: true, ["-started", "YES", "-screen", "list"], updated: true)
        later.launch()
        later.buttons["New each month"].tap()
        XCTAssertTrue(later.staticTexts["Dance floor"].waitForExistence(timeout: 5))
        Walk.picture("new-after-updates")
        later.buttons["Sway, locked"].tap()
        XCTAssertTrue(later.buttons["Not now"].waitForExistence(timeout: 5))
        Walk.picture("paywall-after-updates")
    }

    /// Cancelling, and then the last day, while the app is open.
    @MainActor func testPlanEndsWhileTheAppIsOpen() throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        let app = Walk.app(fresh: true, ["-started", "YES", "-screen", "paywall"])
        app.launch()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        buy.tap()
        XCTAssertTrue(app.buttons["All poses"].waitForExistence(timeout: 15))
        app.buttons["All poses"].tap()
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Renews '")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Manage subscription"].exists)
        Walk.picture("plan-renews")
        app.buttons["Restore purchase"].tap()
        XCTAssertTrue(app.staticTexts["Your plan is back. Every pose is open."].waitForExistence(timeout: 20))
        try session.disableAutoRenewForTransaction(identifier: numericCast(XCTUnwrap(session.allTransactions().first).identifier))
        let cancelled = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Cancelled. Open until '")).firstMatch
        // The test store does not always send the news. Coming back to the app looks again.
        if !cancelled.waitForExistence(timeout: 15) { XCUIDevice.shared.press(.home); app.activate() }
        XCTAssertTrue(cancelled.waitForExistence(timeout: 15))
        Walk.picture("plan-cancelled")
        let end = try XCTUnwrap(session.allTransactions().first?.expirationDate), day = DateFormatter()
        day.locale = Locale(identifier: "en_US"); day.dateFormat = "MMMM d"
        XCTAssertEqual(cancelled.label, "Cancelled. Open until " + day.string(from: end))
        try session.expireSubscription(productIdentifier: "app.posestencil.ios.monthly")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Open every pose'")).firstMatch.waitForExistence(timeout: 15))
        Walk.picture("plan-ended")
    }

    /// Subscribes, and puts a paid pose on the camera.
    @MainActor private func subscribeAndChoose(_ session: SKTestSession, cancelled: Bool) throws -> XCUIApplication {
        let app = Walk.app(fresh: true, ["-started", "YES"])
        app.launch()
        XCTAssertTrue(app.buttons["All poses"].waitForExistence(timeout: 8))
        app.buttons["All poses"].tap()
        XCTAssertTrue(app.buttons["Sitting"].waitForExistence(timeout: 5))
        app.buttons["Sitting"].tap()
        app.scroll(to: "Elbows on knees, locked").tap()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        buy.tap()
        XCTAssertTrue(app.staticTexts["Every pose is open"].waitForExistence(timeout: 15))
        if cancelled { try session.disableAutoRenewForTransaction(identifier: numericCast(XCTUnwrap(session.allTransactions().first).identifier)) }
        // The price page has left and the list has scrolled to the pose.
        sleep(2)
        for _ in 0..<6 where (try? app.top("Elbows on knees")) == nil { app.swipeUp(velocity: .slow) }
        try app.top("Elbows on knees").tap()
        XCTAssertTrue(app.descendants(matching: .any)["Camera with the outline: Elbows on knees"].firstMatch.waitForExistence(timeout: 5))
        return app
    }

    /// The last day comes while a paid pose is on the camera, and nobody touches the iPhone.
    @MainActor func testPaidPoseLeavesTheCameraWhenThePlanEnds() throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.timeRate = .oneRenewalEveryThirtySeconds
        let app = try subscribeAndChoose(session, cancelled: true)
        XCTAssertTrue(app.descendants(matching: .any)["Camera with the outline: Hand on hip"].firstMatch.waitForExistence(timeout: 90))
        Walk.picture("plan-ended-on-camera")
        app.buttons["All poses"].tap()
        XCTAssertTrue(app.buttons["Sitting"].waitForExistence(timeout: 5))
        app.buttons["Sitting"].tap()
        XCTAssertTrue(app.scroll(to: "Elbows on knees, locked").exists)
    }

    /// Closing the app loses nothing that was paid for. If the plan ends while it is closed, the next start has a free pose.
    @MainActor func testPlanStaysAfterClosingAndEndsWhileClosed() throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        let app = try subscribeAndChoose(session, cancelled: false)
        app.terminate()

        let again = Walk.app(["-started", "YES"])
        again.launch()
        XCTAssertTrue(again.buttons["Take photo"].waitForExistence(timeout: 8))
        sleep(8)
        XCTAssertTrue(again.descendants(matching: .any)["Camera with the outline: Elbows on knees"].firstMatch.exists)
        if again.frame.height > 700 { XCTAssertTrue(again.frame.contains(again.buttons["Elbows on knees"].firstMatch.frame), "The row shows the paid pose once the plan is confirmed") }
        again.terminate()
        try session.expireSubscription(productIdentifier: "app.posestencil.ios.monthly")

        let third = Walk.app(["-started", "YES"])
        third.launch()
        XCTAssertTrue(third.descendants(matching: .any)["Camera with the outline: Hand on hip"].firstMatch.waitForExistence(timeout: 20))
    }

    @MainActor func testWaitingForAParent() throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.askToBuyEnabled = true
        let app = Walk.app(fresh: true, ["-started", "YES", "-screen", "paywall"])
        app.launch()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        buy.tap()
        XCTAssertTrue(app.staticTexts["Waiting for approval. The poses open as soon as it is approved."].waitForExistence(timeout: 10))
        Walk.picture("waiting")
        let asked = try XCTUnwrap(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: numericCast(asked.identifier))
        XCTAssertTrue(app.buttons["Not now"].waitForNonExistence(timeout: 15))
    }

    /// Settings and Privacy follow the largest text size, and everything can still be reached.
    @MainActor func testLargestText() throws {
        for screen in ["settings", "privacy", "paywall", "welcome", "camera", "list", "new", "outlines"] {
            let app = Walk.app(fresh: true, ["-started", screen == "welcome" ? "NO" : "YES", "-screen", screen,
                                             "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"], updated: screen == "new")
            app.launch()
            XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 8))
            sleep(1)
            Walk.picture("largest-" + screen)
            if screen == "list" {
                for name in ["Copy a pose from my photo", "Settings", "Close"] { XCTAssertTrue(app.frame.contains(try app.top(name).frame), name) }
            }
            if screen == "paywall" { for name in ["Not now", "Restore", "Terms", "Privacy", "Close"] { XCTAssertNotNil(try app.top(name)) } }
        }
    }

    /// The words in Settings and My outlines really grow with the text size of the iPhone.
    @MainActor func testRowsGrow() throws {
        let words = ["settings": ["Outline color", "Thick outline", "Restore purchase", "Privacy", "Help", "Send feedback", "Terms"],
                     "paidsettings": ["Manage subscription"], "outlines": ["My outline 1"]]
        for (screen, names) in words {
            var heights: [[CGFloat]] = []
            for size in ["UICTContentSizeCategoryL", "UICTContentSizeCategoryAccessibilityXXXL"] {
                let app = Walk.app(fresh: true, ["-started", "YES", "-screen", screen, "-UIPreferredContentSizeCategoryName", size])
                app.launch()
                XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 8))
                heights.append(names.map { name in
                    let text = app.staticTexts[name].firstMatch
                    for _ in 0..<8 where !text.exists { app.swipeUp(velocity: .slow) }
                    XCTAssertTrue(text.exists, name)
                    return text.frame.height
                })
            }
            for (i, name) in names.enumerated() { XCTAssertGreaterThan(heights[1][i], heights[0][i] * 2, name) }
        }
    }

    /// The waiting languages, on every screen. Only the languages build has them.
    @MainActor func testEveryLanguage() throws {
        let words = ["es-MX": "Continuar", "pt-BR": "Continuar", "ja": "続ける", "de": "Weiter", "fr": "Continuer",
                     "es": "Continuar", "it": "Continua", "ko": "계속", "zh-Hant": "繼續", "ar": "متابعة"]
        let countries = ["ja": "ja_JP", "de": "de_DE", "fr": "fr_FR", "es": "es_ES", "it": "it_IT", "ko": "ko_KR", "zh-Hant": "zh_TW", "es-MX": "es_MX", "pt-BR": "pt_BR", "ar": "ar_SA"]
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LANGUAGES"] == "1", "Only in the languages build")
        for (language, open) in words {
            for screen in ["welcome", "camera", "list", "new", "paywall", "settings", "privacy", "refused", "asking", "result", "own", "paidlist", "paidsettings", "outlines"] {
                let app = Walk.app(fresh: true, ["-started", screen == "welcome" ? "NO" : "YES", "-screen", screen, "-AppleLanguages", "(\(language))", "-AppleLocale", countries[language]!], updated: screen == "new")
                app.launch()
                XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 8))
                if screen == "welcome" { XCTAssertTrue(app.buttons[open].waitForExistence(timeout: 5), language) }
                sleep(1)
                Walk.picture("\(language)-\(screen)")
            }
        }
    }

    /// Every text twice as long, the way Apple suggests testing for other languages. Text that is not doubled cannot be translated.
    @MainActor func testLongerLanguages() throws {
        for screen in ["welcome", "camera", "list", "new", "paywall", "settings", "privacy", "asking", "result", "own", "outlines"] {
            let app = Walk.app(fresh: true, ["-started", screen == "welcome" ? "NO" : "YES", "-screen", screen, "-NSDoubleLocalizedStrings", "YES"], updated: screen == "new")
            app.launch()
            XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 8))
            sleep(1)
            Walk.picture("double-" + screen)
        }
    }

    /// Apple's own check for weak contrast, small buttons, cut-off text and buttons without a name.
    @MainActor func testAppleAccessibilityCheck() throws {
        continueAfterFailure = true
        var found: [String] = []
        for screen in ["welcome", "camera", "list", "new", "paywall", "settings", "privacy", "refused", "asking", "result", "own", "paidlist", "paidsettings", "outlines"] {
            // Without the hint, because it fades away while Apple's check is measuring the camera screen.
            let app = Walk.app(fresh: true, ["-started", screen == "welcome" ? "NO" : "YES", "-hintDone", "YES", "-screen", screen], updated: screen == "new")
            app.launch()
            XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 8))
            sleep(1)
            let before = found.count
            try app.performAccessibilityAudit { issue in
                // Written exceptions. Screens built around one big picture grow their text only so far (see steadyText).
                // And Apple measures a pose card or the camera as one picture, so ContrastTests measures their words instead.
                // Rows that move the button under the words at large sizes confuse Apple's check. testRowsGrow measures those.
                if issue.auditType == .dynamicType, screen != "privacy" { return true }
                if issue.auditType == .contrast, ["camera", "list", "new", "paidlist"].contains(screen), (issue.element?.frame.height ?? 0) > 200 { return true }
                found.append("\(screen) | \(issue.auditType.rawValue) | \(issue.compactDescription) | \(issue.element?.label ?? "-") | \(issue.element?.frame ?? .zero)")
                return true
            }
            if found.count > before { Walk.picture("check-\(screen)") }
        }
        Walk.write("accessibility.txt", found.joined(separator: "\n"))
        XCTAssertEqual(found, [])
    }

    /// Random taps, the same ones each run, so a crash can be repeated.
    @MainActor func testRandomTapping() throws {
        let seconds = Double(ProcessInfo.processInfo.environment["RANDOM_SECONDS"] ?? "") ?? 0
        try XCTSkipIf(seconds == 0, "Runs only on the main iPhone")
        for round in 1...3 {
            var seed = UInt64(round) &* 0x9E37_79B9_7F4A_7C15
            func next() -> Double {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                return Double(seed % 10_000) / 10_000
            }
            let app = Walk.app(fresh: true)
            app.launch()
            let end = Date().addingTimeInterval(seconds)
            var taps = 0
            while Date() < end {
                let spot = app.coordinate(withNormalizedOffset: CGVector(dx: next(), dy: 0.03 + next() * 0.94))
                if next() < 0.12 { app.swipeUp(velocity: .fast) } else { spot.tap() }
                taps += 1
                XCTAssertNotEqual(app.state, .notRunning, "Crashed in round \(round) after \(taps) taps")
                if app.state != .runningForeground { app.activate() }
            }
            print("RANDOM round \(round): \(taps) taps")
            Walk.picture("random-\(round)")
            XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 5), "Stuck in round \(round)")
        }
    }
}
