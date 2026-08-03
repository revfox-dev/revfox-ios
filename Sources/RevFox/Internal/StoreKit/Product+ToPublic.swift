//
//  Product+ToPublic.swift
//  RevFox
//

import Foundation
import StoreKit

extension Product {
    func toPublic() -> RevFoxProduct? {
        guard let kind = RevFoxProductKind(type) else { return nil }

        return RevFoxProduct(
            id: id,
            kind: kind,
            title: displayName,
            description: description,
            price: price,
            displayPrice: displayPrice,
            currencyCode: priceFormatStyle.currencyCode,
            currencySymbol: priceFormatStyle.locale.currencySymbol,
            subscriptionPeriod: subscription?.subscriptionPeriod.toPublic(),
            subscriptionGroupId: subscription?.subscriptionGroupID,
            isFamilyShareable: isFamilyShareable,
            introductoryOffer: subscription?.introductoryOffer?.toPublic(),
            promotionalOffers: subscription?.promotionalOffers
                .compactMap { $0.toPublic() } ?? []
        )
    }
}

extension RevFoxProductKind {
    /// `nil` for product types added to StoreKit after this SDK was built.
    init?(_ type: Product.ProductType) {
        switch type {
        case .consumable: self = .consumable
        case .nonConsumable: self = .nonConsumable
        case .autoRenewable: self = .autoRenewableSubscription
        case .nonRenewable: self = .nonRenewableSubscription
        default: return nil
        }
    }
}

extension Product.SubscriptionPeriod {
    func toPublic() -> RevFoxSubscriptionPeriod? {
        guard let unit = RevFoxPeriodUnit(unit) else { return nil }
        return RevFoxSubscriptionPeriod(unit: unit, value: value)
    }
}

extension RevFoxPeriodUnit {
    init?(_ unit: Product.SubscriptionPeriod.Unit) {
        switch unit {
        case .day: self = .day
        case .week: self = .week
        case .month: self = .month
        case .year: self = .year
        default: return nil
        }
    }
}

extension Product.SubscriptionOffer {
    func toPublic() -> RevFoxOffer? {
        guard let kind = RevFoxOfferKind(type),
            let paymentMode = RevFoxOfferPaymentMode(paymentMode),
            let period = period.toPublic()
        else { return nil }

        return RevFoxOffer(
            id: id,
            kind: kind,
            paymentMode: paymentMode,
            price: price,
            displayPrice: displayPrice,
            period: period,
            periodCount: periodCount
        )
    }
}

extension RevFoxOfferKind {
    init?(_ type: Product.SubscriptionOffer.OfferType) {
        switch type {
        case .introductory: self = .introductory
        case .promotional: self = .promotional
        default: return nil
        }
    }
}

extension RevFoxOfferPaymentMode {
    init?(_ paymentMode: Product.SubscriptionOffer.PaymentMode) {
        switch paymentMode {
        case .payAsYouGo: self = .payAsYouGo
        case .payUpFront: self = .payUpFront
        case .freeTrial: self = .freeTrial
        default: return nil
        }
    }
}
