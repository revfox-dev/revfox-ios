//
//  PromotionalOfferTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// Apple refuses a promotional offer whose signature covers a different
/// `appAccountToken` than the purchase sends, so the token the backend signs
/// has to be the one the purchase will carry.
@Suite("Backend-signed promotional offers")
struct PromotionalOfferTests {

    private func makeSDK(
        backend: FakeBackendClient,
        customerId: String? = nil
    ) throws -> RevFox {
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
                customerId: customerId
            )
        )
        return sdk
    }

    private let product = FakeStoreProduct(
        id: "pro_monthly",
        subscriptionInfo: FakeStoreSubscription(
            promotional: [FakeStoreOffer(id: "come_back", paymentMode: .payAsYouGo)]
        )
    ).toPublic()!

    private var offer: RevFoxOffer { product.promotionalOffers[0] }

    private static let signed = PromotionalOfferResponseBody(
        success: true,
        eventType: "PROMOTIONAL_OFFER",
        promotionalOffer: SignedPromotionalOfferBody(
            offerId: "come_back",
            keyId: "KEY1",
            nonce: "a1b2c3d4-0000-4000-8000-000000000000",
            timestamp: 1_700_000_000_123,
            signature: Data("signature".utf8).base64EncodedString()
        )
    )

    @Test("An offer the product doesn't have is refused before asking the backend")
    func unknownOfferIsRefused() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)
        let other = RevFoxOffer(
            id: "not_on_this_product",
            kind: .promotional,
            paymentMode: .payAsYouGo,
            price: 1,
            displayPrice: "$1",
            period: .init(unit: .month, value: 1),
            periodCount: 1
        )

        let error = await #expect(throws: RevFoxError.self) {
            _ = try await sdk.purchase(product, promotionalOffer: other)
        }
        #expect(error?.code == "offer_not_found")
        #expect(backend.promotionalOfferRequests.isEmpty)
    }

    @Test("An introductory offer is not a promotional offer")
    func introductoryOfferIsRefused() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)
        let intro = RevFoxOffer(
            id: "come_back",
            kind: .introductory,
            paymentMode: .freeTrial,
            price: 0,
            displayPrice: "$0",
            period: .init(unit: .week, value: 1),
            periodCount: 1
        )

        let error = await #expect(throws: RevFoxError.self) {
            _ = try await sdk.purchase(product, promotionalOffer: intro)
        }
        #expect(error?.code == "offer_not_found")
    }

    @Test("A backend that can't sign stops the purchase with its error")
    func signingFailureIsThrown() async throws {
        let backend = FakeBackendClient()
        let sdk = try makeSDK(backend: backend)

        let error = await #expect(throws: RevFoxError.self) {
            _ = try await sdk.purchase(product, promotionalOffer: offer)
        }
        #expect(error?.code == "network_failure")
        #expect(backend.promotionalOfferRequests.map(\.offerId) == ["come_back"])
    }

    @Test("An anonymous customer's offer is signed for its generated id")
    func anonymousTokenIsSigned() async throws {
        let backend = FakeBackendClient()
        backend.promotionalOfferAnswer = Self.signed
        let sdk = try makeSDK(backend: backend)
        let customerId = try #require(sdk.currentCustomerId)

        // The App Store is not available to the test host, so the purchase
        // itself fails after signing.
        _ = try? await sdk.purchase(product, promotionalOffer: offer)

        let request = try #require(backend.promotionalOfferRequests.first)
        #expect(request.customerId == customerId)
        #expect(request.productId == "pro_monthly")
        #expect(request.appAccountToken == UUID(uuidString: customerId))
    }

    @Test("A signed-in customer's offer is signed with no token, or the one given")
    func identifiedTokenIsSigned() async throws {
        let backend = FakeBackendClient()
        backend.promotionalOfferAnswer = Self.signed
        let sdk = try makeSDK(backend: backend, customerId: "alice")
        let token = UUID()

        _ = try? await sdk.purchase(product, promotionalOffer: offer)
        _ = try? await sdk.purchase(product, promotionalOffer: offer, appAccountToken: token)

        #expect(backend.promotionalOfferRequests.map(\.appAccountToken) == [nil, token])
    }

    @Test("A signature the backend sent malformed is refused")
    func malformedSignatureIsRefused() async throws {
        let backend = FakeBackendClient()
        backend.promotionalOfferAnswer = PromotionalOfferResponseBody(
            success: true,
            eventType: "PROMOTIONAL_OFFER",
            promotionalOffer: SignedPromotionalOfferBody(
                offerId: "come_back",
                keyId: "KEY1",
                nonce: "not-a-uuid",
                timestamp: 1,
                signature: "%%%"
            )
        )
        let sdk = try makeSDK(backend: backend)

        let error = await #expect(throws: RevFoxError.self) {
            _ = try await sdk.purchase(product, promotionalOffer: offer)
        }
        #expect(error?.code == "invalid_response")
    }
}
