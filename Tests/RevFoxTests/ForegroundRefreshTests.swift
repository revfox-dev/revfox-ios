//
//  ForegroundRefreshTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

#if canImport(UIKit)
    import UIKit

    /// Entitlements bought on another device, refunds, and expiries all land on
    /// the backend while this app is closed. Without a refresh when it comes
    /// back, the paywall keeps answering from a snapshot that may be days old.
    @Suite("Foreground refresh")
    struct ForegroundRefreshTests {

        private func makeSDK(
            backend: FakeBackendClient,
            center: NotificationCenter,
            customerId: String? = nil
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
                transactionFeed: FakeTransactionFeed(),
                notificationCenter: center,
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

        @Test("Coming back to the foreground asks the backend again")
        func foregroundRefreshesTheCustomer() async throws {
            let center = NotificationCenter()
            let backend = FakeBackendClient()
            let sdk = try makeSDK(backend: backend, center: center, customerId: "alice")
            await backend.waitForCustomerRequests(1)

            center.post(
                name: UIApplication.didBecomeActiveNotification,
                object: nil
            )

            await backend.waitForCustomerRequests(2)
            #expect(backend.customerRequests.count >= 2)
            #expect(sdk.currentCustomerId == "alice")
        }

        @Test("A refresh never asks the backend to merge again")
        func refreshDoesNotRepeatTheMerge() async throws {
            let center = NotificationCenter()
            let backend = FakeBackendClient()
            let sdk = try makeSDK(backend: backend, center: center)
            await backend.waitForCustomerRequests(1)
            backend.customerAnswer = .success(.stub(customerId: "alice"))
            _ = try await sdk.setCustomer(id: "alice")

            center.post(
                name: UIApplication.didBecomeActiveNotification,
                object: nil
            )
            await backend.waitForCustomerRequests(3)

            // The merge happens once. Sending the anonymous id again on every
            // foreground would re-alias it for the life of the install.
            #expect(backend.customerRequests.last?.customerId == "alice")
            #expect(backend.customerRequests.last?.previousId == nil)
        }

        @Test("A foreground before initialize asks nothing")
        func foregroundBeforeInitializeIsIgnored() async {
            let center = NotificationCenter()
            let backend = FakeBackendClient()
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
                transactionFeed: FakeTransactionFeed(),
                notificationCenter: center,
                deviceAttributes: FakeDeviceAttributes()
            )

            center.post(
                name: UIApplication.didBecomeActiveNotification,
                object: nil
            )
            for _ in 0..<100 { await Task.yield() }

            #expect(backend.customerRequests.isEmpty)
            withExtendedLifetime(sdk) {}
        }
    }
#endif
