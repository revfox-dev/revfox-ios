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

        /// Shows Apple's subscription management sheet, where the customer can
        /// change plan, cancel, or turn renewal back on. Changes reach RevFox
        /// through App Store notifications; the customer is also refreshed once
        /// the sheet closes.
        ///
        /// - Parameter subscriptionGroupId: Opens one subscription group's
        ///   page, such as ``RevFoxProduct/subscriptionGroupId``. iOS 17 and
        ///   later; ignored before.
        /// - Throws: ``RevFoxError`` with `store_sheet_failed` when StoreKit
        ///   can't show the sheet.
        @MainActor
        public func showManageSubscriptions(
            in scene: UIWindowScene,
            subscriptionGroupId: String? = nil
        ) async throws {
            try ensureInitialized()
            try await runStoreSheet("subscription management") {
                if #available(iOS 17.0, *), let subscriptionGroupId {
                    try await AppStore.showManageSubscriptions(
                        in: scene,
                        subscriptionGroupID: subscriptionGroupId
                    )
                } else {
                    try await AppStore.showManageSubscriptions(in: scene)
                }
            }
        }

        /// Shows Apple's sheet for asking a refund of an App Store purchase.
        ///
        /// Apple decides the refund, usually within 48 hours. When it grants
        /// one, the `REFUND` notification ends the purchase's benefits and
        /// ``customerUpdates`` reflects it.
        ///
        /// - Parameter purchase: An App Store purchase from
        ///   ``RevFoxCustomer/purchases``.
        /// - Returns: Whether the customer sent the request.
        /// - Throws: ``RevFoxError`` with `refund_unavailable` for a purchase
        ///   from another store, or `store_sheet_failed` when StoreKit can't
        ///   show the sheet or refuses the request, for example a duplicate one.
        @MainActor
        public func beginRefundRequest(
            for purchase: RevFoxPurchaseStatus,
            in scene: UIWindowScene
        ) async throws -> RevFoxRefundRequestStatus {
            try ensureInitialized()
            let transactionId = try refundTransactionId(for: purchase)
            let status = try await runStoreSheet("refund request") {
                try await StoreKit.Transaction.beginRefundRequest(for: transactionId, in: scene)
            }
            return status == .success ? .success : .userCancelled
        }
    #endif

    /// Runs a StoreKit sheet, then refreshes the customer, since what the
    /// sheet did reaches the backend on its own.
    @MainActor
    func runStoreSheet<Result>(
        _ name: String,
        present: () async throws -> Result
    ) async throws -> Result {
        let result: Result
        do {
            result = try await present()
        } catch {
            throw RevFoxError(
                code: "store_sheet_failed",
                message: "The App Store could not show the \(name) sheet.",
                userInfo: ["underlyingError": String(describing: error)]
            )
        }
        refreshCustomer()
        return result
    }

    /// The App Store transaction a refund request is for.
    func refundTransactionId(for purchase: RevFoxPurchaseStatus) throws -> UInt64 {
        guard purchase.store == "APP_STORE", let id = UInt64(purchase.id) else {
            throw RevFoxError(
                code: "refund_unavailable",
                message: "Only App Store purchases can be refunded from the app.",
                userInfo: ["purchaseId": purchase.id, "store": purchase.store]
            )
        }
        return id
    }
}
