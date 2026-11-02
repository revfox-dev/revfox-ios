//
//  StoreSheetTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// What a store sheet changes, such as a redeemed offer code, reaches the
/// backend on its own. The app should see it once the sheet closes, without
/// waiting for the next foreground.
@Suite("Store sheets")
struct StoreSheetTests {

    private func makeSDK(backend: FakeBackendClient) throws -> RevFox {
        let preferences = InMemoryPreferences()
        let sdk = RevFox(
            preferences: preferences,
            keychain: InMemoryKeychain(),
            backendClient: backend,
            customerCache: InMemoryCustomerCache(),
            transactionLedger: PreferencesTransactionLedger(preferences: preferences),
            benefitMap: PreferencesBenefitMapStore(preferences: preferences),
            transactionFeed: FakeTransactionFeed(),
            deviceAttributes: FakeDeviceAttributes()
        )
        try sdk.initialize(
            RevFoxConfiguration(
                apiKey: "test-key",
                baseURL: URL(string: "https://example.invalid")!,
                customerId: "alice"
            )
        )
        return sdk
    }

    @Test("Closing a store sheet refreshes the customer")
    @MainActor
    func closedSheetRefreshesTheCustomer() async throws {
        let backend = FakeBackendClient()
        backend.customerAnswer = .success(.stub(customerId: "alice", benefits: ["pro"]))
        let sdk = try makeSDK(backend: backend)
        await backend.waitForCustomerRequests(1)

        try await sdk.runStoreSheet("test") {}

        await backend.waitForCustomerRequests(2)
        #expect(backend.customerRequests.count == 2)
        #expect(backend.customerRequests.last?.previousId == nil)
    }

    @Test("A sheet StoreKit can't show is a store_sheet_failed, with no refresh")
    @MainActor
    func failedSheetIsReported() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)
        await backend.waitForCustomerRequests(1)

        let error = await #expect(throws: RevFoxError.self) {
            try await sdk.runStoreSheet("test") { throw URLError(.notConnectedToInternet) }
        }

        #expect(error?.code == "store_sheet_failed")
        try await Task.sleep(nanoseconds: 50_000_000)
        #expect(backend.customerRequests.count == 1)
    }
}
