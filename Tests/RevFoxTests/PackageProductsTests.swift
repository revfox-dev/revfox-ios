//
//  PackageProductsTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

@Suite("Package products")
struct PackageProductsTests {

    private func product(_ id: String) -> RevFoxProduct {
        RevFoxProduct(
            id: id, kind: .autoRenewableSubscription, title: id, description: "", price: 9.99,
            displayPrice: "$9.99", currencyCode: "USD", currencySymbol: "$",
            subscriptionPeriod: .init(unit: .month, value: 1), subscriptionGroupId: "group-1",
            isFamilyShareable: false, introductoryOffer: nil, promotionalOffers: [])
    }

    @Test("The PACKAGES response keeps metadata keys and product ids as sent")
    func decodesLiteralKeys() throws {
        let json = """
            {"success": true, "event_type": "PACKAGES", "currentPackageIdentifier": "default",
             "benefits_by_product": {"pro_monthly": ["pro"]},
             "packages": [{"packageIdentifier": "default", "packageDisplayName": "Default",
               "storeIds": ["pro_monthly", "pro_annual"], "metadata": {"paywall_title": "Go Pro"},
               "products": [{"identifier": "monthly", "type": "MONTHLY", "displayName": "Monthly", "storeIds": ["pro_monthly"]},
                            {"identifier": "gift", "type": "SOMETHING_NEW", "storeIds": ["pro_annual"]}]}]}
            """
        let body = try JSONDecoder().decode(PackagesResponseBody.self, from: Data(json.utf8))
        #expect(body.eventType == "PACKAGES")
        #expect(body.currentPackageIdentifier == "default")
        #expect(body.benefitsByProduct == ["pro_monthly": ["pro"]])
        let package = try #require(body.packages?.first)
        #expect(package.metadata == ["paywall_title": "Go Pro"])
        #expect(package.products?.map(\.identifier) == ["monthly", "gift"])
    }

    @Test("An older backend's response, without products or metadata, still decodes")
    func decodesOlderResponse() throws {
        let json = """
            {"success": true, "event_type": "PACKAGES",
             "packages": [{"packageIdentifier": "default", "storeIds": ["pro_monthly"]}]}
            """
        let body = try JSONDecoder().decode(PackagesResponseBody.self, from: Data(json.utf8))
        #expect(body.currentPackageIdentifier == nil)
        #expect(body.packages?.first?.products == nil)
    }

    @Test("A package finds its products by type and identifier")
    func looksUpProducts() {
        let package = RevFoxPackage(
            id: "default",
            products: [product("pro_monthly"), product("pro_annual")],
            packageProducts: [
                RevFoxPackageProduct(identifier: "monthly", type: .monthly, storeIds: ["pro_monthly"]),
                RevFoxPackageProduct(identifier: "annual", type: .annual, storeIds: ["pro_annual"]),
                // The store did not return this one.
                RevFoxPackageProduct(identifier: "weekly", type: .weekly, storeIds: ["pro_weekly"]),
                RevFoxPackageProduct(identifier: "gift", type: .custom, storeIds: ["pro_annual"]),
            ])
        #expect(package.monthly?.id == "pro_monthly")
        #expect(package.annual?.id == "pro_annual")
        #expect(package.product(identifier: "gift")?.id == "pro_annual")
        #expect(package.weekly == nil)
        #expect(package.lifetime == nil)
        #expect(package.product(identifier: "missing") == nil)
    }

    @Test("A package encoded before package products existed still decodes")
    func oldPackageDecodes() throws {
        let package = RevFoxPackage(id: "default", products: [product("pro_monthly")])
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(package)) as! [String: Any]
        json.removeValue(forKey: "packageProducts")
        json.removeValue(forKey: "metadata")
        let decoded = try JSONDecoder().decode(RevFoxPackage.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.packageProducts.isEmpty)
        #expect(decoded.metadata.isEmpty)
        #expect(decoded.products.map(\.id) == ["pro_monthly"])
    }
}
