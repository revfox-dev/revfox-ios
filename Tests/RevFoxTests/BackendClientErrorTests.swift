//
//  BackendClientErrorTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// The public API promises every failure is a `RevFoxError`. These drive the
/// real client through stubbed transports to check that nothing from
/// `URLSession` or `JSONDecoder` leaks out raw.
@Suite("Backend client error mapping")
struct BackendClientErrorTests {

    @Test("An unreachable backend is a network_failure")
    func unreachable() async throws {
        let client = makeClient(protocol: UnreachableProtocol.self)

        let error = try await #require(throws: RevFoxError.self) {
            _ = try await client.sendPackagesEvent(ids: ["pro"])
        }

        #expect(error.code == "network_failure")
        #expect(error.httpStatus == nil)
        // No status, so the purchase paths keep the transaction and retry.
        #expect(!error.isPermanentRejection)
    }

    @Test("A success the SDK cannot read is an invalid_response")
    func unreadable() async throws {
        let client = makeClient(protocol: UnreadableProtocol.self)

        let error = try await #require(throws: RevFoxError.self) {
            _ = try await client.sendPackagesEvent(ids: ["pro"])
        }

        #expect(error.code == "invalid_response")
        #expect(error.httpStatus == 200)
        #expect(!error.isPermanentRejection)
    }

    private func makeClient(protocol stub: URLProtocol.Type) -> SystemBackendClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [stub]
        let client = SystemBackendClient(session: URLSession(configuration: configuration))
        client.initialize(
            RevFoxConfiguration(
                apiKey: "test",
                baseURL: URL(string: "https://revfox.test")!
            )
        )
        return client
    }
}

/// Fails every request the way an offline device does.
private final class UnreachableProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        client?.urlProtocol(self, didFailWithError: URLError(.cannotConnectToHost))
    }
}

/// Answers every request with a 200 whose body is not JSON.
private final class UnreadableProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        let response = HTTPURLResponse(
            url: request.url!,
            statusCode: 200,
            httpVersion: nil,
            headerFields: ["Content-Type": "text/html"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("<html>gateway</html>".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
