//
//  RevFoxProduct.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

public struct RevFoxProduct: Sendable, Codable, Hashable {
    public let id: String
    public let kind: RevFoxProductKind

    public let title: String
    public let description: String

    public let price: Decimal
    public let displayPrice: String
    public let currencyCode: String?
    public let currencySymbol: String?

    public let subscriptionPeriod: RevFoxSubscriptionPeriod?
    public let subscriptionGroupId: String?

    public let isFamilyShareable: Bool

    public let introductoryOffer: RevFoxOffer?
    public let promotionalOffers: [RevFoxOffer]
    /// Every win-back offer configured for the product, eligible or not. Ask
    /// ``RevFox/eligibleWinBackOffers(for:)`` which ones this customer can
    /// redeem. Always empty before iOS 18.
    public let winBackOffers: [RevFoxOffer]

    /// The RevFox package this product was fetched through with
    /// ``RevFox/fetchPackage(id:)``, or `nil` for a product fetched on its own.
    /// Buying the product reports it as the package the customer was shown.
    public let packageId: String?

    init(
        id: String,
        kind: RevFoxProductKind,
        title: String,
        description: String,
        price: Decimal,
        displayPrice: String,
        currencyCode: String?,
        currencySymbol: String?,
        subscriptionPeriod: RevFoxSubscriptionPeriod?,
        subscriptionGroupId: String?,
        isFamilyShareable: Bool,
        introductoryOffer: RevFoxOffer?,
        promotionalOffers: [RevFoxOffer],
        winBackOffers: [RevFoxOffer] = [],
        packageId: String? = nil
    ) {
        self.id = id
        self.kind = kind
        self.title = title
        self.description = description
        self.price = price
        self.displayPrice = displayPrice
        self.currencyCode = currencyCode
        self.currencySymbol = currencySymbol
        self.subscriptionPeriod = subscriptionPeriod
        self.subscriptionGroupId = subscriptionGroupId
        self.isFamilyShareable = isFamilyShareable
        self.introductoryOffer = introductoryOffer
        self.promotionalOffers = promotionalOffers
        self.winBackOffers = winBackOffers
        self.packageId = packageId
    }

    /// The same product without its introductory offer, for a customer who is
    /// not eligible for it.
    func withoutIntroductoryOffer() -> RevFoxProduct {
        RevFoxProduct(
            id: id,
            kind: kind,
            title: title,
            description: description,
            price: price,
            displayPrice: displayPrice,
            currencyCode: currencyCode,
            currencySymbol: currencySymbol,
            subscriptionPeriod: subscriptionPeriod,
            subscriptionGroupId: subscriptionGroupId,
            isFamilyShareable: isFamilyShareable,
            introductoryOffer: nil,
            promotionalOffers: promotionalOffers,
            winBackOffers: winBackOffers,
            packageId: packageId
        )
    }

    /// The same product, as shown in the package `id`, or in none for `nil`.
    /// ``RevFox/fetchPackage(id:)`` does this for you; it is for wrappers
    /// that hand products across a boundary and rebuild them on the way back.
    public func shown(inPackage id: String?) -> RevFoxProduct {
        RevFoxProduct(
            id: self.id,
            kind: kind,
            title: title,
            description: description,
            price: price,
            displayPrice: displayPrice,
            currencyCode: currencyCode,
            currencySymbol: currencySymbol,
            subscriptionPeriod: subscriptionPeriod,
            subscriptionGroupId: subscriptionGroupId,
            isFamilyShareable: isFamilyShareable,
            introductoryOffer: introductoryOffer,
            promotionalOffers: promotionalOffers,
            winBackOffers: winBackOffers,
            packageId: id
        )
    }
}
