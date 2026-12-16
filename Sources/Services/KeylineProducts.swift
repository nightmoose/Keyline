import Foundation

/// App Store product identifiers for the Keyline Pro subscription group.
/// Pricing and Group Purchases (multiseat) are configured in App Store Connect.
enum KeylineProducts {
    static let monthlyID = "com.nightmoose.keyline.pro.monthly"
    static let yearlyID = "com.nightmoose.keyline.pro.yearly"

    static let allIDs: Set<String> = [monthlyID, yearlyID]
    static let allIDList: [String] = [monthlyID, yearlyID]

    /// Display name of the subscription group. The numeric group ID comes from StoreKit at runtime.
    static let subscriptionGroupName = "Keyline Pro"

    /// App Store Group Purchases allow up to 100 seats, including the group purchaser.
    static let maxSeats = 100
}

enum KeylineFeature: String, Equatable, CaseIterable {
    /// Opening and viewing every supported file. Always free.
    case view
    /// PDF, PNG, JPEG, TIFF, and OpenRaster export.
    case export
    /// Batch export, if the app adds it later. Same gate as single-file export.
    case batchExport
}
