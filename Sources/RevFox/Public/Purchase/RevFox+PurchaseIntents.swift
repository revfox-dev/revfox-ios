//
//  RevFox+PurchaseIntents.swift
//  RevFox
//

import Foundation
import StoreKit

extension RevFox {

    /// Purchases the customer started on the App Store, from promoted in-app
    /// purchases or in-app events. Listen from launch and buy each intent's
    /// product when the app is ready to:
    ///
    /// ```swift
    /// for await intent in RevFox.shared.purchaseIntents {
    ///     _ = try await RevFox.shared.purchase(intent.product)
    /// }
    /// ```
    ///
    /// Nothing is bought unless the app does. An intent that arrived before
    /// anyone listened goes to the first listener only. iOS 16.4 and later;
    /// earlier versions never yield.
    public var purchaseIntents: AsyncStream<RevFoxPurchaseIntent> {
        purchaseIntentRelay.stream()
    }

    func startObservingPurchaseIntents() {
        guard #available(iOS 16.4, macOS 14.4, *) else { return }
        Task { [weak self] in
            for await intent in PurchaseIntent.intents {
                guard let self, let product = intent.product.toPublic() else { continue }
                var offer: RevFoxOffer?
                if #available(iOS 18.0, macOS 15.0, *) {
                    offer = intent.offer?.toPublic()
                }
                self.purchaseIntentRelay.deliver(
                    RevFoxPurchaseIntent(product: product, offer: offer)
                )
            }
        }
    }
}
