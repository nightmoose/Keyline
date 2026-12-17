import AppKit
import StoreKit
import SwiftUI

struct PaywallView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @Environment(\.dismiss) private var dismiss

    @State private var selectedProductID = KeylineProducts.yearlyID
    @State private var seatCount = 1

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            planPicker
            if showsSeatStepper {
                seatRow
            }
            if let message = store.statusMessage {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            subscribeButton
            HStack {
                Button("Restore Purchases") {
                    Task { await store.restorePurchases() }
                }
                .disabled(store.products.isEmpty && store.statusMessage != nil)
                Spacer()
                Button("Manage Subscription") {
                    store.manageSubscription()
                }
            }
            .controlSize(.small)
            footnotes
        }
        .padding(24)
        .frame(minWidth: 420, idealWidth: 460, maxWidth: 520)
        .task {
            await store.refresh()
            if store.yearlyProduct == nil, let monthly = store.monthlyProduct {
                selectedProductID = monthly.id
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Keyline Pro")
                .font(.title2.weight(.semibold))
            Text("Opening and viewing files stays free. Pro unlocks export to PDF, PNG, JPEG, TIFF, and OpenRaster.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var planPicker: some View {
        VStack(spacing: 8) {
            if store.products.isEmpty {
                ProgressView("Loading plans…")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(store.products, id: \.id) { product in
                Button {
                    selectedProductID = product.id
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(product.displayName)
                                .font(.headline)
                            Text(planSubtitle(product))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if let seatPricing = Self.seatPricingSummary(product) {
                                Text(seatPricing)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        Spacer()
                        Text(product.displayPrice)
                            .font(.body.monospacedDigit())
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selectedProductID == product.id ? Color.accentColor.opacity(0.12) : Color.secondary.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .strokeBorder(selectedProductID == product.id ? Color.accentColor : Color.clear, lineWidth: 1.5)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var showsSeatStepper: Bool { true }

    private var seatRow: some View {
        HStack {
            Text("Seats")
            Spacer()
            Stepper(value: $seatCount, in: 1...KeylineProducts.maxSeats) {
                Text("\(seatCount)")
                    .font(.body.monospacedDigit())
                    .frame(minWidth: 28, alignment: .trailing)
            }
            .frame(maxWidth: 160)
        }
    }

    private var subscribeButton: some View {
        Button {
            guard let product = selectedProduct else { return }
            Task { await store.purchase(product, seatCount: seatCount) }
        } label: {
            Text(subscribeTitle)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(selectedProduct == nil)
    }

    private var footnotes: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Auto-renewable. Cancel any time in Manage Subscription. Pricing is set in App Store Connect.")
            if selectedProduct?.isFamilyShareable == true {
                Text("Family Sharing: family members of the purchaser receive their own entitlement. If this plan is also a Group Purchase, only the group purchaser’s seat can be shared with Family.")
            }
            Text("Teams: buy up to \(KeylineProducts.maxSeats) seats in one purchase (App Store Group Purchases). Invite people in Manage Subscription. Each member signs in with their own Apple Account.")
            Button("Not now") {
                dismiss()
            }
            .buttonStyle(.link)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var selectedProduct: Product? {
        store.products.first { $0.id == selectedProductID }
            ?? store.yearlyProduct
            ?? store.monthlyProduct
    }

    private var subscribeTitle: String {
        guard let product = selectedProduct else { return "Subscribe" }
        if seatCount > 1 {
            return "Subscribe · \(seatCount) seats"
        }
        return "Subscribe · \(product.displayPrice)"
    }

    private func planSubtitle(_ product: Product) -> String {
        if product.id == KeylineProducts.yearlyID {
            return "Billed yearly"
        }
        if product.id == KeylineProducts.monthlyID {
            return "Billed monthly"
        }
        return product.description
    }

    /// Per-seat tiers from StoreKit `pricingTerms`. Requires macOS 27.3 SDK and runtime.
    private static func seatPricingSummary(_ product: Product) -> String? {
        if #available(macOS 27.3, *) {
            return MultiSeatPriceCopy.summary(for: product)
        }
        return nil
    }
}

@available(macOS 27.3, *)
enum MultiSeatPriceCopy {
    static func summary(for product: Product) -> String? {
        guard product.supportsMultiSeatPurchase,
              let pricingTerms = product.subscription?.pricingTerms else {
            return nil
        }
        var lines: [String] = []
        for terms in pricingTerms {
            guard case .seatBased(let seatPricing) = terms.pricingModel else { continue }
            for tier in seatPricing.priceTiers {
                let range = tier.maximumSeats.map { "\(tier.minimumSeats)–\($0)" } ?? "\(tier.minimumSeats)+"
                lines.append("\(range) seats: \(tier.billingInfo.displayPrice) / seat")
            }
        }
        guard !lines.isEmpty else { return nil }
        return lines.joined(separator: " · ")
    }
}

/// Presents Apple’s manage-subscriptions sheet. The group-scoped variant
/// (`subscriptionGroupID`) is the one Group Purchases docs recommend on macOS 27.3+.
struct ManageSubscriptionsPresenter: ViewModifier {
    @Binding var isPresented: Bool
    let subscriptionGroupID: String?

    func body(content: Content) -> some View {
        if #available(macOS 27.3, *) {
            if let subscriptionGroupID, !subscriptionGroupID.isEmpty {
                content.manageSubscriptionsSheet(isPresented: $isPresented, subscriptionGroupID: subscriptionGroupID)
            } else {
                content.manageSubscriptionsSheet(isPresented: $isPresented)
            }
        } else {
            // manageSubscriptionsSheet is macOS 27.3+ on the Mac, so older systems
            // open the App Store subscriptions page instead.
            content
                .onChange(of: isPresented) { _, presented in
                    guard presented else { return }
                    if let url = URL(string: "https://apps.apple.com/account/subscriptions") {
                        NSWorkspace.shared.open(url)
                    }
                    isPresented = false
                }
        }
    }
}
