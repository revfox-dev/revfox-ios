//
//  PurchaseIntentTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// A customer who taps "Buy" on the App Store page opens the app with that
/// purchase waiting. Losing it means a lost sale; delivering it twice could
/// start the purchase twice.
@Suite("Purchase intents")
struct PurchaseIntentTests {

    private func intent(_ id: String) -> RevFoxPurchaseIntent {
        RevFoxPurchaseIntent(product: FakeStoreProduct(id: id).toPublic()!, offer: nil)
    }

    private func first(
        _ count: Int,
        of stream: AsyncStream<RevFoxPurchaseIntent>
    ) async -> [String] {
        var ids: [String] = []
        for await intent in stream {
            ids.append(intent.product.id)
            if ids.count == count { break }
        }
        return ids
    }

    @Test("An intent that arrived before anyone listened reaches the first listener")
    func earlyIntentIsKept() async {
        let relay = PurchaseIntentRelay()
        relay.deliver(intent("pro_monthly"))

        #expect(await first(1, of: relay.stream()) == ["pro_monthly"])
    }

    @Test("A kept intent goes to the first listener only")
    func earlyIntentIsDeliveredOnce() async throws {
        let relay = PurchaseIntentRelay()
        relay.deliver(intent("pro_monthly"))
        _ = await first(1, of: relay.stream())

        let second = relay.stream()
        relay.deliver(intent("pro_yearly"))

        #expect(await first(1, of: second) == ["pro_yearly"])
    }

    @Test("Live intents reach every listener, in order")
    func liveIntentsReachEveryListener() async {
        let relay = PurchaseIntentRelay()
        let a = relay.stream()
        let b = relay.stream()

        relay.deliver(intent("pro_monthly"))
        relay.deliver(intent("pro_yearly"))

        #expect(await first(2, of: a) == ["pro_monthly", "pro_yearly"])
        #expect(await first(2, of: b) == ["pro_monthly", "pro_yearly"])
    }

    @Test("Intents aren't kept while someone is listening")
    func liveIntentsAreNotKept() async {
        let relay = PurchaseIntentRelay()
        let listener = relay.stream()
        relay.deliver(intent("pro_monthly"))
        _ = await first(1, of: listener)

        let late = relay.stream()
        relay.deliver(intent("pro_yearly"))

        #expect(await first(1, of: late) == ["pro_yearly"])
    }
}
