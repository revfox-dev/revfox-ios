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
        learnBenefits(from: response)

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

        let products = try await fetchProducts(ids: package.storeIds ?? [])
        return makePackage(package, from: products)
    }

    /// Every package configured for this app, and the one marked current on
    /// the dashboard. Show ``RevFoxPackages/current`` on the paywall to change
    /// what it offers from the dashboard, without an app update.
    ///
    /// The products of every package are fetched from StoreKit in one request.
    public func fetchPackages() async throws -> RevFoxPackages {
        try ensureInitialized()

        let response = try await backendClient.sendPackagesEvent(ids: [])
        learnBenefits(from: response)

        let packages = response.packages ?? []
        var storeIds: [String] = []
        for id in packages.flatMap({ $0.storeIds ?? [] }) where !storeIds.contains(id) {
            storeIds.append(id)
        }
        let products = try await fetchProducts(ids: storeIds)

        var all: [String: RevFoxPackage] = [:]
        for package in packages {
            all[package.packageIdentifier] = makePackage(package, from: products)
        }
        return RevFoxPackages(
            current: response.currentPackageIdentifier.flatMap { all[$0] },
            all: all
        )
    }

    // Learning what each product unlocks here is what lets a purchase made
    // later without a reachable backend still report the right benefits.
    private func learnBenefits(from response: PackagesResponseBody) {
        if let benefitsByProduct = response.benefitsByProduct {
            benefitMap.merge(benefitsByProduct)
        }
    }

    // Each product remembers the package it was shown in, so buying it
    // reports that package without the app passing it along.
    private func makePackage(
        _ package: PackageResponseBody,
        from products: [RevFoxProduct]
    ) -> RevFoxPackage {
        let byId = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return RevFoxPackage(
            id: package.packageIdentifier,
            displayName: package.packageDisplayName,
            products: (package.storeIds ?? []).compactMap { byId[$0] }
                .map { $0.shown(inPackage: package.packageIdentifier) },
            metadata: package.metadata ?? [:],
            packageProducts: (package.products ?? []).map {
                RevFoxPackageProduct(
                    identifier: $0.identifier,
                    type: $0.type.flatMap { RevFoxPackageProductType(rawValue: $0.uppercased()) } ?? .custom,
                    displayName: $0.displayName,
                    storeIds: $0.storeIds ?? []
                )
            }
        )
    }

    /// Fetches products from StoreKit. Ids the store does not know about are
    /// dropped, so the result can be shorter than `ids` — order follows `ids`.
    ///
    /// A subscription's `introductoryOffer` is only set when the customer is
    /// eligible for it, as on Android, so a paywall can show it as is.
    public func fetchProducts(ids: [String]) async throws -> [RevFoxProduct] {
        try ensureInitialized()

        guard !ids.isEmpty else { return [] }

        let products: [Product]
        do {
            products = try await Product.products(for: ids)
        } catch {
            throw RevFoxError.storeKit(
                error,
                fallbackCode: "store_products_unavailable",
                message: "Could not load products from the App Store."
            )
        }

        var byId: [String: RevFoxProduct] = [:]
        // Eligibility is per subscription group, so each group is asked once.
        var eligibleByGroup: [String: Bool] = [:]
        for product in products where byId[product.id] == nil {
            guard var mapped = product.toPublic() else { continue }
            if mapped.introductoryOffer != nil, let subscription = product.subscription {
                let group = subscription.subscriptionGroupID
                if eligibleByGroup[group] == nil {
                    eligibleByGroup[group] = await subscription.isEligibleForIntroOffer
                }
                if eligibleByGroup[group] == false {
                    mapped = mapped.withoutIntroductoryOffer()
                }
            }
            byId[product.id] = mapped
        }

        return ids.compactMap { byId[$0] }
    }
}
