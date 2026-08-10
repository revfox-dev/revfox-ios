//
//  ProductMappingTests.swift
//  RevFoxTests
//

import Foundation
import StoreKit
import Testing

@testable import RevFox

/// `StoreKit.Product` cannot be constructed outside a store session, so the
/// whole-product mapping is only reachable from the example app. Everything it
/// is built out of can be tested here — and these are the values a Flutter or
/// React Native bridge mirrors verbatim, so a changed string is a broken
/// contract in another language.
@Suite("Product mapping")
struct ProductMappingTests {

    @Test("Every StoreKit product type has a public counterpart")
    func productKinds() {
        #expect(RevFoxProductKind(.consumable) == .consumable)
        #expect(RevFoxProductKind(.nonConsumable) == .nonConsumable)
        #expect(RevFoxProductKind(.autoRenewable) == .autoRenewableSubscription)
        #expect(RevFoxProductKind(.nonRenewable) == .nonRenewableSubscription)
    }

    @Test("Every subscription period unit has a public counterpart")
    func periodUnits() {
        #expect(RevFoxPeriodUnit(.day) == .day)
        #expect(RevFoxPeriodUnit(.week) == .week)
        #expect(RevFoxPeriodUnit(.month) == .month)
        #expect(RevFoxPeriodUnit(.year) == .year)
    }

    @Test("Both offer types have a public counterpart")
    func offerKinds() {
        #expect(RevFoxOfferKind(.introductory) == .introductory)
        #expect(RevFoxOfferKind(.promotional) == .promotional)
    }

    @Test("Every payment mode has a public counterpart")
    func paymentModes() {
        #expect(RevFoxOfferPaymentMode(.payAsYouGo) == .payAsYouGo)
        #expect(RevFoxOfferPaymentMode(.payUpFront) == .payUpFront)
        #expect(RevFoxOfferPaymentMode(.freeTrial) == .freeTrial)
    }

    /// The wire contract. A bridge in another language hard-codes these, so
    /// they are not free to rename.
    @Test("Public enums keep their SCREAMING_SNAKE wire values")
    func wireValues() {
        #expect(RevFoxProductKind.consumable.rawValue == "CONSUMABLE")
        #expect(RevFoxProductKind.nonConsumable.rawValue == "NON_CONSUMABLE")
        #expect(
            RevFoxProductKind.autoRenewableSubscription.rawValue
                == "AUTO_RENEWABLE_SUBSCRIPTION"
        )
        #expect(
            RevFoxProductKind.nonRenewableSubscription.rawValue
                == "NON_RENEWABLE_SUBSCRIPTION"
        )

        #expect(RevFoxPeriodUnit.day.rawValue == "DAY")
        #expect(RevFoxPeriodUnit.week.rawValue == "WEEK")
        #expect(RevFoxPeriodUnit.month.rawValue == "MONTH")
        #expect(RevFoxPeriodUnit.year.rawValue == "YEAR")

        #expect(RevFoxOfferKind.introductory.rawValue == "INTRODUCTORY")
        #expect(RevFoxOfferKind.promotional.rawValue == "PROMOTIONAL")

        #expect(RevFoxOfferPaymentMode.payAsYouGo.rawValue == "PAY_AS_YOU_GO")
        #expect(RevFoxOfferPaymentMode.payUpFront.rawValue == "PAY_UP_FRONT")
        #expect(RevFoxOfferPaymentMode.freeTrial.rawValue == "FREE_TRIAL")
    }

    @Test("A period round-trips through the public shape")
    func subscriptionPeriod() {
        let period = RevFoxSubscriptionPeriod(unit: .month, value: 3)

        #expect(period.unit == .month)
        #expect(period.value == 3)
    }

    /// Apple adds cases to these over time. Decoding one we have never heard of
    /// must not crash a paywall — the product is dropped instead.
    @Test("A product type from a future StoreKit is dropped, not guessed")
    func unknownProductTypeIsNil() {
        #expect(RevFoxProductKind(Product.ProductType(rawValue: "spatial")) == nil)
    }

    @Test("An offer type from a future StoreKit is dropped, not guessed")
    func unknownOfferTypeIsNil() {
        #expect(
            RevFoxOfferKind(
                Product.SubscriptionOffer.OfferType(rawValue: "winback")
            ) == nil
        )
    }
}
