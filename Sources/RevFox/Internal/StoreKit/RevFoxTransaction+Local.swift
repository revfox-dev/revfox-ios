//
//  RevFoxTransaction+Local.swift
//  RevFox
//

import Foundation

extension RevFoxTransaction {
    /// Describes a transaction from the device alone, for the case where Apple
    /// approved a purchase the backend has not confirmed yet.
    ///
    /// The fields left empty are ones only the backend can fill: what the
    /// purchase earned after commission and tax, which lifecycle event it
    /// represents, where in a renewal chain it sits. They arrive on the next
    /// successful sync, when this transaction is replaced by the server's
    /// version of itself.
    init(
        local transaction: any StoreTransactionRepresenting,
        customerId: String,
        benefits: [String]
    ) {
        self.init(
            id: String(transaction.id),
            originalTransactionId: String(transaction.originalId),
            customerId: customerId,
            ownerId: customerId,
            accountId: transaction.appAccountToken?.uuidString,
            environment: transaction.environment,
            store: "APP_STORE",
            productId: transaction.productId,
            productDisplayName: nil,
            country: nil,
            purchasedAt: transaction.purchasedAt,
            expiresAt: transaction.expiresAt,
            price: nil,
            priceInPurchasedCurrency: nil,
            amountPaid: nil,
            currency: nil,
            type: "UNKNOWN",
            renewalNumber: nil,
            commissionPercentage: nil,
            taxPercentage: nil,
            benefits: benefits,
            jws: transaction.jws
        )
    }
}
