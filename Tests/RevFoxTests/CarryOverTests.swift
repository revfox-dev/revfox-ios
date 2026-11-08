//
//  CarryOverTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// What an anonymous session bought has to follow the customer it signs in as,
/// and nothing else on the Apple ID may move with it.
@Suite("Carry over")
struct CarryOverTests {

    private struct Restorer {
        let backend: FakeBackendClient
        let ledger = PreferencesTransactionLedger(preferences: InMemoryPreferences())
        let restorer: PurchaseRestorer

        init(feed: FakeTransactionFeed, backend: FakeBackendClient) {
            self.backend = backend
            let ledger = ledger
            restorer = PurchaseRestorer(
                feed: feed,
                linker: TransactionLinker(
                    backendClient: backend,
                    submitter: TransactionSubmitter(
                        backendClient: backend,
                        ledger: ledger,
                        benefitMap: PreferencesBenefitMapStore(
                            preferences: InMemoryPreferences()
                        )
                    )
                ),
                backendClient: backend,
                ledger: ledger,
                context: { nil }
            )
        }

        func carryOver(from previousId: String) async -> PurchaseRestorer.CarryOverResult {
            await restorer.carryOver(
                from: previousId,
                context: TransactionObserver.Context(
                    customerId: "alice",
                    isAnonymous: false,
                    environment: .production,
                    finishesTransactions: true
                )
            )
        }
    }

    private static let anonymousId = UUID()

    @Test("Only purchases the anonymous session made move")
    func onlyTheSessionsPurchasesMove() async {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        let feed = FakeTransactionFeed(owned: [
            .verified(
                FakeStoreTransaction(
                    id: 1,
                    appAccountToken: Self.anonymousId,
                    jws: "tagged"
                )
            ),
            .verified(FakeStoreTransaction(id: 2, jws: "reported")),
            .verified(FakeStoreTransaction(id: 3, appAccountToken: UUID(), jws: "someone-else")),
            .verified(FakeStoreTransaction(id: 4, jws: "untraced")),
        ])
        let restorer = Restorer(feed: feed, backend: backend)
        restorer.ledger.markPending(
            transactionId: 2,
            customerId: Self.anonymousId.uuidString
        )

        let result = await restorer.carryOver(from: Self.anonymousId.uuidString)

        #expect(result == .init(linked: 2, isComplete: true))
        #expect(backend.transferRequests.map(\.jws) == ["tagged", "reported"])
        #expect(backend.transferRequests.allSatisfy { $0.customerId == "alice" })
    }

    @Test("A family-shared purchase stays with whoever bought it")
    func familySharedIsSkipped() async {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        let feed = FakeTransactionFeed(owned: [
            .verified(
                FakeStoreTransaction(
                    id: 1,
                    ownership: .familyShared,
                    appAccountToken: Self.anonymousId
                )
            ),
        ])

        let result = await Restorer(feed: feed, backend: backend)
            .carryOver(from: Self.anonymousId.uuidString)

        #expect(result == .init(linked: 0, isComplete: true))
        #expect(backend.transferRequests.isEmpty)
    }

    @Test("A backend that cannot be reached leaves the carry-over to retry")
    func deferredIsIncomplete() async {
        let backend = FakeBackendClient(transferAnswer: .failure(.offline))
        let feed = FakeTransactionFeed(owned: [
            .verified(FakeStoreTransaction(id: 1, appAccountToken: Self.anonymousId)),
        ])

        let result = await Restorer(feed: feed, backend: backend)
            .carryOver(from: Self.anonymousId.uuidString)

        #expect(result == .init(linked: 0, isComplete: false))
    }

    @Test("A purchase the backend refuses for good is not retried")
    func rejectedIsComplete() async {
        let backend = FakeBackendClient(transferAnswer: .failure(.http(422)))
        let feed = FakeTransactionFeed(owned: [
            .verified(FakeStoreTransaction(id: 1, appAccountToken: Self.anonymousId)),
        ])

        let result = await Restorer(feed: feed, backend: backend)
            .carryOver(from: Self.anonymousId.uuidString)

        #expect(result == .init(linked: 0, isComplete: true))
    }

    // MARK: - Through the SDK

    private func makeSDK(
        backend: FakeBackendClient,
        feed: FakeTransactionFeed,
        preferences: InMemoryPreferences = InMemoryPreferences(),
        keychain: InMemoryKeychain = InMemoryKeychain(),
        customerId: String? = nil
    ) throws -> RevFox {
        let sdk = RevFox(
            preferences: preferences,
            keychain: keychain,
            backendClient: backend,
            customerCache: InMemoryCustomerCache(),
            transactionLedger: PreferencesTransactionLedger(preferences: preferences),
            benefitMap: PreferencesBenefitMapStore(preferences: preferences),
            transactionFeed: feed,
            deviceAttributes: FakeDeviceAttributes()
        )
        try sdk.initialize(
            RevFoxConfiguration(
                apiKey: "test-key",
                baseURL: URL(string: "https://example.invalid")!,
                customerId: customerId
            )
        )
        return sdk
    }

    private func bought(by customerId: String) throws -> StoreTransactionResult {
        .verified(
            FakeStoreTransaction(
                id: 42,
                appAccountToken: try #require(UUID(uuidString: customerId)),
                jws: "anonymous-purchase"
            )
        )
    }

    private func waitForTransfers(_ backend: FakeBackendClient, _ count: Int) async {
        for _ in 0..<2000 where backend.transferRequests.count < count {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    @Test("Signing in moves the anonymous purchases and returns the customer read back")
    func signInCarriesPurchasesOver() async throws {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        let feed = FakeTransactionFeed()
        let sdk = try makeSDK(backend: backend, feed: feed)
        let anonymousId = try #require(sdk.currentCustomerId)
        feed.setOwned([try bought(by: anonymousId)])
        await backend.waitForCustomerRequests(1)
        let before = backend.customerRequests.count
        backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )

        let customer = try await sdk.setCustomer(id: "alice")

        #expect(customer.benefits == ["pro"])
        #expect(sdk.currentCustomer?.benefits == ["pro"])
        #expect(backend.transferRequests.map(\.customerId) == ["alice"])
        #expect(backend.transferRequests.map(\.jws) == ["anonymous-purchase"])
        #expect(backend.customerRequests.count == before + 2)
        #expect(sdk.preferences.read(key: PreferencesKey.carryOverFrom) == nil)
    }

    @Test("A carry-over that could not reach the backend is retried on the next sync")
    func failedCarryOverIsRetried() async throws {
        let backend = FakeBackendClient(transferAnswer: .failure(.offline))
        let feed = FakeTransactionFeed()
        let sdk = try makeSDK(backend: backend, feed: feed)
        let anonymousId = try #require(sdk.currentCustomerId)
        feed.setOwned([try bought(by: anonymousId)])
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .success(.stub(customerId: "alice"))

        let customer = try await sdk.setCustomer(id: "alice")

        #expect(customer.id == "alice")
        #expect(sdk.currentCustomerId == "alice")
        #expect(sdk.preferences.read(key: PreferencesKey.carryOverFrom) == anonymousId)

        backend.transferAnswer = .success(.stub())
        backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )
        sdk.refreshCustomer()
        await waitForTransfers(backend, 2)
        for _ in 0..<2000 where sdk.currentCustomer?.benefits != ["pro"] {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }

        #expect(sdk.currentCustomer?.benefits == ["pro"])
        #expect(sdk.preferences.read(key: PreferencesKey.carryOverFrom) == nil)
    }

    @Test("A sign-in the backend refused carries the purchases over when retried")
    func retriedSignInCarriesOver() async throws {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        let feed = FakeTransactionFeed()
        let sdk = try makeSDK(backend: backend, feed: feed)
        let anonymousId = try #require(sdk.currentCustomerId)
        feed.setOwned([try bought(by: anonymousId)])
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .failure(.offline)
        _ = try? await sdk.setCustomer(id: "alice")

        #expect(sdk.currentCustomerId == anonymousId)
        #expect(backend.transferRequests.isEmpty)

        backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )
        let customer = try await sdk.setCustomer(id: "alice")

        #expect(customer.benefits == ["pro"])
        #expect(backend.transferRequests.map(\.customerId) == ["alice"])
    }

    @Test("Switching between two real customers moves nothing")
    func switchMovesNothing() async throws {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        let feed = FakeTransactionFeed(owned: [
            .verified(FakeStoreTransaction(id: 42, appAccountToken: UUID())),
        ])
        let sdk = try makeSDK(backend: backend, feed: feed, customerId: "alice")
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .success(.stub(customerId: "bob"))

        _ = try await sdk.setCustomer(id: "bob")

        #expect(backend.transferRequests.isEmpty)
        #expect(sdk.preferences.read(key: PreferencesKey.carryOverFrom) == nil)
    }

    @Test("Signing out forgets a carry-over still owed to the previous customer")
    func signOutForgetsThePendingCarryOver() async throws {
        let backend = FakeBackendClient(transferAnswer: .failure(.offline))
        let feed = FakeTransactionFeed()
        let sdk = try makeSDK(backend: backend, feed: feed)
        feed.setOwned([try bought(by: try #require(sdk.currentCustomerId))])
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .success(.stub(customerId: "alice"))
        _ = try await sdk.setCustomer(id: "alice")

        try sdk.clearCustomer()

        #expect(sdk.preferences.read(key: PreferencesKey.carryOverFrom) == nil)
    }

    @Test("A launch that names a customer after an anonymous one carries its purchases over")
    func launchWithAConfiguredIdCarriesOver() async throws {
        let backend = FakeBackendClient(transferAnswer: .success(.stub()))
        let preferences = InMemoryPreferences()
        let keychain = InMemoryKeychain()
        let feed = FakeTransactionFeed()
        let first = try makeSDK(
            backend: backend,
            feed: feed,
            preferences: preferences,
            keychain: keychain
        )
        feed.setOwned([try bought(by: try #require(first.currentCustomerId))])
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )

        let second = try makeSDK(
            backend: backend,
            feed: feed,
            preferences: preferences,
            keychain: keychain,
            customerId: "alice"
        )
        await waitForTransfers(backend, 1)
        for _ in 0..<2000
        where preferences.read(key: PreferencesKey.carryOverFrom) != nil {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }

        #expect(backend.transferRequests.map(\.customerId) == ["alice"])
        #expect(second.currentCustomerId == "alice")
        #expect(preferences.read(key: PreferencesKey.carryOverFrom) == nil)
    }
}
