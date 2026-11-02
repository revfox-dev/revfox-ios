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

    @Test("A sheet's answer is passed back once the customer is refreshed")
    @MainActor
    func sheetResultIsReturned() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)

        let answer = try await sdk.runStoreSheet("test") { 42 }

        #expect(answer == 42)
    }

    @Test("A refund is asked for the purchase's App Store transaction")
    func refundUsesTheTransactionId() throws {
        let sdk = try makeSDK(backend: FakeBackendClient())

        #expect(try sdk.refundTransactionId(for: .stub(id: "2000000123456789")) == 2_000_000_123_456_789)
    }

    @Test("Only App Store purchases can be refunded from the app")
    func refundNeedsAnAppStorePurchase() throws {
        let sdk = try makeSDK(backend: FakeBackendClient())
        let play = RevFoxPurchaseStatus(
            id: "GPA.1234-5678-9012-34567",
            productId: "pro_monthly:monthly",
            store: "PLAY_STORE",
            environment: .production,
            benefits: ["pro"],
            isActive: true,
            willRenew: true,
            inGracePeriod: false,
            ownership: .purchased,
            purchasedAt: Date(),
            renewedAt: nil,
            expiresAt: nil,
            unsubscribedAt: nil,
            billingIssueDetectedAt: nil
        )

        for purchase in [play, .stub(id: "promotional:pro")] {
            let error = #expect(throws: RevFoxError.self) {
                _ = try sdk.refundTransactionId(for: purchase)
            }
            #expect(error?.code == "refund_unavailable")
        }
    }
}
