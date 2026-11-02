//
//  OfflineLaunchTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// An app without its own backend has nothing but this SDK's customer to decide
/// access on. When the RevFox backend can't be reached, that customer has to
/// come from what the device can prove, not stay empty or stale.
@Suite("Offline launch")
struct OfflineLaunchTests {

    /// Launches share their storage, so a second `RevFox` over the same stores
    /// is the next launch of the same install.
    private final class Install {
        let preferences = InMemoryPreferences()
        let keychain = InMemoryKeychain()
        let cache = InMemoryCustomerCache()
        let benefitMap: PreferencesBenefitMapStore
        let feed: FakeTransactionFeed
        let benefits: [String: [String]]

        init(feed: FakeTransactionFeed, benefits: [String: [String]] = [:]) {
            self.feed = feed
            self.benefits = benefits
            benefitMap = PreferencesBenefitMapStore(preferences: preferences)
        }

        func launch() throws -> RevFox {
            let sdk = RevFox(
                preferences: preferences,
                keychain: keychain,
                backendClient: FakeBackendClient(),
                customerCache: cache,
                transactionLedger: PreferencesTransactionLedger(preferences: preferences),
                benefitMap: benefitMap,
                transactionFeed: feed,
                deviceAttributes: FakeDeviceAttributes()
            )
            try sdk.initialize(
                RevFoxConfiguration(
                    apiKey: "test-key",
                    baseURL: URL(string: "https://example.invalid")!,
                    customerId: "customer-1"
                )
            )
            return sdk
        }

        /// A later launch that starts from `snapshot`, the backend's last answer.
        func relaunch(cachedAs snapshot: RevFoxCustomer) throws -> RevFox {
            // The first launch wipes everything an unknown app key left behind.
            _ = try launch()
            cache.write(snapshot)
            benefitMap.merge(benefits)
            return try launch()
        }
    }

    private func waitForCustomer(
        _ sdk: RevFox,
        where condition: (RevFoxCustomer) -> Bool = { _ in true }
    ) async -> RevFoxCustomer? {
        for _ in 0..<2000 {
            if let customer = sdk.currentCustomer, condition(customer) {
                return customer
            }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return sdk.currentCustomer
    }

    @Test("A first launch offline reports what StoreKit says the customer owns")
    func coldStartWithoutCacheUsesStoreKit() async throws {
        let feed = FakeTransactionFeed(
            owned: [.verified(FakeStoreTransaction(id: 1, productId: "pro_monthly"))]
        )
        let sdk = try Install(feed: feed).launch()

        let customer = try #require(await waitForCustomer(sdk))
        #expect(customer.purchases.map(\.productId) == ["pro_monthly"])
        #expect(customer.purchases[0].isActive)
    }

    @Test("A first launch offline with nothing owned still reports a customer")
    func coldStartWithNothingOwnedReportsAnEmptyCustomer() async throws {
        let sdk = try Install(feed: FakeTransactionFeed()).launch()

        let customer = try #require(await waitForCustomer(sdk))
        #expect(customer.id == "customer-1")
        #expect(customer.purchases.isEmpty)
    }

    @Test("The offline customer is not cached over the backend's last answer")
    func offlineCustomerIsNotCached() async throws {
        let install = Install(
            feed: FakeTransactionFeed(
                owned: [.verified(FakeStoreTransaction(id: 1, productId: "pro_monthly"))]
            )
        )
        let sdk = try install.launch()

        _ = await waitForCustomer(sdk)
        #expect(install.cache.read() == nil)
    }

    @Test("A cached subscription that ended while offline is not active at launch")
    func cachedSnapshotExpiresAtLaunch() throws {
        let sdk = try Install(feed: FakeTransactionFeed()).relaunch(
            cachedAs: .stub(
                benefits: ["pro"],
                purchases: [
                    .stub(id: "1", expiresAt: Date(timeIntervalSinceNow: -60))
                ]
            )
        )

        let customer = try #require(sdk.currentCustomer)
        #expect(!customer.purchases[0].isActive)
        #expect(customer.benefits.isEmpty)
    }

    @Test("After an upgrade, the old plan stops granting access offline")
    func upgradedPlanIsInactiveOffline() async throws {
        let feed = FakeTransactionFeed(
            owned: [.verified(FakeStoreTransaction(id: 2, productId: "premium_monthly"))],
            latest: [
                "pro_monthly": .verified(
                    FakeStoreTransaction(id: 1, productId: "pro_monthly", isUpgraded: true)
                )
            ]
        )
        let sdk = try Install(
            feed: feed,
            benefits: ["pro_monthly": ["pro"], "premium_monthly": ["premium"]]
        ).relaunch(
            cachedAs: .stub(
                benefits: ["pro"],
                purchases: [.stub(id: "1", productId: "pro_monthly")]
            )
        )

        let customer = try #require(
            await waitForCustomer(sdk) { $0.benefits == ["premium"] }
        )
        let old = try #require(customer.purchases.first { $0.productId == "pro_monthly" })
        #expect(!old.isActive)
        #expect(customer.benefits == ["premium"])
    }

    @Test("A cached purchase from another Apple ID keeps its access offline")
    func purchaseWithoutLocalTransactionIsKept() async throws {
        let sdk = try Install(feed: FakeTransactionFeed()).relaunch(
            cachedAs: .stub(
                benefits: ["pro"],
                purchases: [.stub(id: "1", productId: "pro_monthly")]
            )
        )

        // Give the failed sync time to rebuild the customer.
        try await Task.sleep(nanoseconds: 50_000_000)
        let customer = try #require(sdk.currentCustomer)
        #expect(customer.purchases[0].isActive)
        #expect(customer.benefits == ["pro"])
    }
}
