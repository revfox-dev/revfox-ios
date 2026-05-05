//
//  RevFoxTransaction.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

public struct RevFoxTransaction: Sendable, Codable, Hashable {
    public let id: String
    public let productId: String
    public let purchasedAt: Date
    public let jws: String

    public init(id: String, productId: String, purchasedAt: Date, jws: String) {
        self.id = id
        self.productId = productId
        self.purchasedAt = purchasedAt
        self.jws = jws
    }
}
