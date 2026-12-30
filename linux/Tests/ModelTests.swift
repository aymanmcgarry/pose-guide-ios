import AVFoundation
import Photos
import StoreKit
import XCTest
@testable import PoseStencil

@MainActor final class ModelTests: XCTestCase {
    private func pay(_ model: AppModel) async {
        Shop.entitlements = [.verified(month())]
        await model.store.refresh()
        XCTAssertTrue(model.store.paid)
    }
    private func endPlan(_ model: AppModel) async {
        Shop.entitlements = []
        await model.store.refresh()
        XCTAssertFalse(model.store.paid)
    }

    // MARK: Free and paid

    func testAccess() async {
        let poses = PoseCatalog.shared.poses, locked = poses.first { !$0.free }!
        XCTAssertEqual(poses.count, 100)
        let free = Access(paid: false, ownOutlinesMade: 0), used = Access(paid: false, ownOutlinesMade: 1), paid = Access(paid: true, ownOutlinesMade: 9)
        XCTAssertEqual(poses.filter(free.canUse).count, 10)
        XCTAssertEqual(poses.filter(paid.canUse).count, 100)
        XCTAssertFalse(free.canUse(locked))
        XCTAssertTrue(free.canMakeOwnOutline)
        XCTAssertFalse(used.canMakeOwnOutline)
        XCTAssertTrue(paid.canMakeOwnOutline)
        XCTAssertTrue(used.canUse(OutlineMaker.pose(from: outline(), number: 1)), "Your own outlines stay")
    }

    func testTheFreeOutlineIsCountedOnce() async {
        let phone = Phone(), model = phone.open()
        XCTAssertTrue(model.access.canMakeOwnOutline)
        model.keep(outline())
        XCTAssertFalse(model.access.canMakeOwnOutline)
        XCTAssertEqual(model.pose, model.own[0], "The new outline is on the camera")
        XCTAssertNil(model.problem)
        let again = phone.open()
        XCTAssertFalse(again.access.canMakeOwnOutline, "Also after closing")
        XCTAssertEqual(again.own.map(\.title), ["My outline 1"])
        again.delete(again.own[0])
        XCTAssertFalse(again.access.canMakeOwnOutline, "Deleting does not give the free one back")
        XCTAssertEqual(phone.open().own, [])
    }

    /// Outlines made during a plan count too. After it ends there is no free one left, and no name comes twice.
    func testOutlinesMadeWithAPlanCount() async {
        let phone = Phone(), model = phone.open()
        await pay(model)
        for _ in 1...3 { XCTAssertTrue(model.access.canMakeOwnOutline); model.keep(outline()) }
        XCTAssertEqual(model.own.map(\.title), ["My outline 3", "My outline 2", "My outline 1"], "The newest first")
        model.delete(model.own[1])
        model.keep(outline())
        XCTAssertEqual(model.own.map(\.title), ["My outline 4", "My outline 3", "My outline 1"])
        await endPlan(model)
        XCTAssertFalse(model.access.canMakeOwnOutline)
        XCTAssertEqual(model.own.count, 3, "They stay")
        XCTAssertTrue(model.own.allSatisfy(model.access.canUse))
        let next = phone.open()
        XCTAssertFalse(next.access.canMakeOwnOutline)
        XCTAssertEqual(next.own.map(\.title), ["My outline 4", "My outline 3", "My outline 1"], "In the same order")
        next.keep(outline())
        XCTAssertEqual(next.own[0].title, "My outline 5", "The count goes on, it does not jump")
    }

    func testChoosingAPose() async {
        let model = Phone().open(), locked = model.poses.first { !$0.free }!, free = model.poses[3]
        model.placement.offset = CGSize(width: 9, height: 9)
        XCTAssertFalse(model.choose(locked))
        XCTAssertNotEqual(model.pose, locked)
        XCTAssertEqual(model.placement.offset.width, 9, "Nothing happened")
        XCTAssertTrue(model.choose(free))
        XCTAssertEqual(model.pose, free)
        XCTAssertEqual(model.placement, Placement())
        await pay(model)
        XCTAssertTrue(model.choose(locked))
        XCTAssertEqual(model.pose, locked)
    }

    func testAPaidPoseLeavesWhenThePlanEnds() async {
        let phone = Phone(), model = phone.open(), locked = model.poses.first { !$0.free }!
        await pay(model)
        model.select(locked)
        model.leaveLockedPose()
        XCTAssertEqual(model.pose, locked)
        await endPlan(model)
        model.leaveLockedPose()
        XCTAssertEqual(model.pose, model.poses[0])
        XCTAssertEqual(phone.open().pose, model.poses[0])
        model.select(model.poses[2])
        model.leaveLockedPose()
        XCTAssertEqual(model.pose, model.poses[2], "A free pose stays")
    }

    func testTheRowAndNextPose() async {
        let model = Phone().open(), free = model.poses.filter(\.free), locked = model.poses.first { !$0.free }!
        XCTAssertEqual(model.row, free)
        XCTAssertEqual(model.pose, free[0])
        for want in Array(free[1...]) + [free[0], free[1]] { model.nextPose(); XCTAssertEqual(model.pose, want) }
        model.toggleHeart(locked); model.toggleHeart(free[4])
        XCTAssertEqual(model.row, [free[4]] + free.filter { $0 != free[4] }, "Hearts first, nothing twice, and a heart opens nothing")
        model.keep(outline())
        XCTAssertEqual(model.row.first, model.own[0])
        XCTAssertEqual(model.row.count, 11)
        model.nextPose()
        XCTAssertEqual(model.pose, free[4])
        await pay(model)
        XCTAssertEqual(model.row.count, 101)
        XCTAssertEqual(Array(model.row[1...2]), [locked, free[4]])
        // After Swap places the pose is not in the row, so the next one is the first.
        model.select(OutlineMaker.swapPose(from: outline()))
        model.nextPose()
        XCTAssertEqual(model.pose, model.row[0])
    }

    func testHearts() async {
        let phone = Phone(), model = phone.open(), a = model.poses[3], b = model.poses[50]
        model.toggleHeart(a); model.toggleHeart(b)
        XCTAssertTrue(model.hasHeart(a) && model.hasHeart(b))
        XCTAssertFalse(model.hasHeart(model.poses[4]))
        XCTAssertEqual(phone.open().heartPoses, [a, b])
        model.toggleHeart(a)
        XCTAssertEqual(phone.open().heartPoses, [b])
        model.removeHearts()
        XCTAssertEqual(phone.open().heartPoses, [])
        phone.defaults.set(["gone"], forKey: "hearts")
        XCTAssertEqual(phone.open().heartPoses, [])
    }

    // MARK: Saving

    func testEveryChoiceIsKept() async {
        let phone = Phone(), first = phone.open()
        XCTAssertEqual(phone.defaults.integer(forKey: "settingsVersion"), 1)
        XCTAssertFalse(first.started || first.hintDone || first.sawPrice || first.askedRating)
        XCTAssertEqual(first.timer, 0)
        XCTAssertEqual(first.lineColor, .orange)
        XCTAssertTrue(first.thickLine)
        // One at a time, so a choice that is saved under the name of another one shows.
        first.started = true
        var next = phone.open()
        XCTAssertTrue(next.started && !next.hintDone && !next.sawPrice && !next.askedRating)
        first.hintDone = true
        next = phone.open()
        XCTAssertTrue(next.hintDone && !next.sawPrice && !next.askedRating)
        first.sawPrice = true
        next = phone.open()
        XCTAssertTrue(next.sawPrice && !next.askedRating)
        first.askedRating = true
        XCTAssertTrue(phone.open().askedRating)
        first.timer = 10
        next = phone.open()
        XCTAssertEqual(next.timer, 10)
        XCTAssertEqual(next.savedPhotos, 0)
        XCTAssertTrue(next.access.canMakeOwnOutline)
        for color in LineColor.allCases { first.lineColor = color; XCTAssertEqual(phone.open().lineColor, color) }
        first.thickLine = false
        XCTAssertFalse(phone.open().thickLine)
        first.thickLine = true
        XCTAssertTrue(phone.open().thickLine)
        first.select(first.poses[4])
        XCTAssertEqual(phone.open().pose, first.poses[4])
        phone.defaults.set("gone", forKey: "pose"); phone.defaults.set("pink", forKey: "lineColor")
        XCTAssertEqual(phone.open().pose, first.poses[0])
        XCTAssertEqual(phone.open().lineColor, .orange)
    }

    func testAnOutlineThatCannotBeSavedSaysSo() async {
        let phone = Phone(), model = phone.open(outlines: OwnOutlines(file: URL(filePath: "/dev/null/x/outlines.json")))
        XCTAssertNil(model.problem)
        model.keep(outline())
        XCTAssertEqual(model.problem, "Your outline could not be saved. Check that your iPhone has free space.")
        XCTAssertEqual(model.own.count, 1, "It can still be used now")
        model.problem = nil
        model.delete(model.own[0])
        XCTAssertNotNil(model.problem)
    }

    func testDeletingAnOutline() async {
        let phone = Phone(), model = phone.open()
        await pay(model)
        for _ in 1...3 { model.keep(outline()) }
        let used = model.own[0], other = model.own[2]
        XCTAssertEqual(model.pose, used)
        model.delete(other)
        XCTAssertEqual(model.pose, used, "Deleting another one changes nothing on the camera")
        XCTAssertFalse(model.own.contains(other))
        XCTAssertEqual(phone.open().own.count, 2)
        model.delete(used)
        XCTAssertEqual(model.pose, model.poses[0])
        XCTAssertEqual(phone.open().own.map(\.title), ["My outline 2"])
    }

    // MARK: The photo

    func testAPhotoIsSavedAndCounted() async {
        let phone = Phone(), model = phone.open()
        await model.press()
        XCTAssertEqual(model.shot?.outcome, .saved)
        XCTAssertEqual(PHPhotoLibrary.saved, [Data("photo".utf8)])
        XCTAssertEqual(model.camera.engine.takes, 1)
        XCTAssertEqual(OutlineMaker.asked, 2000, "Big enough for the screen, small enough for the memory")
        XCTAssertTrue(model.hintDone)
        XCTAssertFalse(model.capturing)
        XCTAssertNil(model.problem)
        XCTAssertEqual(phone.open().savedPhotos, 1)
        XCTAssertNil(phone.waiting.find(), "It is in Photos, so it does not come back at the next start")
        XCTAssertEqual(try Data(contentsOf: XCTUnwrap(model.shot?.file)), Data("photo".utf8), "Share still finds the file")
        await model.save(model.shot!)
        XCTAssertEqual(PHPhotoLibrary.saved.count, 1, "Not twice")
        model.closeShot()
        XCTAssertNil(model.shot)
    }

    func testAFullPhone() async {
        let phone = Phone(), model = phone.open()
        PHPhotoLibrary.full = true
        await model.press()
        XCTAssertEqual(model.shot?.outcome, .failed)
        XCTAssertEqual(phone.open().savedPhotos, 0)
        XCTAssertNotNil(phone.waiting.find(), "The photo waits")
        PHPhotoLibrary.full = false
        await model.save(model.shot!)
        XCTAssertEqual(model.shot?.outcome, .saved)
        XCTAssertEqual(model.savedPhotos, 1)
        XCTAssertNil(phone.waiting.find())
    }

    /// Apple's question comes only after our own step.
    func testBeforeApplesQuestion() async {
        let phone = Phone(), model = phone.open()
        PHPhotoLibrary.status = .notDetermined
        await model.press()
        XCTAssertEqual(model.shot?.outcome, .asking)
        XCTAssertEqual(PHPhotoLibrary.saved, [])
        PHPhotoLibrary.status = .denied
        await model.save(model.shot!)
        XCTAssertEqual(model.shot?.outcome, .refused)
        XCTAssertNotNil(phone.waiting.find())
        PHPhotoLibrary.status = .limited
        await model.save(model.shot!)
        XCTAssertEqual(model.shot?.outcome, .saved)
    }

    func testADoubleTapSavesOnce() async {
        let model = Phone().open(), shot = photo(.asking)
        PHPhotoLibrary.slow = true
        async let a: Void = model.save(shot)
        async let b: Void = model.save(shot)
        _ = await (a, b)
        XCTAssertEqual(PHPhotoLibrary.saved.count, 1)
        XCTAssertEqual(model.savedPhotos, 1)
        await model.save(photo(.asking))
        XCTAssertEqual(PHPhotoLibrary.saved.count, 2, "The next photo is saved as usual")
    }

    func testAPhotoThatWasNotTaken() async {
        let phone = Phone(), model = phone.open()
        for photo in [nil, Data("bad".utf8)] {
            model.problem = nil
            model.camera.engine.photo = photo
            await model.press()
            XCTAssertEqual(model.problem, "The photo was not taken. Please try again.")
            XCTAssertNil(model.shot)
            XCTAssertFalse(model.capturing)
            XCTAssertFalse(model.hintDone)
        }
    }

    /// The app was closed before the photo was saved.
    func testAnUnsavedPhotoComesBack() async {
        let phone = Phone(), first = phone.open()
        PHPhotoLibrary.full = true
        await first.press()
        PHPhotoLibrary.full = false
        let next = phone.open()
        OutlineMaker.asked = 0
        await next.finishWaitingPhoto()
        XCTAssertEqual(OutlineMaker.asked, 2000)
        XCTAssertEqual(next.shot?.outcome, .saved)
        XCTAssertEqual(PHPhotoLibrary.saved, [Data("photo".utf8)])
        XCTAssertFalse(next.capturing)
        await next.finishWaitingPhoto()
        XCTAssertEqual(PHPhotoLibrary.saved.count, 1)
        let third = phone.open()
        await third.finishWaitingPhoto()
        XCTAssertNil(third.shot)
        // While another photo is on the screen, nothing comes over it.
        _ = phone.waiting.keep(Data("other".utf8))
        let shown = next.shot
        await next.finishWaitingPhoto()
        XCTAssertTrue(next.shot === shown)
        // A file that is no picture goes away for good.
        _ = phone.waiting.keep(Data("bad".utf8))
        await third.finishWaitingPhoto()
        XCTAssertNil(third.shot)
        XCTAssertNil(phone.waiting.find())
        XCTAssertNil(third.problem)
        // Deleting the photo on the screen deletes the waiting one too.
        _ = phone.waiting.keep(Data("other".utf8))
        third.closeShot()
        XCTAssertNil(phone.waiting.find())
    }

    /// The button works only once while a photo is being finished.
    func testNoSecondPhotoWhileOneIsFinished() async {
        let phone = Phone(), model = phone.open()
        _ = phone.waiting.keep(Data("other".utf8))
        PHPhotoLibrary.slow = true
        async let finish: Void = model.finishWaitingPhoto()
        await until { model.capturing }
        XCTAssertTrue(model.capturing)
        await model.press()
        XCTAssertEqual(model.camera.engine.takes, 0)
        await finish
        model.closeShot()
        async let press: Void = model.press()
        await until { model.capturing }
        _ = phone.waiting.keep(Data("other".utf8))
        await model.finishWaitingPhoto()
        XCTAssertNil(model.shot)
        await press
        XCTAssertEqual(model.camera.engine.takes, 1)
    }

    // MARK: The timer

    func testTheTimer() async {
        let model = Phone().open(), clock = ContinuousClock(), start = clock.now
        model.timer = 3
        let press = Task { await model.press() }
        var shown: [Int] = []
        await until { model.countdown != nil }
        while let left = model.countdown, clock.now - start < .seconds(6) {
            if shown.last != left { shown.append(left) }
            XCTAssertEqual(model.camera.engine.takes, 0)
            XCTAssertTrue(model.capturing)
            try? await Task.sleep(for: .milliseconds(5))
        }
        let waited = clock.now - start
        await press.value
        XCTAssertEqual(shown, [3, 2, 1])
        XCTAssertEqual(UIAccessibility.said, ["3", "2", "1"], "Read aloud")
        XCTAssertGreaterThan(waited, .milliseconds(2950))
        XCTAssertLessThan(waited, .milliseconds(3500))
        XCTAssertNotNil(model.shot)
        XCTAssertNil(model.countdown)
        XCTAssertFalse(model.capturing)
    }

    func testStoppingTheTimer() async {
        let model = Phone().open()
        model.timer = 3
        var press = Task { await model.press() }
        await until { model.countdown != nil }
        await model.press()
        XCTAssertEqual(model.countdown, 3, "The second half of a double tap does not stop it")
        try? await Task.sleep(for: .milliseconds(600))
        await model.press()
        XCTAssertNil(model.countdown, "A later tap does")
        await press.value
        XCTAssertNil(model.shot)
        XCTAssertFalse(model.capturing)
        // Leaving the app.
        press = Task { await model.press() }
        await until { model.countdown != nil }
        model.stopCountdown()
        await press.value
        XCTAssertNil(model.shot)
        XCTAssertNil(model.countdown)
        XCTAssertEqual(model.camera.engine.takes, 0)
    }

    private func interrupt(_ camera: Camera, _ reason: AVCaptureSession.InterruptionReason?) async {
        let session = camera.engine.session
        let post = { @Sendable in
            NotificationCenter.default.post(name: AVCaptureSession.wasInterruptedNotification, object: session,
                                            userInfo: reason.map { [AVCaptureSessionInterruptionReasonKey: $0.rawValue] })
        }
        await Task.detached { post() }.value
        await settle()
    }

    func testACallStopsTheTimer() async {
        let model = Phone().open()
        model.timer = 3
        let press = Task { await model.press() }
        await until { model.countdown != nil }
        await interrupt(model.camera, .videoDeviceInUseByAnotherClient)
        XCTAssertEqual(model.camera.pause, .inUse)
        await press.value
        XCTAssertNil(model.shot)
        XCTAssertNil(model.countdown)
        XCTAssertEqual(model.camera.engine.takes, 0)
        model.timer = 0
        await model.press()
        XCTAssertNil(model.shot, "No photo while a call has the camera")
        XCTAssertEqual(model.camera.engine.takes, 0)
    }

    // MARK: Swap places

    func testSwapPlaces() async {
        let phone = Phone(), model = phone.open()
        model.select(model.poses[4])
        await model.press()
        let shot = model.shot!
        var worked = await model.swapPlaces(after: shot)
        XCTAssertFalse(worked, "Nobody in the photo")
        XCTAssertNotNil(model.shot)
        XCTAssertFalse(model.swapHint)
        OutlineMaker.found = outline()
        worked = await model.swapPlaces(after: shot)
        XCTAssertTrue(worked)
        XCTAssertEqual(OutlineMaker.looked, Data("photo".utf8), "It looks at the photo that was just taken")
        XCTAssertTrue(model.pose.isSwap && model.swapHint)
        XCTAssertNil(model.shot)
        XCTAssertTrue(model.access.canUse(model.pose), "Free")
        XCTAssertTrue(model.access.canMakeOwnOutline, "It does not count as an outline of your own")
        XCTAssertEqual(model.own, [])
        XCTAssertEqual(phone.open().pose, model.poses[4], "It lives only until the next pose or start")
        model.select(model.poses[1])
        XCTAssertFalse(model.swapHint)
    }

    func testOnlyUprightSavedPhotosCanSwap() async {
        XCTAssertTrue(photo(.saved).canSwap)
        XCTAssertFalse(photo(.saved, wide: true).canSwap)
        for outcome in [PhotoSaver.Outcome.asking, .refused, .failed] { XCTAssertFalse(photo(outcome).canSwap); XCTAssertFalse(photo(outcome).saved) }
        XCTAssertFalse(Shot(image: UIImage(size: CGSize(width: 30, height: 30)), file: nil, outcome: .saved).canSwap)
    }

    // MARK: The price page and the rating question

    func testThePricePageComesOnce() async {
        let phone = Phone(), model = phone.open()
        XCTAssertFalse(model.shouldShowPrice(after: photo(.saved)), "No price yet")
        await model.store.loadProduct()
        XCTAssertTrue(model.shouldShowPrice(after: photo(.saved)))
        XCTAssertFalse(model.shouldShowPrice(after: photo(.failed)))
        XCTAssertEqual(model.again(after: photo(.saved)), .price)
        for outcome in [PhotoSaver.Outcome.asking, .refused, .failed] { XCTAssertEqual(model.again(after: photo(outcome)), .warn) }
        await pay(model)
        XCTAssertFalse(model.shouldShowPrice(after: photo(.saved)), "Already pays")
        XCTAssertEqual(model.again(after: photo(.saved)), .close)
        await endPlan(model)
        model.sawPrice = true
        XCTAssertFalse(model.shouldShowPrice(after: photo(.saved)))
        XCTAssertEqual(model.again(after: photo(.saved)), .close)
    }

    func testTheRatingQuestion() async {
        let phone = Phone()
        phone.defaults.set(4, forKey: "savedPhotos")
        let model = phone.open()
        XCTAssertFalse(model.shouldAskRating(after: photo(.saved)))
        await model.save(photo(.asking))
        XCTAssertTrue(model.shouldAskRating(after: photo(.saved)), "After the fifth")
        for outcome in [PhotoSaver.Outcome.asking, .refused, .failed] { XCTAssertFalse(model.shouldAskRating(after: photo(outcome))) }
        await model.save(photo(.asking))
        XCTAssertTrue(model.shouldAskRating(after: photo(.saved)), "Or a later one")
        await model.store.loadProduct()
        XCTAssertFalse(model.shouldAskRating(after: photo(.saved)), "Never with the price page")
        model.sawPrice = true
        XCTAssertTrue(model.shouldAskRating(after: photo(.saved)))
        model.askedRating = true
        XCTAssertFalse(model.shouldAskRating(after: photo(.saved)))
    }

    // MARK: What the screens say

    func testWordsAfterAPhoto() async {
        let head: [PhotoSaver.Outcome: String] = [.saved: "Nothing to fix", .asking: "Ready to save", .failed: "Not saved yet", .refused: "Not saved yet"]
        let words: [PhotoSaver.Outcome: String] = [
            .saved: "Saved to Photos. No watermark.", .asking: "Your iPhone asks next if the app may add photos. It cannot see your other photos.",
            .failed: "The photo could not be saved. Check that your iPhone has free space.", .refused: "Adding to Photos is turned off. You can still share this photo.",
        ]
        for (outcome, text) in head {
            XCTAssertEqual(photo(outcome).headline(nobody: false), text)
            XCTAssertEqual(photo(outcome).message(nobody: false), words[outcome])
        }
        XCTAssertEqual(photo(.saved).headline(nobody: true), "Photo saved")
        XCTAssertEqual(photo(.saved).message(nobody: true), "No person was found in this photo, so there is no outline to swap.")
    }

    func testTheLineOnTheCamera() async {
        let model = Phone().open()
        XCTAssertEqual(model.hint(tipsOpen: false, over: false), "Drag or pinch the outline")
        XCTAssertNil(model.hint(tipsOpen: true, over: false))
        XCTAssertNil(model.hint(tipsOpen: false, over: true))
        model.swapHint = true
        XCTAssertEqual(model.hint(tipsOpen: false, over: true), "Hand over the phone, then stand in the outline")
        XCTAssertNil(model.hint(tipsOpen: true, over: true))
        model.swapHint = false; model.hintDone = true
        XCTAssertNil(model.hint(tipsOpen: false, over: false))
    }

    func testWordsOnTheCameraButtons() async {
        let model = Phone().open(), camera = model.camera
        XCTAssertEqual(model.timerWords.shown, "Timer"); XCTAssertEqual(model.timerWords.read, "Timer, off")
        model.timer = 3
        XCTAssertEqual(model.timerWords.shown, "3 s"); XCTAssertEqual(model.timerWords.read, "Timer, 3 seconds")
        model.timer = 1
        XCTAssertEqual(model.timerWords.shown, "1 s")
        XCTAssertEqual([0, 3, 10].map(model.timerChoice), ["No timer", "3 seconds", "10 seconds"])
        XCTAssertEqual([camera.flashIcon, camera.flashWords, camera.switchWords], ["bolt.slash", "Flash, off", "Use the front camera"])
        camera.toggleFlash()
        await camera.swap()
        XCTAssertEqual([camera.flashIcon, camera.flashWords, camera.switchWords], ["bolt.fill", "Flash, on", "Use the back camera"])
    }

    func testLineColors() async {
        XCTAssertEqual(LineColor.allCases.map(\.color), [.vermilion, .gold, .cobalt, .white])
        XCTAssertEqual(LineColor.allCases.map(\.edge), [.white, .navy, .white, .navy])
        XCTAssertEqual(LineColor.allCases.map(\.id), ["orange", "gold", "blue", "white"])
    }

    func testTheCardsOfTheList() async {
        let poses = PoseCatalog.shared.poses
        XCTAssertEqual(PoseCard.rows(of: Array(poses.prefix(12))).map { $0.map(\.index) }, [[0], [1, 2], [3, 4], [5], [6, 7], [8, 9], [10], [11]])
        XCTAssertEqual(PoseCard.rows(of: poses).flatMap { $0 }.map(\.pose), poses)
        XCTAssertEqual(PoseCard.rows(of: []), [])
    }

    // MARK: The camera

    /// Leaving the app stops the timer and the camera. Coming back looks at everything that may have changed.
    func testLeavingAndComingBack() async {
        AVCaptureDevice.status = .authorized
        let phone = Phone(), model = phone.open()
        await model.scene(.active)
        XCTAssertFalse(model.camera.ready, "Not under the first screen")
        model.started = true
        await model.camera.start()
        model.countdown = 2
        await model.scene(.inactive)
        XCTAssertEqual(model.countdown, 2, "A look at the notifications stops nothing")
        XCTAssertTrue(model.camera.ready)
        await model.scene(.background)
        XCTAssertNil(model.countdown)
        XCTAssertFalse(model.camera.ready)
        XCTAssertEqual(model.camera.engine.log.last, "stop")
        AVCaptureDevice.status = .denied
        await model.scene(.active)
        XCTAssertEqual(model.camera.permission, .refused)
        XCTAssertFalse(model.camera.ready)
        AVCaptureDevice.status = .authorized
        // The plan ended in the meantime, with a paid pose on the camera.
        let paid = model.poses.first { !$0.free }!
        model.select(paid)
        await model.scene(.background)
        XCTAssertEqual(model.pose, paid)
        await model.scene(.active)
        XCTAssertTrue(model.camera.ready)
        XCTAssertEqual(model.camera.engine.log.last, "back")
        XCTAssertEqual(model.pose, model.poses[0])
        // A plan that started in the meantime opens it.
        Shop.entitlements = [.verified(month())]
        model.select(paid)
        await model.scene(.active)
        XCTAssertTrue(model.store.paid)
        XCTAssertEqual(model.pose, paid)
    }

    func testAMessageIsShownOnce() async {
        let model = Phone().open()
        XCTAssertNil(model.takeProblem())
        model.problem = "Full"
        XCTAssertEqual(model.takeProblem(), "Full")
        XCTAssertNil(model.problem)
    }

    func testCameraPermission() async {
        _ = Phone()
        for (status, want) in [(AVCaptureDevice.Status.authorized, Camera.Permission.allowed), (.notDetermined, .unknown), (.denied, .refused), (.restricted, .refused)] {
            AVCaptureDevice.status = status
            XCTAssertEqual(Camera().permission, want)
        }
        AVCaptureDevice.status = .denied
        let refused = Camera()
        await refused.ask()
        XCTAssertEqual(AVCaptureDevice.asked, 0, "Apple asks only once")
        await refused.start()
        XCTAssertFalse(refused.ready)
        XCTAssertEqual(refused.engine.log, [])
        AVCaptureDevice.status = .notDetermined
        let camera = Camera()
        await camera.ask()
        XCTAssertEqual(AVCaptureDevice.asked, 1)
        XCTAssertEqual(camera.permission, .allowed)
        XCTAssertFalse(camera.ready)
        await camera.start()
        XCTAssertTrue(camera.ready)
        XCTAssertEqual(camera.zooms, [0.5, 1, 2])
        XCTAssertEqual(camera.engine.log, ["back"])
        // Turned on later in Settings.
        AVCaptureDevice.status = .authorized
        refused.readPermission()
        XCTAssertEqual(refused.permission, .allowed)
        camera.stop()
        XCTAssertEqual(camera.engine.log.last, "stop")
    }

    func testLensesAndFlash() async {
        _ = Phone()
        let camera = Camera()
        XCTAssertEqual(camera.zooms, [1], "No lens button before the camera runs")
        await camera.start()
        XCTAssertEqual(camera.zoom, 1)
        for want in [2, 0.5, 1, 2] {
            camera.nextZoom()
            XCTAssertEqual(camera.zoom, want)
            XCTAssertEqual(camera.engine.log.last, "zoom \(Double(want))")
        }
        await camera.swap()
        XCTAssertTrue(camera.front)
        XCTAssertEqual(camera.zoom, 1)
        XCTAssertEqual(camera.zooms, [1])
        XCTAssertEqual(camera.engine.log.last, "front")
        camera.nextZoom()
        XCTAssertEqual(camera.zoom, 1)
        await camera.swap()
        XCTAssertFalse(camera.front)
        XCTAssertFalse(camera.flash)
        camera.engine.photo = Data("photo".utf8)
        let photo = await camera.capture()
        XCTAssertEqual(photo, Data("photo".utf8))
        XCTAssertEqual(camera.engine.log.last, "photo")
        camera.toggleFlash()
        XCTAssertTrue(camera.flash)
        _ = await camera.capture()
        XCTAssertEqual(camera.engine.log.last, "flash")
    }

    /// Apple's page first. Pressed again soon, or while it is still said to be open: the browser. Later: Apple's page once more.
    func testThePlanPage() async {
        var page = PlanPage()
        let start = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertFalse(page.press(at: start))
        XCTAssertTrue(page.open)
        XCTAssertTrue(page.press(at: start + 100), "Still open after a long time, so it never came")
        XCTAssertFalse(page.open)
        XCTAssertFalse(page.press(at: start + 101), "After the browser it begins anew")
        page.open = false
        XCTAssertTrue(page.press(at: start + 115))
        XCTAssertFalse(page.press(at: start + 200))
        page.open = false
        XCTAssertFalse(page.press(at: start + 215), "Closed by hand and wanted once more")
        XCTAssertTrue(page.open)
    }

    func testPauses() async {
        _ = Phone()
        let wants: [(AVCaptureSession.InterruptionReason?, Camera.Pause?)] = [
            (.videoDeviceInUseByAnotherClient, .inUse), (.videoDeviceNotAvailableWithMultipleForegroundApps, .inUse), (.videoDeviceNotAvailableDueToSystemPressure, .tooWarm),
            (.videoDeviceNotAvailableInBackground, nil), (.audioDeviceInUseByAnotherClient, nil), (nil, nil),
        ]
        let camera = Camera()
        for (reason, want) in wants {
            XCTAssertEqual(Camera.pause(for: reason), want)
            await interrupt(camera, reason)
            XCTAssertEqual(camera.pause, want)
        }
        await interrupt(camera, .videoDeviceInUseByAnotherClient)
        let session = camera.engine.session
        await Task.detached { _ = NotificationCenter.default.post(name: AVCaptureSession.interruptionEndedNotification, object: session) }.value
        await settle()
        XCTAssertNil(camera.pause, "It comes back by itself")
        await interrupt(camera, .videoDeviceInUseByAnotherClient)
        session.isInterrupted = true
        await camera.start()
        XCTAssertEqual(camera.pause, .inUse)
        session.isInterrupted = false
        await camera.start()
        XCTAssertNil(camera.pause)
        XCTAssertEqual(Camera.Pause.inUse.message, "Another app or a call is using the camera. The camera comes back when that ends.")
        XCTAssertEqual(Camera.Pause.tooWarm.message, "Your iPhone is too warm for the camera. Let it cool down for a few minutes.")
    }
}
