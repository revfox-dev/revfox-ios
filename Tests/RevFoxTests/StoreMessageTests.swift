//
//  StoreMessageTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// An app that holds StoreKit messages, so a price-increase sheet doesn't
/// cover its onboarding, still has to show every one of them later.
@Suite("Store messages")
struct StoreMessageTests {

    @Test("Held messages come back by type, oldest first, and only once")
    func messagesAreTakenByType() {
        let queue = StoreMessageQueue()
        queue.add("billing-1", type: .billingIssue)
        queue.add("price-1", type: .priceIncreaseConsent)
        queue.add("billing-2", type: .billingIssue)

        #expect(queue.take([.billingIssue]).compactMap { $0 as? String } == ["billing-1", "billing-2"])
        #expect(queue.take([.billingIssue]).isEmpty)
        #expect(queue.take(Set(RevFoxStoreMessageType.allCases)).compactMap { $0 as? String } == ["price-1"])
    }

    @Test("iOS shows store messages on its own unless the app asks to hold them")
    func automaticByDefault() {
        let configuration = RevFoxConfiguration(
            apiKey: "key",
            baseURL: URL(string: "https://example.invalid")!
        )

        #expect(configuration.showStoreMessagesAutomatically)
    }

    @Test("A configuration encoded before store messages existed still decodes")
    func olderConfigurationDecodes() throws {
        let json = """
            {"apiKey":"key","baseURL":"https://example.invalid","transactionFinisher":"AUTOMATIC","allowInsecure":false}
            """
        let configuration = try JSONDecoder().decode(RevFoxConfiguration.self, from: Data(json.utf8))

        #expect(configuration.apiKey == "key")
        #expect(configuration.showStoreMessagesAutomatically)
    }

    @Test("The store message setting survives encoding")
    func settingRoundTrips() throws {
        let configuration = RevFoxConfiguration(
            apiKey: "key",
            baseURL: URL(string: "https://example.invalid")!,
            customerId: "alice",
            showStoreMessagesAutomatically: false
        )

        let decoded = try JSONDecoder().decode(
            RevFoxConfiguration.self,
            from: JSONEncoder().encode(configuration)
        )

        #expect(decoded.showStoreMessagesAutomatically == false)
        #expect(decoded.customerId == "alice")
    }
}
