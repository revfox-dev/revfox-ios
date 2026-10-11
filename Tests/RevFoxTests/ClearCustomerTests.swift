//
//  ClearCustomerTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// Signing out has to leave the app locked immediately — a paywall that keeps
/// showing the previous customer's entitlements after they sign out is giving
/// away access.
@Suite("Clear customer")
struct ClearCustomerTests {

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

    @Test("Signing out of an anonymous session is refused")
    func anonymousClearThrows() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)
        await backend.waitForCustomerRequests(1)

        // Minting a second anonymous id would orphan the first one's purchases.
        #expect(throws: RevFoxError.self) {
            try sdk.clearCustomer()
        }
    }

    @Test("Signing out starts a fresh anonymous session")
    func clearMintsANewAnonymousIdentity() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend, customerId: "alice")
        await backend.waitForCustomerRequests(1)

        try sdk.clearCustomer()

        let id = try #require(sdk.currentCustomerId)
        #expect(id != "alice")
        #expect(UUID(uuidString: id) != nil)
        #expect(sdk.currentCustomer?.isAnonymous == true)
    }

    @Test("Signing out drops the previous customer's entitlements at once")
    func clearEmptiesTheCustomer() async throws {
        let backend = FakeBackendClient()
        let cache = InMemoryCustomerCache()
        let sdk = try makeSDK(backend: backend, customerId: "alice", cache: cache)
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .success(
            .stub(customerId: "bob", benefits: ["pro"])
        )
        _ = try await sdk.setCustomer(id: "bob")

        try sdk.clearCustomer()

        #expect(sdk.currentCustomer?.benefits.isEmpty == true)
        #expect(cache.read()?.benefits.isEmpty == true)
    }

    @Test("Signing out tells the backend nothing")
    func clearMakesNoBackendCall() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend, customerId: "alice")
        await backend.waitForCustomerRequests(1)
        let before = backend.customerRequests.count

        try sdk.clearCustomer()

        // An anonymous customer has no server-side state until it purchases.
        #expect(backend.customerRequests.count == before)
    }

    @Test("Signing out keeps what the device learned about transactions")
    func ledgerSurvivesClear() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend, customerId: "alice")
        await backend.waitForCustomerRequests(1)
        sdk.transactionLedger.markPending(
            transactionId: 42,
            customerId: "alice"
        )
        sdk.transactionLedger.markSynced(transactionId: 42)
        sdk.benefitMap.merge(["pro_monthly": ["pro"]])

        try sdk.clearCustomer()

        #expect(sdk.transactionLedger.entry(for: 42)?.isSynced == true)
        #expect(sdk.benefitMap.benefits(forProductId: "pro_monthly") == ["pro"])
    }
}
