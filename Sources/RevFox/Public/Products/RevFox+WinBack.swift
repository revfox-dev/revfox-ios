//
//  RevFox+WinBack.swift
//  RevFox
//

import Foundation
import StoreKit

extension RevFox {

    /// The win-back offers this customer can redeem on `product`, best first,
    /// as App Store Connect ranks them. Buy one with
    /// ``purchase(_:offer:winBackOffer:appAccountToken:)``.
    ///
    /// Apple decides eligibility from the customer's subscription history in
    /// the product's group, so the answer is usually empty for someone who is
    /// subscribed now or never was. Always empty before iOS 18.
    public func eligibleWinBackOffers(
        for product: RevFoxProduct
    ) async throws -> [RevFoxOffer] {
        try ensureInitialized()

        guard #available(iOS 18.0, macOS 15.0, *), !product.winBackOffers.isEmpty
        else { return [] }

        guard let subscription = try await storeProduct(id: product.id).subscription
        else { return [] }

        let statuses: [Product.SubscriptionInfo.Status]
        do {
            statuses = try await subscription.status
        } catch {
            throw RevFoxError(
                code: "store_products_unavailable",
                message: "Could not load the subscription status from the App Store.",
                userInfo: [
                    "productId": product.id,
                    "underlyingError": String(describing: error),
                ]
            )
        }

        let eligibleIds = statuses.flatMap { status -> [String] in
            guard case let .verified(renewalInfo) = status.renewalInfo else { return [] }
            return renewalInfo.eligibleWinBackOfferIDs
        }
        return product.winBackOffers.ordered(byEligibleIds: eligibleIds)
    }
}

extension Array where Element == RevFoxOffer {
    /// The offers named in `ids`, in that order, each once.
    func ordered(byEligibleIds ids: [String]) -> [RevFoxOffer] {
        var seen: Set<String> = []
        return ids.compactMap { id in
            guard seen.insert(id).inserted else { return nil }
            return first { $0.id == id }
        }
    }
}
