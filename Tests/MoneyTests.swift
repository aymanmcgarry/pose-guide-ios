import StoreKit
import SwiftUI
import StoreKitTest
import XCTest
@testable import PoseStencil

/// Everything that can happen between tapping the price and owning the poses.
@MainActor final class MoneyTests: XCTestCase {
    private var session: SKTestSession!

    override func setUp() async throws {
        try XCTSkipIf(ProcessInfo.processInfo.environment["NO_PURCHASES"] == "1", "Test purchases need iOS 26.2")
        session = try SKTestSession(configurationFileNamed: "Store")
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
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
        XCTAssertNotEqual(store.product?.displayPrice, "$14.99")
        XCTAssertEqual(store.product?.price, 14.99)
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
