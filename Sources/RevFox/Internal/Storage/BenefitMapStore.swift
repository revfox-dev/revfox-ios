//
//  BenefitMapStore.swift
//  RevFox
//

import Foundation

/// Maps store product ids to the benefits they grant.
///
/// The backend decides what a product unlocks, so the device can only ever hold
/// a copy. That copy is what lets a purchase made while the backend is
/// unreachable still report the right benefits instead of looking unentitled
/// until the next successful sync.
///
/// Two things fill it: the `benefits_by_product` map on a `PACKAGES` response,
/// and every purchase the backend confirms. The second source means the map
/// still works before the first source ships — it just cannot describe a
/// product the customer has never successfully bought.
protocol BenefitMapStoring: Sendable {
    func benefits(forProductId productId: String) -> [String]
    func merge(_ benefitsByProduct: [String: [String]])
    func clear()
}

final class PreferencesBenefitMapStore: BenefitMapStoring, @unchecked Sendable {

    init(preferences: PreferencesStoring) {
        self.preferences = preferences
        benefitsByProduct = Self.load(from: preferences)
    }

    func benefits(forProductId productId: String) -> [String] {
        lock.withLock { benefitsByProduct[productId] ?? [] }
    }

    func merge(_ incoming: [String: [String]]) {
        guard !incoming.isEmpty else { return }

        lock.withLock {
            var merged = benefitsByProduct
            for (productId, benefits) in incoming {
                // An empty list is absence of knowledge, not a statement that
                // the product grants nothing — a confirmed purchase of a
                // product whose benefits we already know must not erase them.
                if benefits.isEmpty, merged[productId] != nil { continue }
                merged[productId] = benefits
            }

            guard merged != benefitsByProduct else { return }
            benefitsByProduct = merged
            persist(merged)
        }
    }

    func clear() {
        lock.withLock {
            benefitsByProduct = [:]
            preferences.delete(key: PreferencesKey.benefitsByProduct)
        }
    }

    /// Called with `lock` held.
    private func persist(_ map: [String: [String]]) {
        guard let data = try? Self.encoder.encode(map),
            let json = String(data: data, encoding: .utf8)
        else { return }
        preferences.write(key: PreferencesKey.benefitsByProduct, value: json)
    }

    private static func load(
        from preferences: PreferencesStoring
    ) -> [String: [String]] {
        guard
            let json = preferences.read(key: PreferencesKey.benefitsByProduct),
            let data = json.data(using: .utf8),
            let decoded = try? decoder.decode(
                [String: [String]].self,
                from: data
            )
        else { return [:] }
        return decoded
    }

    private let preferences: PreferencesStoring
    private var benefitsByProduct: [String: [String]]
    private let lock = NSLock()

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()
}
