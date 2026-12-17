import Combine
import Foundation
import StoreKit

/// StoreKit 2 controller for the Keyline Pro auto-renewable subscription.
///
/// Entitlement: `Transaction.currentEntitlements` plus `Transaction.updates`.
/// Access is decided from this Apple Account’s own verified transaction, including
/// `ownershipType` of purchased, familyShared, and assigned (Group Purchases /
/// Volume Purchasing). See Apple’s “Supporting multiseat purchases in your app”.
@MainActor
final class SubscriptionStore: ObservableObject {
    static let shared = SubscriptionStore()

    @Published private(set) var products: [Product] = []
    @Published private(set) var decision: EntitlementDecision = .free
    @Published private(set) var statusMessage: String?
    @Published var isPaywallPresented = false
    @Published var isManageSubscriptionsPresented = false

    private var updatesTask: Task<Void, Never>?

    var isPro: Bool { decision.isPro }

    var monthlyProduct: Product? {
        products.first { $0.id == KeylineProducts.monthlyID }
    }

    var yearlyProduct: Product? {
        products.first { $0.id == KeylineProducts.yearlyID }
    }

    var subscriptionGroupID: String? {
        products.first?.subscription?.subscriptionGroupID
    }

    init() {
        updatesTask = Task { [weak self] in
            await self?.listenForUpdates()
        }
        Task { [weak self] in
            await self?.refresh()
        }
    }

    func presentPaywall() {
        isPaywallPresented = true
        Task { await refresh() }
    }

    func allows(_ feature: KeylineFeature) -> Bool {
        EntitlementEvaluator.allows(feature, decision: decision)
    }

    func refresh() async {
        await loadProducts()
        await refreshEntitlements()
    }

    func loadProducts() async {
        do {
            let loaded = try await Product.products(for: KeylineProducts.allIDList)
            products = loaded.sorted { lhs, rhs in
                let order = [KeylineProducts.monthlyID, KeylineProducts.yearlyID]
                let li = order.firstIndex(of: lhs.id) ?? .max
                let ri = order.firstIndex(of: rhs.id) ?? .max
                return li < ri
            }
        } catch {
            statusMessage = "Couldn’t load subscription plans. \(error.localizedDescription)"
        }
    }

    func refreshEntitlements() async {
        var snapshots: [EntitlementSnapshot] = []
        for await result in Transaction.currentEntitlements {
            guard let transaction = verified(result) else { continue }
            snapshots.append(EntitlementSnapshot(transaction: transaction))
        }
        decision = EntitlementEvaluator.decision(from: snapshots)
    }

    /// Buy `seatCount` seats of `product`. Pass 1 for an individual subscription.
    /// `Product.PurchaseOption.seats(_:)` is the Group Purchases purchase option
    /// (back-deployed to macOS 12; merchandising APIs need macOS 27.3).
    func purchase(_ product: Product, seatCount: Int) async {
        statusMessage = nil
        let seats = min(KeylineProducts.maxSeats, max(1, seatCount))
        do {
            var options: Set<Product.PurchaseOption> = []
            if seats > 1 {
                options.insert(.seats(seats))
            }
            let result = try await product.purchase(options: options)
            switch result {
            case .success(let verification):
                guard let transaction = verified(verification) else {
                    statusMessage = "The App Store could not verify this purchase."
                    return
                }
                await transaction.finish()
                await refreshEntitlements()
                if decision.isPro {
                    isPaywallPresented = false
                }
            case .userCancelled:
                break
            case .pending:
                statusMessage = "This purchase is pending approval."
            @unknown default:
                break
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func restorePurchases() async {
        statusMessage = nil
        do {
            try await AppStore.sync()
            await refreshEntitlements()
            if !decision.isPro {
                statusMessage = "No Keyline Pro subscription was found for this Apple Account."
            } else {
                isPaywallPresented = false
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func manageSubscription() {
        isManageSubscriptionsPresented = true
    }

    private func listenForUpdates() async {
        for await result in Transaction.updates {
            if let transaction = verified(result) {
                await transaction.finish()
            }
            await refreshEntitlements()
        }
    }

    private func verified<T>(_ result: VerificationResult<T>) -> T? {
        switch result {
        case .verified(let value):
            return value
        case .unverified:
            return nil
        }
    }
}

extension EntitlementSnapshot {
    init(transaction: Transaction) {
        self.init(
            productID: transaction.productID,
            expirationDate: transaction.expirationDate,
            revocationDate: transaction.revocationDate,
            isUpgraded: transaction.isUpgraded,
            ownership: SubscriptionOwnership(transaction.ownershipType),
            purchasedQuantity: max(1, transaction.purchasedQuantity)
        )
    }
}

extension SubscriptionOwnership {
    init(_ type: Transaction.OwnershipType) {
        switch type {
        case .familyShared:
            self = .familyShared
        case .purchased:
            self = .purchased
        default:
            // Includes `.assigned` (Group Purchases invitees and volume assignees).
            self = .assigned
        }
    }
}
