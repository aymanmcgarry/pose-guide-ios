import StoreKit
import XCTest
@testable import PoseStencil

/// What the app makes of everything Apple can say about the plan. Real test purchases run on the Mac (Tests/MoneyTests.swift).
@MainActor final class StoreTests: XCTestCase {
    private func shop() -> Store { Shop.reset(); return Store() }

    // MARK: Who pays

    func testOnlyARunningPlanOpensThePoses() async {
        let store = shop()
        await store.refresh()
        XCTAssertFalse(store.paid)
        let cases: [(VerificationResult<Transaction>, Bool)] = [
            (.verified(month()), true), (.unverified(month()), false), (.verified(month(product: "other")), false), (.verified(month(revoked: true)), false),
        ]
        for (entitlement, want) in cases {
            Shop.entitlements = [entitlement]
            await store.refresh()
            XCTAssertEqual(store.paid, want, "\(entitlement)")
            Shop.entitlements = []
            await store.refresh()
            XCTAssertFalse(store.paid)
        }
    }

    /// iOS 27 still lists a purchase that a parent refused (0) and a month whose payment failed (3).
    func testRefusedAndUnpaidMonthsStayClosed() async {
        let store = shop()
        Shop.entitlements = [.verified(month())]
        for (state, want) in [(0, false), (1, true), (2, true), (3, false), (4, true), (5, true)] {
            Shop.statuses = [Status(.init(rawValue: state), month())]
            await store.refresh()
            XCTAssertEqual(store.paid, want, "state \(state)")
        }
        // One good answer among several is enough, and no answer never locks out somebody who pays.
        Shop.statuses = [Status(.inBillingRetryPeriod, month()), Status(.subscribed, month())]
        await store.refresh()
        XCTAssertTrue(store.paid)
        for silent in [nil, []] as [[Status]?] {
            Shop.statuses = silent
            await store.refresh()
            XCTAssertTrue(store.paid)
        }
        var nameless = month(); nameless.subscriptionGroupID = nil
        Shop.entitlements = [.verified(nameless)]
        Shop.statuses = [Status(.inBillingRetryPeriod, month())]
        await store.refresh()
        XCTAssertTrue(store.paid)
    }

    func testAnswersThatTakeTooLong() async {
        let store = shop(), clock = ContinuousClock(), start = clock.now
        Shop.entitlements = [.verified(month())]
        store.askApple = { _ in try? await Task.sleep(for: .seconds(20)); return [Status(.inBillingRetryPeriod, month())] }
        await store.refresh()
        XCTAssertTrue(store.paid)
        XCTAssertGreaterThan(clock.now - start, .milliseconds(2900))
        XCTAssertLessThan(clock.now - start, .milliseconds(5500), "Three seconds, once")
        // A slow answer within the limit counts.
        store.askApple = { _ in try? await Task.sleep(for: .milliseconds(200)); return [Status(.inBillingRetryPeriod, month())] }
        await store.refresh()
        XCTAssertFalse(store.paid)
    }

    /// Apple sends nothing on the last day of a plan.
    func testThePosesCloseByThemselves() async {
        let store = shop()
        Shop.entitlements = [.verified(month(0.3))]
        await store.refresh()
        XCTAssertTrue(store.paid)
        Shop.entitlements = []
        try? await Task.sleep(for: .milliseconds(1900))
        XCTAssertTrue(store.paid, "Not before the end")
        await until(1.5) { !store.paid }
        XCTAssertFalse(store.paid)
        let looks = Shop.entitlementLooks
        try? await Task.sleep(for: .milliseconds(2500))
        XCTAssertEqual(Shop.entitlementLooks, looks, "Only once")
    }

    /// A renewal moves the last day, so the first one no longer matters.
    func testARenewalMovesTheLastDay() async {
        let store = shop()
        Shop.entitlements = [.verified(month(0.2))]
        await store.refresh()
        Shop.entitlements = [.verified(month(86400))]
        await store.refresh()
        let looks = Shop.entitlementLooks
        try? await Task.sleep(for: .milliseconds(2600))
        XCTAssertEqual(Shop.entitlementLooks, looks)
        XCTAssertTrue(store.paid)
        // A month that Apple closed early needs no look on its last day.
        Shop.entitlements = [.verified(month(0.2))]
        Shop.statuses = [Status(.inBillingRetryPeriod, month())]
        await store.refresh()
        let after = Shop.entitlementLooks
        try? await Task.sleep(for: .milliseconds(2600))
        XCTAssertEqual(Shop.entitlementLooks, after)
        // Nor one that is already over.
        Shop.statuses = []
        Shop.entitlements = [.verified(month(-1))]
        await store.refresh()
        let last = Shop.entitlementLooks
        try? await Task.sleep(for: .milliseconds(1500))
        XCTAssertEqual(Shop.entitlementLooks, last)
    }

    /// Looks run one after the other, and the last one has the newest answer.
    func testLooksWaitForEachOther() async {
        let store = shop()
        Shop.entitlements = [.verified(month())]
        Shop.whileLooking = { try? await Task.sleep(for: .milliseconds(100)) }
        let first = Task { await store.refresh() }
        await until { Shop.entitlementLooks == 1 }
        Shop.entitlements = []
        Shop.whileLooking = nil
        let second = Task { await store.refresh() }, third = Task { await store.refresh() }
        await settle()
        XCTAssertEqual(Shop.entitlementLooks, 1, "The second waits for the first")
        await second.value
        XCTAssertFalse(store.paid, "The newest answer wins")
        await first.value; await third.value
        XCTAssertFalse(store.paid)
        XCTAssertEqual(Shop.entitlementLooks, 2, "Two that wait share one look")
        await store.refresh()
        XCTAssertEqual(Shop.entitlementLooks, 3)
    }

    // MARK: The words about the plan

    func testThePlan() async {
        let store = shop(), end = month(), day = end.expirationDate!
        await store.loadProduct()
        let cases: [(Int, Bool, Store.Plan)] = [(1, true, .renews(day)), (1, false, .ends(day)), (2, true, .ended), (3, true, .paymentProblem), (4, true, .paymentProblem), (5, true, .ended), (0, true, .none)]
        for (state, renews, want) in cases {
            Shop.statuses = [Status(.init(rawValue: state), renews: renews, end)]
            await store.refresh()
            XCTAssertEqual(store.plan, want, "state \(state)")
        }
        // No answer: somebody who pays keeps the last words, somebody who does not has no plan.
        Shop.statuses = [Status(.subscribed, end)]
        Shop.entitlements = [.verified(end)]
        await store.refresh()
        Shop.statuses = nil
        await store.refresh()
        XCTAssertEqual(store.plan, .renews(day))
        Shop.statuses = [Status(.expired, end, checked: false)]
        await store.refresh()
        XCTAssertEqual(store.plan, .renews(day), "An answer without Apple's signature says nothing")
        Shop.entitlements = []
        await store.refresh()
        XCTAssertEqual(store.plan, .none)
        // Without the product the group is not known yet.
        let other = Store()
        Shop.statuses = [Status(.subscribed, end)]
        await other.refresh()
        XCTAssertEqual(other.plan, .none)
    }

    func testSettingsAboutThePlan() async {
        let store = shop(), end = month(), say = { (date: Date) in date == end.expirationDate ? "January 5" : "?" }
        await store.loadProduct()
        func now(_ state: Int, renews: Bool = true, pays: Bool) async {
            Shop.statuses = [Status(.init(rawValue: state), renews: renews, end)]
            Shop.entitlements = pays ? [.verified(end)] : []
            await store.refresh()
        }
        Shop.statuses = []
        await store.refresh()
        XCTAssertFalse(store.canManage, "Never had a plan")
        XCTAssertFalse(store.closedByPayment)
        XCTAssertEqual(store.planLine(say), "Thank you")
        await now(1, pays: true)
        XCTAssertTrue(store.canManage)
        XCTAssertFalse(store.closedByPayment)
        XCTAssertEqual(store.planLine(say), "Renews January 5")
        await now(1, renews: false, pays: true)
        XCTAssertEqual(store.planLine(say), "Cancelled. Open until January 5")
        await now(4, pays: true)
        XCTAssertFalse(store.closedByPayment, "Apple gives some extra days")
        XCTAssertEqual(store.planLine(say), "The last payment failed. Check it under Manage subscription.")
        await now(3, pays: true)
        XCTAssertFalse(store.paid)
        XCTAssertTrue(store.closedByPayment)
        XCTAssertTrue(store.canManage, "The words above the row send people to it")
        await now(2, pays: false)
        XCTAssertTrue(store.canManage)
        XCTAssertFalse(store.closedByPayment)
        XCTAssertEqual(store.planLine(say), "Thank you")
        // Paid, but Apple has not said anything about the plan yet.
        let early = Store()
        Shop.entitlements = [.verified(end)]; Shop.statuses = nil
        await early.refresh()
        XCTAssertEqual(early.plan, .none)
        XCTAssertTrue(early.canManage)
    }

    func testWordsAfterBuying() async {
        let store = shop()
        XCTAssertNil(store.note(after: .bought))
        XCTAssertNil(store.note(after: .cancelled))
        XCTAssertEqual(store.note(after: .waiting), "Waiting for approval. The poses open as soon as it is approved.")
        XCTAssertEqual(store.note(after: .failed), "The App Store could not be reached. Check your connection and try again.")
        await store.loadProduct()
        XCTAssertEqual(store.note(after: .failed), "The purchase did not finish. If Apple shows a charge, tap Restore.")
    }

    // MARK: The price

    func testWordsWhileThereIsNoPrice() async {
        let store = shop()
        XCTAssertEqual([store.noPrice, store.buyIcon], ["The price did not load", "arrow.clockwise"])
        let load = Task { await store.loadProduct() }
        await until { store.loading }
        XCTAssertEqual(store.noPrice, "Getting the price")
        await load.value
        XCTAssertEqual(store.buyIcon, "arrow.forward")
    }

    func testLoadingThePrice() async {
        let store = shop()
        Shop.open = false
        await store.loadProduct()
        XCTAssertNil(store.product)
        XCTAssertFalse(store.loading)
        Shop.open = true
        async let a: Void = store.loadProduct()
        async let b: Void = store.loadProduct()
        await until { store.loading }
        XCTAssertTrue(store.loading)
        _ = await (a, b)
        XCTAssertEqual(store.product?.id, "app.posestencil.ios.monthly")
        XCTAssertFalse(store.loading)
        XCTAssertEqual(Shop.productLoads, 2, "Two at once ask once")
        await store.loadProduct()
        XCTAssertEqual(Shop.productLoads, 2)
    }

    // MARK: Buying

    private func sell(_ t: Transaction, opens: Bool = true) {
        Shop.result = { if opens { Shop.entitlements = [.verified(t)] }; return .success(.verified(t)) }
    }

    func testBuying() async {
        let store = shop()
        sell(month(id: 7))
        let outcome = await store.buy()
        XCTAssertEqual(outcome, .bought)
        XCTAssertTrue(store.paid)
        XCTAssertEqual(Shop.finished, [7])
        XCTAssertEqual(Shop.purchases, 1)
        XCTAssertNotNil(store.product, "The price is loaded first when it was missing")
        let again = await store.buy()
        XCTAssertEqual(again, .bought)
        XCTAssertEqual(Shop.productLoads, 1)
    }

    func testBuyingThatDoesNotHappen() async {
        let store = shop()
        Shop.open = false
        var outcome = await store.buy()
        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(Shop.purchases, 0)
        Shop.open = true
        let cases: [(() async throws -> Product.PurchaseResult, Store.Outcome)] = [
            ({ .userCancelled }, .cancelled), ({ .pending }, .waiting), ({ .success(.unverified(month())) }, .failed),
            ({ throw StoreKitError.userCancelled }, .cancelled), ({ throw StoreKitError.networkError }, .failed),
        ]
        for (i, one) in cases.enumerated() {
            Shop.result = one.0
            outcome = await store.buy()
            XCTAssertEqual(outcome, one.1, "case \(i)")
            XCTAssertEqual(Shop.purchases, i + 1)
            XCTAssertFalse(store.paid)
            XCTAssertEqual(Shop.finished, [])
        }
    }

    /// To somebody who comes back, iOS 27 can hand over the old month first. Nothing was paid, so the app asks once more.
    func testComingBackAfterAPlanEnded() async {
        let store = shop()
        Shop.result = {
            if Shop.purchases == 1 { return .success(.verified(month(-60, id: 1))) }
            Shop.entitlements = [.verified(month(id: 2))]
            return .success(.verified(month(id: 2)))
        }
        var outcome = await store.buy()
        XCTAssertEqual(outcome, .bought)
        XCTAssertEqual(Shop.purchases, 2)
        XCTAssertEqual(Shop.finished, [1, 2])
        // And if it is the old one again, that is no purchase.
        let other = shop()
        Shop.result = { .success(.verified(month(-60))) }
        outcome = await other.buy()
        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(Shop.purchases, 2)
        XCTAssertFalse(other.paid)
    }

    /// Apple's list can be a moment behind.
    func testAListThatIsBehind() async {
        let store = shop(), t = month()
        sell(t, opens: false)
        Task { try? await Task.sleep(for: .milliseconds(700)); Shop.entitlements = [.verified(t)] }
        let clock = ContinuousClock(), start = clock.now
        var outcome = await store.buy()
        XCTAssertEqual(outcome, .bought)
        XCTAssertLessThan(clock.now - start, .milliseconds(1600), "It goes on as soon as the list is right")
        // Far behind: Apple confirmed the purchase, so the poses open, and close on the last day.
        let late = shop()
        sell(month(4), opens: false)
        outcome = await late.buy()
        XCTAssertEqual(outcome, .bought)
        XCTAssertTrue(late.paid)
        XCTAssertGreaterThanOrEqual(Shop.entitlementLooks, 11)
        await until(4) { !late.paid }
        XCTAssertFalse(late.paid)
    }

    func testARefundWhileBuyingOpensNothing() async {
        let store = shop()
        sell(month(revoked: true), opens: false)
        var outcome = await store.buy()
        XCTAssertEqual(outcome, .failed)
        XCTAssertFalse(store.paid)
        sell(Transaction(productID: Store.productID, until: nil), opens: false)
        outcome = await store.buy()
        XCTAssertEqual(outcome, .failed)
    }

    /// The switch for our own store pictures. It is not in the app that customers get.
    func testPretendingForPictures() async {
        let store = shop()
        store.setPaidForScreenshots()
        XCTAssertTrue(store.paid)
        await store.refresh()
        XCTAssertTrue(store.paid)
    }

    // MARK: Restore and news

    func testRestore() async {
        let store = shop()
        var found = await store.restore()
        XCTAssertFalse(found)
        XCTAssertEqual(Shop.synced, 1)
        Shop.afterSync = [.verified(month())]
        found = await store.restore()
        XCTAssertTrue(found)
        XCTAssertTrue(store.paid)
    }

    /// A parent says yes, a renewal, a refund: the app hears it while it is open.
    func testNewsFromApple() async {
        let store = shop()
        store.start(); store.start()
        await until { store.product != nil && Shop.listeners > 0 }
        await settle()
        XCTAssertNotNil(store.product)
        XCTAssertEqual(Shop.listeners, 1, "One listener, however often the screen appears")
        XCTAssertEqual(Shop.entitlementLooks, 1)
        let bought = month(id: 5)
        Shop.entitlements = [.verified(bought)]
        Shop.tell(.verified(bought))
        await until { store.paid }
        XCTAssertTrue(store.paid)
        XCTAssertEqual(Shop.finished, [5])
        // A payment that failed changes the state only.
        let failed = Status(.inBillingRetryPeriod, bought)
        Shop.statuses = [failed]
        Shop.tell(failed)
        await until { !store.paid }
        XCTAssertFalse(store.paid)
        XCTAssertEqual(Shop.finished, [5])
        Shop.tell(.unverified(month(id: 6)))
        await settle()
        XCTAssertEqual(Shop.finished, [5], "Not from Apple, so not finished")
    }

    func testAStartLooksAtThePlan() async {
        let store = shop()
        Shop.entitlements = [.verified(month())]
        store.start()
        await until { store.paid }
        XCTAssertTrue(store.paid)
    }
}
