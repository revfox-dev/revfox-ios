//
//  RevFoxPromoOffer.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

public struct RevFoxPromoOffer: Sendable, Codable {
    public let id: String
    public let keyId: String
    public let nonce: UUID
    public let signature: Data
    public let timestamp: Int

    public init(
        id: String,
        keyId: String,
        nonce: UUID,
        signature: Data,
        timestamp: Int
    ) {
        self.id = id
        self.keyId = keyId
        self.nonce = nonce
        self.signature = signature
        self.timestamp = timestamp
    }
}
