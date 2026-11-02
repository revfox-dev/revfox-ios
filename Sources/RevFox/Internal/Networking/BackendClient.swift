//
//  BackendClient.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 17.05.2026.
//

import Foundation

protocol BackendClient: Sendable {
    func initialize(_ configuration: RevFoxConfiguration)
    func sendCustomerEvent(
        customerId: String,
        previousId: String?,
        environment: RevFoxEnvironment,
        attributes: [String: String]?
    ) async throws -> CustomerResponseBody
    func sendTransferEvent(customerId: String, jws: String) async throws
        -> TransferResponseBody
    func sendPurchaseEvent(
        customerId: String,
        jws: String,
        presentedPackageId: String?
    ) async throws -> PurchaseResponseBody
    func sendPackagesEvent(ids: [String]) async throws -> PackagesResponseBody
    func sendPromotionalOfferEvent(
        customerId: String,
        productId: String,
        offerId: String,
        appAccountToken: UUID?
    ) async throws -> PromotionalOfferResponseBody
}

final class SystemBackendClient: BackendClient, @unchecked Sendable {
    func initialize(_ configuration: RevFoxConfiguration) {
        configurationLock.withLock { configuration_ = configuration }
    }

    private var configuration: RevFoxConfiguration? {
        configurationLock.withLock { configuration_ }
    }

    func sendCustomerEvent(
        customerId: String,
        previousId: String?,
        environment: RevFoxEnvironment,
        attributes: [String: String]?
    ) async throws -> CustomerResponseBody {
        return try await post(
            body: CustomerEventBody(
                customerId: customerId,
                previousCustomerId: previousId,
                environment: environment.rawValue,
                country: nil,
                attributes: attributes
            )
        )
    }

    func sendTransferEvent(customerId: String, jws: String) async throws
        -> TransferResponseBody
    {
        return try await post(
            body: TransferEventBody(customerId: customerId, receipt: jws)
        )
    }

    func sendPurchaseEvent(
        customerId: String,
        jws: String,
        presentedPackageId: String?
    ) async throws -> PurchaseResponseBody {
        return try await post(
            body: PurchaseEventBody(
                customerId: customerId,
                receipt: jws,
                country: nil,
                presentedPackageId: presentedPackageId
            )
        )
    }

    func sendPackagesEvent(ids: [String]) async throws -> PackagesResponseBody {
        return try await post(body: PackagesEventBody(packages: ids))
    }

    func sendPromotionalOfferEvent(
        customerId: String,
        productId: String,
        offerId: String,
        appAccountToken: UUID?
    ) async throws -> PromotionalOfferResponseBody {
        return try await post(
            body: PromotionalOfferEventBody(
                customerId: customerId,
                productId: productId,
                offerId: offerId,
                appAccountToken: appAccountToken?.uuidString.lowercased()
            )
        )
    }

    private func post<RequestBody: Encodable, ResponseBody: Decodable>(
        body: RequestBody
    ) async throws -> ResponseBody {
        guard let configuration = configuration else {
            throw RevFoxError(
                code: "not_initialized",
                message: "BackendClient is not initialized"
            )
        }

        let url: URL
        if #available(iOS 16.0, macOS 13.0, *) {
            url = configuration.baseURL.appending(path: "sdk-events")
        } else {
            url = configuration.baseURL.appendingPathComponent("sdk-events")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "Bearer \(configuration.apiKey)",
            forHTTPHeaderField: "Authorization"
        )
        let bodyData = try Self.encoder.encode(body)
        request.httpBody = bodyData

        log.debug(
            """
            request method=\(request.httpMethod ?? "—") \
            url=\(url.absoluteString) \
            payload=\(String(decoding: bodyData, as: UTF8.self))
            """
        )

        // Every failure leaves here as a RevFoxError, as the public API
        // promises. One with no HTTP status reads as retryable to the
        // purchase paths, which is what an unreachable backend is.
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            throw RevFoxError.networkFailure(underlying: error)
        }

        guard let http = response as? HTTPURLResponse else {
            throw RevFoxError(
                code: "network_failure",
                message: "Invalid response"
            )
        }

        log.debug(
            """
            response status=\(http.statusCode) \
            url=\(url.absoluteString) \
            body=\(String(decoding: data, as: UTF8.self))
            """
        )

        switch http.statusCode {
        case 200..<300:
            do {
                return try Self.decoder.decode(ResponseBody.self, from: data)
            } catch {
                throw RevFoxError(
                    code: "invalid_response",
                    message:
                        "The RevFox backend sent a response the SDK could not read.",
                    userInfo: [
                        RevFoxError.httpStatusKey: "\(http.statusCode)",
                        "underlyingError": String(describing: error),
                    ]
                )
            }
        default:
            throw mapErrorResponse(status: http.statusCode, data: data)
        }
    }

    func mapErrorResponse(status: Int, data: Data) -> RevFoxError {
        // The status has to survive onto every error, decoded body or not: the
        // purchase flow decides whether to finish a transaction based on
        // whether the backend rejected it (4xx) or merely failed to answer
        // (5xx), and it can only tell those apart from this field.
        if let decoded = try? Self.decoder.decode(RevFoxError.self, from: data)
        {
            var userInfo = decoded.userInfo
            userInfo[RevFoxError.httpStatusKey] = "\(status)"
            return RevFoxError(
                code: decoded.code,
                message: decoded.message,
                userInfo: userInfo
            )
        }
        let body = String(data: data, encoding: .utf8) ?? ""
        return RevFoxError(
            code: "http_\(status)",
            message: body.isEmpty ? "HTTP \(status)" : body,
            userInfo: [RevFoxError.httpStatusKey: "\(status)"]
        )
    }

    init(session: URLSession = .shared) {
        self.session = session
    }

    private var configuration_: RevFoxConfiguration?
    private let configurationLock = NSLock()
    private let session: URLSession

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.keyEncodingStrategy = .convertToSnakeCase
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }()

}

private protocol EventBody: Encodable {
    var eventType: String { get }
}

protocol ResponseBody: Decodable {}

private struct CustomerEventBody: EventBody {
    let eventType = "CUSTOMER"
    let customerId: String
    let previousCustomerId: String?
    /// Scopes which entitlements come back. Omitting it returns production and
    /// sandbox together, which no build ever wants.
    let environment: String
    let country: String?
    let attributes: [String: String]?
}

/// `benefits` and `purchases` are omitted by the backend when the customer has
/// none, so both decode as optional and default to empty.
struct CustomerResponseBody: ResponseBody {
    let success: Bool
    let eventType: String
    let customerId: String
    let hadPurchases: Bool?
    let benefits: [String]?
    let purchases: [PurchaseStatusResponseBody]?
}

struct PurchaseStatusResponseBody: ResponseBody {
    let id: String
    let store: String
    let productId: String
    let environment: String?
    let benefits: [String]?
    let isActive: Bool
    let willRenew: Bool
    let inGracePeriod: Bool
    let ownership: RevFoxOwnershipKind
    let purchasedAtMs: Int64?
    let renewedAtMs: Int64?
    let expiresAtMs: Int64?
    let unsubscribedAtMs: Int64?
    let billingIssueDetectedAtMs: Int64?
}

struct PurchaseResponseBody: ResponseBody {
    let success: Bool
    let eventType: String
    let customerId: String
    let transaction: TransactionResponseBody
    let benefits: [String]?
    let purchases: [PurchaseStatusResponseBody]?
}

struct TransactionResponseBody: ResponseBody {
    let id: String
    let originalTransactionId: String
    let customerId: String
    let ownerId: String
    let accountId: String?
    let environment: String
    let store: String
    let productId: String
    let productDisplayName: String?
    let country: String?
    let purchasedAtMs: Int64
    let expiresAtMs: Int64?
    let price: Double?
    let priceInPurchasedCurrency: Double?
    let amountPaid: Double?
    let currency: String?
    let type: String
    let renewalNumber: Int?
    let commissionPercentage: Double?
    let taxPercentage: Double?
    let benefits: [String]?
}

struct TransferResponseBody: ResponseBody {
    let success: Bool
    let eventType: String
    let customerId: String
    let transfer: TransferRecordResponseBody
}

struct TransferRecordResponseBody: ResponseBody {
    let id: String
    let projectId: String
    let transferedFrom: String
    let transferedTo: String
    let date: Int64
}

struct PackagesResponseBody: ResponseBody {
    let success: Bool
    let eventType: String
    let packages: [PackageResponseBody]?
    /// Which benefits each store product grants. Optional because the backend
    /// does not send it yet — until it does, the benefit map is filled in from
    /// confirmed purchases alone. See `BenefitMapStore`.
    let benefitsByProduct: [String: [String]]?
}

struct PackageResponseBody: ResponseBody {
    let packageIdentifier: String
    let packageDisplayName: String?
    let storeIds: [String]?
}

private struct TransferEventBody: EventBody {
    let eventType = "TRANSFER"
    let customerId: String
    let store = "app_store"
    let receipt: String
}

private struct PurchaseEventBody: EventBody {
    let eventType = "PURCHASE"
    let customerId: String
    let store = "app_store"
    let receipt: String
    let country: String?
    /// The package the product was shown in. Left out when there is none.
    let presentedPackageId: String?
}

struct PromotionalOfferResponseBody: ResponseBody {
    let success: Bool
    let eventType: String
    let promotionalOffer: SignedPromotionalOfferBody?
}

struct SignedPromotionalOfferBody: ResponseBody {
    let offerId: String
    let keyId: String
    let nonce: String
    let timestamp: Int
    /// Base64 of the DER signature.
    let signature: String
}

private struct PromotionalOfferEventBody: EventBody {
    let eventType = "PROMOTIONAL_OFFER"
    let customerId: String
    let store = "app_store"
    let productId: String
    let offerId: String
    let appAccountToken: String?
}

private struct PackagesEventBody: EventBody {
    let eventType = "PACKAGES"
    let store = "app_store"
    let packages: [String]
}
