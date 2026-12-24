import StoreKit
import Observation

/// The single purchase, straight through Apple. Nothing else is involved.
@MainActor
@Observable
final class Store {
    static let productID = "app.posestencil.ios.full"

    enum Outcome { case bought, cancelled, waiting, failed }

    private(set) var product: Product?
    private(set) var paid = false
    private(set) var loading = false
    private var updates: Task<Void, Never>?

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in StoreKit.Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await loadProduct()
        }
    }

    func loadProduct() async {
        guard product == nil, !loading else { return }
        loading = true
        product = try? await Product.products(for: [Self.productID]).first
        loading = false
    }

    /// Works offline too: Apple keeps a signed copy on the phone. A refund closes the paid poses again.
    func refresh() async {
        var owned = false
        for await entitlement in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = entitlement, t.productID == Self.productID, t.revocationDate == nil { owned = true }
        }
        #if DEBUG
        paid = owned || pretendPaid
        #else
        paid = owned
        #endif
    }

    func buy() async -> Outcome {
        if product == nil { await loadProduct() }
        guard let product else { return .failed }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                return paid ? .bought : .failed
            case .success(.unverified): return .failed
            case .userCancelled: return .cancelled
            case .pending: return .waiting
            @unknown default: return .failed
            }
        } catch StoreKitError.userCancelled {
            return .cancelled
        } catch { return .failed }
    }

    /// True if an earlier purchase was found.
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
