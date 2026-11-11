import Foundation

extension CustomerResponseBody {
    func toPublic(isAnonymous: Bool) -> RevFoxCustomer {
        RevFoxCustomer(
            id: customerId,
            isAnonymous: isAnonymous,
            benefits: benefits ?? [],
            purchases: (purchases ?? []).map { $0.toPublic() }
        )
    }
}

extension PurchaseStatusResponseBody {
    func toPublic() -> RevFoxPurchaseStatus {
        RevFoxPurchaseStatus(
            id: id,
            productId: productId,
            store: store,
            // A response that omits it predates the field; an unqualified
            // entitlement has always meant production.
            environment: environment.flatMap(RevFoxEnvironment.init(rawValue:))
                ?? .production,
            benefits: benefits ?? [],
            isActive: isActive,
            willRenew: willRenew,
            inGracePeriod: inGracePeriod,
            ownership: ownership,
            purchasedAt: Date(epochMs: purchasedAtMs ?? 0),
            renewedAt: renewedAtMs.map(Date.init(epochMs:)),
            expiresAt: expiresAtMs.map(Date.init(epochMs:)),
            unsubscribedAt: unsubscribedAtMs.map(Date.init(epochMs:)),
            billingIssueDetectedAt: billingIssueDetectedAtMs.map(
                Date.init(epochMs:)),
            gracePeriodExpiresAt: gracePeriodExpiresAtMs.map(Date.init(epochMs:)),
            periodType: periodType ?? .normal,
            managementURL: managementUrl.flatMap(URL.init(string:)),
            pendingProductId: pendingProductId
        )
    }
}

extension TransactionResponseBody {
    func toPublic(jws: String) -> RevFoxTransaction {
        RevFoxTransaction(
            id: id,
            originalTransactionId: originalTransactionId,
            customerId: customerId,
            ownerId: ownerId,
            accountId: accountId,
            environment: environment,
            store: store,
            productId: productId,
            productDisplayName: productDisplayName,
            country: country,
            purchasedAt: Date(epochMs: purchasedAtMs),
            expiresAt: expiresAtMs.map(Date.init(epochMs:)),
            price: price,
            priceInPurchasedCurrency: priceInPurchasedCurrency,
            amountPaid: amountPaid,
            currency: currency,
            type: type,
            renewalNumber: renewalNumber,
            commissionPercentage: commissionPercentage,
            taxPercentage: taxPercentage,
            benefits: benefits ?? [],
            jws: jws
        )
    }
}

extension Date {
    fileprivate init(epochMs: Int64) {
        self.init(timeIntervalSince1970: TimeInterval(epochMs) / 1000)
    }
}
