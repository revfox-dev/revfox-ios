//
//  PurchaseRestorerTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// Restore is the one path with no safety net: `currentEntitlements` returns
/// transactions Apple has already finished, so nothing is redelivered and no
/// later launch quietly catches up. Whatever this returns is what the customer
/// gets.
@Suite("Purchase restorer")
struct PurchaseRestorerTests {

    private func makeRestorer(
        feed: FakeTransactionFeed,
        backend: FakeBackendClient,
        customerId: String = "customer-2"
    ) -> PurchaseRestorer {
        let preferences = InMemoryPreferences()
        let ledger = PreferencesTransactionLedger(preferences: preferences)
        let submitter = TransactionSubmitter(
            backendClient: backend,
            ledger: ledger,
            benefitMap: PreferencesBenefitMapStore(preferences: preferences)
        )
        return PurchaseRestorer(
            feed: feed,
            linker: TransactionLinker(
                backendClient: backend,
                submitter: submitter
            ),
            backendClient: backend,
            ledger: ledger,
            context: {
                TransactionObserver.Context(
                    customerId: customerId,
                    isAnonymous: false,
                    environment: .production,
                    finishesTransactions: true
                )
            }
        )
    }

    @Test("A linked purchase comes back as the customer's")
    func linkedPurchaseIsReturned() async throws {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        backend.customerAnswer = .success(
            .stub(benefits: ["pro"], purchases: [.stub(id: "42")])
        )
        let feed = FakeTransactionFeed(
            owned: [.verified(FakeStoreTransaction(id: 42))]
        )

        let customer = try await makeRestorer(feed: feed, backend: backend)
            .restore()

        #expect(customer.benefits == ["pro"])
        #expect(backend.transferRequests.count == 1)
        #expect(backend.customerRequests.count == 1)
    }

    @Test("Owning nothing is an answer, not a failure")
    func nothingToRestore() async throws {
        let backend = FakeBackendClient()
        backend.customerAnswer = .success(.stub())
        let feed = FakeTransactionFeed(owned: [])

        let customer = try await makeRestorer(feed: feed, backend: backend)
            .restore()

        #expect(customer.purchases.isEmpty)
        #expect(backend.transferRequests.isEmpty)
    }

    @Test("An empty entitlement list is worth a refresh")
    func emptyListTriggersSync() async throws {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        backend.customerAnswer = .success(.stub(benefits: ["pro"]))
        let feed = FakeTransactionFeed(
            owned: [],
            ownedAfterSync: [.verified(FakeStoreTransaction(id: 42))]
        )

        let customer = try await makeRestorer(feed: feed, backend: backend)
            .restore()

        #expect(feed.syncCount == 1)
        #expect(backend.transferRequests.count == 1)
        #expect(customer.benefits == ["pro"])
    }

    @Test("A refresh is not attempted when Apple already listed something")
    func syncSkippedWhenEntitlementsExist() async throws {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        backend.customerAnswer = .success(.stub())
        let feed = FakeTransactionFeed(
            owned: [.verified(FakeStoreTransaction(id: 42))]
        )

        _ = try await makeRestorer(feed: feed, backend: backend).restore()

        // It shows a password prompt. Not for free.
        #expect(feed.syncCount == 0)
    }

    @Test("A cancelled refresh means nothing to restore, not a failure")
    func cancelledSyncIsNotAnError() async throws {
        let backend = FakeBackendClient()
        backend.customerAnswer = .success(.stub())
        let feed = FakeTransactionFeed(
            owned: [],
            syncError: RevFoxError(code: "cancelled", message: "cancelled")
        )

        let customer = try await makeRestorer(feed: feed, backend: backend)
            .restore()

        #expect(customer.purchases.isEmpty)
    }

    @Test("Unverified entitlements are never sent")
    func unverifiedAreSkipped() async throws {
        let backend = FakeBackendClient()
        backend.customerAnswer = .success(.stub())
        let feed = FakeTransactionFeed(
            owned: [
                .unverified(
                    productId: "pro_monthly",
                    transactionId: 42,
                    reason: "bad signature"
                )
            ]
        )

        _ = try await makeRestorer(feed: feed, backend: backend).restore()

        #expect(backend.transferRequests.isEmpty)
        #expect(backend.purchaseRequests.isEmpty)
    }

    @Test("Family-shared entitlements are never sent")
    func familySharedAreSkipped() async throws {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        backend.customerAnswer = .success(.stub())
        let feed = FakeTransactionFeed(
            owned: [
                .verified(
                    FakeStoreTransaction(
                        id: 42,
                        ownership: .familyShared,
                        jws: "signed-42"
                    )
                ),
                .verified(FakeStoreTransaction(id: 43, jws: "signed-43")),
            ]
        )

        _ = try await makeRestorer(feed: feed, backend: backend).restore()

        // Transferring the shared one would take the subscription off whoever
        // bought it. The customer's own purchase still restores.
        #expect(backend.transferRequests.map(\.jws) == ["signed-43"])
        #expect(backend.purchaseRequests.isEmpty)
    }

    @Test("Failing to link everything throws")
    func totalFailureThrows() async {
        let backend = FakeBackendClient(transferAnswer: .failure(.offline))
        backend.customerAnswer = .success(.stub())
        let feed = FakeTransactionFeed(
            owned: [.verified(FakeStoreTransaction(id: 42))]
        )
        let restorer = makeRestorer(feed: feed, backend: backend)

        await #expect(throws: RevFoxError.self) {
            _ = try await restorer.restore()
        }
    }

    @Test("Linking some of them is a success")
    func partialSuccessReturns() async throws {
        // The first transfer succeeds, the second cannot be sent. What linked
        // is real, and saying otherwise would hide it.
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        backend.customerAnswer = .success(.stub(benefits: ["pro"]))
        let feed = FakeTransactionFeed(
            owned: [
                .verified(FakeStoreTransaction(id: 42)),
                .verified(FakeStoreTransaction(id: 43)),
            ]
        )
        backend.transferAnswerSequence = [
            .success(.stub()),
            .failure(.offline),
        ]

        let customer = try await makeRestorer(feed: feed, backend: backend)
            .restore()

        #expect(customer.benefits == ["pro"])
    }

    @Test("Linking and then failing to read the customer back throws")
    func readBackFailureThrows() async {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        backend.customerAnswer = .failure(.offline)
        let feed = FakeTransactionFeed(
            owned: [.verified(FakeStoreTransaction(id: 42))]
        )
        let restorer = makeRestorer(feed: feed, backend: backend)

        // The transfers happened, but there is nothing truthful to hand back.
        // Retrying is harmless: the second transfer answers "already belongs
        // to customer", which counts as linked.
        await #expect(throws: RevFoxError.self) {
            _ = try await restorer.restore()
        }
    }

    @Test("Restore before initialize is refused")
    func uninitialisedThrows() async {
        let backend = FakeBackendClient()
        let feed = FakeTransactionFeed()
        let restorer = PurchaseRestorer(
            feed: feed,
            linker: TransactionLinker(
                backendClient: backend,
                submitter: TransactionSubmitter(
                    backendClient: backend,
                    ledger: PreferencesTransactionLedger(
                        preferences: InMemoryPreferences()
                    ),
                    benefitMap: PreferencesBenefitMapStore(
                        preferences: InMemoryPreferences()
                    )
                )
            ),
            backendClient: backend,
            ledger: PreferencesTransactionLedger(
                preferences: InMemoryPreferences()
            ),
            context: { nil }
        )

        await #expect(throws: RevFoxError.self) {
            _ = try await restorer.restore()
        }
    }
}
