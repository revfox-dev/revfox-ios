//
//  RevFox+Products.swift
//  RevFox
//

import Foundation
import StoreKit

extension RevFox {

    /// Resolves a package configured on the RevFox dashboard into the products
    /// the App Store can actually sell right now.
    ///
    /// The backend answers with the store product ids attached to the package;
    /// the metadata (title, price, offers) always comes from StoreKit, so a
    /// paywall never shows a price the store disagrees with.
    public func fetchPackage(id: String) async throws -> RevFoxPackage {
        try ensureInitialized()

        let response = try await backendClient.sendPackagesEvent(ids: [id])

        // Learning what each product unlocks here is what lets a purchase made
        // later without a reachable backend still report the right benefits.
        if let benefitsByProduct = response.benefitsByProduct {
            benefitMap.merge(benefitsByProduct)
        }

        guard
            let package = (response.packages ?? []).first(where: {
                $0.packageIdentifier == id
            })
        else {
            throw RevFoxError(
                code: "package_not_found",
                message:
                    "No package \"\(id)\" is configured for this app and store."
            )
        }

        // Each product remembers the package it was shown in, so buying it
        // reports that package without the app passing it along.
        return RevFoxPackage(
            id: package.packageIdentifier,
            displayName: package.packageDisplayName,
            products: try await fetchProducts(ids: package.storeIds ?? [])
                .map { $0.shown(inPackage: package.packageIdentifier) }
        )
    }

    /// Fetches products from StoreKit. Ids the store does not know about are
    /// dropped, so the result can be shorter than `ids` — order follows `ids`.
    public func fetchProducts(ids: [String]) async throws -> [RevFoxProduct] {
        try ensureInitialized()

        guard !ids.isEmpty else { return [] }

        let products: [Product]
        do {
            products = try await Product.products(for: ids)
        } catch {
            throw RevFoxError(
                code: "store_products_unavailable",
                message: "Could not load products from the App Store.",
                userInfo: ["underlyingError": String(describing: error)]
            )
        }

        let byId = Dictionary(
            products.compactMap { product -> (String, RevFoxProduct)? in
                guard let mapped = product.toPublic() else { return nil }
                return (product.id, mapped)
            },
            uniquingKeysWith: { first, _ in first }
        )

        return ids.compactMap { byId[$0] }
    }
}
