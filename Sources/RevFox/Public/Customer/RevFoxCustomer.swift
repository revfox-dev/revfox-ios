//
//  RevFoxCustomer.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

public struct RevFoxCustomer: Sendable, Codable, Hashable {
    public let id: String
    public let isAnonymous: Bool
    public let entitlements: [RevFoxEntitlement]
    public let nonSubscriptions: [RevFoxNonSubscriptionPurchase]

    public init(
        id: String,
        isAnonymous: Bool,
        entitlements: [RevFoxEntitlement],
        nonSubscriptions: [RevFoxNonSubscriptionPurchase]
    ) {
        self.id = id
        self.isAnonymous = isAnonymous
        self.entitlements = entitlements
        self.nonSubscriptions = nonSubscriptions
    }
}
