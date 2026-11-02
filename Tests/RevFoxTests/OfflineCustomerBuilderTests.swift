//
//  OfflineCustomerBuilderTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

@Suite("Offline customer")
struct OfflineCustomerBuilderTests {

    private func builder(
        knowing benefitsByProduct: [String: [String]] = [:]
    ) -> OfflineCustomerBuilder {
        let store = PreferencesBenefitMapStore(preferences: InMemoryPreferences())
        store.merge(benefitsByProduct)
        return OfflineCustomerBuilder(benefitMap: store)
    }

    @Test("A purchase made offline reports the benefits it grants")
    func benefitsComeFromTheLearnedMap() {
        let customer = builder(knowing: ["pro_monthly": ["pro"]]).build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: nil,
            entitlements: [],
            including: FakeStoreTransaction(id: 1, productId: "pro_monthly")
        )

        #expect(customer.benefits == ["pro"])
        #expect(customer.purchases.count == 1)
        #expect(customer.purchases[0].isActive)
    }

    @Test("A product nobody has told us about yet grants nothing")
    func unknownProductHasNoBenefits() {
        let customer = builder().build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: nil,
            entitlements: [],
            including: FakeStoreTransaction(id: 1, productId: "mystery")
        )

        // The purchase is still recorded — it happened — it just cannot be
        // described until the backend explains what it unlocks.
        #expect(customer.purchases.count == 1)
        #expect(customer.benefits.isEmpty)
    }

    @Test("An expired subscription is not active")
    func expiredSubscriptionIsInactive() {
        let past = Date(timeIntervalSince1970: 500)
        let customer = builder(knowing: ["pro_monthly": ["pro"]]).build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: nil,
            entitlements: [],
            including: FakeStoreTransaction(
                id: 1,
                productId: "pro_monthly",
                expiresAt: past
            ),
            now: Date(timeIntervalSince1970: 1_000)
        )

        #expect(!customer.purchases[0].isActive)
        #expect(customer.benefits.isEmpty)
    }

    @Test("A refunded purchase is not active")
    func revokedPurchaseIsInactive() {
        let customer = builder(knowing: ["pro_monthly": ["pro"]]).build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: nil,
            entitlements: [],
            including: FakeStoreTransaction(
                id: 1,
                productId: "pro_monthly",
                revokedAt: Date(timeIntervalSince1970: 900)
            )
        )

        #expect(!customer.purchases[0].isActive)
        #expect(customer.benefits.isEmpty)
    }

    @Test("Server-only knowledge survives from the last synced snapshot")
    func serverOnlyFieldsAreCarriedOver() {
        // Whether a subscription will renew, and whether billing is in trouble,
        // are things only the store's servers know. Losing them on every
        // offline purchase would make the customer look worse than they are.
        let cached = RevFoxCustomer.stub(
            purchases: [
                .stub(
                    id: "1",
                    productId: "pro_monthly",
                    willRenew: false,
                    inGracePeriod: true
                )
            ]
        )

        let customer = builder(knowing: ["pro_monthly": ["pro"]]).build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: cached,
            entitlements: [],
            including: FakeStoreTransaction(id: 1, productId: "pro_monthly")
        )

        #expect(customer.purchases[0].willRenew == false)
        #expect(customer.purchases[0].inGracePeriod == true)
    }

    @Test("Cached purchases for other products are kept")
    func unrelatedCachedPurchasesSurvive() {
        let cached = RevFoxCustomer.stub(
            benefits: ["legacy"],
            purchases: [
                .stub(id: "1", productId: "legacy_pack", benefits: ["legacy"])
            ]
        )

        let customer = builder(knowing: ["pro_monthly": ["pro"]]).build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: cached,
            entitlements: [],
            including: FakeStoreTransaction(id: 2, productId: "pro_monthly")
        )

        #expect(customer.purchases.count == 2)
        #expect(customer.benefits == ["legacy", "pro"])
    }

    @Test("A transaction already in current entitlements is not duplicated")
    func noDuplicateWhenAlsoInEntitlements() {
        let transaction = FakeStoreTransaction(id: 1, productId: "pro_monthly")

        let customer = builder(knowing: ["pro_monthly": ["pro"]]).build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: nil,
            entitlements: [transaction],
            including: transaction
        )

        #expect(customer.purchases.count == 1)
    }

    @Test("A cached subscription past its end is no longer active")
    func cachedPurchaseExpiresWithTheClock() {
        let cached = RevFoxCustomer.stub(
            benefits: ["pro"],
            purchases: [
                .stub(id: "1", expiresAt: Date(timeIntervalSince1970: 500))
            ]
        )

        let customer = builder().build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: cached,
            entitlements: [],
            now: Date(timeIntervalSince1970: 1_000)
        )

        #expect(!customer.purchases[0].isActive)
        #expect(customer.benefits.isEmpty)
    }

    @Test("A cached subscription in grace keeps its access past the end")
    func cachedPurchaseInGraceStaysActive() {
        let cached = RevFoxCustomer.stub(
            benefits: ["pro"],
            purchases: [
                .stub(
                    id: "1",
                    inGracePeriod: true,
                    expiresAt: Date(timeIntervalSince1970: 500)
                )
            ]
        )

        let customer = builder().build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: cached,
            entitlements: [],
            now: Date(timeIntervalSince1970: 1_000)
        )

        #expect(customer.purchases[0].isActive)
        #expect(customer.benefits == ["pro"])
    }

    @Test("An upgraded subscription is neither active nor renewing")
    func upgradedTransactionIsInactive() {
        let cached = RevFoxCustomer.stub(
            benefits: ["pro"],
            purchases: [.stub(id: "1", productId: "pro_monthly")]
        )

        let customer = builder(
            knowing: ["pro_monthly": ["pro"], "premium_monthly": ["premium"]]
        ).build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: cached,
            entitlements: [
                FakeStoreTransaction(id: 1, productId: "pro_monthly", isUpgraded: true),
                FakeStoreTransaction(id: 2, productId: "premium_monthly"),
            ]
        )

        let old = try? #require(customer.purchases.first { $0.productId == "pro_monthly" })
        #expect(old?.isActive == false)
        #expect(old?.willRenew == false)
        #expect(customer.benefits == ["premium"])
    }

    @Test("A snapshot with nothing expired is returned as it is")
    func unexpiredSnapshotIsUnchanged() {
        let cached = RevFoxCustomer.stub(
            benefits: ["pro", "granted"],
            purchases: [.stub(id: "1", expiresAt: Date(timeIntervalSince1970: 5_000))]
        )

        #expect(cached.expired(at: Date(timeIntervalSince1970: 1_000)) == cached)
    }

    @Test("Expiring a snapshot keeps benefits no expired purchase granted")
    func expiringKeepsOtherBenefits() {
        let cached = RevFoxCustomer.stub(
            benefits: ["granted", "pro"],
            purchases: [.stub(id: "1", expiresAt: Date(timeIntervalSince1970: 500))]
        )

        let expired = cached.expired(at: Date(timeIntervalSince1970: 1_000))

        #expect(!expired.purchases[0].isActive)
        #expect(expired.benefits == ["granted"])
    }
}
