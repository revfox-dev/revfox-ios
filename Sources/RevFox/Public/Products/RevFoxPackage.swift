//
//  RevFoxPackage.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

public struct RevFoxPackage: Sendable, Codable, Hashable {
    public let id: String
    public let displayName: String?
    /// The App Store products the package sells, as the store returned them.
    public let products: [RevFoxProduct]
    /// Text set on the package on the dashboard, such as a paywall's title.
    public let metadata: [String: String]
    /// The package's products as configured on the dashboard, with their
    /// types. Look products up with ``product(ofType:)``,
    /// ``product(identifier:)`` or shorthands such as ``monthly``.
    public let packageProducts: [RevFoxPackageProduct]

    public init(
        id: String,
        displayName: String? = nil,
        products: [RevFoxProduct],
        metadata: [String: String] = [:],
        packageProducts: [RevFoxPackageProduct] = []
    ) {
        self.id = id
        self.displayName = displayName
        self.products = products
        self.metadata = metadata
        self.packageProducts = packageProducts
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        displayName = try container.decodeIfPresent(String.self, forKey: .displayName)
        products = try container.decode([RevFoxProduct].self, forKey: .products)
        metadata = try container.decodeIfPresent([String: String].self, forKey: .metadata) ?? [:]
        packageProducts =
            try container.decodeIfPresent([RevFoxPackageProduct].self, forKey: .packageProducts) ?? []
    }

    /// The App Store product of the package's product of this type, or `nil`
    /// when it has none or the store did not return it.
    public func product(ofType type: RevFoxPackageProductType) -> RevFoxProduct? {
        packageProducts.first { $0.type == type }.flatMap(storeProduct(for:))
    }

    /// The App Store product of the package's product with this identifier,
    /// such as `monthly` or a custom product's identifier.
    public func product(identifier: String) -> RevFoxProduct? {
        packageProducts.first { $0.identifier == identifier }.flatMap(storeProduct(for:))
    }

    public var monthly: RevFoxProduct? { product(ofType: .monthly) }
    public var annual: RevFoxProduct? { product(ofType: .annual) }
    public var sixMonth: RevFoxProduct? { product(ofType: .sixMonth) }
    public var threeMonth: RevFoxProduct? { product(ofType: .threeMonth) }
    public var twoMonth: RevFoxProduct? { product(ofType: .twoMonth) }
    public var weekly: RevFoxProduct? { product(ofType: .weekly) }
    public var lifetime: RevFoxProduct? { product(ofType: .lifetime) }

    private func storeProduct(for packageProduct: RevFoxPackageProduct) -> RevFoxProduct? {
        packageProduct.storeIds.lazy.compactMap { id in self.products.first { $0.id == id } }.first
    }
}
