//
//  Product+ToPublic.swift
//  RevFox
//

import Foundation
import StoreKit

extension StoreProductRepresenting {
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
            subscriptionPeriod: subscriptionInfo.flatMap(\.period),
            subscriptionGroupId: subscriptionInfo?.groupId,
            isFamilyShareable: isFamilyShareable,
            introductoryOffer: subscriptionInfo?.introductory?.toPublic(),
            // An offer this SDK cannot describe is dropped; the product it
            // belongs to is still sellable without it.
            promotionalOffers: subscriptionInfo?.promotional
                .compactMap { $0.toPublic() } ?? [],
            winBackOffers: subscriptionInfo?.winBack
                .compactMap { $0.toPublic() } ?? []
        )
    }
}

extension StoreSubscriptionRepresenting {
    var period: RevFoxSubscriptionPeriod? {
        guard let unit = RevFoxPeriodUnit(periodUnit) else { return nil }
        return RevFoxSubscriptionPeriod(unit: unit, value: periodValue)
    }
}

extension StoreOfferRepresenting {
    func toPublic() -> RevFoxOffer? {
        guard let kind = RevFoxOfferKind(type),
            let paymentMode = RevFoxOfferPaymentMode(paymentMode),
            let unit = RevFoxPeriodUnit(periodUnit)
        else { return nil }

        return RevFoxOffer(
            id: id,
            kind: kind,
            paymentMode: paymentMode,
            price: price,
            displayPrice: displayPrice,
            period: RevFoxSubscriptionPeriod(unit: unit, value: periodValue),
            periodCount: periodCount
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

extension RevFoxOfferKind {
    init?(_ type: Product.SubscriptionOffer.OfferType) {
        switch type {
        case .introductory: self = .introductory
        case .promotional: self = .promotional
        default:
            if #available(iOS 18.0, macOS 15.0, *), type == .winBack {
                self = .winBack
            } else {
                return nil
            }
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
