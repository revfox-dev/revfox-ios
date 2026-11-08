enum PreferencesKey {
    static let apiKeyHash = "revfox.apiKeyHash"
    static let cachedCustomer = "revfox.cachedCustomer"
    static let isAnonymous = "revfox.isAnonymous"
    static let benefitsByProduct = "revfox.benefitsByProduct"
    static let transactionLedger = "revfox.transactionLedger"
    static let attributes = "revfox.attributes"
    /// Set once the AdServices attribution token was collected for this
    /// install.
    static let adServicesTokenCollected = "revfox.adServicesTokenCollected"
    /// Set once the app opted in to device identifiers with
    /// `collectDeviceIdentifiers()`; device details are only sent after.
    static let deviceIdentifiersCollected = "revfox.deviceIdentifiersCollected"
    /// The anonymous id whose purchases still have to move to the signed-in
    /// customer. Kept until every one of them has.
    static let carryOverFrom = "revfox.carryOverFrom"
}

enum KeychainKey {
    static let customerId = "revfox.customerId"
}
