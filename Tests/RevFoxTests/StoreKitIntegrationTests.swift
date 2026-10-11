//
//  StoreKitIntegrationTests.swift
//  RevFoxTests
//
//  End-to-end tests against a real StoreKit 2 test session. Everything below
//  the backend is genuine: real products, real purchases, real signed
//  transactions, real `Transaction.unfinished`, real `finish()`. Only the
//  RevFox backend is faked, so each test can decide what the server says and
//  then check what the store is left holding.
//
//  `Product.purchase()` itself cannot run here — it needs a window scene to
//  present in, and a library test bundle has none. The store side is driven
//  through `SKTestSession.buyProduct` instead, which leaves an identical
//  unfinished transaction behind. That is the input every recovery path in this
//  SDK actually consumes.
//

import Foundation
import StoreKit
import StoreKitTest
import Testing

@testable import RevFox

@Suite(
    .serialized,
    .disabled(
        """
        Needs a test target with an app host. `SKTestSession.buyProduct` fails \
        with StoreKitError.unknown in this bundle, and StoreKitTest soft-links \
        XCTest, which a hostless bundle cannot load. The same flows are covered \
        end-to-end by the example app — see Examples/RevFoxExample and the \
        StoreKitTestHarness there. Re-enable once a host-app test target exists.
        """
    )
)
struct StoreKitIntegrationTests {

    static let productId = "example_pro_monthly"

    @Test("A confirmed purchase is finished with the store")
    func confirmedPurchaseIsFinished() async throws {
        // The SDK targets iOS 16, but `SKTestSession.buyProduct` — the only
        // way to complete a purchase without a window scene — is iOS 17+.
        guard #available(iOS 17.0, *) else { return }

        let session = try makeSession()
        defer { session.clearTransactions() }

        let bought = try await session.buyProduct(identifier: Self.productId)
        let transaction = try await pendingTransaction()
        #expect(transaction.id == bought.id)

        let harness = SubmitterHarness(
            purchaseAnswer: .success(
                .stub(transaction: .stub(id: String(transaction.id)))
            )
        )

        let outcome = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        guard case .recorded = outcome else {
            Issue.record("expected .recorded, got \(outcome)")
            return
        }
        // A real signed payload travelled, not a placeholder.
        #expect(harness.backend.purchaseRequests[0].jws.count > 100)
        // And Apple has nothing left to redeliver.
        #expect(await unfinishedCount() == 0)
    }

    @Test("A purchase the backend cannot take is kept by the store")
    func deferredPurchaseStaysUnfinished() async throws {
        // The SDK targets iOS 16, but `SKTestSession.buyProduct` — the only
        // way to complete a purchase without a window scene — is iOS 17+.
        guard #available(iOS 17.0, *) else { return }

        let session = try makeSession()
        defer { session.clearTransactions() }

        _ = try await session.buyProduct(identifier: Self.productId)
        let transaction = try await pendingTransaction()

        // Exactly what a self-hosted backend without App Store credentials
        // answers today: a configuration problem dressed as a client error.
        let harness = SubmitterHarness(
            purchaseAnswer: .failure(
                RevFoxError(
                    code: "http_400",
                    message: "app store IAP credentials are required",
                    userInfo: [RevFoxError.httpStatusKey: "400"]
                )
            )
        )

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
        // The purchase survives because Apple still holds it. Finishing here
        // would have destroyed it.
        #expect(await unfinishedCount() == 1)
    }

    @Test("A purchase named as permanently invalid is finished")
    func permanentlyRejectedPurchaseIsFinished() async throws {
        // The SDK targets iOS 16, but `SKTestSession.buyProduct` — the only
        // way to complete a purchase without a window scene — is iOS 17+.
        guard #available(iOS 17.0, *) else { return }

        let session = try makeSession()
        defer { session.clearTransactions() }

        _ = try await session.buyProduct(identifier: Self.productId)
        let transaction = try await pendingTransaction()

        let harness = SubmitterHarness(
            purchaseAnswer: .failure(
                RevFoxError(
                    code: "receipt_invalid",
                    message: "receipt is not valid",
                    userInfo: [RevFoxError.httpStatusKey: "400"]
                )
            )
        )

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
        #expect(await unfinishedCount() == 0)
    }

    @Test("Observer mode reports the purchase but never finishes it")
    func observerModeLeavesFinishingToTheApp() async throws {
        // The SDK targets iOS 16, but `SKTestSession.buyProduct` — the only
        // way to complete a purchase without a window scene — is iOS 17+.
        guard #available(iOS 17.0, *) else { return }

        let session = try makeSession()
        defer { session.clearTransactions() }

        _ = try await session.buyProduct(identifier: Self.productId)
        let transaction = try await pendingTransaction()

        let harness = SubmitterHarness(
            purchaseAnswer: .success(
                .stub(transaction: .stub(id: String(transaction.id)))
            )
        )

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
        // Reported to the backend, but the host app still owns the lifecycle.
        #expect(harness.backend.purchaseRequests.count == 1)
        #expect(await unfinishedCount() == 1)
    }

    @Test("A purchase stranded by one launch is replayed by the next")
    func strandedPurchaseIsReplayedOnNextLaunch() async throws {
        // The SDK targets iOS 16, but `SKTestSession.buyProduct` — the only
        // way to complete a purchase without a window scene — is iOS 17+.
        guard #available(iOS 17.0, *) else { return }

        let session = try makeSession()
        defer { session.clearTransactions() }

        // Launch one: the backend is unreachable, so the purchase is stranded.
        _ = try await session.buyProduct(identifier: Self.productId)
        let stranded = try await pendingTransaction()

        let offline = SubmitterHarness(purchaseAnswer: .failure(.offline))
        _ = await offline.submitter.submit(
            stranded,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )
        #expect(await unfinishedCount() == 1)

        // Launch two: same device, backend is back up. Nothing was written to
        // a queue of our own — Apple simply still has the transaction, which is
        // the whole argument for this design.
        let backend = FakeBackendClient(
            purchaseAnswer: .success(
                .stub(transaction: .stub(id: String(stranded.id)))
            )
        )
        let sdk = try makeSDK(backend: backend)
        try await waitUntil { backend.purchaseRequests.count == 1 }
        await sdk.transactionObserver.stop()

        #expect(await unfinishedCount() == 0)
        #expect(sdk.currentCustomer?.benefits == ["pro"])
    }

    @Test("Benefits learned from a purchase describe the next offline one")
    func benefitsLearnedOnlineDescribeLaterOfflinePurchases() async throws {
        // The SDK targets iOS 16, but `SKTestSession.buyProduct` — the only
        // way to complete a purchase without a window scene — is iOS 17+.
        guard #available(iOS 17.0, *) else { return }

        let session = try makeSession()
        defer { session.clearTransactions() }

        _ = try await session.buyProduct(identifier: Self.productId)
        let transaction = try await pendingTransaction()

        let harness = SubmitterHarness(
            purchaseAnswer: .success(
                .stub(
                    transaction: .stub(
                        id: String(transaction.id),
                        productId: Self.productId,
                        benefits: ["pro"]
                    )
                )
            )
        )
        _ = await harness.submitter.submit(
            transaction,
            customerId: "customer-1",
            isAnonymous: false,
            finishesTransactions: true
        )

        // Now the device can describe the same product without asking anyone.
        let offline = OfflineCustomerBuilder(benefitMap: harness.benefitMap)
            .build(
                customerId: "customer-1",
                isAnonymous: false,
                cached: nil,
                entitlements: [transaction]
            )

        #expect(offline.benefits == ["pro"])
    }

    // MARK: - Helpers

    /// Each test gets its own store, emptied of anything a previous one left.
    private func makeSession() throws -> SKTestSession {
        let url = try #require(
            Bundle.module.url(
                forResource: "Products",
                withExtension: "storekit"
            )
        )
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.clearTransactions()
        session.disableDialogs = true
        session.askToBuyEnabled = false
        return session
    }

    private func makeSDK(
        backend: FakeBackendClient,
        finisher: RevFoxTransactionFinisher = .automatic
    ) throws -> RevFox {
        let preferences = InMemoryPreferences()
        let sdk = RevFox(
            preferences: preferences,
            keychain: InMemoryKeychain(),
            backendClient: backend,
            customerCache: InMemoryCustomerCache(),
            transactionLedger: PreferencesTransactionLedger(
                preferences: preferences
            ),
            benefitMap: PreferencesBenefitMapStore(preferences: preferences),
            transactionFeed: SystemTransactionFeed(),
            deviceAttributes: FakeDeviceAttributes()
        )

        try sdk.initialize(
            RevFoxConfiguration(
                apiKey: "test-key",
                baseURL: URL(string: "https://example.invalid")!,
                customerId: "customer-1",
                transactionFinisher: finisher
            )
        )
        return sdk
    }

    /// The single transaction the store is currently holding open.
    private func pendingTransaction() async throws
        -> any StoreTransactionRepresenting
    {
        let pending = await SystemTransactionFeed().unfinished()
        #expect(pending.count == 1)
        return try #require(pending.first?.verified)
    }

    private func unfinishedCount() async -> Int {
        await SystemTransactionFeed().unfinished().count
    }
}
