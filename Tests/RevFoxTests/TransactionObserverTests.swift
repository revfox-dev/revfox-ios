//
//  TransactionObserverTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

@Suite("Transaction observer")
struct TransactionObserverTests {

    private func makeObserver(
        harness: SubmitterHarness,
        feed: FakeTransactionFeed,
        context: TransactionObserver.Context?,
        onCustomer: @escaping @Sendable (RevFoxCustomer) -> Void = { _ in }
    ) -> TransactionObserver {
        TransactionObserver(
            feed: feed,
            submitter: harness.submitter,
            context: { context },
            onCustomer: onCustomer
        )
    }

    private func managed(_ id: String = "customer-1") -> TransactionObserver.Context {
        .init(
            customerId: id,
            isAnonymous: false,
            environment: .production,
            finishesTransactions: true
        )
    }

    private func observing(_ id: String = "customer-1") -> TransactionObserver.Context {
        .init(
            customerId: id,
            isAnonymous: false,
            environment: .production,
            finishesTransactions: false
        )
    }

    @Test("Unfinished transactions from an earlier run are replayed")
    func drainReportsUnfinishedTransactions() async {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        let transaction = FakeStoreTransaction(id: 42)
        let feed = FakeTransactionFeed(pending: [.verified(transaction)])

        let observer = makeObserver(
            harness: harness,
            feed: feed,
            context: managed()
        )
        await observer.drainUnfinished()

        // This is the retry queue doing its job: a purchase the previous launch
        // could not report gets reported now.
        #expect(harness.backend.purchaseRequests.count == 1)
        #expect(transaction.didFinish)
    }

    @Test("Observer mode leaves the host app's unfinished backlog alone")
    func drainIsSkippedInObserverMode() async {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        let transaction = FakeStoreTransaction(id: 42)
        let feed = FakeTransactionFeed(pending: [.verified(transaction)])

        let observer = makeObserver(
            harness: harness,
            feed: feed,
            context: observing()
        )
        await observer.drainUnfinished()

        // Those transactions are deliberately held open by the host app until
        // their own backend delivers what they grant.
        #expect(harness.backend.purchaseRequests.isEmpty)
        #expect(!transaction.didFinish)
    }

    @Test("Nothing is replayed before the SDK is initialized")
    func drainDoesNothingWithoutContext() async {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        let feed = FakeTransactionFeed(
            pending: [.verified(FakeStoreTransaction(id: 42))]
        )

        let observer = makeObserver(harness: harness, feed: feed, context: nil)
        await observer.drainUnfinished()

        #expect(harness.backend.purchaseRequests.isEmpty)
    }

    @Test("An unverified transaction is neither reported nor finished")
    func unverifiedTransactionIsLeftAlone() async {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        let feed = FakeTransactionFeed(
            pending: [
                .unverified(
                    productId: "pro_monthly",
                    transactionId: 42,
                    reason: "bad signature"
                )
            ]
        )

        let observer = makeObserver(
            harness: harness,
            feed: feed,
            context: managed()
        )
        await observer.drainUnfinished()

        // Posting it would ask the backend to trust something the device knows
        // is broken; finishing it would discard a purchase that might be real.
        #expect(harness.backend.purchaseRequests.isEmpty)
    }

    @Test("Renewals arriving from the store update the customer")
    func streamedTransactionsAreReported() async throws {
        let harness = SubmitterHarness(
            purchaseAnswer: .success(.stub(transaction: .stub(id: "42")))
        )
        let feed = FakeTransactionFeed(
            streamed: [.verified(FakeStoreTransaction(id: 42))]
        )

        let received = Received()
        let observer = makeObserver(
            harness: harness,
            feed: feed,
            context: managed(),
            onCustomer: { received.append($0) }
        )

        await observer.start()
        try await waitUntil { received.count == 1 }
        await observer.stop()

        #expect(harness.backend.purchaseRequests.count == 1)
        #expect(received.customers.first?.benefits == ["pro"])
    }

    @Test("A deferred replay does not report a customer update")
    func deferredReplayEmitsNothing() async {
        let harness = SubmitterHarness(purchaseAnswer: .failure(.offline))
        let transaction = FakeStoreTransaction(id: 42)
        let feed = FakeTransactionFeed(pending: [.verified(transaction)])

        let received = Received()
        let observer = makeObserver(
            harness: harness,
            feed: feed,
            context: managed(),
            onCustomer: { received.append($0) }
        )
        await observer.drainUnfinished()

        #expect(received.count == 0)
        #expect(!transaction.didFinish)
    }
}

// MARK: - Helpers

final class Received: @unchecked Sendable {
    private var storage: [RevFoxCustomer] = []
    private let lock = NSLock()

    func append(_ customer: RevFoxCustomer) {
        lock.withLock { storage.append(customer) }
    }

    var customers: [RevFoxCustomer] { lock.withLock { storage } }
    var count: Int { lock.withLock { storage.count } }
}

/// Polls a condition that a detached task is expected to satisfy.
func waitUntil(
    timeout: Duration = .seconds(2),
    _ condition: @Sendable () -> Bool
) async throws {
    let deadline = ContinuousClock.now + timeout
    while ContinuousClock.now < deadline {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(10))
    }
    Issue.record("condition was not met within \(timeout)")
}
