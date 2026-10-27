//
//  LaunchIdentityTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// `initialize(_:)` decides identity from state the app cannot see — the id an
/// earlier launch stored — so the same configuration can mean carry the session
/// forward, or start over as somebody else. Getting it wrong reports one
/// customer's entitlements against another.
@Suite("Launch identity")
struct LaunchIdentityTests {

    /// Two launches of the same install share their storage; a fresh `RevFox`
    /// over the same stores is the next launch.
    private struct Install {
        let preferences = InMemoryPreferences()
        let keychain = InMemoryKeychain()
        let cache = InMemoryCustomerCache()
        let backend = FakeBackendClient()

        func launch(customerId: String?) throws -> RevFox {
            let sdk = RevFox(
                preferences: preferences,
                keychain: keychain,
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

        /// Suspends until the launch sync has cached a customer.
        func waitForCachedCustomer() async {
            for _ in 0..<2000 where cache.read() == nil {
                try? await Task.sleep(nanoseconds: 1_000_000)
            }
        }
    }

    @Test("A launch as a different customer drops the previous one's entitlements")
    func relaunchAsAnotherCustomerDropsTheCachedOne() async throws {
        let install = Install()
        install.backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )
        _ = try install.launch(customerId: "alice")
        await install.waitForCachedCustomer()

        // Offline, so nothing replaces what the previous launch cached.
        install.backend.customerAnswer = .failure(.offline)
        let second = try install.launch(customerId: "bob")

        #expect(second.currentCustomerId == "bob")
        #expect(second.currentCustomer?.benefits.contains("pro") != true)
        #expect(install.cache.read()?.id != "alice")
    }

    @Test("A launch that names the customer an anonymous session bought under merges it")
    func relaunchWithAConfiguredIdMergesTheAnonymousSession() async throws {
        let install = Install()
        let first = try install.launch(customerId: nil)
        let anonymousId = try #require(first.currentCustomerId)
        await install.backend.waitForCustomerRequests(1)

        _ = try install.launch(customerId: "alice")
        await install.backend.waitForCustomerRequests(2)

        // The app signed the customer in between launches, so the purchases
        // made anonymously have to follow them.
        #expect(
            install.backend.customerRequests.contains {
                $0.customerId == "alice" && $0.previousId == anonymousId
            }
        )
    }

    @Test("A launch as the same customer keeps what was cached")
    func relaunchAsTheSameCustomerKeepsTheCache() async throws {
        let install = Install()
        install.backend.customerAnswer = .success(
            .stub(customerId: "alice", benefits: ["pro"])
        )
        _ = try install.launch(customerId: "alice")
        await install.waitForCachedCustomer()

        // Offline: whatever the paywall sees has to come from the cache.
        install.backend.customerAnswer = .failure(.offline)
        let second = try install.launch(customerId: "alice")

        #expect(second.currentCustomer?.benefits == ["pro"])
    }
}
