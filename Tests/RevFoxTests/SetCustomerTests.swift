//
//  SetCustomerTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// Identity decides which customer every purchase is reported against, so a
/// sign-in that lands on the wrong id reports everything after it wrongly.
@Suite("Set customer")
struct SetCustomerTests {

    private func makeSDK(
        backend: FakeBackendClient,
        customerId: String? = nil,
        cache: InMemoryCustomerCache = InMemoryCustomerCache()
    ) throws -> RevFox {
        let preferences = InMemoryPreferences()
        let sdk = RevFox(
            preferences: preferences,
            keychain: InMemoryKeychain(),
            backendClient: backend,
            customerCache: cache,
            transactionLedger: PreferencesTransactionLedger(
                preferences: preferences
            ),
            benefitMap: PreferencesBenefitMapStore(preferences: preferences),
            transactionFeed: FakeTransactionFeed(),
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

    /// Suspends until the launch sync has applied a customer.
    ///
    /// Waiting on the request count is not enough — the fake records a request
    /// before the SDK has done anything with the answer.
    private func waitForCachedCustomer(_ sdk: RevFox) async {
        for _ in 0..<2000 where sdk.currentCustomer == nil {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    @Test("Signing in from anonymous becomes the named customer")
    func anonymousSignIn() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )

        let customer = try await sdk.setCustomer(id: "alice")

        #expect(customer.id == "alice")
        #expect(sdk.currentCustomerId == "alice")
        #expect(backend.customerRequests.last?.customerId == "alice")
    }

    @Test("Signing in as the customer already signed in sends nothing")
    func sameIdIsANoOp() async throws {
        let backend = FakeBackendClient()
        backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )
        let sdk = try makeSDK(backend: backend, customerId: "alice")
        await waitForCachedCustomer(sdk)
        let before = backend.customerRequests.count

        let customer = try await sdk.setCustomer(id: "alice")

        #expect(customer.id == "alice")
        #expect(backend.customerRequests.count == before)
    }

    @Test("The same id with nothing cached fetches the customer")
    func sameIdWithEmptyCacheFetches() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend, customerId: "alice")
        await backend.waitForCustomerRequests(1)
        // The launch sync failed, so nothing was ever cached.
        backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )

        let customer = try await sdk.setCustomer(id: "alice")

        #expect(customer.benefits == ["pro"])
    }

    @Test("A backend that refuses leaves the identity untouched")
    func failureLeavesIdentityUnchanged() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)
        let anonymousId = try #require(sdk.currentCustomerId)
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .failure(.offline)

        await #expect(throws: RevFoxError.self) {
            _ = try await sdk.setCustomer(id: "alice")
        }

        #expect(sdk.currentCustomerId == anonymousId)
    }

    @Test("An empty id is refused before anything is sent")
    func emptyIdThrows() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)
        await backend.waitForCustomerRequests(1)
        let before = backend.customerRequests.count

        await #expect(throws: RevFoxError.self) {
            _ = try await sdk.setCustomer(id: "")
        }
        #expect(backend.customerRequests.count == before)
    }

    @Test("An id that is only whitespace is refused too")
    func whitespaceIdThrows() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)
        await backend.waitForCustomerRequests(1)
        let before = backend.customerRequests.count

        await #expect(throws: RevFoxError.self) {
            _ = try await sdk.setCustomer(id: "   ")
        }
        #expect(backend.customerRequests.count == before)
    }

    @Test("A signed-in customer reaches the cache and the update stream")
    func successIsApplied() async throws {
        let backend = FakeBackendClient()
        let cache = InMemoryCustomerCache()
        let sdk = try makeSDK(backend: backend, cache: cache)
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )

        _ = try await sdk.setCustomer(id: "alice")

        #expect(cache.read()?.id == "alice")
        #expect(sdk.currentCustomer?.benefits == ["pro"])
    }

    @Test("Switching customers keeps what the device learned about transactions")
    func ledgerSurvivesASwitch() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend, customerId: "alice")
        await backend.waitForCustomerRequests(1)
        sdk.transactionLedger.markPending(
            transactionId: 42,
            customerId: "alice"
        )
        sdk.transactionLedger.markSynced(transactionId: 42)
        backend.customerAnswer = .success(.stub(customerId: "bob"))

        _ = try await sdk.setCustomer(id: "bob")

        // TransactionSubmitter re-sends a transaction when the customer
        // differs. Wiping the ledger here would throw that away.
        #expect(sdk.transactionLedger.entry(for: 42)?.isSynced == true)
    }
}
