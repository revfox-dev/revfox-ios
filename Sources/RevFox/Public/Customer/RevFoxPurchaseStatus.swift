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
        billingIssueDetectedAt: Date?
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
    }
}
