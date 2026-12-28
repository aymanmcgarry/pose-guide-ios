@_exported import SwiftUI

/// The App Store as the tests want it to be. It only repeats facts; every rule about them is in the app.
@MainActor public enum Shop {
    public static var open = true
    public static var result: () async throws -> Product.PurchaseResult = { .userCancelled }
    public static var purchases = 0, productLoads = 0, statusLooks = 0, synced = 0, entitlementLooks = 0
    public static var entitlements: [VerificationResult<Transaction>] = []
    public static var statuses: [Product.SubscriptionInfo.Status]? = []
    public static var finished: [UInt64] = []
    /// What Restore finds that the phone did not know.
    public static var afterSync: [VerificationResult<Transaction>]?
    /// Runs while the app is looking at the plan.
    public static var whileLooking: (() async -> Void)?
    static var transactionNews: [AsyncStream<VerificationResult<Transaction>>.Continuation] = []
    static var statusNews: [AsyncStream<Product.SubscriptionInfo.Status>.Continuation] = []
    public static var listeners: Int { transactionNews.count }
    public static func tell(_ t: VerificationResult<Transaction>) { transactionNews.forEach { $0.yield(t) } }
    public static func tell(_ s: Product.SubscriptionInfo.Status) { statusNews.forEach { $0.yield(s) } }
    public static func reset() {
        open = true; result = { .userCancelled }; purchases = 0; productLoads = 0; statusLooks = 0; synced = 0; entitlementLooks = 0
        entitlements = []; statuses = []; finished = []; afterSync = nil; whileLooking = nil; transactionNews = []; statusNews = []
    }
}

public enum VerificationResult<Value: Sendable>: Sendable { case verified(Value), unverified(Value) }
public enum StoreKitError: Error { case userCancelled, networkError }

public struct Transaction: Sendable {
    public var id: UInt64, productID: String, subscriptionGroupID: String?, expirationDate: Date?, revocationDate: Date?
    public init(id: UInt64 = 1, productID: String, group: String? = "group", until: Date?, revoked: Date? = nil) {
        self.id = id; self.productID = productID; subscriptionGroupID = group; expirationDate = until; revocationDate = revoked
    }
    @MainActor public func finish() async { Shop.finished.append(id) }
    @MainActor public static var updates: AsyncStream<VerificationResult<Transaction>> { AsyncStream { Shop.transactionNews.append($0) } }
    @MainActor public static var currentEntitlements: AsyncStream<VerificationResult<Transaction>> {
        Shop.entitlementLooks += 1
        let now = Shop.entitlements, wait = Shop.whileLooking
        return AsyncStream { go in Task { await wait?(); now.forEach { go.yield($0) }; go.finish() } }
    }
}

public struct Product: Sendable {
    public var id: String, displayPrice: String, subscription: SubscriptionInfo?
    public init(id: String, displayPrice: String = "$4.99", group: String = "group") { self.id = id; self.displayPrice = displayPrice; subscription = .init(subscriptionGroupID: group) }
    public enum PurchaseResult: Sendable { case success(VerificationResult<Transaction>), userCancelled, pending }
    @MainActor public static func products(for ids: [String]) async throws -> [Product] {
        Shop.productLoads += 1
        try? await Task.sleep(for: .milliseconds(20))
        if !Shop.open { throw StoreKitError.networkError }
        return ids.map { Product(id: $0) }
    }
    @MainActor public func purchase() async throws -> PurchaseResult { Shop.purchases += 1; return try await Shop.result() }

    public struct SubscriptionInfo: Sendable {
        public var subscriptionGroupID: String
        @MainActor public static func status(for group: String) async throws -> [Status] {
            Shop.statusLooks += 1
            guard let all = Shop.statuses, group == "group" else { throw StoreKitError.networkError }
            return all
        }
        public struct RenewalState: RawRepresentable, Equatable, Sendable {
            public var rawValue: Int
            public init(rawValue: Int) { self.rawValue = rawValue }
            public static let subscribed = Self(rawValue: 1), expired = Self(rawValue: 2), inBillingRetryPeriod = Self(rawValue: 3), inGracePeriod = Self(rawValue: 4), revoked = Self(rawValue: 5)
        }
        public struct RenewalInfo: Sendable { public var willAutoRenew: Bool; public init(willAutoRenew: Bool) { self.willAutoRenew = willAutoRenew } }
        public struct Status: Sendable {
            public var state: RenewalState, renewalInfo: VerificationResult<RenewalInfo>, transaction: VerificationResult<Transaction>
            public init(_ state: RenewalState, renews: Bool = true, _ transaction: Transaction, checked: Bool = true) {
                self.state = state; let info = RenewalInfo(willAutoRenew: renews)
                renewalInfo = checked ? .verified(info) : .unverified(info); self.transaction = checked ? .verified(transaction) : .unverified(transaction)
            }
            @MainActor public static var updates: AsyncStream<Status> { AsyncStream { Shop.statusNews.append($0) } }
        }
    }
}
@MainActor public enum AppStore { public static func sync() async throws { Shop.synced += 1; if let found = Shop.afterSync { Shop.entitlements = found } } }
