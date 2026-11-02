//
//  StoreProduct.swift
//  RevFox
//

import Foundation
import StoreKit

/// The parts of a `StoreKit.Product` this SDK reads.
///
/// `StoreKit.Product` has no public initializer and can only be fetched from a
/// live store, so a mapping written against the concrete type is unreachable
/// from a test bundle. Everything below the public surface works through these
/// protocols instead — the same reason `StoreTransactionRepresenting` exists.
protocol StoreProductRepresenting: Sendable {
    var id: String { get }
    var type: Product.ProductType { get }
    var displayName: String { get }
    var description: String { get }
    var price: Decimal { get }
    var displayPrice: String { get }
    /// Carried whole rather than pre-extracted, so deriving the currency stays
    /// part of the mapping instead of hiding in the StoreKit conformance.
    var priceFormatStyle: Decimal.FormatStyle.Currency { get }
    var isFamilyShareable: Bool { get }
    var subscriptionInfo: (any StoreSubscriptionRepresenting)? { get }
}

/// `Product.SubscriptionPeriod` has an internal initializer, so the period
/// arrives as the two parts it is made of.
protocol StoreSubscriptionRepresenting: Sendable {
    var groupId: String { get }
    var periodUnit: Product.SubscriptionPeriod.Unit { get }
    var periodValue: Int { get }
    var introductory: (any StoreOfferRepresenting)? { get }
    var promotional: [any StoreOfferRepresenting] { get }
    /// Empty before iOS 18, which introduced win-back offers.
    var winBack: [any StoreOfferRepresenting] { get }
}

protocol StoreOfferRepresenting: Sendable {
    var id: String? { get }
    var type: Product.SubscriptionOffer.OfferType { get }
    var paymentMode: Product.SubscriptionOffer.PaymentMode { get }
    var price: Decimal { get }
    var displayPrice: String { get }
    var periodUnit: Product.SubscriptionPeriod.Unit { get }
    var periodValue: Int { get }
    var periodCount: Int { get }
}

extension Product: StoreProductRepresenting {
    var subscriptionInfo: (any StoreSubscriptionRepresenting)? { subscription }
}

extension Product.SubscriptionInfo: StoreSubscriptionRepresenting {
    var groupId: String { subscriptionGroupID }
    var periodUnit: Product.SubscriptionPeriod.Unit { subscriptionPeriod.unit }
    var periodValue: Int { subscriptionPeriod.value }
    var introductory: (any StoreOfferRepresenting)? { introductoryOffer }
    var promotional: [any StoreOfferRepresenting] { promotionalOffers }

    var winBack: [any StoreOfferRepresenting] {
        if #available(iOS 18.0, macOS 15.0, *) {
            return winBackOffers
        }
        return []
    }
}

extension Product.SubscriptionOffer: StoreOfferRepresenting {
    var periodUnit: Product.SubscriptionPeriod.Unit { period.unit }
    var periodValue: Int { period.value }
}
