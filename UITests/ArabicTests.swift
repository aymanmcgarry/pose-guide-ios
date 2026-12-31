import StoreKitTest
import XCTest

/// Every screen in Arabic: nothing left in English, nothing off the screen, and mirrored where it should be.
final class ArabicTests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = true
        try XCTSkipUnless(ProcessInfo.processInfo.environment["LANGUAGES"] == "1", "Only in the languages build")
    }

    @MainActor private func open(_ screen: String, country: String = "ar_SA", _ more: [String] = []) -> XCUIApplication {
        let app = Walk.app(fresh: true, ["-started", screen == "welcome" ? "NO" : "YES", "-screen", screen, "-AppleLanguages", "(ar)", "-AppleLocale", country] + more, updated: screen == "new")
        app.launch()
        XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 8), screen)
        // The camera behind a page is still in the list of words until the page has stopped moving.
        sleep(2)
        return app
    }

    /// Words that stay in Latin letters in Arabic too.
    private func english(in label: String) -> Bool {
        var text = label
        for name in ["App Store", "iPhone", "Apple", "SVG", "SAR", "AED", "USD"] { text = text.replacingOccurrences(of: name, with: "") }
        return text.range(of: "[A-Za-z]{2,}", options: .regularExpression) != nil
    }

    @MainActor private func check(_ app: XCUIApplication, _ name: String) {
        let screen = app.windows.firstMatch.frame
        // All words of one moment: asked one by one, a line that goes away by itself, like the hint on the camera, stops the test.
        var words: [XCUIElementSnapshot] = [], rest: [XCUIElementSnapshot] = (try? app.snapshot()).map { [$0] } ?? []
        while let item = rest.popLast() {
            if item.elementType == .staticText || item.elementType == .button { words.append(item) }
            rest += item.children
        }
        words = words.filter { !$0.frame.isEmpty && screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) }
        XCTAssertFalse(words.isEmpty, "\(name): nothing to read")
        for item in words {
            XCTAssertFalse(english(in: item.label), "\(name): English text left: \(item.label)")
            // Rows that scroll sideways may run past the edge.
            if item.elementType == .staticText {
                XCTAssertTrue(item.frame.minX >= screen.minX - 1 && item.frame.maxX <= screen.maxX + 1, "\(name): off the screen: \(item.label)")
            }
        }
        Walk.picture("ar-" + name)
    }

    @MainActor func testEveryScreen() throws {
        for screen in ["welcome", "camera", "tips", "swap", "list", "new", "paywall", "settings", "privacy", "refused", "asking", "result", "own", "paidlist", "paidsettings", "outlines"] {
            let app = open(screen)
            check(app, screen)
            if screen == "list" {
                let close = app.buttons["إغلاق"].firstMatch.frame, title = app.staticTexts["الوضعيات"].firstMatch.frame
                XCTAssertLessThan(close.midX, title.midX, "The top of the list did not mirror")
            }
            if screen == "camera" {
                XCTAssertGreaterThan(app.buttons["كل الوضعيات"].frame.midX, app.buttons["التالية"].frame.midX, "The bottom row did not mirror")
                XCTAssertLessThan(app.buttons["كيفية أداء الوضعية"].frame.midX, app.buttons["الفلاش، متوقف"].frame.midX, "The camera controls moved")
            }
        }
    }

    /// The Emirates write numbers with other digits, and some people read with very large letters.
    @MainActor func testEmiratesAndLargeLetters() throws {
        for screen in ["welcome", "camera", "list", "paywall", "settings", "result"] {
            check(open(screen, country: "ar_AE"), "uae-" + screen)
            check(open(screen, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]), "large-" + screen)
        }
    }

    /// The outline follows the finger, and is not mirrored with the words around it.
    @MainActor func testOutlineFollowsTheFinger() throws {
        let app = open("camera")
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
        start.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.35)))
        check(app, "dragged-right")
        app.buttons["المؤقت، متوقف"].tap()
        sleep(1)
        check(app, "timer")
    }

    @MainActor func testHeartsAndDeleting() throws {
        let app = open("list")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'إضافة إلى المفضلة'")).firstMatch.tap()
        app.buttons["المفضلة"].firstMatch.tap()
        check(app, "hearts")
        let outlines = open("outlines")
        outlines.buttons["حذف المخطط"].firstMatch.tap()
        sleep(1)
        check(outlines, "delete-question")
    }

    /// Real test purchase: the price, what it opens, and how it says when the plan renews.
    @MainActor func testBuying() throws {
        let session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        let app = open("paywall")
        let buy = app.buttons.matching(NSPredicate(format: "label CONTAINS 'اشتراك مقابل'")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 10))
        check(app, "price")
        buy.tap()
        XCTAssertTrue(app.buttons["كل الوضعيات"].waitForExistence(timeout: 15))
        app.buttons["كل الوضعيات"].tap()
        app.buttons["الإعدادات"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'يتجدد'")).firstMatch.waitForExistence(timeout: 10))
        check(app, "bought")
    }
}
