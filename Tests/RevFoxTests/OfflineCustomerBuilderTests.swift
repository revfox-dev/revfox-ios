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
}
