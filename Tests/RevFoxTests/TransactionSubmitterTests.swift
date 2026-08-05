//
//  TransactionSubmitterTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// Finishing a transaction is irreversible — Apple stops redelivering it — so
/// every test here is really asking the same question: could this branch lose a
/// purchase the backend never stored?
@Suite("Transaction submitter")
struct TransactionSubmitterTests {

    @Test("Confirmed purchase is finished and remembered")
    func confirmedPurchaseIsFinished() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(
                .stub(transaction: .stub(id: "42"))
            )
        )
        let transaction = FakeStoreTransaction(id: 42)

        let outcome = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        guard case let .recorded(recorded, customer) = outcome else {
            Issue.record("expected .recorded, got \(outcome)")
            return
        }

        #expect(recorded.id == "42")
        #expect(customer.benefits == ["pro"])
        #expect(transaction.didFinish)
        #expect(harness.ledger.entry(for: 42)?.isSynced == true)
    }

    @Test("A renewal confirmed by its original id still counts")
    func confirmationMatchesOriginalId() async throws {
        // The backend keys a subscription chain by its original transaction, so
        // a renewal comes back identified by the id the chain started with.
        let harness = SubmitterHarness(
            purchaseAnswer: .success(
                .stub(transaction: .stub(id: "7", originalTransactionId: "7"))
            )
        )
        let renewal = FakeStoreTransaction(id: 99, originalId: 7)

        let outcome = await harness.submitter.submit(
            renewal,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        guard case .recorded = outcome else {
            Issue.record("expected .recorded, got \(outcome)")
            return
        }
        #expect(renewal.didFinish)
    }

    @Test("Success that does not mention our transaction leaves it open")
    func unconfirmedPurchaseIsNotFinished() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(
                .stub(transaction: .stub(id: "999"))
            )
        )
        let transaction = FakeStoreTransaction(id: 42)

        let outcome = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        guard case .unconfirmed = outcome else {
            Issue.record("expected .unconfirmed, got \(outcome)")
            return
        }
        // The whole point: a 200 that did not name this transaction is not
        // proof it was stored, so Apple must be allowed to offer it again.
        #expect(!transaction.didFinish)
        #expect(harness.ledger.entry(for: 42)?.isSynced == false)
    }

    @Test("A refused purchase is finished so it stops replaying")
    func rejectedPurchaseIsFinished() async throws {
        let harness = SubmitterHarness(purchaseAnswer: .failure(.http(422)))
        let transaction = FakeStoreTransaction(id: 42)

        let outcome = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        guard case .rejected = outcome else {
            Issue.record("expected .rejected, got \(outcome)")
            return
        }
        #expect(transaction.didFinish)
        #expect(harness.ledger.entry(for: 42) == nil)
    }

    @Test(
        "A backend that failed to answer leaves the transaction open",
        arguments: [500, 501, 503, 400, 401]
    )
    func serverErrorDefers(status: Int) async throws {
        let harness = SubmitterHarness(purchaseAnswer: .failure(.http(status)))
        let transaction = FakeStoreTransaction(id: 42)

        let outcome = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        guard case .deferred = outcome else {
            Issue.record("expected .deferred, got \(outcome)")
            return
        }
        #expect(!transaction.didFinish)
        #expect(harness.ledger.entry(for: 42)?.isSynced == false)
    }

    @Test("Being offline leaves the transaction open")
    func networkFailureDefers() async throws {
        let harness = SubmitterHarness(purchaseAnswer: .failure(.offline))
        let transaction = FakeStoreTransaction(id: 42)

        let outcome = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        guard case .deferred = outcome else {
            Issue.record("expected .deferred, got \(outcome)")
            return
        }
        #expect(!transaction.didFinish)
    }

    @Test("A transaction already confirmed is not sent twice")
    func alreadyRecordedIsNotResent() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        let first = FakeStoreTransaction(id: 42)
        _ = await harness.submitter.submit(
            first,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        // Apple offers it again because the previous run confirmed it but
        // could not finish it.
        let replay = FakeStoreTransaction(id: 42)
        let outcome = await harness.submitter.submit(
            replay,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        guard case .alreadyRecorded = outcome else {
            Issue.record("expected .alreadyRecorded, got \(outcome)")
            return
        }
        #expect(harness.backend.purchaseRequests.count == 1)
        // Still finished, otherwise it would come back forever.
        #expect(replay.didFinish)
    }

    @Test("A confirmed transaction is re-sent for a different customer")
    func replayForDifferentCustomerIsSent() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        _ = await harness.submitter.submit(
            FakeStoreTransaction(id: 42),
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        _ = await harness.submitter.submit(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false,
            finishesTransactions: true
        )

        // Ownership of a purchase can move between customers; the dedupe must
        // not swallow the second customer's claim to it.
        #expect(harness.backend.purchaseRequests.count == 2)
        #expect(harness.backend.purchaseRequests.last?.customerId == "customer-2")
    }

    @Test("Observer mode never finishes, even on success")
    func observerModeNeverFinishes() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        let transaction = FakeStoreTransaction(id: 42)

        let outcome = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: false
        )

        guard case .recorded = outcome else {
            Issue.record("expected .recorded, got \(outcome)")
            return
        }
        // The host app owns finishing; doing it here could cut short a grant
        // their own server has not delivered.
        #expect(!transaction.didFinish)
    }

    @Test("Observer mode does not finish a refused purchase either")
    func observerModeDoesNotFinishRejections() async throws {
        let harness = SubmitterHarness(purchaseAnswer: .failure(.http(422)))
        let transaction = FakeStoreTransaction(id: 42)

        _ = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: false
        )

        #expect(!transaction.didFinish)
    }

    @Test("Confirmed purchases teach the device what a product unlocks")
    func benefitsAreLearnedFromConfirmedPurchases() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(
                .stub(
                    transaction: .stub(
                        id: "42",
                        productId: "pro_monthly",
                        benefits: ["pro"]
                    ),
                    purchases: [
                        .stub(
                            id: "9",
                            productId: "coins_100",
                            benefits: ["coins"]
                        )
                    ]
                )
            )
        )

        _ = await harness.submitter.submit(
            FakeStoreTransaction(id: 42, productId: "pro_monthly"),
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        #expect(harness.benefitMap.benefits(forProductId: "pro_monthly") == ["pro"])
        #expect(harness.benefitMap.benefits(forProductId: "coins_100") == ["coins"])
    }
}
