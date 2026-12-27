import StoreKit
import Observation

/// The one monthly plan, straight through Apple. Nothing else is involved.
@MainActor
@Observable
final class Store {
    static let productID = "app.posestencil.ios.monthly"

    enum Outcome { case bought, cancelled, waiting, failed }
    enum Plan: Equatable {
        case none
        case renews(Date)
        /// Cancelled, but already paid for until this day.
        case ends(Date)
        /// Apple could not take the payment. It keeps trying for a while.
        case paymentProblem
        case ended
    }

    private(set) var product: Product?
    private(set) var paid = false
    private(set) var plan = Plan.none
    private(set) var loading = false
    private var updates: [Task<Void, Never>] = []
    private var atExpiry: Task<Void, Never>?
    /// Apple's answer about the plan. The tests put a silent one in its place.
    @ObservationIgnored var askApple: @MainActor (String) async -> [Product.SubscriptionInfo.Status]? = { try? await Product.SubscriptionInfo.status(for: $0) }
    /// The look at the plan that began last, and one that has not begun yet.
    private var looking: Task<Void, Never>?
    private var waiting: Task<Void, Never>?

    func start() {
        guard updates.isEmpty else { return }
        updates = [
            Task { [weak self] in
                for await update in StoreKit.Transaction.updates {
                    if case .verified(let transaction) = update { await transaction.finish() }
                    await self?.refresh()
                }
            },
            // Cancelling, or a payment that failed, changes the plan without a new transaction.
            Task { [weak self] in
                for await _ in Product.SubscriptionInfo.Status.updates { await self?.refresh() }
            },
        ]
        Task {
            await loadProduct()
            await refresh()
        }
    }

    func loadProduct() async {
        guard product == nil, !loading else { return }
        loading = true
        product = try? await Product.products(for: [Self.productID]).first
        loading = false
    }

    /// One look after the other. Two at once could end with the older answer, and leave a plan open that Apple just closed.
    func refresh() async {
        if let waiting { return await waiting.value }
        let before = looking
        let next = Task {
            await before?.value
            waiting = nil
            await look()
        }
        waiting = next
        looking = next
        await next.value
    }

    /// Works offline too: Apple keeps a signed copy on the phone. Apple's list already leaves out plans that
    /// ended or were refunded, and keeps ones in the extra days Apple gives after a failed payment.
    private func look() async {
        var owned = false, until: Date?, group: String?
        for await entitlement in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = entitlement, t.productID == Self.productID, t.revocationDate == nil {
                owned = true
                until = t.expirationDate
                group = t.subscriptionGroupID
            }
        }
        // iOS 27 also lists a purchase that a parent refused, and a month whose payment failed after any extra days.
        // Only the state of the plan gives them away. The refused one has 0, which is none of Apple's real states.
        // No answer, for example offline, never locks out somebody who pays.
        if owned, let group, let known = await statuses(of: group), !known.isEmpty,
           known.allSatisfy({ $0.state.rawValue == 0 || $0.state == .inBillingRetryPeriod }) {
            owned = false
            until = nil
        }
        #if DEBUG
        paid = owned || pretendPaid
        #else
        paid = owned
        #endif
        lookAgain(at: until)
        await readPlan()
    }

    /// Apple's own words about the plan, or nil when they take longer than three seconds.
    /// Looks wait for each other, so one without a limit could hold up every later one, and buying with it.
    private func statuses(of group: String) async -> [Product.SubscriptionInfo.Status]? {
        let first = FirstAnswer()
        return await withCheckedContinuation { waiting in
            first.waiting = waiting
            Task { @MainActor in first.give(await askApple(group)) }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(3))
                first.give(nil)
            }
        }
    }

    private func readPlan() async {
        guard let group = product?.subscription?.subscriptionGroupID, let status = await statuses(of: group)?.first,
              case .verified(let renewal) = status.renewalInfo, case .verified(let last) = status.transaction else {
            if !paid { plan = .none }
            return
        }
        let day = last.expirationDate ?? .now
        plan = switch status.state {
        case .subscribed: renewal.willAutoRenew ? .renews(day) : .ends(day)
        case .inGracePeriod, .inBillingRetryPeriod: .paymentProblem
        case let state where state.rawValue == 0: .none
        default: .ended
        }
    }

    /// The end of a plan arrives without any message from Apple, so look once at that moment.
    private func lookAgain(at end: Date?) {
        atExpiry?.cancel()
        guard let end, end > .now else { return }
        atExpiry = Task { [weak self] in
            try? await Task.sleep(for: .seconds(end.timeIntervalSinceNow + 2))
            if !Task.isCancelled { await self?.refresh() }
        }
    }

    func buy() async -> Outcome {
        if product == nil { await loadProduct() }
        guard let product else { return .failed }
        do {
            for again in [false, true] {
                switch try await product.purchase() {
                case .success(.verified(let transaction)):
                    await transaction.finish()
                    // To somebody whose plan ended, iOS 27 can hand back the old month instead of selling a new one. Nothing was paid, so ask once more.
                    if !again, let end = transaction.expirationDate, end <= .now { continue }
                    return await opens(after: transaction) ? .bought : .failed
                case .success(.unverified): return .failed
                case .userCancelled: return .cancelled
                case .pending: return .waiting
                @unknown default: return .failed
                }
            }
            return .failed
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch {
            #if DEBUG
            print("RANDOM purchase failed: \(error)")
            #endif
            return .failed
        }
    }

    /// Apple's list can be a moment behind the purchase that Apple just confirmed.
    private func opens(after transaction: StoreKit.Transaction) async -> Bool {
        await refresh()
        for _ in 0..<10 where !paid {
            try? await Task.sleep(for: .milliseconds(300))
            await refresh()
        }
        if !paid, transaction.revocationDate == nil, let end = transaction.expirationDate, end > .now {
            paid = true
            lookAgain(at: end)
        }
        #if DEBUG
        if !paid { print("RANDOM bought but not open: until \(String(describing: transaction.expirationDate)), revoked \(String(describing: transaction.revocationDate))") }
        #endif
        return paid
    }

    /// True if a plan that is still running was found.
    func restore() async -> Bool {
        try? await AppStore.sync()
        await refresh()
        return paid
    }

    #if DEBUG
    private var pretendPaid = false
    func setPaidForScreenshots() {
        pretendPaid = true
        paid = true
    }
    #endif
}

/// Hands on the first of two answers and ignores the other.
@MainActor private final class FirstAnswer {
    var waiting: CheckedContinuation<[Product.SubscriptionInfo.Status]?, Never>?

    func give(_ statuses: [Product.SubscriptionInfo.Status]?) {
        waiting?.resume(returning: statuses)
        waiting = nil
    }
}
