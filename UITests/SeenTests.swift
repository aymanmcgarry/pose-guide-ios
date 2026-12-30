import StoreKitTest
import Vision
import XCTest

/// Everything a person sees on every screen, compared with a record that was looked at by hand (UITests/Seen).
/// A wrong value is easy to miss when something is still there: a price without its sign, or the outline of another pose.
/// After a wanted change, copy the new record from the results of the run (walk/seen-*.json) and look at it before keeping it.
extension ExperienceTests {
    /// Every word, and which buttons are chosen or can be pressed.
    @MainActor private func words(_ app: XCUIApplication) throws -> [String] {
        var out: [String] = []
        func walk(_ element: any XCUIElementSnapshot) {
            let value = (element.value as? String).map { $0 == element.label ? "" : $0 } ?? ""
            if !element.label.isEmpty || !value.isEmpty, element.elementType != .application, element.elementType != .window {
                out.append([element.label, value, element.isSelected ? "chosen" : "", element.isEnabled ? "" : "off"].filter { !$0.isEmpty }.joined(separator: " | "))
            }
            element.children.forEach(walk)
        }
        walk(try app.snapshot())
        return out
    }

    /// The screen as 12 by 26 fields, each with its average color. The clock at the top is left out.
    @MainActor private func colors() -> [Int] {
        let cg = XCUIScreen.main.screenshot().image.cgImage!, across = 12, down = 26, n = 8
        let clock = 180, width = across * n, height = down * n
        let below = cg.cropping(to: CGRect(x: 0, y: clock, width: cg.width, height: cg.height - clock))!
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        context.interpolationQuality = .high
        context.draw(below, in: CGRect(x: 0, y: 0, width: width, height: height))
        var out: [Int] = []
        for row in 0..<down { for column in 0..<across { for part in 0..<3 {
            var sum = 0
            for y in 0..<n { for x in 0..<n { sum += Int(bytes[((row * n + y) * width + column * n + x) * 4 + part]) } }
            out.append(sum / (n * n))
        } } }
        return out
    }

    private struct Record: Codable { var words: [String]; var colors: [Int] }

    /// Compares and says what is different.
    @MainActor private func compare(_ app: XCUIApplication, _ name: String) throws -> [String] {
        let now = Record(words: try words(app), colors: colors())
        Walk.picture("seen-" + name)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        Walk.write("seen-\(name).json", String(decoding: try encoder.encode(now), as: UTF8.self))
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Seen/seen-\(name).json")
        guard let data = try? Data(contentsOf: file) else { return ["\(name): no record yet"] }
        let then = try JSONDecoder().decode(Record.self, from: data)
        var wrong: [String] = []
        for change in now.words.difference(from: then.words) {
            switch change {
            case .insert(_, let word, _): wrong.append("\(name): new \"\(word)\"")
            case .remove(_, let word, _): wrong.append("\(name): gone \"\(word)\"")
            }
        }
        let fields = stride(from: 0, to: min(now.colors.count, then.colors.count), by: 3).filter { i in (0..<3).contains { abs(now.colors[i + $0] - then.colors[i + $0]) > 9 } }
        if !fields.isEmpty { wrong.append("\(name): looks different at " + fields.map { "\($0 / 3 % 12),\($0 / 36)" }.joined(separator: " ")) }
        return wrong
    }

    /// The record is of one iPhone with one iOS.
    @MainActor private func onlyWhereItWasRecorded() throws {
        let system = ProcessInfo.processInfo.operatingSystemVersion, screen = XCUIScreen.main.screenshot().image.size
        try XCTSkipUnless(system.majorVersion == 26 && screen == CGSize(width: 402, height: 874), "The record is of the iPhone 17 with iOS 26")
    }

    @MainActor private func open(_ screen: String, _ more: [String] = [], updated: Bool = false) -> XCUIApplication {
        let app = Walk.app(fresh: true, ["-started", screen == "welcome" ? "NO" : "YES", "-hintDone", "YES", "-screen", screen] + more, updated: updated)
        app.launch()
        XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 8))
        return app
    }

    @MainActor private func see(_ name: String, _ screen: String? = nil, _ more: [String] = [], updated: Bool = false, tabs: [String] = []) throws {
        try onlyWhereItWasRecorded()
        let app = open(screen ?? name, more, updated: updated)
        if screen ?? name == "paywall" { XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Subscribe'")).firstMatch.waitForExistence(timeout: 15)) }
        if screen ?? name == "settings" { XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'a month'")).firstMatch.waitForExistence(timeout: 15)) }
        sleep(3)
        var wrong = try compare(app, name)
        for tab in tabs {
            app.buttons[tab].tap()
            sleep(1)
            wrong += try compare(app, "\(name)-\(tab.lowercased().replacingOccurrences(of: " ", with: "-"))")
        }
        XCTAssertEqual(wrong, [])
    }

    @MainActor func testSeeingWelcome() throws { try see("welcome") }
    @MainActor func testSeeingTheCamera() throws { try see("camera") }
    @MainActor func testSeeingOtherChoices() throws { try see("choices", "camera", ["-lineColor", "blue", "-pose", "walk", "-timer", "10"]) }
    @MainActor func testSeeingTips() throws { try see("tips") }
    @MainActor func testSeeingTheSwap() throws { try see("swap") }
    @MainActor func testSeeingACall() throws { try see("call", "camera", ["-pause", "call"]) }
    @MainActor func testSeeingTooWarm() throws { try see("warm", "camera", ["-pause", "warm"]) }
    @MainActor func testSeeingARefusedCamera() throws { try see("refused") }
    @MainActor func testSeeingTheQuestion() throws { try see("asking") }
    @MainActor func testSeeingTheResult() throws { try see("result") }
    @MainActor func testSeeingAnOwnOutline() throws { try see("own", nil, ["-lineColor", "gold"]) }
    /// Hearts in another order than the list, one of them on a pose of the plan.
    @MainActor func testSeeingTheList() throws { try see("list", nil, ["-hearts", "(walk, back, cross)"], tabs: ["Hearts", "Sitting", "Two people"]) }
    @MainActor func testSeeingThePaidList() throws { try see("paidlist") }
    @MainActor func testSeeingNewPoses() throws { try see("new", updated: true) }
    @MainActor func testSeeingThePrice() throws { try see("paywall") }
    @MainActor func testSeeingThePriceLater() throws {
        try see("paywall-later", "paywall", updated: true)
        // Only the newest ten, in the last of 16 rows, are white.
        let app = open("paywall", updated: true), poses = app.descendants(matching: .any)["Every pose. Ten of them are free."].firstMatch
        XCTAssertTrue(poses.waitForExistence(timeout: 8))
        sleep(3)
        let look = Look(poses), size = poses.frame.size
        XCTAssertEqual(look.share(CGRect(x: 0, y: 0, width: size.width, height: size.height * 15 / 16), \.isWhite), 0)
        XCTAssertGreaterThan(look.share(CGRect(x: 0, y: size.height * 15 / 16, width: size.width, height: size.height / 16), \.isWhite), 0.03)
    }
    @MainActor func testSeeingSettings() throws { try see("settings", nil, ["-hearts", "(walk, back, cross)"]) }
    @MainActor func testSeeingPaidSettings() throws { try see("paidsettings") }
    @MainActor func testSeeingPrivacy() throws { try see("privacy") }
    @MainActor func testSeeingMyOutlines() throws { try see("outlines") }

    @MainActor func testSeeingLargeSettings() throws { try see("settings-large", "settings", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL", "-hearts", "(walk, back, cross)"]) }
    /// Three own outlines on top of the list, each with its own drawing.
    @MainActor func testSeeingOwnOutlinesInTheList() throws {
        try onlyWhereItWasRecorded()
        let first = open("outlines")
        XCTAssertTrue(first.staticTexts["My outline 3"].waitForExistence(timeout: 8))
        first.terminate()
        let app = Walk.app(["-started", "YES", "-hintDone", "YES", "-screen", "list"])
        app.launch()
        XCTAssertTrue(app.buttons["My outline 3"].waitForExistence(timeout: 8))
        sleep(3)
        XCTAssertEqual(try compare(app, "ownlist"), [])
    }

    private struct Listed: Decodable { var title: String; var group: String; var free: Bool? }
    private struct Month: Decodable { var poses: [Listed] }

    /// Every card of the open list from top to bottom, two beside each other from left to right.
    @MainActor private func cards(_ app: XCUIApplication, until count: Int) throws -> [String] {
        var names: [String] = [], still = 0
        while still < 2, names.count < count + 5 {
            var found: [(CGRect, String)] = []
            func walk(_ element: any XCUIElementSnapshot) {
                if element.elementType == .button, abs(element.frame.height - 210) < 2 { found.append((element.frame, element.label)) }
                element.children.forEach(walk)
            }
            walk(try app.snapshot())
            let new = found.sorted { abs($0.0.minY - $1.0.minY) > 5 ? $0.0.minY < $1.0.minY : $0.0.minX < $1.0.minX }.map(\.1).filter { !names.contains($0) }
            still = new.isEmpty ? still + 1 : 0
            names += new
            app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.9)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.3)), withVelocity: .fast, thenHoldForDuration: 0.15)
        }
        return names
    }

    /// The whole list, not only what is on the screen at first: nothing missing, nothing extra, and in the right order.
    @MainActor func testEveryPoseInTheList() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let poses = try JSONDecoder().decode([Listed].self, from: Data(contentsOf: root.appendingPathComponent("App/Resources/poses.json")))
        let label = { (pose: Listed) in pose.title + (pose.free == true ? "" : ", locked") }
        let app = open("list")
        XCTAssertEqual(try cards(app, until: 100), poses.map(label))
        app.buttons["Two people"].tap()
        sleep(1)
        XCTAssertEqual(try cards(app, until: 12), poses.filter { $0.group == "two" }.map(label))
    }

    /// The same for the poses of the updates, the latest first.
    @MainActor func testEveryNewPose() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("next-poses")
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).filter { $0.pathExtension == "json" }.sorted { $0.path > $1.path }
        let expected = try files.flatMap { try JSONDecoder().decode(Month.self, from: Data(contentsOf: $0)).poses.map { $0.title + ", locked" } }
        let app = open("new", updated: true)
        XCTAssertEqual(try cards(app, until: expected.count), expected)
    }

    /// The words in a picture of the screen. What is only drawn, and not read aloud, can be checked no other way.
    @MainActor private func drawn(_ element: XCUIElement, _ place: CGRect? = nil) throws -> [String] {
        let image = element.screenshot().image
        var cg = image.cgImage!
        if let place {
            let k = CGFloat(cg.width) / image.size.width
            cg = cg.cropping(to: place.applying(CGAffineTransform(scaleX: k, y: k)))!
        }
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = false
        request.recognitionLanguages = ["en-US"]
        try VNImageRequestHandler(cgImage: cg).perform([request])
        return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
    }

    /// The line about the outline, the lens and the seconds that are left stand on the camera picture, which is one single thing for VoiceOver.
    @MainActor func testWhatIsDrawnOnTheCamera() throws {
        let app = Walk.app(fresh: true, ["-started", "YES"])
        app.launch()
        let camera = app.descendants(matching: .any)["Camera with the outline: Hand on hip"].firstMatch
        XCTAssertTrue(camera.waitForExistence(timeout: 8))
        XCTAssertEqual(camera.value as? String, "Drag or pinch the outline")
        let words = try drawn(camera)
        XCTAssertTrue(words.contains { $0.contains("Drag or pinch the outline") }, "\(words)")
        app.buttons["Zoom, 1×"].tap()
        XCTAssertTrue(app.buttons["Zoom, 2×"].waitForExistence(timeout: 3))
        sleep(1)
        let zoom = try drawn(app.buttons["Zoom, 2×"])
        XCTAssertTrue(zoom.contains { $0.contains("2") }, "\(zoom)")
    }

    /// The seconds count down to 1. A 1 is much narrower than the other numbers, so the last one that is drawn has to be narrow.
    @MainActor func testTheSecondsThatAreLeft() throws {
        let app = Walk.app(fresh: true, ["-started", "YES", "-hintDone", "YES", "-timer", "10"])
        app.launch()
        XCTAssertTrue(app.buttons["Take photo"].waitForExistence(timeout: 8))
        let box = app.descendants(matching: .any)["Camera with the outline: Hand on hip"].firstMatch.frame
        // The upper part of the numbers, above the white trousers on the picture.
        let place = CGRect(x: box.midX - 120, y: box.midY - 50, width: 240, height: 32)
        func white(_ image: UIImage) -> [Bool] {
            let k = CGFloat(image.cgImage!.width) / image.size.width, wide = 240, high = 32
            let cg = image.cgImage!.cropping(to: place.applying(CGAffineTransform(scaleX: k, y: k)))!
            var bytes = [UInt8](repeating: 0, count: wide * high * 4)
            CGContext(data: &bytes, width: wide, height: high, bitsPerComponent: 8, bytesPerRow: wide * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(cg, in: CGRect(x: 0, y: 0, width: wide, height: high))
            return (0..<wide * high).map { i in (0..<3).allSatisfy { bytes[i * 4 + $0] > 225 } }
        }
        let before = white(XCUIScreen.main.screenshot().image)
        app.buttons["Take photo"].tap()
        var pictures: [UIImage] = []
        let end = Date.now.addingTimeInterval(9.6)
        while Date.now < end { pictures.append(XCUIScreen.main.screenshot().image); usleep(150_000) }
        try? pictures.last?.jpegData(compressionQuality: 0.8)?.write(to: Walk.folder.appendingPathComponent("last-second.jpg"))
        // How many columns the number fills.
        let widths = pictures.map { picture in
            let now = white(picture)
            return (0..<240).filter { x in (0..<32).filter { now[$0 * 240 + x] && !before[$0 * 240 + x] }.count > 10 }.count
        }
        let last = widths.suffix(2).min()!, usual = widths.dropLast(8).sorted()[(widths.count - 8) / 2]
        XCTAssertGreaterThan(usual, 40, "\(widths)")
        XCTAssertGreaterThan(last, 8, "\(widths)")
        XCTAssertLessThan(Double(last), Double(usual) * 0.82, "\(widths)")
    }

    /// What Apple's page for sending shows.
    @MainActor private func sheet(_ app: XCUIApplication, _ name: String) throws -> [String] {
        XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.cells["Copy"].firstMatch.waitForExistence(timeout: 60), "Apple's page for sending is empty")
        sleep(2)
        Walk.picture(name)
        return try words(app)
    }

    @MainActor func testSendingTheHearts() throws {
        let app = open("settings", ["-hearts", "(walk, cross, hip)"])
        app.buttons["Hearts, 3"].tap()
        XCTAssertTrue(app.buttons["Send the list"].waitForExistence(timeout: 5))
        app.buttons["Send the list"].tap()
        let shown = try sheet(app, "send-hearts")
        XCTAssertTrue(shown.contains { $0.hasPrefix("Walking") }, "\(shown)")
    }

    @MainActor func testSendingEveryOutline() throws {
        // Apple's page only offers to save pictures while the app has not been refused.
        XCUIApplication().resetAuthorizationStatus(for: .photos)
        let app = open("outlines")
        XCTAssertTrue(app.buttons["Send all of them"].waitForExistence(timeout: 8))
        app.buttons["Send all of them"].tap()
        let shown = try sheet(app, "send-all")
        XCTAssertTrue(shown.contains { $0.hasPrefix("Save 3 Images") }, "\(shown)")
    }

    /// All poses in the row under the camera, from left to right.
    @MainActor private func row(_ app: XCUIApplication) -> [String] {
        var names: [String] = []
        let line = app.buttons["All poses"].frame.minY
        for _ in 0..<8 {
            let now = app.buttons.allElementsBoundByIndex.filter { abs($0.frame.height - 58) < 3 && abs($0.frame.width - 52) < 3 }.map(\.label)
            let new = now.filter { !names.contains($0) }
            if new.isEmpty, !names.isEmpty { break }
            names += new
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 330, dy: line - 45)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 60, dy: line - 45)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        return names
    }

    /// Somebody's plan has ended, and hearts are still on poses of the plan. Those may not come back through the row or Next pose.
    @MainActor func testHeartsOnPosesOfThePlan() throws {
        let app = open("camera", ["-hearts", "(back, walk, sit)"])
        try XCTSkipIf(app.frame.height < 700, "Short screens have no row")
        let free = ["Walking", "Hand on hip", "Arms crossed", "On the floor", "Hand in hair", "Holding hands", "Hands in pockets", "Dancing", "On the steps", "Against a wall"]
        // The row begins at the pose in use, so go to its start first.
        app.buttons["Hand on hip"].firstMatch.tap()
        app.buttons["Walking"].firstMatch.tap()
        sleep(1)
        XCTAssertEqual(row(app), free, "The free ones, those with a heart first, and nothing else")
        for name in free.dropFirst() + ["Walking"] {
            app.buttons["Next pose"].tap()
            XCTAssertTrue(app.descendants(matching: .any)["Camera with the outline: \(name)"].firstMatch.waitForExistence(timeout: 3), name)
        }
    }

    /// The price is Apple's own text with its currency, everywhere it stands.
    @MainActor func testThePriceWithItsCurrency() throws {
        try XCTSkipUnless(Walk.purchases)
        let app = open("settings")
        XCTAssertTrue(app.buttons["Open every pose, $4.99 a month"].waitForExistence(timeout: 15), "\(app.buttons.allElementsBoundByIndex.map(\.label))")
        app.buttons["Open every pose, $4.99 a month"].tap()
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Subscribe for '")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15))
        XCTAssertTrue(button.label == "Subscribe for $4.99 a month" || button.label.hasPrefix("Subscribe for $4.99 a month,"), button.label)
        XCTAssertTrue(app.staticTexts["All poses, monthly plan, $4.99, a month, Renews every month until you cancel."].exists, "\(app.staticTexts.allElementsBoundByIndex.map(\.label))")
    }

    /// Each Send button sends its own outline. The name on the sheet and the name of the file are two different things, so this looks at both.
    @MainActor func testEachOutlineIsSentAsItself() throws {
        for (place, name) in [(1, "My outline 2"), (2, "My outline 1")] {
            let app = open("outlines")
            XCTAssertTrue(app.staticTexts["My outline 3"].waitForExistence(timeout: 8))
            app.buttons.matching(identifier: "Send outline").element(boundBy: place).tap()
            XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10))
            // The page can stay empty for a while the first time.
            XCTAssertTrue(app.cells["Copy"].firstMatch.waitForExistence(timeout: 60), "Apple's page for sending is empty")
            sleep(2)
            Walk.picture("send-\(place)")
            let shown = try words(app).filter { $0.contains("outline") }
            XCTAssertEqual(shown, [name], "The name on Apple's page")
            for _ in 0..<3 where !app.cells["Save to Files"].firstMatch.isHittable { app.swipeUp(velocity: .slow) }
            let file = app.textFields["DOCPicker.filenameTextField"], save = app.cells["Save to Files"].firstMatch
            // A tap while the sheet still moves is lost.
            for _ in 0..<3 where !file.exists { sleep(2); if save.isHittable { save.tap() }; _ = file.waitForExistence(timeout: 15) }
            XCTAssertTrue(file.exists, "Apple's page for saving a file")
            Walk.picture("send-\(place)-file")
            XCTAssertEqual(file.value as? String, name, "The file is that outline too")
            app.terminate()
        }
    }
}
