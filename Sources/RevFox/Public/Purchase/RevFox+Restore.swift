//
//  RevFox+Restore.swift
//  RevFox
//

import Foundation

extension RevFox {

    /// Re-attaches purchases the customer already owns to this install.
    ///
    /// Wire your "Restore Purchases" button to this. Apple requires one in any
    /// app selling non-consumables or subscriptions, and this is what it is
    /// for: someone who bought on another device, or reinstalled, and whose
    /// purchases are recorded against a customer id this install has never
    /// seen.
    ///
    /// Works in both integration modes, and never finishes a transaction —
    /// that stays the store's business in managed mode and yours in observer
    /// mode.
    ///
    /// - Returns: The customer as the backend sees them once every purchase
    ///   that could be linked has been. A customer with no purchases means
    ///   Apple reported nothing to restore, which is an answer rather than a
    ///   failure.
    /// - Throws: ``RevFoxError`` when nothing could be linked at all, or when
    ///   the purchases were linked but the resulting customer could not be
    ///   read back. Calling it again is safe in both cases.
    @discardableResult
    public func restorePurchases() async throws -> RevFoxCustomer {
        try ensureInitialized()

        let customer = try await purchaseRestorer.restore()
        apply(customer)
        return customer
    }
}
