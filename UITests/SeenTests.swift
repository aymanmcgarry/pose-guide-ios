import StoreKitTest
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
    @MainActor func testSeeingThePriceLater() throws { try see("paywall-later", "paywall", updated: true) }
    @MainActor func testSeeingSettings() throws { try see("settings", nil, ["-hearts", "(walk, back, cross)"]) }
    @MainActor func testSeeingPaidSettings() throws { try see("paidsettings") }
    @MainActor func testSeeingPrivacy() throws { try see("privacy") }
    @MainActor func testSeeingMyOutlines() throws { try see("outlines") }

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
            sleep(2)
            Walk.picture("send-\(place)")
            XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.exists)
            for _ in 0..<3 where !app.cells["Save to Files"].firstMatch.isHittable { app.swipeUp(velocity: .slow) }
            app.cells["Save to Files"].firstMatch.tap()
            sleep(5)
            Walk.picture("send-\(place)-file")
            Walk.write("send-\(place)-file.txt", app.debugDescription)
            let file = NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", name, name)
            XCTAssertTrue(app.textFields.matching(file).firstMatch.exists || app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", name + ".svg")).firstMatch.exists || app.cells.matching(file).firstMatch.exists, "The file is \(name)")
            app.terminate()
        }
    }
}
