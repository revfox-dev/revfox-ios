//
//  RevFoxNonSubscriptionPurchase.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

public struct RevFoxNonSubscriptionPurchase: Sendable, Codable, Hashable {
    public let id: String
    public let productId: String
    public let purchasedAt: Date
    public let isRefund: Bool
    public let isConsumable: Bool

    public init(
        id: String,
        productId: String,
        purchasedAt: Date,
        isRefund: Bool,
        isConsumable: Bool
    ) {
        self.id = id
        self.productId = productId
        self.purchasedAt = purchasedAt
        self.isRefund = isRefund
        self.isConsumable = isConsumable
    }
}
