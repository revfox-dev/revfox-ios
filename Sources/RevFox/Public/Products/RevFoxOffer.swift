//
//  RevFoxOffer.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

public struct RevFoxOffer: Sendable, Codable, Hashable {
    public let id: String?
    public let kind: RevFoxOfferKind
    public let paymentMode: RevFoxOfferPaymentMode
    public let price: Decimal
    public let displayPrice: String
    public let period: RevFoxSubscriptionPeriod
    public let periodCount: Int

    public init(
        id: String?,
        kind: RevFoxOfferKind,
        paymentMode: RevFoxOfferPaymentMode,
        price: Decimal,
        displayPrice: String,
        period: RevFoxSubscriptionPeriod,
        periodCount: Int
    ) {
        self.id = id
        self.kind = kind
        self.paymentMode = paymentMode
        self.price = price
        self.displayPrice = displayPrice
        self.period = period
        self.periodCount = periodCount
    }
}
