//
//  ProductToPublicTests.swift
//  RevFoxTests
//

import Foundation
import StoreKit
import Testing

@testable import RevFox

/// What a paywall shows comes from here. A field wired to the wrong source
/// shows the wrong price or the wrong name, and neither fails loudly.
@Suite("Product to public")
struct ProductToPublicTests {

    @Test("Every field comes from the store's own value")
    func fieldsAreWiredThrough() throws {
        let mapped = try #require(
            FakeStoreProduct(
                id: "pro_monthly",
                type: .autoRenewable,
                displayName: "Pro Monthly",
                description: "Everything, every month",
                price: 9.99,
                displayPrice: "$9.99",
                isFamilyShareable: true
            ).toPublic()
        )

        #expect(mapped.id == "pro_monthly")
        #expect(mapped.kind == .autoRenewableSubscription)
        #expect(mapped.title == "Pro Monthly")
        #expect(mapped.description == "Everything, every month")
        #expect(mapped.price == 9.99)
        #expect(mapped.displayPrice == "$9.99")
        #expect(mapped.isFamilyShareable)
    }

    @Test("Currency is read out of the store's price format")
    func currencyComesFromTheFormatStyle() throws {
        let mapped = try #require(
            FakeStoreProduct(
                priceFormatStyle: .init(
                    code: "EUR",
                    locale: Locale(identifier: "de_DE")
                )
            ).toPublic()
        )

        #expect(mapped.currencyCode == "EUR")
        #expect(mapped.currencySymbol == "€")
    }

    @Test("A product with no subscription carries no subscription fields")
    func nonSubscriptionHasNoPeriod() throws {
        let mapped = try #require(
            FakeStoreProduct(type: .nonConsumable).toPublic()
        )

        #expect(mapped.kind == .nonConsumable)
        #expect(mapped.subscriptionPeriod == nil)
        #expect(mapped.subscriptionGroupId == nil)
        #expect(mapped.introductoryOffer == nil)
        #expect(mapped.promotionalOffers.isEmpty)
    }

    @Test("A subscription carries its period and group")
    func subscriptionCarriesItsPeriod() throws {
        let mapped = try #require(
            FakeStoreProduct(
                type: .autoRenewable,
                subscriptionInfo: FakeStoreSubscription(
                    groupId: "group-1",
                    periodUnit: .month,
                    periodValue: 3
                )
            ).toPublic()
        )

        #expect(mapped.subscriptionPeriod == .init(unit: .month, value: 3))
        #expect(mapped.subscriptionGroupId == "group-1")
    }

    @Test("An introductory offer is carried across whole")
    func introductoryOfferIsMapped() throws {
        let mapped = try #require(
            FakeStoreProduct(
                type: .autoRenewable,
                subscriptionInfo: FakeStoreSubscription(
                    introductory: FakeStoreOffer(
                        id: "intro-1",
                        type: .introductory,
                        paymentMode: .freeTrial,
                        price: 0,
                        displayPrice: "$0.00",
                        periodUnit: .week,
                        periodValue: 1,
                        periodCount: 2
                    )
                )
            ).toPublic()
        )

        let offer = try #require(mapped.introductoryOffer)
        #expect(offer.id == "intro-1")
        #expect(offer.kind == .introductory)
        #expect(offer.paymentMode == .freeTrial)
        #expect(offer.price == 0)
        #expect(offer.displayPrice == "$0.00")
        #expect(offer.period == .init(unit: .week, value: 1))
        #expect(offer.periodCount == 2)
    }

    @Test("Promotional offers are carried across in order")
    func promotionalOffersAreMapped() throws {
        let mapped = try #require(
            FakeStoreProduct(
                type: .autoRenewable,
                subscriptionInfo: FakeStoreSubscription(
                    promotional: [
                        FakeStoreOffer(id: "promo-1", paymentMode: .payUpFront),
                        FakeStoreOffer(id: "promo-2", paymentMode: .payAsYouGo),
                    ]
                )
            ).toPublic()
        )

        #expect(mapped.promotionalOffers.map(\.id) == ["promo-1", "promo-2"])
        #expect(mapped.promotionalOffers.map(\.paymentMode) == [.payUpFront, .payAsYouGo])
    }

    /// Apple adds product types over time. One we cannot describe is dropped
    /// rather than guessed at, so a paywall never shows a product this SDK
    /// would mishandle at purchase time.
    @Test("A product type this SDK does not know is dropped")
    func unknownProductTypeIsDropped() {
        let product = FakeStoreProduct(type: .init(rawValue: "spatial"))

        #expect(product.toPublic() == nil)
    }

    @Test("An offer this SDK cannot describe is dropped, keeping the product")
    func unknownOfferIsDroppedButProductSurvives() throws {
        let mapped = try #require(
            FakeStoreProduct(
                type: .autoRenewable,
                subscriptionInfo: FakeStoreSubscription(
                    promotional: [
                        FakeStoreOffer(id: "promo-1"),
                        FakeStoreOffer(id: "promo-2", type: .init(rawValue: "winback")),
                    ]
                )
            ).toPublic()
        )

        // Losing one offer is not a reason to hide a product the store will
        // happily sell.
        #expect(mapped.promotionalOffers.map(\.id) == ["promo-1"])
    }
}
