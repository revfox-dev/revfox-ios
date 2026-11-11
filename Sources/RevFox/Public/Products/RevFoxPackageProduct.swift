//
//  RevFoxPackageProduct.swift
//  RevFox
//

import Foundation

/// The role a product has in its package, set on the RevFox dashboard. A
/// package has at most one product of each type except ``custom``.
public enum RevFoxPackageProductType: String, Sendable, Codable, Hashable, CaseIterable {
    case monthly = "MONTHLY"
    case annual = "ANNUAL"
    case sixMonth = "SIX_MONTH"
    case threeMonth = "THREE_MONTH"
    case twoMonth = "TWO_MONTH"
    case weekly = "WEEKLY"
    case lifetime = "LIFETIME"
    /// Anything else, such as a consumable, found by its identifier.
    case custom = "CUSTOM"

    /// A value this SDK does not know yet is treated as custom.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = RevFoxPackageProductType(rawValue: raw.uppercased()) ?? .custom
    }
}

/// One of a package's products as configured on the RevFox dashboard: what it
/// is called and which App Store products it sells in this app. The products
/// themselves, with prices, are in ``RevFoxPackage/products``.
public struct RevFoxPackageProduct: Sendable, Codable, Hashable {
    /// How the package names the product: the type's name in lower case for
    /// the standard types (`monthly`, `annual`, `six_month`, …), or the
    /// identifier set on the dashboard for a custom product.
    public let identifier: String
    public let type: RevFoxPackageProductType
    public let displayName: String?
    /// The App Store product ids linked to the product.
    public let storeIds: [String]

    public init(
        identifier: String,
        type: RevFoxPackageProductType,
        displayName: String? = nil,
        storeIds: [String]
    ) {
        self.identifier = identifier
        self.type = type
        self.displayName = displayName
        self.storeIds = storeIds
    }
}

/// Every package configured for the app, and the one marked current on the
/// RevFox dashboard. Returned by ``RevFox/fetchPackages()``.
public struct RevFoxPackages: Sendable, Codable, Hashable {
    /// The package marked current on the dashboard, or `nil` when there is
    /// none or it sells nothing the App Store returned.
    public let current: RevFoxPackage?
    /// Every package by identifier, the current one included.
    public let all: [String: RevFoxPackage]

    public init(current: RevFoxPackage?, all: [String: RevFoxPackage]) {
        self.current = current
        self.all = all
    }

    /// The package with this identifier, or `nil`.
    public func package(id: String) -> RevFoxPackage? {
        all[id]
    }
}
