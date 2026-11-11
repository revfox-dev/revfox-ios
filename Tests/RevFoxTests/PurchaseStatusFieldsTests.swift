//
//  PurchaseStatusFieldsTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

@Suite("Purchase status fields")
struct PurchaseStatusFieldsTests {

    private func decodeStatus(_ json: String) throws -> RevFoxPurchaseStatus {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return try decoder.decode(PurchaseStatusResponseBody.self, from: Data(json.utf8)).toPublic()
    }

    @Test("The backend's period type, management URL and grace period end are read")
    func readsTheNewFields() throws {
        let status = try decodeStatus("""
            {"id": "1", "store": "APP_STORE", "product_id": "pro_monthly", "is_active": true, "will_renew": true,
             "in_grace_period": true, "ownership": "PURCHASED", "purchased_at_ms": 1000, "expires_at_ms": 2000,
             "grace_period_expires_at_ms": 3000, "period_type": "TRIAL",
             "management_url": "https://apps.apple.com/account/subscriptions", "pending_product_id": "pro_monthly"}
            """)
        #expect(status.pendingProductId == "pro_monthly")
        #expect(status.periodType == .trial)
        #expect(status.managementURL == URL(string: "https://apps.apple.com/account/subscriptions"))
        #expect(status.gracePeriodExpiresAt == Date(timeIntervalSince1970: 3))
    }

    @Test("An older backend, or a period type this SDK does not know, reads as full price")
    func defaultsWhenMissing() throws {
        let old = try decodeStatus("""
            {"id": "1", "store": "PLAY_STORE", "product_id": "pro", "is_active": true, "will_renew": false,
             "in_grace_period": false, "ownership": "PURCHASED", "purchased_at_ms": 1000}
            """)
        #expect(old.periodType == .normal)
        #expect(old.managementURL == nil)
        #expect(old.gracePeriodExpiresAt == nil)
        #expect(old.pendingProductId == nil)

        let unknown = try decodeStatus("""
            {"id": "1", "store": "PLAY_STORE", "product_id": "pro", "is_active": true, "will_renew": true,
             "in_grace_period": false, "ownership": "PURCHASED", "purchased_at_ms": 1000, "period_type": "SOMETHING_NEW",
             "management_url": null}
            """)
        #expect(unknown.periodType == .normal)
    }

    @Test("A customer cached by an earlier version still loads")
    func oldCacheDecodes() throws {
        let status = RevFoxPurchaseStatus(
            id: "1", productId: "pro", store: "APP_STORE", environment: .production, benefits: ["pro"],
            isActive: true, willRenew: true, inGracePeriod: false, ownership: .purchased,
            purchasedAt: Date(timeIntervalSince1970: 1), renewedAt: nil, expiresAt: Date(timeIntervalSince1970: 2),
            unsubscribedAt: nil, billingIssueDetectedAt: nil,
            gracePeriodExpiresAt: nil, periodType: .intro, managementURL: URL(string: "https://example.com"),
            pendingProductId: "pro_yearly")
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(status)) as! [String: Any]
        for key in ["gracePeriodExpiresAt", "periodType", "managementURL", "pendingProductId"] {
            json.removeValue(forKey: key)
        }
        let decoded = try JSONDecoder().decode(RevFoxPurchaseStatus.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.periodType == .normal)
        #expect(decoded.managementURL == nil)
        #expect(decoded.pendingProductId == nil)
        #expect(decoded.productId == "pro")

        let roundTrip = try JSONDecoder().decode(RevFoxPurchaseStatus.self, from: JSONEncoder().encode(status))
        #expect(roundTrip == status)
    }

    @Test("Offline, a subscription links to the App Store and keeps its offer's period type")
    func offlineFields() {
        let store = PreferencesBenefitMapStore(preferences: InMemoryPreferences())
        store.merge(["pro_monthly": ["pro"], "lifetime": ["pro"]])
        let customer = OfflineCustomerBuilder(benefitMap: store).build(
            customerId: "customer-1",
            isAnonymous: false,
            cached: nil,
            entitlements: [
                FakeStoreTransaction(id: 1, productId: "pro_monthly", expiresAt: Date().addingTimeInterval(3600), periodType: .trial),
                FakeStoreTransaction(id: 2, productId: "lifetime"),
            ]
        )
        let monthly = customer.purchases.first { $0.productId == "pro_monthly" }
        let lifetime = customer.purchases.first { $0.productId == "lifetime" }
        #expect(monthly?.periodType == .trial)
        #expect(monthly?.managementURL == URL(string: "https://apps.apple.com/account/subscriptions"))
        #expect(lifetime?.periodType == .normal)
        #expect(lifetime?.managementURL == nil)
    }
}
