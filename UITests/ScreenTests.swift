import StoreKitTest
import XCTest

/// Every button and every "if" that the bigger tests pass by. `scripts/every_if.py` breaks each of them and looks which test notices.
extension ExperienceTests {
    /// Where the outline lies: right, down, percent, mirrored, and whether the camera runs. The app tells it with `-lies YES`.
    @MainActor private func lies(_ app: XCUIApplication) -> [Int] {
        app.staticTexts["lies"].firstMatch.label.split(separator: " ").compactMap { Int($0) }
    }

    @MainActor private func camera(_ app: XCUIApplication, _ pose: String) -> XCUIElement {
        app.descendants(matching: .any)["Camera with the outline: \(pose)"].firstMatch
    }

    @MainActor private func start(_ more: [String]) -> XCUIApplication {
        let app = Walk.app(fresh: true, ["-started", "YES"] + more)
        app.launch()
        return app
    }

    // MARK: The camera

    @MainActor func testMovingTheOutline() throws {
        let app = start(["-lies", "YES"]), view = camera(app, "Hand on hip")
        XCTAssertTrue(view.waitForExistence(timeout: 8))
        sleep(1)
        XCTAssertEqual(lies(app), [0, 0, 100, 0, 1])
        XCTAssertEqual(view.value as? String, "Drag or pinch the outline")
        func drag() { view.coordinate(withNormalizedOffset: .init(dx: 0.4, dy: 0.6)).press(forDuration: 0.1, thenDragTo: view.coordinate(withNormalizedOffset: .init(dx: 0.55, dy: 0.5))) }
        drag()
        let once = lies(app)
        XCTAssertGreaterThan(once[0], 30); XCTAssertLessThan(once[1], -25)
        XCTAssertEqual(view.value as? String ?? "", "", "Whoever has moved it needs no help")
        drag()
        let twice = lies(app)
        XCTAssertEqual(twice[0], once[0] * 2, accuracy: 12, "It goes on from where it was")
        XCTAssertEqual(twice[1], once[1] * 2, accuracy: 12)
        app.buttons["Flip the outline"].tap()
        XCTAssertEqual(lies(app)[3], 1)
        view.doubleTap()
        sleep(1)
        XCTAssertEqual(lies(app), [0, 0, 100, 1, 1], "Back in its place, still mirrored")
        app.terminate()
        let again = Walk.app(["-started", "YES"])
        again.launch()
        XCTAssertTrue(camera(again, "Hand on hip").waitForExistence(timeout: 8))
        XCTAssertEqual(camera(again, "Hand on hip").value as? String ?? "", "")
    }

    @MainActor func testPinchingTheOutline() throws {
        let app = start(["-lies", "YES"]), view = camera(app, "Hand on hip")
        XCTAssertTrue(view.waitForExistence(timeout: 8))
        sleep(1)
        view.pinch(withScale: 0.8, velocity: -1)
        let once = lies(app)[2]
        XCTAssertLessThan(once, 97)
        XCTAssertEqual(view.value as? String ?? "", "")
        view.pinch(withScale: 0.8, velocity: -1)
        XCTAssertLessThan(lies(app)[2], once - 3, "It goes on from the size it had")
        app.terminate()
        let again = Walk.app(["-started", "YES"])
        again.launch()
        XCTAssertTrue(camera(again, "Hand on hip").waitForExistence(timeout: 8))
        XCTAssertEqual(camera(again, "Hand on hip").value as? String ?? "", "")
    }

    /// After swapping places the line at the bottom stays longer, because the phone changes hands. Moving the outline ends it.
    @MainActor func testTheLineAfterSwapping() throws {
        for way in ["wait", "drag", "pinch"] {
            let app = start(["-hintDone", "YES"])
            app.resetAuthorizationStatus(for: .photos)
            app.launch()
            XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
            app.buttons["Take photo"].tap()
            app.answerPhotoQuestion(allow: true)
            XCTAssertTrue(app.buttons["Swap places"].waitForExistence(timeout: 12))
            app.buttons["Swap places"].tap()
            let view = camera(app, "Your turn")
            XCTAssertTrue(view.waitForExistence(timeout: 8))
            sleep(way == "wait" ? 7 : 1)
            XCTAssertNotEqual(view.value as? String ?? "", "")
            if way == "wait" { sleep(8) }
            if way == "drag" { view.swipeUp() }
            if way == "pinch" { view.pinch(withScale: 0.8, velocity: -1) }
            XCTAssertEqual(view.value as? String ?? "", "", way)
            app.terminate()
        }
    }

    @MainActor func testTimerAndCameraButtons() throws {
        let app = start([])
        XCTAssertTrue(app.buttons["Timer, off"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Use the front camera"].exists)
        XCTAssertFalse(app.buttons["No timer"].exists)
        app.buttons["Timer, off"].tap()
        XCTAssertTrue(app.buttons["No timer"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["No timer"].isSelected)
        XCTAssertFalse(app.buttons["10 seconds"].isSelected)
        XCTAssertTrue(app.buttons["No timer"].pixel(4, 4).isNavy)
        XCTAssertFalse(app.buttons["10 seconds"].pixel(4, 4).isNavy)
        app.buttons["10 seconds"].tap()
        XCTAssertTrue(app.buttons["Timer, 10 seconds"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons["No timer"].exists)
        app.buttons["Timer, 10 seconds"].tap()
        XCTAssertTrue(app.buttons["10 seconds"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["10 seconds"].isSelected)
        app.buttons["No timer"].tap()
        XCTAssertTrue(app.buttons["Timer, off"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Take photo"].isEnabled)
        // With the tips open their text has the room to itself.
        XCTAssertEqual(app.buttons["How to pose"].frame.width, 44, accuracy: 1)
        app.buttons["How to pose"].tap()
        XCTAssertTrue(app.buttons["Flash, off"].waitForNonExistence(timeout: 3))
        XCTAssertFalse(app.buttons["Zoom, 1×"].exists)
        XCTAssertEqual(camera(app, "Hand on hip").value as? String ?? "", "")
        let tips = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Put your weight on one leg.'")).firstMatch
        XCTAssertGreaterThan(tips.frame.width, 150, "The words are on the screen, not only read aloud")
        tips.tap()
        XCTAssertTrue(app.buttons["Flash, off"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Zoom, 1×"].exists)
        app.buttons["Use the front camera"].tap()
        XCTAssertTrue(app.buttons["Use the back camera"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Zoom, 1×"].waitForNonExistence(timeout: 3), "One lens, so nothing to choose")
    }

    /// The row under the camera marks the pose in use and brings it into view.
    @MainActor func testTheRowFollowsThePose() throws {
        let app = start([])
        XCTAssertTrue(camera(app, "Hand on hip").waitForExistence(timeout: 8))
        try XCTSkipIf(app.frame.height < 700, "Short screens have no row")
        XCTAssertTrue(app.buttons["Walking"].exists)
        XCTAssertTrue(app.buttons["Hand on hip"].isSelected)
        XCTAssertTrue(app.buttons["Hand on hip"].pixel(1.5, 20).isNavy)
        app.buttons["Walking"].tap()
        XCTAssertTrue(camera(app, "Walking").waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["Walking"].isSelected)
        XCTAssertFalse(app.buttons["Hand on hip"].isSelected)
        XCTAssertFalse(app.buttons["Hand on hip"].pixel(1.5, 20).isNavy)
        for _ in 0..<12 {
            app.buttons["Next pose"].tap()
            sleep(1)
            let chosen = app.buttons.matching(NSPredicate(format: "selected == YES")).firstMatch
            XCTAssertTrue(chosen.exists && app.frame.insetBy(dx: -1, dy: 0).contains(chosen.frame), "\(chosen.label) \(chosen.frame)")
        }
        // The last pose of the row is in view at the next start too.
        let name = "Against a wall"
        for _ in 0..<12 where !camera(app, name).exists { app.buttons["Next pose"].tap(); usleep(400_000) }
        XCTAssertTrue(camera(app, name).exists)
        app.terminate()
        let again = Walk.app(["-started", "YES"])
        again.launch()
        XCTAssertTrue(again.buttons[name].waitForExistence(timeout: 8), name)
        XCTAssertTrue(again.frame.insetBy(dx: -1, dy: 0).contains(again.buttons[name].frame), name)
    }

    @MainActor func testAPhotoThatWasNotTaken() throws {
        let app = start(["-photo", "none"])
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.staticTexts["The photo was not taken. Please try again."].waitForExistence(timeout: 5))
        Walk.picture("photo-not-taken")
        app.buttons["OK"].tap()
        XCTAssertTrue(app.buttons["OK"].waitForNonExistence(timeout: 5))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.buttons["OK"].waitForExistence(timeout: 5), "It says so every time")
    }

    // MARK: After the photo

    @MainActor func testTryAgainSavesThePhoto() throws {
        let app = start(["-saving", "once", "-sawPrice", "YES"])
        app.resetAuthorizationStatus(for: .photos)
        app.launch()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Swap places"].exists)
        app.buttons["Try again"].tap()
        let ask = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if ask.waitForExistence(timeout: 12) { ask.buttons.element(boundBy: ask.buttons.count - 1).tap() }
        XCTAssertTrue(app.staticTexts["Saved to Photos. No watermark."].waitForExistence(timeout: 12))
        XCTAssertFalse(app.buttons["Try again"].exists)
        XCTAssertFalse(app.buttons["Turn it on in Settings"].exists)
        app.buttons["Again"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 5), "Straight back, without a question")
    }

    @MainActor func testTheWaysToSettings() throws {
        let settings = XCUIApplication(bundleIdentifier: "com.apple.Preferences")
        let app = start(["-screen", "refused"])
        XCTAssertTrue(app.buttons["Turn it on in Settings"].waitForExistence(timeout: 8))
        app.buttons["Turn it on in Settings"].tap()
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10))
        settings.terminate()
        let photo = start([])
        photo.resetAuthorizationStatus(for: .photos)
        photo.launch()
        XCTAssertTrue(photo.buttons["Take photo"].waitForExistence(timeout: 8))
        photo.buttons["Take photo"].tap()
        photo.answerPhotoQuestion(allow: false)
        XCTAssertTrue(photo.buttons["Turn it on in Settings"].waitForExistence(timeout: 10))
        photo.buttons["Turn it on in Settings"].tap()
        XCTAssertTrue(settings.wait(for: .runningForeground, timeout: 10))
        settings.terminate()
    }

    // MARK: The list

    @MainActor func testTheListOfPoses() throws {
        let app = start(["-screen", "list"]), wide = app.frame.width
        let first = app.buttons.matching(identifier: "Hand on hip").allElementsBoundByIndex.last!
        XCTAssertTrue(first.waitForExistence(timeout: 8))
        sleep(1)
        let card = try app.top("Hand on hip")
        XCTAssertEqual(card.frame.width, wide, accuracy: 1, "Every sixth card has the row to itself")
        XCTAssertTrue(app.buttons["All"].isSelected)
        XCTAssertFalse(app.buttons["Sitting"].isSelected)
        XCTAssertFalse(app.staticTexts["Every pose is open"].exists)
        // A wide card has the person at the side and the name in large letters at the bottom.
        if app.frame.width > 390 {
            let look = Look(card), shirt = card.pixel(290, 112)
            XCTAssertTrue(shirt.r > 180 && shirt.g < 110 && shirt.b < 90, "\(shirt)")
            XCTAssertGreaterThan(look.share(CGRect(x: 18, y: 120, width: 110, height: 70), \.isWhite), 0.15)
            XCTAssertGreaterThan(app.buttons["Copy a pose from my photo"].frame.width, 110, "A picture and words")
            // Only a pose of the plan has a lock under its heart.
            let lock = CGRect(x: 158, y: 52, width: 24, height: 18)
            XCTAssertTrue(Look(app.buttons["Arms crossed"].firstMatch).isPlain(lock))
            XCTAssertTrue(Look(app.buttons["Arms crossed"].firstMatch).isPlain(CGRect(x: 14, y: 40, width: 20, height: 60)), "A small card has the person in the middle")
        }
        app.swipeUp(velocity: .slow)
        let locked = app.scroll(to: "Hands in hair, locked").exists ? app.buttons["Hands in hair, locked"].firstMatch : app.buttons.matching(NSPredicate(format: "label ENDSWITH ', locked'")).firstMatch
        XCTAssertLessThan(locked.frame.width, wide)
        if app.frame.width > 390 {
            // One that is in view from top to bottom.
            let area = CGRect(x: 0, y: app.buttons["Sitting"].frame.maxY, width: wide, height: app.frame.maxY - app.buttons["Sitting"].frame.maxY)
            let clear = { app.buttons.matching(NSPredicate(format: "label ENDSWITH ', locked'")).allElementsBoundByIndex.first { $0.frame.width < wide - 1 && area.contains($0.frame) } }
            for _ in 0..<4 where clear() == nil { app.swipeUp(velocity: .slow) }
            XCTAssertFalse(Look(try XCTUnwrap(clear())).isPlain(CGRect(x: 158, y: 48, width: 38, height: 26)), "The lock")
        }
        app.swipeUp()
        app.buttons["Two people"].tap()
        XCTAssertTrue(app.buttons["Two people"].isSelected)
        XCTAssertFalse(app.buttons["All"].isSelected)
        app.swipeUp(); app.swipeUp()
        app.buttons["Sitting"].tap()
        sleep(1)
        let tabs = app.buttons["Sitting"].frame.maxY
        let top = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.frame.height > 200 }.map(\.frame.minY).min() ?? 0
        XCTAssertEqual(top, tabs, accuracy: 12, "Another tab begins at its top")
        XCTAssertEqual(try app.top("On the floor").frame.minY, tabs, accuracy: 12, "And with its first pose")
        app.buttons["Settings"].tap()
        XCTAssertTrue(app.buttons["Restore purchase"].waitForExistence(timeout: 5))
        try app.top("Close").tap()
        XCTAssertTrue(app.buttons["Restore purchase"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Sitting"].isSelected)
        try app.top("Close").tap()
        XCTAssertTrue(app.buttons["Sitting"].waitForNonExistence(timeout: 5))
    }

    /// Taking the last heart away in the list of hearts goes back to all poses. With one left it stays.
    @MainActor func testTakingHeartsAway() throws {
        let app = start(["-screen", "list"])
        for name in ["Hand on hip", "Arms crossed"] {
            XCTAssertTrue(app.buttons["Heart for \(name)"].waitForExistence(timeout: 8))
            app.buttons["Heart for \(name)"].tap()
        }
        XCTAssertFalse(app.buttons["Hearts"].isSelected)
        app.buttons["Hearts"].tap()
        XCTAssertTrue(app.buttons["Heart for Walking"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Hearts"].isSelected)
        app.buttons["Heart for Hand on hip"].tap()
        XCTAssertTrue(app.buttons["Heart for Hand on hip"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Heart for Arms crossed"].exists)
        app.buttons["Heart for Arms crossed"].tap()
        XCTAssertTrue(app.buttons["Heart for Walking"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["All"].isSelected)
        XCTAssertFalse(app.buttons["Hearts"].exists)
    }

    @MainActor private func pickAPhoto(_ app: XCUIApplication) {
        let photo = app.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info' OR label BEGINSWITH 'Photo, '")).firstMatch
        if !photo.waitForExistence(timeout: 60) {
            // Was the tap lost, or does the button do nothing any more? The second would be our fault.
            Walk.picture("picker-missing")
            app.buttons["Copy a pose from my photo"].tap()
            let late = photo.waitForExistence(timeout: 60)
            Walk.picture("picker-missing-again")
            XCTFail(late ? "Apple's photo picker came only after a second tap" : "Apple's photo picker did not come, also not after a second tap")
        }
        // The picker is another app inside ours. Its photos cannot be tapped as elements, only at their place on the screen.
        // The first time the photos still move while it loads, so try again when it stays open.
        for _ in 0..<4 where photo.exists {
            sleep(2)
            Walk.picture("photo-picker")
            let place = photo.frame
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: place.midX, dy: place.midY)).tap()
            _ = photo.waitForNonExistence(timeout: 5)
        }
        XCTAssertFalse(photo.exists, "The picker closes after a photo is chosen")
    }

    /// Apple's example photos show flowers and water, so nobody is found in them. The message has to come up over the list, every time.
    @MainActor func testAPhotoWithoutAnOutline() throws {
        let app = start(["-screen", "list"])
        XCTAssertTrue(app.buttons["Copy a pose from my photo"].waitForExistence(timeout: 8))
        for time in 1...2 {
            app.buttons["Copy a pose from my photo"].tap()
            pickAPhoto(app)
            let told = app.staticTexts["Something went wrong"].waitForExistence(timeout: 40)
            Walk.picture("no-outline-\(time)")
            XCTAssertTrue(told, "Time \(time)")
            app.buttons["OK"].tap()
            XCTAssertTrue(app.staticTexts["Something went wrong"].waitForNonExistence(timeout: 5))
            XCTAssertFalse(app.staticTexts["Finding the person"].exists)
            _ = try app.top("Hand on hip")
        }
    }

    @MainActor func testFromAPhotoToAnOutline() throws {
        let app = start(["-finds", "YES"])
        XCTAssertTrue(app.buttons["All poses"].waitForExistence(timeout: 8))
        app.buttons["All poses"].tap()
        app.buttons["Copy a pose from my photo"].tap()
        pickAPhoto(app)
        XCTAssertTrue(app.buttons["Pick another"].waitForExistence(timeout: 20))
        app.buttons["Pick another"].tap()
        // Changing one's mind leads back to the list, not to the outline from before.
        XCTAssertTrue(app.images.matching(identifier: "PXGGridLayout-Info").firstMatch.waitForExistence(timeout: 20))
        sleep(2)
        // By the edge above its buttons, which is higher up on a small iPhone.
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: app.frame.height < 700 ? 0.07 : 0.1)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.95)))
        let photos = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        // On iOS 27 the drag scrolls the photos instead, so press the round Close button at the top left.
        if !photos.waitForNonExistence(timeout: 5) { app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 38, dy: 100)).tap() }
        XCTAssertTrue(photos.waitForNonExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Pick another"].exists)
        app.buttons["Copy a pose from my photo"].tap()
        pickAPhoto(app)
        XCTAssertTrue(app.buttons["Use it"].waitForExistence(timeout: 20))
        app.buttons["Use it"].doubleTap()
        XCTAssertTrue(camera(app, "My outline 1").waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Copy a pose from my photo"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["Something went wrong"].exists)
    }

    /// Looking for the person can be stopped, for example when the photo still has to come from iCloud.
    @MainActor func testStoppingTheSearch() throws {
        let app = start(["-finds", "YES", "-slow", "YES", "-screen", "list"])
        XCTAssertTrue(app.buttons["Copy a pose from my photo"].waitForExistence(timeout: 8))
        app.buttons["Copy a pose from my photo"].tap()
        let grid = app.images.matching(identifier: "PXGGridLayout-Info").firstMatch
        XCTAssertTrue(grid.waitForExistence(timeout: 20))
        sleep(3)
        let place = grid.frame
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: place.midX, dy: place.midY)).tap()
        // The spinner keeps the app busy, so this looks at the screen without waiting for it to be still.
        XCTAssertTrue(app.staticTexts["Finding the person"].waitForExistence(timeout: 8))
        Walk.picture("finding")
        try app.top("Close").tap()
        XCTAssertTrue(app.staticTexts["Finding the person"].waitForNonExistence(timeout: 3))
        sleep(9)
        XCTAssertFalse(app.buttons["Use it"].exists, "Stopped is stopped")
        XCTAssertFalse(app.staticTexts["Something went wrong"].exists)
        app.buttons["Copy a pose from my photo"].tap()
        pickAPhoto(app)
        XCTAssertTrue(app.buttons["Use it"].waitForExistence(timeout: 30), "The same photo can be picked again")
    }

    /// The photo goes out as the file it is, at full size.
    @MainActor func testSharingThePhoto() throws {
        let app = start(["-saving", "full"])
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        app.buttons["Take photo"].tap()
        XCTAssertTrue(app.buttons["Share"].waitForExistence(timeout: 12))
        app.buttons["Share"].tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10))
        sleep(2)
        Walk.picture("share-photo")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'JPEG'")).firstMatch.waitForExistence(timeout: 5))
    }

    /// Apple's question about the camera comes after Continue, and only then the camera.
    @MainActor func testTheFirstQuestion() throws {
        let app = Walk.app(fresh: true, ["-camera", "new", "-started", "YES", "-lies", "YES"])
        app.launch()
        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["Take photo"].exists)
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        sleep(1)
        XCTAssertEqual(lies(app).last, 1, "The camera runs")
    }

    /// After paying, the list brings the pose that was tapped to the middle, wherever it was.
    @MainActor func testThePoseThatWasPaidFor() throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        let app = start(["-screen", "list"]), high = app.frame.height
        XCTAssertTrue(app.buttons["Sitting"].waitForExistence(timeout: 8))
        app.buttons["Sitting"].tap()
        let card = app.scroll(to: "Side on a bench, locked")
        // To the bottom edge first.
        let from = app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: high * 0.9 - card.frame.midY)), withVelocity: .slow, thenHoldForDuration: 0.4)
        XCTAssertGreaterThan(card.frame.midY, high * 0.72)
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: card.frame.midX, dy: min(card.frame.midY, high - 40))).tap()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        buy.tap()
        let open = app.buttons["Side on a bench"].firstMatch
        XCTAssertTrue(open.waitForExistence(timeout: 15))
        sleep(2)
        XCTAssertLessThan(open.frame.midY, high * 0.7)
    }

    /// No room for the outline: the app says so on the screen in front, and it can still be used now.
    @MainActor func testAnOutlineThatCannotBeKept() throws {
        let app = start(["-finds", "YES", "-outlinesFull", "YES"]), words = "Your outline could not be saved. Check that your iPhone has free space."
        XCTAssertTrue(app.buttons["All poses"].waitForExistence(timeout: 8))
        app.buttons["All poses"].tap()
        app.buttons["Copy a pose from my photo"].tap()
        pickAPhoto(app)
        XCTAssertTrue(app.buttons["Use it"].waitForExistence(timeout: 20))
        app.buttons["Use it"].tap()
        XCTAssertTrue(app.staticTexts[words].waitForExistence(timeout: 5))
        Walk.picture("outline-not-kept")
        app.buttons["OK"].tap()
        XCTAssertTrue(camera(app, "My outline 1").waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts[words].waitForNonExistence(timeout: 5))
        app.buttons["All poses"].tap()
        sleep(1)
        try app.top("My outline 1").press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Delete outline"].waitForExistence(timeout: 5))
        app.buttons["Delete outline"].tap()
        XCTAssertTrue(app.staticTexts[words].waitForExistence(timeout: 5))
        app.terminate()

        let list = Walk.app(fresh: true, ["-started", "YES", "-outlinesFull", "YES", "-screen", "outlines"])
        list.launch()
        XCTAssertTrue(list.buttons["Delete outline"].firstMatch.waitForExistence(timeout: 8))
        list.buttons["Delete outline"].firstMatch.tap()
        XCTAssertTrue(list.buttons["Keep it"].waitForExistence(timeout: 5))
        try list.top("Delete outline").tap()
        XCTAssertTrue(list.staticTexts[words].waitForExistence(timeout: 5))
        list.buttons["OK"].tap()
        XCTAssertTrue(list.staticTexts[words].waitForNonExistence(timeout: 5))
    }

    @MainActor func testDeletingEveryOutline() throws {
        let app = start(["-screen", "outlines"])
        XCTAssertTrue(app.staticTexts["My outline 3"].waitForExistence(timeout: 8))
        app.terminate()
        let again = Walk.app(["-started", "YES", "-screen", "settings"])
        again.launch()
        XCTAssertTrue(again.buttons["My outlines"].waitForExistence(timeout: 8))
        again.buttons["My outlines"].tap()
        XCTAssertTrue(again.staticTexts["My outline 3"].waitForExistence(timeout: 5))
        again.buttons["Delete outline"].firstMatch.tap()
        XCTAssertTrue(again.buttons["Keep it"].waitForExistence(timeout: 5))
        again.buttons["Keep it"].tap()
        XCTAssertTrue(again.buttons["Keep it"].waitForNonExistence(timeout: 5))
        XCTAssertTrue(again.staticTexts["My outline 3"].exists)
        for left in [2, 1, 0] {
            XCTAssertEqual(again.buttons["Send all of them"].exists, left > 0, "Only for more than one")
            again.buttons["Delete outline"].firstMatch.tap()
            XCTAssertTrue(again.buttons["Keep it"].waitForExistence(timeout: 5))
            try again.top("Delete outline").tap()
            XCTAssertTrue(again.staticTexts["My outline \(3 - (2 - left))"].waitForNonExistence(timeout: 5))
            if left > 0 { XCTAssertTrue(again.staticTexts["My outline 1"].exists) }
        }
        XCTAssertTrue(again.buttons["Restore purchase"].waitForExistence(timeout: 5), "Nothing is left, so back to Settings")
        XCTAssertTrue(again.buttons["Restore purchase"].isHittable)
        XCTAssertFalse(again.buttons["My outlines"].exists)
        XCTAssertFalse(again.buttons["Manage subscription"].exists)
        XCTAssertFalse(again.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Hearts'")).firstMatch.exists)
    }

    // MARK: Settings and the price page

    @MainActor func testTheButtonsInSettings() throws {
        let app = start(["-screen", "settings"])
        XCTAssertTrue(app.buttons["Blue"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["Orange"].isSelected)
        let drawn = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Open every pose'")).firstMatch.pixel(286, 112)
        if app.frame.width > 390 { XCTAssertTrue(drawn.r > 180 && drawn.g < 110 && drawn.b < 90, "Somebody stands in the banner: \(drawn)") }
        XCTAssertTrue(app.buttons["Orange"].pixel(2.5, 22).isNavy)
        app.buttons["Blue"].tap()
        XCTAssertTrue(app.buttons["Blue"].isSelected)
        XCTAssertFalse(app.buttons["Orange"].isSelected)
        XCTAssertFalse(app.buttons["Orange"].pixel(2.5, 22).isNavy)
        let problem = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Your last payment did not go through'")).firstMatch
        XCTAssertFalse(problem.exists)
        app.buttons["Privacy"].tap()
        XCTAssertTrue(app.staticTexts["We collect nothing"].waitForExistence(timeout: 5))
        try app.top("Close").tap()
        XCTAssertTrue(app.staticTexts["We collect nothing"].waitForNonExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Open every pose'")).firstMatch.tap()
        XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 5))
        try app.top("Privacy").tap()
        XCTAssertTrue(app.staticTexts["We collect nothing"].waitForExistence(timeout: 5))
        try app.top("Close").tap()
        XCTAssertTrue(app.staticTexts["We collect nothing"].waitForNonExistence(timeout: 5))
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.buttons["Not now"].waitForNonExistence(timeout: 5))
        try app.top("Close").tap()
        XCTAssertTrue(app.buttons["Restore purchase"].waitForNonExistence(timeout: 5))
    }

    @MainActor func testTermsOpenInTheBrowser() throws {
        let app = start(["-screen", "paywall"])
        XCTAssertTrue(app.buttons["Terms"].waitForExistence(timeout: 8))
        app.buttons["Terms"].tap()
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").wait(for: .runningForeground, timeout: 40))
    }

    /// The price could not be loaded when the app started. The price page asks again by itself.
    @MainActor func testThePriceComesWhenThePageOpens() async throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let app = start(["-screen", "settings"])
        let banner = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Open every pose'")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 8))
        sleep(2)
        XCTAssertTrue(banner.label.contains("A monthly plan"), "No price yet")
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        banner.tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch.waitForExistence(timeout: 10))
    }

    /// While the App Store is busy the button waits. Afterwards it works again, and an old message is gone.
    @MainActor func testTheButtonWaitsForTheAppStore() throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        let app = start(["-screen", "paywall", "-slow", "YES"])
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch, none = app.staticTexts["No running plan was found for this Apple Account."]
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        XCTAssertTrue(buy.isEnabled)
        app.buttons["Restore"].tap()
        let waits = buy.waitForNonExistence(timeout: 5)
        Walk.picture("store-busy")
        XCTAssertTrue(waits, "It shows that something is happening")
        XCTAssertTrue(none.waitForExistence(timeout: 30))
        XCTAssertTrue(buy.waitForExistence(timeout: 3))
        XCTAssertTrue(buy.isEnabled)
        session.askToBuyEnabled = true
        buy.tap()
        XCTAssertTrue(buy.waitForNonExistence(timeout: 5))
        XCTAssertFalse(none.exists, "The old message is gone")
        XCTAssertTrue(app.staticTexts["Waiting for approval. The poses open as soon as it is approved."].waitForExistence(timeout: 30))
        XCTAssertTrue(buy.waitForExistence(timeout: 3))
        XCTAssertTrue(buy.isEnabled)
    }

    /// A month that was not paid: Settings says so and leads to Apple's page.
    @MainActor func testAFailedPaymentInSettings() throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.billingGracePeriodIsEnabled = false
        session.shouldEnterBillingRetryOnRenewal = true
        let app = start(["-screen", "settings"])
        let banner = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Open every pose'")).firstMatch
        let problem = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Your last payment did not go through'")).firstMatch
        XCTAssertTrue(banner.waitForExistence(timeout: 8))
        banner.tap()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        buy.tap()
        XCTAssertTrue(app.staticTexts["Every pose is open"].waitForExistence(timeout: 15))
        XCTAssertFalse(problem.exists)
        XCTAssertTrue(app.buttons["Manage subscription"].exists)
        try session.forceRenewalOfSubscription(productIdentifier: "app.posestencil.ios.monthly")
        XCUIDevice.shared.press(.home)
        app.activate()
        XCTAssertTrue(problem.waitForExistence(timeout: 30))
        XCTAssertTrue(banner.exists, "The poses are closed")
        XCTAssertTrue(app.buttons["Manage subscription"].exists)
        Walk.picture("payment-failed")
        app.buttons["Manage subscription"].tap()
        // The test store is slow now and then, and sometimes it opens nothing at the first tap.
        for i in 1...20 where app.buttons["Restore purchase"].isHittable { usleep(500_000); if i == 10 { app.buttons["Manage subscription"].tap() } }
        XCTAssertFalse(app.buttons["Restore purchase"].isHittable, "Apple's page lies over Settings")
        Walk.picture("manage-subscription")
    }

    /// Apple's page for the plan can stay away without a word. Pressing again opens it in the browser.
    @MainActor func testThePlanPageThatDoesNotCome() throws {
        let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")
        // On a new iPhone the very first start of the browser takes more than a minute on a slow Mac.
        safari.launch()
        safari.terminate()
        let app = start(["-screen", "paidsettings", "-noPlanPage", "YES"])
        XCTAssertTrue(app.buttons["Manage subscription"].waitForExistence(timeout: 8))
        app.buttons["Manage subscription"].tap()
        XCTAssertFalse(safari.wait(for: .runningForeground, timeout: 4), "The first press asks Apple's own page")
        app.buttons["Manage subscription"].tap()
        let came = safari.wait(for: .runningForeground, timeout: 90)
        if !came { Walk.picture("plan-page-in-browser") }
        XCTAssertTrue(came, "The second press opens the browser")
        safari.terminate()
    }

    /// Opening the price page from "My photo" marks no pose afterwards, whatever was tapped before.
    @MainActor func testPayingForMyPhotos() throws {
        try XCTSkipUnless(Walk.purchases)
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        let app = start(["-screen", "list", "-ownMade", "1"])
        XCTAssertTrue(app.buttons["Sitting"].waitForExistence(timeout: 8))
        app.buttons["Sitting"].tap()
        let card = app.scroll(to: "Elbows on knees, locked")
        card.tap()
        XCTAssertTrue(app.buttons["Not now"].waitForExistence(timeout: 5))
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.buttons["Not now"].waitForNonExistence(timeout: 5))
        app.buttons["Copy a pose from my photo"].tap()
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        buy.tap()
        XCTAssertTrue(app.staticTexts["Every pose is open"].waitForExistence(timeout: 15))
        sleep(1)
        XCTAssertFalse(app.buttons["Elbows on knees"].firstMatch.pixel(3, 100).isWhite)
    }
}
