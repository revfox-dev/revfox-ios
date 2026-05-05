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
        promotionalOffers: [RevFoxOffer]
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
    }
}
