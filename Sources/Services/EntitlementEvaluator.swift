import Foundation

/// How the current Apple Account holds Keyline Pro.
///
/// Matches StoreKit `Transaction.OwnershipType` as documented for Family Sharing
/// and Group Purchases / Volume Purchasing:
/// - `purchased`: the group purchaser or individual subscriber
/// - `familyShared`: a Family Sharing beneficiary of the purchaser’s seat
/// - `assigned`: an invited Group Purchases member (Apple-hosted) or an
///   organization assignee (Apple Business / School Manager)
enum SubscriptionOwnership: String, Equatable {
    case purchased
    case familyShared
    case assigned

    var grantsAccess: Bool { true }
}

/// A StoreKit-independent snapshot of one transaction, for tests and gating.
struct EntitlementSnapshot: Equatable {
    var productID: String
    var expirationDate: Date?
    var revocationDate: Date?
    var isUpgraded: Bool
    var ownership: SubscriptionOwnership
    var purchasedQuantity: Int

    init(
        productID: String,
        expirationDate: Date? = nil,
        revocationDate: Date? = nil,
        isUpgraded: Bool = false,
        ownership: SubscriptionOwnership = .purchased,
        purchasedQuantity: Int = 1
    ) {
        self.productID = productID
        self.expirationDate = expirationDate
        self.revocationDate = revocationDate
        self.isUpgraded = isUpgraded
        self.ownership = ownership
        self.purchasedQuantity = purchasedQuantity
    }
}

struct EntitlementDecision: Equatable {
    var isPro: Bool
    var productID: String?
    var ownership: SubscriptionOwnership?
    /// Seat count on the entitled transaction (`purchasedQuantity`). Members typically have 1.
    var seatCount: Int

    static let free = EntitlementDecision(isPro: false, productID: nil, ownership: nil, seatCount: 0)
}

/// Pure entitlement and feature-gate logic. No StoreKit types, so unit tests run without the store.
enum EntitlementEvaluator {
    /// Grant access from the customer’s own verified, unrevoked, unexpired entitlement.
    /// Includes Family Sharing (`familyShared`) and Group Purchases / volume seats (`assigned`).
    static func decision(from entitlements: [EntitlementSnapshot], now: Date = Date()) -> EntitlementDecision {
        let active = entitlements.filter { snapshot in
            guard KeylineProducts.allIDs.contains(snapshot.productID) else { return false }
            if snapshot.revocationDate != nil { return false }
            if snapshot.isUpgraded { return false }
            if let expiration = snapshot.expirationDate, expiration <= now { return false }
            return true
        }

        guard let match = active.first else { return .free }
        return EntitlementDecision(
            isPro: true,
            productID: match.productID,
            ownership: match.ownership,
            seatCount: max(1, match.purchasedQuantity)
        )
    }

    static func allows(_ feature: KeylineFeature, decision: EntitlementDecision) -> Bool {
        switch feature {
        case .view:
            return true
        case .export, .batchExport:
            return decision.isPro
        }
    }
}
