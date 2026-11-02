//
//  WinBackOfferTests.swift
//  RevFoxTests
//

import Foundation
import StoreKit
import Testing

@testable import RevFox

/// Win-back offers are how a lapsed subscriber gets asked back. A paywall that
/// can't see them, or shows ones the customer can't redeem, loses that customer
/// or fails at checkout.
@Suite("Win-back offers")
struct WinBackOfferTests {

    @Test("Win-back offers are carried across in order, as win-back offers")
    @available(iOS 18.0, macOS 15.0, *)
    func winBackOffersAreMapped() throws {
        let mapped = try #require(
            FakeStoreProduct(
                type: .autoRenewable,
                subscriptionInfo: FakeStoreSubscription(
                    winBack: [
                        FakeStoreOffer(id: "come-back-50", type: .winBack, paymentMode: .payAsYouGo),
                        FakeStoreOffer(id: "come-back-free", type: .winBack, paymentMode: .freeTrial),
                    ]
                )
            ).toPublic()
        )

        #expect(mapped.winBackOffers.map(\.id) == ["come-back-50", "come-back-free"])
        #expect(mapped.winBackOffers.allSatisfy { $0.kind == .winBack })
        #expect(mapped.promotionalOffers.isEmpty)
    }

    @Test("A product with no win-back offers has none")
    func noWinBackOffers() throws {
        let mapped = try #require(
            FakeStoreProduct(
                type: .autoRenewable,
                subscriptionInfo: FakeStoreSubscription()
            ).toPublic()
        )

        #expect(mapped.winBackOffers.isEmpty)
    }

    @Test("Win-back offers survive being shown in a package")
    func winBackOffersSurviveRepackaging() throws {
        let offer = RevFoxOffer(
            id: "come-back-50",
            kind: .winBack,
            paymentMode: .payAsYouGo,
            price: 4.99,
            displayPrice: "$4.99",
            period: .init(unit: .month, value: 1),
            periodCount: 3
        )
        let product = RevFoxProduct(
            id: "pro_monthly",
            kind: .autoRenewableSubscription,
            title: "Pro",
            description: "",
            price: 9.99,
            displayPrice: "$9.99",
            currencyCode: "USD",
            currencySymbol: "$",
            subscriptionPeriod: .init(unit: .month, value: 1),
            subscriptionGroupId: "group-1",
            isFamilyShareable: false,
            introductoryOffer: nil,
            promotionalOffers: [],
            winBackOffers: [offer]
        )

        #expect(product.shown(inPackage: "default").winBackOffers == [offer])
        #expect(product.withoutIntroductoryOffer().winBackOffers == [offer])
    }

    @Test("Eligible offers follow Apple's ranking, each once, and skip unknown ids")
    func eligibleOffersFollowAppleOrder() {
        let offers = ["a", "b", "c"].map {
            RevFoxOffer(
                id: $0,
                kind: .winBack,
                paymentMode: .payAsYouGo,
                price: 1,
                displayPrice: "$1",
                period: .init(unit: .month, value: 1),
                periodCount: 1
            )
        }

        let eligible = offers.ordered(byEligibleIds: ["c", "missing", "a", "c"])

        #expect(eligible.map(\.id) == ["c", "a"])
    }

    @Test("A purchase can't apply a promotional and a win-back offer at once")
    func promotionalAndWinBackConflict() async throws {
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
        try sdk.initialize(
            RevFoxConfiguration(
                apiKey: "test-key",
                baseURL: URL(string: "https://example.invalid")!
            )
        )
        let product = try #require(FakeStoreProduct().toPublic())
        let winBack = RevFoxOffer(
            id: "come-back-50",
            kind: .winBack,
            paymentMode: .payAsYouGo,
            price: 4.99,
            displayPrice: "$4.99",
            period: .init(unit: .month, value: 1),
            periodCount: 3
        )
        let promo = RevFoxPromoOffer(
            id: "promo-1",
            keyId: "key",
            nonce: UUID(),
            signature: Data(),
            timestamp: 0
        )

        let error = await #expect(throws: RevFoxError.self) {
            _ = try await sdk.purchase(product, offer: promo, winBackOffer: winBack)
        }
        #expect(error?.code == "conflicting_offers")
    }
}
