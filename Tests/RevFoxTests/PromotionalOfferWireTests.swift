//
//  PromotionalOfferWireTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// The request and response names are shared with the Go backend. These
/// pin them, so a rename on either side fails here.
@Suite("Promotional offer wire format")
struct PromotionalOfferWireTests {

    @Test("The request carries the backend's field names and a lowercase token")
    func requestShape() async throws {
        let client = makeClient()
        let token = try #require(UUID(uuidString: "6D92078A-8246-4BA4-AE5B-76104861E7DC"))

        let response = try await client.sendPromotionalOfferEvent(
            customerId: "alice",
            productId: "pro_monthly",
            offerId: "come_back",
            appAccountToken: token
        )

        let sent = try #require(SigningProtocol.lastBody)
        #expect(sent["event_type"] as? String == "PROMOTIONAL_OFFER")
        #expect(sent["store"] as? String == "app_store")
        #expect(sent["customer_id"] as? String == "alice")
        #expect(sent["product_id"] as? String == "pro_monthly")
        #expect(sent["offer_id"] as? String == "come_back")
        #expect(sent["app_account_token"] as? String == "6d92078a-8246-4ba4-ae5b-76104861e7dc")

        let offer = try #require(response.promotionalOffer)
        #expect(offer.offerId == "come_back")
        #expect(offer.keyId == "2X9R4HXF34")
        #expect(offer.nonce == "a1b2c3d4-0000-4000-8000-000000000000")
        #expect(offer.timestamp == 1_767_225_600_000)
        #expect(offer.signature == "c2lnbmF0dXJl")
    }

    private func makeClient() -> SystemBackendClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [SigningProtocol.self]
        let client = SystemBackendClient(session: URLSession(configuration: configuration))
        client.initialize(
            RevFoxConfiguration(apiKey: "test", baseURL: URL(string: "https://revfox.test")!)
        )
        return client
    }
}

/// Records the request body and answers with the backend's documented response.
private final class SigningProtocol: URLProtocol {
    nonisolated(unsafe) static var lastBody: [String: Any]?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.lastBody = (try? JSONSerialization.jsonObject(with: body(of: request))) as? [String: Any]
        let json = """
            {"success":true,"event_type":"PROMOTIONAL_OFFER","customer_id":"alice",
             "promotional_offer":{"product_id":"pro_monthly","offer_id":"come_back",
             "key_id":"2X9R4HXF34","nonce":"a1b2c3d4-0000-4000-8000-000000000000",
             "timestamp":1767225600000,"signature":"c2lnbmF0dXJl",
             "app_account_token":"6d92078a-8246-4ba4-ae5b-76104861e7dc"}}
            """
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(json.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    private func body(of request: URLRequest) -> Data {
        if let data = request.httpBody { return data }
        guard let stream = request.httpBodyStream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
