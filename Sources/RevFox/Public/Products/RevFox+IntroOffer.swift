//
//  RevFox+IntroOffer.swift
//  RevFox
//

import Foundation
import StoreKit

extension RevFox {

    /// Whether this customer can get `product`'s introductory offer (a free
    /// trial or an introductory price) right now. Apple allows one per
    /// subscription group, so a customer who had one, or subscribed, in the
    /// group before is not eligible.
    ///
    /// ``fetchProducts(ids:)`` and ``fetchPackage(id:)`` already leave out
    /// ``RevFoxProduct/introductoryOffer`` when the customer is not eligible;
    /// ask this to check again later, such as after a purchase, without
    /// fetching the products again. It is `false` for a product without an
    /// introductory offer and for anything but an auto-renewable subscription.
    public func isEligibleForIntroOffer(_ product: RevFoxProduct) async throws -> Bool {
        try ensureInitialized()

        guard product.kind == .autoRenewableSubscription else { return false }
        // StoreKit's product still has the offer when the fetched one had it
        // left out, so the answer does not depend on when it was fetched.
        guard let subscription = try await storeProduct(id: product.id).subscription,
            subscription.introductoryOffer != nil
        else { return false }
        return await subscription.isEligibleForIntroOffer
    }
}
