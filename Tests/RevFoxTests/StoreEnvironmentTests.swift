//
//  StoreEnvironmentTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// The backend returns production and sandbox entitlements together unless the
/// SDK scopes the request. Unscoped, a tester's sandbox purchase grants benefits
/// to a production reader, and a production subscriber's benefits leak into a
/// sandbox build.
@Suite("Store environment")
struct StoreEnvironmentTests {

    private func makeSDK(
        backend: FakeBackendClient,
        environment: RevFoxEnvironment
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
            storeEnvironment: FakeStoreEnvironment(current: environment),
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

    @Test("A production build asks only for production entitlements")
    func productionScopesTheRequest() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend, environment: .production)

        await backend.waitForCustomerRequests(1)

        #expect(backend.customerRequests.first?.environment == "PRODUCTION")
        #expect(sdk.currentCustomerId == "alice")
    }

    @Test("A sandbox build asks only for sandbox entitlements")
    func sandboxScopesTheRequest() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend, environment: .sandbox)

        await backend.waitForCustomerRequests(1)

        #expect(backend.customerRequests.first?.environment == "SANDBOX")
        #expect(sdk.currentCustomerId == "alice")
    }

    @Test("Signing in stays in the same environment")
    func setCustomerCarriesTheEnvironment() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend, environment: .sandbox)
        await backend.waitForCustomerRequests(1)
        backend.customerAnswer = .success(.stub(customerId: "bob"))

        _ = try await sdk.setCustomer(id: "bob")

        #expect(backend.customerRequests.last?.environment == "SANDBOX")
    }

    /// A build's environment never changes at runtime, so the two values are
    /// the whole vocabulary. Xcode and TestFlight both verify as sandbox.
    @Test("The wire values are the two the backend accepts")
    func wireValues() {
        #expect(RevFoxEnvironment.production.rawValue == "PRODUCTION")
        #expect(RevFoxEnvironment.sandbox.rawValue == "SANDBOX")
    }

    @Test("A purchase status reports which environment it came from")
    func purchaseStatusCarriesEnvironment() {
        let status = PurchaseStatusResponseBody.stub(
            id: "1",
            environment: "SANDBOX"
        ).toPublic()

        #expect(status.environment == .sandbox)
    }

    /// Older backends, and any response that omits the field, must not make the
    /// purchase undecodable — production is the safe reading, since that is what
    /// an unqualified entitlement has always meant.
    @Test("A status with no environment reads as production")
    func missingEnvironmentDefaultsToProduction() {
        let status = PurchaseStatusResponseBody.stub(
            id: "1",
            environment: nil
        ).toPublic()

        #expect(status.environment == .production)
    }
}
