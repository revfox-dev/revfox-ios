//
//  RevFoxStoreMessageType.swift
//  RevFox
//

import Foundation

/// Why the App Store wants to show the customer a message.
public enum RevFoxStoreMessageType: String, Sendable, Codable, CaseIterable {
    /// A renewal failed; the customer can update their payment method.
    case billingIssue = "BILLING_ISSUE"
    /// A subscription's price is going up and needs the customer's consent.
    case priceIncreaseConsent = "PRICE_INCREASE_CONSENT"
    /// A win-back offer for a lapsed subscriber. iOS 18 and later.
    case winBackOffer = "WIN_BACK_OFFER"
    /// Any other reason, including ones newer than this SDK.
    case generic = "GENERIC"
}
