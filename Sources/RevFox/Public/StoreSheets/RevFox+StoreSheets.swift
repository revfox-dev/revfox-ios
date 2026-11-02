//
//  RevFox+StoreSheets.swift
//  RevFox
//

import Foundation
import StoreKit

#if os(iOS)
    import UIKit
#endif

extension RevFox {

    #if os(iOS)
        /// Shows Apple's sheet for redeeming a subscription offer code.
        ///
        /// A redeemed code arrives as a StoreKit transaction, which RevFox
        /// reports like any other purchase, so ``customerUpdates`` picks it
        /// up. The customer is also refreshed once the sheet closes. On iOS 15
        /// the sheet comes from StoreKit 1 and this returns as soon as it
        /// shows.
        ///
        /// - Throws: ``RevFoxError`` with `store_sheet_failed` when StoreKit
        ///   can't show the sheet.
        @MainActor
        public func presentOfferCodeRedeemSheet(in scene: UIWindowScene) async throws {
            try ensureInitialized()
            try await runStoreSheet("offer code redemption") {
                if #available(iOS 16.0, *) {
                    try await AppStore.presentOfferCodeRedeemSheet(in: scene)
                } else {
                    SKPaymentQueue.default().presentCodeRedemptionSheet()
                }
            }
        }
    #endif

    /// Runs a StoreKit sheet, then refreshes the customer, since what the
    /// sheet did reaches the backend on its own.
    @MainActor
    func runStoreSheet(
        _ name: String,
        present: () async throws -> Void
    ) async throws {
        do {
            try await present()
        } catch {
            throw RevFoxError(
                code: "store_sheet_failed",
                message: "The App Store could not show the \(name) sheet.",
                userInfo: ["underlyingError": String(describing: error)]
            )
        }
        refreshCustomer()
    }
}
