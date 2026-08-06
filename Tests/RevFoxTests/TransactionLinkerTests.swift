//
//  TransactionLinkerTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// Restore reaches transactions Apple has already finished, so nothing here
/// gets a second chance from the store. The question each test asks is whether
/// this branch leaves the customer's purchase attached to them.
@Suite("Transaction linker")
struct TransactionLinkerTests {

    @Test("A successful transfer links the transaction")
    func transferLinks() async {
        let harness = LinkerHarness(transferAnswer: .success(.stub()))

        let outcome = await harness.linker.link(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false
        )

        guard case .linked = outcome else {
            Issue.record("expected .linked, got \(outcome)")
            return
        }
        #expect(harness.backend.transferRequests.count == 1)
        // No PURCHASE: the backend already knew this transaction.
        #expect(harness.backend.purchaseRequests.isEmpty)
    }

    @Test("A transfer carries the transaction's signed payload")
    func transferSendsJWS() async {
        let harness = LinkerHarness(transferAnswer: .success(.stub()))

        _ = await harness.linker.link(
            FakeStoreTransaction(id: 42, jws: "signed-42"),
            customerId: "customer-2",
            isAnonymous: false
        )

        #expect(harness.backend.transferRequests.first?.jws == "signed-42")
    }

    @Test("A transaction we already own counts as linked")
    func alreadyOwnedLinks() async {
        let harness = LinkerHarness(
            transferAnswer: .failure(
                .badRequest("transaction already belongs to customer")
            )
        )

        let outcome = await harness.linker.link(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false
        )

        guard case .linked = outcome else {
            Issue.record("expected .linked, got \(outcome)")
            return
        }
        #expect(harness.backend.purchaseRequests.isEmpty)
    }

    @Test("An unknown transaction falls back to a purchase event")
    func unknownFallsBackToPurchase() async {
        let harness = LinkerHarness(
            transferAnswer: .failure(.badRequest("transaction not found")),
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )

        let outcome = await harness.linker.link(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false
        )

        guard case .linked = outcome else {
            Issue.record("expected .linked, got \(outcome)")
            return
        }
        // There was nothing to transfer to, so the transaction is created.
        #expect(harness.backend.purchaseRequests.count == 1)
        #expect(harness.ledger.entry(for: 42)?.isSynced == true)
    }

    @Test("The fallback outranks a ledger that claims the purchase is synced")
    func fallbackIgnoresTheLedger() async {
        let harness = LinkerHarness(
            transferAnswer: .failure(.badRequest("transaction not found")),
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        // What a base url change leaves behind: the ledger survives it, so it
        // still names transactions the new backend has never seen.
        harness.ledger.markPending(transactionId: 42, customerId: "customer-2")
        harness.ledger.markSynced(transactionId: 42)

        let outcome = await harness.linker.link(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false
        )

        guard case .linked = outcome else {
            Issue.record("expected .linked, got \(outcome)")
            return
        }
        #expect(harness.backend.purchaseRequests.count == 1)
    }

    @Test("The fallback never finishes the transaction")
    func fallbackDoesNotFinish() async {
        let harness = LinkerHarness(
            transferAnswer: .failure(.badRequest("transaction not found")),
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        let transaction = FakeStoreTransaction(id: 42)

        _ = await harness.linker.link(
            transaction,
            customerId: "customer-2",
            isAnonymous: false
        )

        // Restore reports; it does not own any transaction's lifecycle. In
        // managed mode these are already finished, and in observer mode
        // finishing is the host app's call.
        #expect(!transaction.didFinish)
    }

    @Test("A fallback the backend refuses is reported as rejected")
    func fallbackRejectionIsReported() async {
        let harness = LinkerHarness(
            transferAnswer: .failure(.badRequest("transaction not found")),
            purchaseAnswer: .failure(.http(422))
        )

        let outcome = await harness.linker.link(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false
        )

        guard case .rejected = outcome else {
            Issue.record("expected .rejected, got \(outcome)")
            return
        }
    }

    @Test("An unreachable backend defers")
    func offlineDefers() async {
        let harness = LinkerHarness(transferAnswer: .failure(.offline))

        let outcome = await harness.linker.link(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false
        )

        guard case .deferred = outcome else {
            Issue.record("expected .deferred, got \(outcome)")
            return
        }
    }

    @Test("An unexplained 400 defers rather than being treated as final")
    func unexplainedBadRequestDefers() async {
        // The backend answers `400 app store IAP credentials are required`
        // when it has no store credentials — a server setup problem wearing a
        // client error's status code.
        let harness = LinkerHarness(
            transferAnswer: .failure(
                .badRequest("app store IAP credentials are required")
            )
        )

        let outcome = await harness.linker.link(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false
        )

        guard case .deferred = outcome else {
            Issue.record("expected .deferred, got \(outcome)")
            return
        }
    }

    @Test("A transfer named as permanently invalid is rejected")
    func permanentRejectionIsReported() async {
        let harness = LinkerHarness(transferAnswer: .failure(.http(422)))

        let outcome = await harness.linker.link(
            FakeStoreTransaction(id: 42),
            customerId: "customer-2",
            isAnonymous: false
        )

        guard case .rejected = outcome else {
            Issue.record("expected .rejected, got \(outcome)")
            return
        }
    }
}
