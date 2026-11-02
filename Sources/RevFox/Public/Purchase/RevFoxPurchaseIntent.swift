//
//  RevFoxPurchaseIntent.swift
//  RevFox
//

import Foundation

/// A purchase the customer started on the App Store, from a promoted in-app
/// purchase on the product page or an in-app event. The app finishes it by
/// buying ``product`` when it is ready to, for example after onboarding.
public struct RevFoxPurchaseIntent: Sendable, Hashable {
    public let product: RevFoxProduct
    /// The offer the App Store promoted with the product, on iOS 18 and later,
    /// or `nil`. Buy with it the way its ``RevFoxOffer/kind`` takes.
    public let offer: RevFoxOffer?

    init(product: RevFoxProduct, offer: RevFoxOffer?) {
        self.product = product
        self.offer = offer
    }
}
