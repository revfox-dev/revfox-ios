//
//  OfflineCustomerBuilder.swift
//  RevFox
//

import Foundation

/// Describes the customer from what the device alone can prove.
///
/// Apple's transactions are signed and self-validating, so a purchase Apple
/// approved is real whether or not the backend has heard about it yet. When a
/// purchase cannot be reported, this is what the caller gets back instead of an
/// error — the alternative is telling someone who just paid that nothing
/// happened.
///
/// Only two things are genuinely known locally: which transactions Apple counts
/// as current, and what each product unlocks (from `BenefitMapStore`).
/// Everything else — renewal intent, grace periods, billing problems — is
/// server knowledge, so it is carried over from the last synced snapshot rather
/// than guessed at.
struct OfflineCustomerBuilder {

    let benefitMap: BenefitMapStoring

    func build(
        customerId: String,
        isAnonymous: Bool,
        cached: RevFoxCustomer?,
        entitlements: [any StoreTransactionRepresenting],
        including extra: (any StoreTransactionRepresenting)? = nil,
        now: Date = Date()
    ) -> RevFoxCustomer {
        var byProductId: [String: RevFoxPurchaseStatus] = [:]
        for purchase in cached?.purchases ?? [] {
            byProductId[purchase.productId] = purchase.expired(at: now)
        }

        var local = entitlements
        // A just-completed purchase may not have landed in `currentEntitlements`
        // yet, and it is the one the caller cares about most.
        if let extra, !local.contains(where: { $0.id == extra.id }) {
            local.append(extra)
        }

        for transaction in local {
            byProductId[transaction.productId] = status(
                for: transaction,
                previous: byProductId[transaction.productId],
                now: now
            )
        }

        let purchases = byProductId.values.sorted { $0.purchasedAt < $1.purchasedAt }
        let benefits = purchases
            .filter(\.isActive)
            .flatMap(\.benefits)

        return RevFoxCustomer(
            id: customerId,
            isAnonymous: isAnonymous,
            benefits: Array(Set(benefits)).sorted(),
            purchases: purchases
        )
    }

    private func status(
        for transaction: any StoreTransactionRepresenting,
        previous: RevFoxPurchaseStatus?,
        now: Date
    ) -> RevFoxPurchaseStatus {
        let isActive =
            transaction.revokedAt == nil
            && !transaction.isUpgraded
            && (transaction.expiresAt.map { $0 > now } ?? true)

        var benefits = benefitMap.benefits(forProductId: transaction.productId)
        if benefits.isEmpty {
            // Nothing learned about this product yet. A previously synced
            // snapshot is the better answer than claiming it grants nothing.
            benefits = previous?.benefits ?? []
        }

        return RevFoxPurchaseStatus(
            id: String(transaction.id),
            productId: transaction.productId,
            store: appStore,
            environment: RevFoxEnvironment(storeKit: transaction.environment),
            benefits: benefits,
            isActive: isActive,
            // Renewal intent, grace periods and billing state come from the
            // store's servers, not from the transaction in hand.
            willRenew: !transaction.isUpgraded
                && (previous?.willRenew ?? (transaction.expiresAt != nil && isActive)),
            inGracePeriod: previous?.inGracePeriod ?? false,
            ownership: transaction.ownership,
            purchasedAt: transaction.purchasedAt,
            renewedAt: previous?.renewedAt,
            expiresAt: transaction.expiresAt,
            unsubscribedAt: previous?.unsubscribedAt,
            billingIssueDetectedAt: previous?.billingIssueDetectedAt,
            gracePeriodExpiresAt: previous?.gracePeriodExpiresAt,
            periodType: transaction.periodType,
            // Only subscriptions are managed in the App Store.
            managementURL: transaction.expiresAt == nil ? nil : appStoreManagementURL,
            // A change the backend reported is still pending while the subscription is on the
            // same product; a transaction for another product means it took effect.
            pendingProductId: previous?.productId == transaction.productId ? previous?.pendingProductId : nil
        )
    }

    /// Matches the value the backend reports for App Store purchases.
    private let appStore = "APP_STORE"
    /// The App Store page where customers manage their subscriptions, as the backend reports it.
    private let appStoreManagementURL = URL(string: "https://apps.apple.com/account/subscriptions")
}

extension RevFoxPurchaseStatus {
    /// The status as the clock now sees it. A snapshot keeps saying "active"
    /// after its period ends until the backend answers again; a purchase in
    /// grace keeps access past `expiresAt`, so it is left to the backend.
    func expired(at now: Date) -> RevFoxPurchaseStatus {
        guard isActive, !inGracePeriod, let expiresAt, expiresAt <= now else {
            return self
        }
        return RevFoxPurchaseStatus(
            id: id,
            productId: productId,
            store: store,
            environment: environment,
            benefits: benefits,
            isActive: false,
            willRenew: willRenew,
            inGracePeriod: inGracePeriod,
            ownership: ownership,
            purchasedAt: purchasedAt,
            renewedAt: renewedAt,
            expiresAt: expiresAt,
            unsubscribedAt: unsubscribedAt,
            billingIssueDetectedAt: billingIssueDetectedAt,
            gracePeriodExpiresAt: gracePeriodExpiresAt,
            periodType: periodType,
            managementURL: managementURL,
            pendingProductId: pendingProductId
        )
    }
}

extension RevFoxCustomer {
    /// Drops the benefits only expired purchases granted. Benefits no purchase
    /// lists, such as ones the backend computed, are kept.
    func expired(at now: Date) -> RevFoxCustomer {
        let current = purchases.map { $0.expired(at: now) }
        guard current != purchases else { return self }
        let stillGranted = Set(current.filter(\.isActive).flatMap(\.benefits))
        let lapsed = Set(
            zip(purchases, current)
                .filter { $0.isActive && !$1.isActive }
                .flatMap { $0.0.benefits }
        ).subtracting(stillGranted)
        return RevFoxCustomer(
            id: id,
            isAnonymous: isAnonymous,
            benefits: benefits.filter { !lapsed.contains($0) },
            purchases: current
        )
    }
}
