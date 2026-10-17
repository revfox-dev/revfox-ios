//
//  PresentedPackageTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// A purchase reports the package its product was shown in, so the backend can
/// tell which package sold it, on every later event of the subscription too.
@Suite("Presented package")
struct PresentedPackageTests {

    @Test("A purchase reports the package it was made from")
    func purchaseReportsPackage() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )

        _ = await harness.submitter.submit(
            FakeStoreTransaction(id: 42),
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true,
            presentedPackageId: "premium"
        )

        #expect(harness.backend.purchasePackageIds == ["premium"])
    }

    @Test("A retried post keeps the package")
    func retryKeepsPackage() async throws {
        let harness = SubmitterHarness(purchaseAnswer: .failure(.offline))
        let transaction = FakeStoreTransaction(id: 42)

        _ = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true,
            presentedPackageId: "premium"
        )
        // A later launch offers the transaction again, without the purchase
        // call that knew the package.
        harness.backend.purchaseAnswer = .success(
            .stub(transaction: .stub(id: "42"))
        )
        _ = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        #expect(harness.backend.purchasePackageIds == ["premium", "premium"])
    }

    @Test("A pending purchase is reported with its package when it goes through")
    func pendingPurchaseKeepsPackage() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        await harness.submitter.notePendingPurchase(
            productId: "pro_monthly",
            packageId: "premium"
        )

        _ = await harness.submitter.submit(
            FakeStoreTransaction(id: 42, originalId: 42, productId: "pro_monthly"),
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )
        // The note is used once; a later transaction of the product is not
        // attributed to it.
        _ = await harness.submitter.submit(
            FakeStoreTransaction(id: 43, originalId: 43, productId: "pro_monthly"),
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        #expect(harness.backend.purchasePackageIds == ["premium", nil])
    }

    @Test("A product fetched on its own has no package")
    func productWithoutPackage() {
        let product = FakeStoreProduct().toPublic()
        #expect(product?.packageId == nil)
        #expect(product?.shown(inPackage: "premium").packageId == "premium")
    }
}
