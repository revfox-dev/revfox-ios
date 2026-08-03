//
//  RevFoxTransaction.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

public struct RevFoxTransaction: Sendable, Codable, Hashable {
    public let id: String
    public let originalTransactionId: String
    public let customerId: String
    public let ownerId: String
    public let accountId: String?
    public let environment: String
    public let store: String
    public let productId: String
    public let productDisplayName: String?
    public let country: String?
    public let purchasedAt: Date
    public let expiresAt: Date?
    public let price: Double?
    public let priceInPurchasedCurrency: Double?
    public let amountPaid: Double?
    public let currency: String?
    public let type: String
    public let renewalNumber: Int?
    public let commissionPercentage: Double?
    public let taxPercentage: Double?
    public let benefits: [String]
    public let jws: String

    public init(
        id: String,
        originalTransactionId: String,
        customerId: String,
        ownerId: String,
        accountId: String?,
        environment: String,
        store: String,
        productId: String,
        productDisplayName: String?,
        country: String?,
        purchasedAt: Date,
        expiresAt: Date?,
        price: Double?,
        priceInPurchasedCurrency: Double?,
        amountPaid: Double?,
        currency: String?,
        type: String,
        renewalNumber: Int?,
        commissionPercentage: Double?,
        taxPercentage: Double?,
        benefits: [String],
        jws: String
    ) {
        self.id = id
        self.originalTransactionId = originalTransactionId
        self.customerId = customerId
        self.ownerId = ownerId
        self.accountId = accountId
        self.environment = environment
        self.store = store
        self.productId = productId
        self.productDisplayName = productDisplayName
        self.country = country
        self.purchasedAt = purchasedAt
        self.expiresAt = expiresAt
        self.price = price
        self.priceInPurchasedCurrency = priceInPurchasedCurrency
        self.amountPaid = amountPaid
        self.currency = currency
        self.type = type
        self.renewalNumber = renewalNumber
        self.commissionPercentage = commissionPercentage
        self.taxPercentage = taxPercentage
        self.benefits = benefits
        self.jws = jws
    }
}
