//
//  RevFoxPackage.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

public struct RevFoxPackage: Sendable, Codable, Hashable {
    public let id: String
    public let displayName: String?
    public let products: [RevFoxProduct]
    public let metadata: [String: String]

    public init(
        id: String,
        displayName: String? = nil,
        products: [RevFoxProduct],
        metadata: [String: String] = [:]
    ) {
        self.id = id
        self.displayName = displayName
        self.products = products
        self.metadata = metadata
    }
}
