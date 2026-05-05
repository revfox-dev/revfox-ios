//
//  RevFoxEntitlement.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

public struct RevFoxEntitlement: Sendable, Codable, Hashable {
    public let id: String
    public let productId: String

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
