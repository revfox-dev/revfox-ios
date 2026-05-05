//
//  RevFoxConfiguration.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

public struct RevFoxConfiguration: Sendable, Codable {
    public let apiKey: String
    public let baseURL: URL
    public let customerId: String?
    public let transactionFinisher: RevFoxTransactionFinisher
    public let allowInsecure: Bool

    public init(
        apiKey: String,
        baseURL: URL,
        customerId: String? = nil,
        transactionFinisher: RevFoxTransactionFinisher = .automatic,
        allowInsecure: Bool = false
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.customerId = customerId
        self.transactionFinisher = transactionFinisher
        self.allowInsecure = allowInsecure
    }

    internal func validate() throws {
        if apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
            .isEmpty
        {
            throw RevFoxError(
                code: "invalid_api_key",
                message: "API key must not be empty."
            )
        }

        switch baseURL.scheme {
        case "https":
            break  // OK
        case "http":
            guard allowInsecure else {
                throw RevFoxError(
                    code: "insecure_url",
                    message:
                        "http baseURL requires allowInsecure: true (use only for local dev)."
                )
            }
        case nil:
            throw RevFoxError(
                code: "invalid_base_url",
                message: "baseURL must have a scheme (https or http)."
            )
        default:
            throw RevFoxError(
                code: "invalid_base_url",
                message:
                    "baseURL scheme must be https (or http with allowInsecure)."
            )
        }

        let host = baseURL.host
        guard host != nil else {
            throw RevFoxError(
                code: "invalid_base_url",
                message: "baseURL must have a host."
            )
        }

        if let customerId = customerId,
            customerId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        {
            throw RevFoxError(
                code: "invalid_customer_id",
                message: "customerId must not be empty or whitespace."
            )
        }

    }

}
