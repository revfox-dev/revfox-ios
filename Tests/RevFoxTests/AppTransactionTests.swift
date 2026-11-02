//
//  AppTransactionTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// Apps that used to be paid decide who keeps access from the app version the
/// customer first downloaded. That answer has to come through unchanged.
@Suite("App transaction")
struct AppTransactionTests {

    private func makeSDK(initialize: Bool = true) throws -> RevFox {
        let preferences = InMemoryPreferences()
        let sdk = RevFox(
            preferences: preferences,
            keychain: InMemoryKeychain(),
            backendClient: FakeBackendClient(),
            customerCache: InMemoryCustomerCache(),
            transactionLedger: PreferencesTransactionLedger(preferences: preferences),
            benefitMap: PreferencesBenefitMapStore(preferences: preferences),
            transactionFeed: FakeTransactionFeed(),
            deviceAttributes: FakeDeviceAttributes()
        )
        if initialize {
            try sdk.initialize(
                RevFoxConfiguration(apiKey: "test-key", baseURL: URL(string: "https://example.invalid")!)
            )
        }
        return sdk
    }

    @Test("The original version and date come from Apple's app transaction")
    func valuesPassThrough() async throws {
        let sdk = try makeSDK()
        let expected = RevFoxAppTransaction(
            originalAppVersion: "41",
            originalPurchaseDate: Date(timeIntervalSince1970: 1_500_000_000),
            appVersion: "120",
            environment: .production
        )
        sdk.appTransactionSource = { expected }

        #expect(try await sdk.appTransaction() == expected)
    }

    @Test("The App Store's failure reaches the app as it is")
    func failurePassesThrough() async throws {
        let sdk = try makeSDK()
        sdk.appTransactionSource = {
            throw RevFoxError(code: "app_transaction_unavailable", message: "offline")
        }

        let error = await #expect(throws: RevFoxError.self) {
            _ = try await sdk.appTransaction()
        }
        #expect(error?.code == "app_transaction_unavailable")
    }

    @Test("Asking before initialize is refused without reading the App Store")
    func requiresInitialize() async throws {
        let sdk = try makeSDK(initialize: false)
        let reads = Counter()
        sdk.appTransactionSource = {
            reads.increment()
            throw RevFoxError(code: "unexpected", message: "")
        }

        let error = await #expect(throws: RevFoxError.self) {
            _ = try await sdk.appTransaction()
        }
        #expect(error?.code == "not_initialized")
        #expect(reads.value == 0)
    }
}

private final class Counter: @unchecked Sendable {
    func increment() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
    private var count = 0
    private let lock = NSLock()
}
