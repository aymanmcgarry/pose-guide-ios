import StoreKit
import SwiftUI
import StoreKitTest
import XCTest
@testable import PoseStencil

/// Everything that can happen to the monthly plan, from tapping Subscribe to its last day.
@MainActor final class MoneyTests: XCTestCase {
    private var session: SKTestSession!

    override func setUp() async throws {
        let environment = ProcessInfo.processInfo.environment
        try XCTSkipIf(environment["NO_PURCHASES"] == "1" && environment["PLANS"] != "1", "Not on this device, see scripts/check.sh")
        session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        // The test store can hold on to the purchase of the test before this one for a moment.
        for _ in 0..<20 {
            var left = 0
            for await _ in StoreKit.Transaction.currentEntitlements { left += 1 }
            if left == 0, session.allTransactions().isEmpty { return }
            session.clearTransactions()
            try await Task.sleep(for: .milliseconds(250))
        }
    }

    override func tearDown() async throws {
        session?.resetToDefaultState()
        session?.clearTransactions()
    }

    private func readyStore() async -> Store {
        let store = Store()
        store.start()
        await store.loadProduct()
        for _ in 0..<40 where store.product == nil { try? await Task.sleep(for: .milliseconds(100)) }
        XCTAssertNotNil(store.product)
        return store
    }

    private func settle(_ store: Store, paid: Bool) async {
        for _ in 0..<60 where store.paid != paid { try? await Task.sleep(for: .milliseconds(200)) }
        XCTAssertEqual(store.paid, paid)
    }

    func testParentSaysYes() async throws {
        session.askToBuyEnabled = true
        let store = await readyStore()
        let outcome = await store.buy()
        XCTAssertEqual(outcome, .waiting)
        XCTAssertFalse(store.paid)
        let asked = try XCTUnwrap(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: numericCast(asked.identifier))
        await settle(store, paid: true)
    }

    func testParentSaysNo() async throws {
        session.askToBuyEnabled = true
        let store = await readyStore()
        let outcome = await store.buy()
        XCTAssertEqual(outcome, .waiting)
        let asked = try XCTUnwrap(session.allTransactions().first)
        try session.declineAskToBuyTransaction(identifier: numericCast(asked.identifier))
        try await Task.sleep(for: .seconds(2))
        await store.refresh()
        XCTAssertFalse(store.paid)
        // Also right after opening the app again.
        let reopened = await readyStore()
        await reopened.refresh()
        XCTAssertFalse(reopened.paid)
    }

    /// Apple stops the purchase, for example to show new terms, and finishes it later.
    func testInterruptedPurchaseFinishesOnce() async throws {
        session.interruptedPurchasesEnabled = true
        let store = await readyStore()
        let outcome = await store.buy()
        XCTAssertNotEqual(outcome, .bought)
        XCTAssertFalse(store.paid)
        session.interruptedPurchasesEnabled = false
        let stopped = try XCTUnwrap(session.allTransactions().first)
        try session.resolveIssueForTransaction(identifier: numericCast(stopped.identifier))
        await settle(store, paid: true)
        XCTAssertEqual(session.allTransactions().filter { $0.state == .purchased }.count, 1)
    }

    func testCancelAndFailureChangeNothing() async throws {
        let store = await readyStore()
        try await session.setSimulatedError(.generic(.userCancelled), forAPI: .purchase)
        let cancelled = await store.buy()
        XCTAssertEqual(cancelled, .cancelled)
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .purchase)
        let failed = await store.buy()
        XCTAssertEqual(failed, .failed)
        XCTAssertFalse(store.paid)
    }

    /// Starts Apple's test shop again between the tries, because it keeps cancelling after a pretend cancel.
    func testSecondTryWorksAfterAFailure() async throws {
        let store = await readyStore()
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .purchase)
        let failed = await store.buy()
        XCTAssertEqual(failed, .failed)
        try await session.setSimulatedError(nil, forAPI: .purchase)
        session.resetToDefaultState()
        session.disableDialogs = true
        let bought = await store.buy()
        XCTAssertEqual(bought, .bought)
    }

    func testStoreDownKeepsPaidCustomersOpen() async throws {
        let store = await readyStore()
        let bought = await store.buy()
        XCTAssertEqual(bought, .bought)
        try await session.setSimulatedError(.generic(.networkError(URLError(.notConnectedToInternet))), forAPI: .loadProducts)
        let offline = Store()
        await offline.loadProduct()
        await offline.refresh()
        XCTAssertNil(offline.product)
        XCTAssertTrue(offline.paid)
        // The connection comes back, and the price loads without restarting the app.
        try await session.setSimulatedError(nil, forAPI: .loadProducts)
        await offline.loadProduct()
        XCTAssertNotNil(offline.product)
    }

    /// The price and its currency come from Apple.
    func testPriceFollowsTheCountry() async throws {
        session.locale = Locale(identifier: "de_DE")
        session.storefront = "DEU"
        let store = await readyStore()
        XCTAssertNotEqual(store.product?.displayPrice, "$4.99")
        XCTAssertEqual(store.product?.price, Decimal(string: "4.99"))
    }

    private func waitFor(_ store: Store, _ what: String, _ done: (Store.Plan) -> Bool) async {
        for _ in 0..<60 where !done(store.plan) {
            try? await Task.sleep(for: .milliseconds(200))
            await store.refresh()
        }
        XCTAssertTrue(done(store.plan), "\(what): the plan is \(store.plan)")
    }
    private func subscribe() async -> Store {
        let store = await readyStore()
        let outcome = await store.buy()
        XCTAssertEqual(outcome, .bought)
        return store
    }

    func testOneMonthlyPlanWithNoTrial() async throws {
        let store = await readyStore()
        let plan = try XCTUnwrap(store.product?.subscription)
        XCTAssertEqual(store.product?.type, .autoRenewable)
        XCTAssertEqual(plan.subscriptionPeriod.unit, .month)
        XCTAssertEqual(plan.subscriptionPeriod.value, 1)
        XCTAssertNil(plan.introductoryOffer)
        XCTAssertEqual(store.plan, .none)
    }

    func testRenewingKeepsThePosesOpen() async throws {
        let store = await subscribe()
        await waitFor(store, "Subscribed") { if case .renews(let day) = $0 { day > .now } else { false } }
        try session.forceRenewalOfSubscription(productIdentifier: Store.productID)
        try await Task.sleep(for: .seconds(1))
        await store.refresh()
        XCTAssertTrue(store.paid)
        await waitFor(store, "Renewed") { if case .renews = $0 { true } else { false } }
    }

    /// Someone who cancels keeps what they paid for until the last day.
    func testCancelledIsStillOpenUntilItEnds() async throws {
        let store = try await cancelledShortPlan()
        await waitFor(store, "Cancelled") { if case .ends(let day) = $0 { day > .now } else { false } }
        XCTAssertTrue(store.paid)
        try await untilItEnds(store)
        await waitFor(store, "Ended", isOver)
        XCTAssertFalse(store.paid)
    }

    /// A month lasts thirty seconds here and ends by itself, because an open app does not notice expireSubscription on iOS 27.
    private func cancelledShortPlan() async throws -> Store {
        session.timeRate = .oneRenewalEveryThirtySeconds
        let store = await subscribe()
        let bought = try XCTUnwrap(session.allTransactions().first)
        try session.disableAutoRenewForTransaction(identifier: numericCast(bought.identifier))
        return store
    }
    /// Apple's status can still say "cancelled" for minutes after the last day. The poses are closed then, and no screen shows it.
    private func isOver(_ plan: Store.Plan) -> Bool {
        if case .ends(let day) = plan { day <= .now } else { plan == .ended }
    }
    private func untilItEnds(_ store: Store) async throws {
        for _ in 0..<90 where store.paid || !isOver(store.plan) {
            try await Task.sleep(for: .seconds(1))
            await store.refresh()
        }
    }

    /// Nobody asks for a new look here, and Apple sends no message on the last day. The app has to look by itself.
    func testThePosesCloseByThemselvesOnTheLastDay() async throws {
        session.timeRate = .oneRenewalEveryThirtySeconds
        let store = Store()
        await store.loadProduct()
        for _ in 0..<40 where store.product == nil { try await Task.sleep(for: .milliseconds(250)); await store.loadProduct() }
        let outcome = await store.buy()
        XCTAssertEqual(outcome, .bought)
        let bought = try XCTUnwrap(session.allTransactions().first)
        try session.disableAutoRenewForTransaction(identifier: numericCast(bought.identifier))
        XCTAssertTrue(store.paid)
        for _ in 0..<90 where store.paid { try await Task.sleep(for: .seconds(1)) }
        XCTAssertFalse(store.paid)
    }

    /// Looks wait for each other. If Apple never answers one, buying and every later look must still go on.
    func testNoAnswerFromAppleHoldsNothingUp() async throws {
        let store = await readyStore()
        store.askApple = { _ in
            try? await Task.sleep(for: .seconds(600))
            return nil
        }
        var outcome: Store.Outcome?
        let buying = Task { outcome = await store.buy() }
        for _ in 0..<200 where outcome == nil { try await Task.sleep(for: .milliseconds(200)) }
        buying.cancel()
        XCTAssertEqual(outcome, .bought)
        XCTAssertTrue(store.paid, "No answer never locks out somebody who pays")
    }

    /// Apple sends a purchase again at every start until the app says it is finished.
    func testEveryPurchaseIsFinished() async throws {
        let store = await subscribe()
        XCTAssertTrue(store.paid)
        await nothingUnfinished()
    }
    func testApprovedPurchaseIsFinished() async throws {
        session.askToBuyEnabled = true
        let store = await readyStore()
        _ = await store.buy()
        let asked = try XCTUnwrap(session.allTransactions().first)
        try session.approveAskToBuyTransaction(identifier: numericCast(asked.identifier))
        await settle(store, paid: true)
        await nothingUnfinished()
    }
    private func nothingUnfinished() async {
        var left = 1
        for _ in 0..<20 where left > 0 {
            left = 0
            for await _ in StoreKit.Transaction.unfinished { left += 1 }
            if left > 0 { try? await Task.sleep(for: .milliseconds(250)) }
        }
        XCTAssertEqual(left, 0)
    }

    /// Restore on a phone that has not looked at the plan yet.
    func testRestoreFindsARunningPlan() async throws {
        _ = await subscribe()
        let other = Store()
        XCTAssertFalse(other.paid)
        let found = await other.restore()
        XCTAssertTrue(found)
        XCTAssertTrue(other.paid)
    }

    func testComingBackAfterThePlanEnded() async throws {
        let store = try await cancelledShortPlan()
        try await untilItEnds(store)
        await waitFor(store, "Ended", isOver)
        XCTAssertFalse(store.paid)
        let restored = await store.restore()
        XCTAssertFalse(restored)
        let again = await store.buy()
        XCTAssertEqual(again, .bought, "\(session.allTransactions().map { "\($0.purchaseDate) to \(String(describing: $0.expirationDate))" })")
        XCTAssertTrue(store.paid)
    }

    /// Apple gives some extra days after a failed payment. The poses stay open during them.
    func testExtraDaysAfterAFailedPayment() async throws {
        session.billingGracePeriodIsEnabled = true
        session.shouldEnterBillingRetryOnRenewal = true
        let store = await subscribe()
        try session.forceRenewalOfSubscription(productIdentifier: Store.productID)
        await waitFor(store, "Payment failed") { $0 == .paymentProblem }
        XCTAssertTrue(store.paid)
    }

    func testFailedPaymentClosesThenOpensWhenPaid() async throws {
        session.billingGracePeriodIsEnabled = false
        session.shouldEnterBillingRetryOnRenewal = true
        let store = await subscribe()
        try session.forceRenewalOfSubscription(productIdentifier: Store.productID)
        await waitFor(store, "Payment failed") { $0 == .paymentProblem }
        // The test store can still show the problem of the test before this one, so wait for the payment that fails here.
        for _ in 0..<60 where store.paid || !session.allTransactions().contains(where: { $0.hasPurchaseIssue }) {
            try await Task.sleep(for: .milliseconds(200))
            await store.refresh()
        }
        if store.paid {
            for await one in StoreKit.Transaction.currentEntitlements {
                let state = await one.unsafePayloadValue.subscriptionStatus?.state.rawValue
                print("RANDOM still open: until \(String(describing: one.unsafePayloadValue.expirationDate)), now \(Date.now), state \(String(describing: state))")
            }
        }
        XCTAssertFalse(store.paid)
        session.shouldEnterBillingRetryOnRenewal = false
        // The test store does not always list the failed payment. Then the customer pays by subscribing again.
        if let failed = session.allTransactions().first(where: { $0.hasPurchaseIssue }) {
            try session.resolveIssueForTransaction(identifier: numericCast(failed.identifier))
        } else {
            print("RANDOM no failed payment listed, subscribing again instead")
            let again = await store.buy()
            XCTAssertEqual(again, .bought)
        }
        for _ in 0..<60 where !store.paid {
            try await Task.sleep(for: .milliseconds(200))
            await store.refresh()
        }
        XCTAssertTrue(store.paid)
    }

    /// By itself once ever: after a saved photo, never without a price, never for someone who pays or has seen it.
    func testPaidScreenComesByItselfOnce() async throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let own = OwnOutlines(file: .temporaryDirectory.appending(path: name + ".json"))
        let photo = { (saved: Bool) in Shot(image: UIImage(), file: nil, outcome: saved ? .saved : .refused) }
        let model = AppModel(defaults: defaults, ownFile: own)
        XCTAssertFalse(model.shouldShowPrice(after: photo(true)), "No price yet")
        await model.store.loadProduct()
        XCTAssertFalse(model.shouldShowPrice(after: photo(false)), "The photo was not saved")
        XCTAssertTrue(model.shouldShowPrice(after: photo(true)))
        model.sawPrice = true
        XCTAssertFalse(model.shouldShowPrice(after: photo(true)))
        let nextLaunch = AppModel(defaults: defaults, ownFile: own)
        await nextLaunch.store.loadProduct()
        XCTAssertFalse(nextLaunch.shouldShowPrice(after: photo(true)), "Once ever")
        nextLaunch.sawPrice = false
        let bought = await nextLaunch.store.buy()
        XCTAssertEqual(bought, .bought)
        XCTAssertFalse(nextLaunch.shouldShowPrice(after: photo(true)), "Already pays")
    }

    func testRatingQuestionNeedsFiveSavedPhotosAndComesOnce() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let own = OwnOutlines(file: .temporaryDirectory.appending(path: name + ".json"))
        let photo = { (outcome: PhotoSaver.Outcome) in Shot(image: UIImage(), file: nil, outcome: outcome) }
        defaults.set(4, forKey: "savedPhotos")
        XCTAssertFalse(AppModel(defaults: defaults, ownFile: own).shouldAskRating(after: photo(.saved)))
        defaults.set(5, forKey: "savedPhotos")
        let model = AppModel(defaults: defaults, ownFile: own)
        XCTAssertFalse(model.shouldAskRating(after: photo(.refused)))
        XCTAssertFalse(model.shouldAskRating(after: photo(.asking)))
        XCTAssertTrue(model.shouldAskRating(after: photo(.saved)))
        model.askedRating = true
        XCTAssertFalse(AppModel(defaults: defaults, ownFile: own).shouldAskRating(after: photo(.saved)), "Once")
    }

    func testHeartsAreKeptAndComeFirst() throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let own = OwnOutlines(file: .temporaryDirectory.appending(path: name + ".json"))
        let first = AppModel(defaults: defaults, ownFile: own)
        let free = first.poses.filter(\.free), locked = try XCTUnwrap(first.poses.first { !$0.free })
        first.toggleHeart(free[3])
        first.toggleHeart(locked)
        first.toggleHeart(free[1])
        let next = AppModel(defaults: defaults, ownFile: own)
        XCTAssertEqual(next.heartPoses, [free[3], locked, free[1]], "Kept after closing the app")
        XCTAssertEqual(Array(next.row.prefix(2)), [free[3], free[1]], "Open ones come first, a heart opens nothing")
        XCTAssertEqual(next.row.count, free.count, "Nothing twice and nothing missing")
        next.toggleHeart(free[3])
        XCTAssertFalse(next.hasHeart(free[3]))
        next.removeHearts()
        defaults.set(["gone"], forKey: "hearts")
        XCTAssertEqual(AppModel(defaults: defaults, ownFile: own).heartPoses, [], "A pose that no longer exists does no harm")
    }

    func testRefundKeepsOwnOutlines() async throws {
        let name = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let model = AppModel(defaults: defaults, ownFile: OwnOutlines(file: .temporaryDirectory.appending(path: name + ".json")))
        model.store.start()
        await model.store.loadProduct()
        for _ in 0..<40 where model.store.product == nil { try await Task.sleep(for: .milliseconds(100)) }
        let bought = await model.store.buy()
        XCTAssertEqual(bought, .bought)
        for i in 1...3 { model.keep(.init(photo: UIImage(), path: Path(ellipseIn: CGRect(x: 0, y: 0, width: 200, height: 400 + i)))) }
        let paidPose = try XCTUnwrap(model.catalog.poses.first { !$0.free })
        model.select(paidPose)
        try session.refundTransaction(identifier: numericCast(XCTUnwrap(session.allTransactions().first).identifier))
        for _ in 0..<60 where model.store.paid {
            try await Task.sleep(for: .milliseconds(200))
            await model.store.refresh()
        }
        XCTAssertFalse(model.store.paid)
        model.leaveLockedPose()
        XCTAssertTrue(model.access.canUse(model.pose))
        XCTAssertEqual(model.own.count, 3)
    }
}
