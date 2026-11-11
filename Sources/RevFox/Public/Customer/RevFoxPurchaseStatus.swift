//
//  RevFoxPurchaseStatus.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 17.05.2026.
//

import Foundation

public struct RevFoxPurchaseStatus: Sendable, Codable, Hashable {
    public let id: String
    public let productId: String
    public let store: String
    /// Which store this was bought against. A sandbox purchase never grants
    /// anything in a production build, and the reverse is equally true.
    public let environment: RevFoxEnvironment
    public let benefits: [String]
    public let isActive: Bool
    public let willRenew: Bool
    public let inGracePeriod: Bool
    public let ownership: RevFoxOwnershipKind
    public let purchasedAt: Date
    public let renewedAt: Date?
    public let expiresAt: Date?
    public let unsubscribedAt: Date?
    public let billingIssueDetectedAt: Date?
    /// When the grace period of a failed renewal ends, while ``inGracePeriod``
    /// is true. The customer keeps access until then.
    public let gracePeriodExpiresAt: Date?
    /// The pricing phase of the latest period: a free trial, an introductory
    /// price, a promotional offer, or full price.
    public let periodType: RevFoxPeriodType
    /// The store page where the customer manages the subscription, or `nil`
    /// for a one-time purchase or access granted from the RevFox panel. A
    /// subscription bought on Android links to Google Play.
    public let managementURL: URL?
    /// The product a subscription that will renew changes to at the end of
    /// its period, or `nil` without a scheduled change: an App Store
    /// downgrade, or a Google Play deferred plan change
    /// (`productId:basePlanId`). Once the change takes effect, ``productId``
    /// is the new product.
    public let pendingProductId: String?

    public init(
        id: String,
        productId: String,
        store: String,
        environment: RevFoxEnvironment,
        benefits: [String],
        isActive: Bool,
        willRenew: Bool,
        inGracePeriod: Bool,
        ownership: RevFoxOwnershipKind,
        purchasedAt: Date,
        renewedAt: Date?,
        expiresAt: Date?,
        unsubscribedAt: Date?,
        billingIssueDetectedAt: Date?,
        gracePeriodExpiresAt: Date? = nil,
        periodType: RevFoxPeriodType = .normal,
        managementURL: URL? = nil,
        pendingProductId: String? = nil
    ) {
        self.id = id
        self.productId = productId
        self.store = store
        self.environment = environment
        self.benefits = benefits
        self.isActive = isActive
        self.willRenew = willRenew
        self.inGracePeriod = inGracePeriod
        self.ownership = ownership
        self.purchasedAt = purchasedAt
        self.renewedAt = renewedAt
        self.expiresAt = expiresAt
        self.unsubscribedAt = unsubscribedAt
        self.billingIssueDetectedAt = billingIssueDetectedAt
        self.gracePeriodExpiresAt = gracePeriodExpiresAt
        self.periodType = periodType
        self.managementURL = managementURL
        self.pendingProductId = pendingProductId
    }

    // A customer cached by an earlier version has none of the newer fields.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        productId = try container.decode(String.self, forKey: .productId)
        store = try container.decode(String.self, forKey: .store)
        environment = try container.decode(RevFoxEnvironment.self, forKey: .environment)
        benefits = try container.decode([String].self, forKey: .benefits)
        isActive = try container.decode(Bool.self, forKey: .isActive)
        willRenew = try container.decode(Bool.self, forKey: .willRenew)
        inGracePeriod = try container.decode(Bool.self, forKey: .inGracePeriod)
        ownership = try container.decode(RevFoxOwnershipKind.self, forKey: .ownership)
        purchasedAt = try container.decode(Date.self, forKey: .purchasedAt)
        renewedAt = try container.decodeIfPresent(Date.self, forKey: .renewedAt)
        expiresAt = try container.decodeIfPresent(Date.self, forKey: .expiresAt)
        unsubscribedAt = try container.decodeIfPresent(Date.self, forKey: .unsubscribedAt)
        billingIssueDetectedAt = try container.decodeIfPresent(Date.self, forKey: .billingIssueDetectedAt)
        gracePeriodExpiresAt = try container.decodeIfPresent(Date.self, forKey: .gracePeriodExpiresAt)
        periodType = try container.decodeIfPresent(RevFoxPeriodType.self, forKey: .periodType) ?? .normal
        managementURL = try container.decodeIfPresent(URL.self, forKey: .managementURL)
        pendingProductId = try container.decodeIfPresent(String.self, forKey: .pendingProductId)
    }
}
