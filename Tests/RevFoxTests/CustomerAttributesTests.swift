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
        try await Task.sleep(nanoseconds: 100_000_000)
        #expect(calls.value == 1)
    }
}

private final class Counter: @unchecked Sendable {
    func increment() { lock.withLock { count += 1 } }
    var value: Int { lock.withLock { count } }
    private var count = 0
    private let lock = NSLock()
}

@Suite("Device identifiers")
struct DeviceIdentifierTests {

    private func makeInstall() async throws -> (RevFox, FakeBackendClient) {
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
            transactionFeed: FakeTransactionFeed()
        )
        sdk.vendorIdentifierSource = { "0F5B5D0E-7A51-4C0B-9E0A-3C1F2B6D8E41" }
        try sdk.initialize(
            RevFoxConfiguration(
                apiKey: "test-key",
                baseURL: URL(string: "https://example.invalid")!,
                customerId: "alice"
            )
        )
        await backend.waitForCustomerRequests(1)
        return (sdk, backend)
    }

    /// Everything sent after launch, merged.
    private func sentAfterLaunch(_ backend: FakeBackendClient) -> [String: String] {
        backend.customerAttributes.dropFirst().reduce(into: [:]) { merged, sent in
            merged.merge(sent ?? [:]) { _, new in new }
        }
    }

    /// Everything sent after launch, merged, once all of `keys` have arrived.
    private func sentAfterLaunch(
        _ backend: FakeBackendClient,
        including keys: [String]
    ) async -> [String: String] {
        for _ in 0..<2000 where !keys.allSatisfy({ sentAfterLaunch(backend)[$0] != nil }) {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        return sentAfterLaunch(backend)
    }

    @Test("Setting an attribution tool's install ID also sends the IDFV")
    func attributionIDSendsIDFV() async throws {
        let (sdk, backend) = try await makeInstall()
        sdk.setAdjustID("adjust-1")

        let sent = await sentAfterLaunch(backend, including: [AttributeKey.adjustId, AttributeKey.idfv])
        #expect(sent[AttributeKey.adjustId] == "adjust-1")
        #expect(sent[AttributeKey.idfv].flatMap(UUID.init(uuidString:)) != nil)
    }

    @Test("Device details and the IP are only sent once the app opts in")
    func deviceDetailsAndIPAreOptIn() async throws {
        let (sdk, backend) = try await makeInstall()
        let launch = try #require(backend.customerAttributes.first ?? nil)
        #expect(launch[AttributeKey.deviceModel] == nil)
        #expect(launch[AttributeKey.osVersion] == nil)
        #expect(launch[AttributeKey.ip] == nil)
        #expect(launch[AttributeKey.platform] != nil)

        sdk.collectDeviceIdentifiers()

        let sent = await sentAfterLaunch(
            backend,
            including: [AttributeKey.ip, AttributeKey.deviceModel, AttributeKey.osVersion]
        )
        #expect(sent[AttributeKey.ip] == "true")
        #expect(sent[AttributeKey.deviceModel] != nil)
        #expect(sent[AttributeKey.osVersion] != nil)
    }

    @Test("The IDFA and tracking answer are sent when tracking is allowed")
    func idfaIsSentWhenAuthorized() async throws {
        let (sdk, backend) = try await makeInstall()
        sdk.advertisingIdentifierSource = { "6D92078A-8246-4BA4-AE5B-76104861E7DC" }
        sdk.trackingStatusSource = { .authorized }
        sdk.collectDeviceIdentifiers()

        let sent = await sentAfterLaunch(backend, including: [AttributeKey.idfa, AttributeKey.attStatus])
        #expect(sent[AttributeKey.idfa] == "6D92078A-8246-4BA4-AE5B-76104861E7DC")
        #expect(sent[AttributeKey.attStatus] == "authorized")
    }

    @Test("Without tracking permission no IDFA is sent, only the answer")
    func idfaIsNotSentWhenDenied() async throws {
        let (sdk, backend) = try await makeInstall()
        sdk.advertisingIdentifierSource = { nil }
        sdk.trackingStatusSource = { .denied }
        sdk.collectDeviceIdentifiers()

        let sent = await sentAfterLaunch(backend, including: [AttributeKey.attStatus, AttributeKey.idfv])
        #expect(sent[AttributeKey.idfa] == nil)
        #expect(sent[AttributeKey.attStatus] == "denied")
        #expect(sent[AttributeKey.idfv] != nil)
    }

    @Test("With automatic collection off, only the install ID is sent")
    func automaticCollectionCanBeTurnedOff() async throws {
        let (sdk, backend) = try await makeInstall()
        sdk.automaticDeviceIdentifierCollectionEnabled = false
        sdk.setAppsflyerID("af-1")
        try await Task.sleep(nanoseconds: 200_000_000)

        let sent = await sentAfterLaunch(backend, including: [AttributeKey.appsflyerId])
        #expect(sent[AttributeKey.appsflyerId] == "af-1")
        #expect(sent[AttributeKey.idfv] == nil)
    }

    @Test("A user's ID in an analytics tool does not send the IDFV")
    func userIDsDoNotSendIDFV() async throws {
        let (sdk, backend) = try await makeInstall()
        sdk.setAmplitudeUserID("amp-1")
        try await Task.sleep(nanoseconds: 200_000_000)

        let sent = await sentAfterLaunch(backend, including: [AttributeKey.amplitudeUserId])
        #expect(sent[AttributeKey.amplitudeUserId] == "amp-1")
        #expect(sent[AttributeKey.idfv] == nil)
    }

    @Test("The IDFV is only sent once the app opts in")
    func idfvIsOptIn() async throws {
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
            transactionFeed: FakeTransactionFeed()
        )
        sdk.vendorIdentifierSource = { "0F5B5D0E-7A51-4C0B-9E0A-3C1F2B6D8E41" }
        try sdk.initialize(
            RevFoxConfiguration(
                apiKey: "test-key",
                baseURL: URL(string: "https://example.invalid")!,
                customerId: "alice"
            )
        )
        await backend.waitForCustomerRequests(1)
        #expect(backend.customerAttributes.first??[AttributeKey.idfv] == nil)

        sdk.collectDeviceIdentifiers()
        await backend.waitForCustomerRequests(2)
        let idfv = try #require(backend.customerAttributes.last??[AttributeKey.idfv])
        #expect(UUID(uuidString: idfv) != nil)
    }
}
