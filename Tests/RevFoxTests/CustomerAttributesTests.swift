//
//  CustomerAttributesTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// The backend merges attributes into the customer on every event, so only
/// what changed goes out — and anything personal must never follow a sign-out
/// onto the next customer.
@Suite("Customer attributes")
struct CustomerAttributesTests {

    private struct Install {
        let sdk: RevFox
        let backend: FakeBackendClient
    }

    private func makeInstall(
        customerId: String? = "alice",
        device: [String: String] = [AttributeKey.platform: "ios"],
        beforeInitialize: (RevFox) -> Void = { _ in }
    ) throws -> Install {
        let backend = FakeBackendClient()
        backend.customerAnswer = .success(.stub(customerId: customerId ?? "anon"))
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
            deviceAttributes: FakeDeviceAttributes(attributes: device)
        )
        beforeInitialize(sdk)
        try sdk.initialize(
            RevFoxConfiguration(
                apiKey: "test-key",
                baseURL: URL(string: "https://example.invalid")!,
                customerId: customerId
            )
        )
        return Install(sdk: sdk, backend: backend)
    }

    @Test("Launch reports the device and whether the customer is anonymous")
    func launchSendsCollectedAttributes() async throws {
        let install = try makeInstall(customerId: nil)
        await install.backend.waitForCustomerRequests(1)

        #expect(
            install.backend.customerAttributes.first == [
                AttributeKey.platform: "ios",
                AttributeKey.anonymous: "true",
            ]
        )
    }

    @Test("Values the backend already has are not sent again")
    func unchangedAttributesAreNotResent() async throws {
        let install = try makeInstall()
        await install.backend.waitForCustomerRequests(1)

        _ = try await install.sdk.requestCustomer(
            .unchanged(try #require(install.sdk.currentIdentity()))
        )

        #expect(install.backend.customerAttributes.last == .some(nil))
    }

    @Test("A value set before initializing goes out with the launch sync")
    func valuesSetBeforeInitializeAreSent() async throws {
        let install = try makeInstall { $0.setEmail("alice@example.com") }
        await install.backend.waitForCustomerRequests(1)

        #expect(
            install.backend.customerAttributes.first??[AttributeKey.email]
                == "alice@example.com"
        )
    }

    @Test("Setting a value sends only that value")
    func setterSendsOnlyTheChange() async throws {
        let install = try makeInstall()
        await install.backend.waitForCustomerRequests(1)

        install.sdk.setEmail("alice@example.com")
        await install.backend.waitForCustomerRequests(2)

        #expect(
            install.backend.customerAttributes.last == [
                AttributeKey.email: "alice@example.com"
            ]
        )
    }

    @Test("Clearing a value sends an empty string")
    func nilClearsTheValue() async throws {
        let install = try makeInstall { $0.setDisplayName("Alice") }
        await install.backend.waitForCustomerRequests(1)

        install.sdk.setDisplayName(nil)
        await install.backend.waitForCustomerRequests(2)

        #expect(
            install.backend.customerAttributes.last == [
                AttributeKey.displayName: ""
            ]
        )
    }

    @Test("Reserved keys cannot be set as custom attributes")
    func reservedKeysAreIgnored() async throws {
        let install = try makeInstall()
        await install.backend.waitForCustomerRequests(1)

        install.sdk.setAttributes(["$email": "spoof", "plan": "team"])
        await install.backend.waitForCustomerRequests(2)

        #expect(install.backend.customerAttributes.last == ["plan": "team"])
    }

    @Test("A value that failed to send goes out on the next sync")
    func failedValuesStayPending() async throws {
        let install = try makeInstall()
        await install.backend.waitForCustomerRequests(1)

        install.backend.customerAnswer = .failure(.offline)
        install.sdk.setEmail("alice@example.com")
        await install.backend.waitForCustomerRequests(2)

        install.backend.customerAnswer = .success(.stub(customerId: "alice"))
        _ = try await install.sdk.requestCustomer(
            .unchanged(try #require(install.sdk.currentIdentity()))
        )

        #expect(
            install.backend.customerAttributes.last == [
                AttributeKey.email: "alice@example.com"
            ]
        )
    }

    @Test("Signing out drops personal values but keeps the push token")
    func signOutDropsPersonalValues() async throws {
        let install = try makeInstall {
            $0.setEmail("alice@example.com")
            $0.setPushToken(Data([0xAB, 0x01]))
        }
        await install.backend.waitForCustomerRequests(1)

        try install.sdk.clearCustomer()
        let anonymous = try #require(install.sdk.currentIdentity())
        let pending = await install.sdk.pendingAttributes(
            for: .unchanged(anonymous)
        )

        #expect(pending[AttributeKey.email] == nil)
        #expect(pending[AttributeKey.pushToken] == "ab01")
        #expect(pending[AttributeKey.anonymous] == "true")
    }

    @Test("Signing in carries values set while anonymous over")
    func signInKeepsAnonymousValues() async throws {
        let install = try makeInstall(customerId: nil)
        await install.backend.waitForCustomerRequests(1)
        install.sdk.setEmail("alice@example.com")
        await install.backend.waitForCustomerRequests(2)

        install.backend.customerAnswer = .success(.stub(customerId: "alice"))
        try await install.sdk.setCustomer(id: "alice")

        let sent = try #require(install.backend.customerAttributes.last ?? nil)
        #expect(sent[AttributeKey.email] == "alice@example.com")
        #expect(sent[AttributeKey.anonymous] == "false")
    }

    @Test("Switching customers does not hand the next one personal values")
    func switchingCustomersDropsPersonalValues() async throws {
        let install = try makeInstall { $0.setEmail("alice@example.com") }
        await install.backend.waitForCustomerRequests(1)

        install.backend.customerAnswer = .success(.stub(customerId: "bob"))
        try await install.sdk.setCustomer(id: "bob")

        let sent = try #require(install.backend.customerAttributes.last ?? nil)
        #expect(sent[AttributeKey.email] == nil)
    }
}

@Suite("Apple Search Ads attribution")
struct AdServicesAttributionTests {

    @Test("The AdServices token is sent once per install")
    func tokenIsSentOnce() async throws {
        let backend = FakeBackendClient()
        backend.customerAnswer = .success(.stub(customerId: "alice"))
        let preferences = InMemoryPreferences()
        let sdk = RevFox(
            preferences: preferences,
            keychain: InMemoryKeychain(),
            backendClient: backend,
            customerCache: InMemoryCustomerCache(),
            transactionLedger: PreferencesTransactionLedger(preferences: preferences),
            benefitMap: PreferencesBenefitMapStore(preferences: preferences),
            transactionFeed: FakeTransactionFeed(),
            deviceAttributes: FakeDeviceAttributes(attributes: [AttributeKey.platform: "ios"])
        )
        let calls = Counter()
        sdk.adServicesTokenSource = {
            calls.increment()
            return "token-1"
        }
        try sdk.initialize(
            RevFoxConfiguration(
                apiKey: "test-key",
                baseURL: URL(string: "https://example.invalid")!,
                customerId: "alice"
            )
        )
        await backend.waitForCustomerRequests(1)

        sdk.enableAdServicesAttributionTokenCollection()
        await backend.waitForCustomerRequests(2)
        #expect(backend.customerAttributes.last == [AttributeKey.adServicesToken: "token-1"])

        sdk.enableAdServicesAttributionTokenCollection()
        try await Task.sleep(for: .milliseconds(100))
        #expect(calls.value == 1)
    }
}

private final class Counter: @unchecked Sendable {
    func increment() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
    private var count = 0
    private let lock = NSLock()
}
