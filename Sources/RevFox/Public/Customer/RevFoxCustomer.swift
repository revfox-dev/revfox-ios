//
//  RevFoxCustomer.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

public struct RevFoxCustomer: Sendable, Codable, Hashable {
    public let id: String
    public let isAnonymous: Bool
    public let benefits: [String]
    public let purchases: [RevFoxPurchaseStatus]

    public init(
        id: String,
        isAnonymous: Bool,
        benefits: [String],
        purchases: [RevFoxPurchaseStatus]
    ) {
        self.id = id
        self.isAnonymous = isAnonymous
        self.benefits = benefits
        self.purchases = purchases
    }
}
