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
    /// Whether iOS shows StoreKit messages, such as price-increase consent or
    /// a billing problem, as soon as the app opens. Set `false` to hold them
    /// and show them with ``RevFox/showStoreMessages(types:in:)`` when the
    /// app is ready, for example after onboarding.
    public let showStoreMessagesAutomatically: Bool

    public init(
        apiKey: String,
        baseURL: URL,
        customerId: String? = nil,
        transactionFinisher: RevFoxTransactionFinisher = .automatic,
        allowInsecure: Bool = false,
        showStoreMessagesAutomatically: Bool = true
    ) {
        self.apiKey = apiKey
        self.baseURL = baseURL
        self.customerId = customerId
        self.transactionFinisher = transactionFinisher
        self.allowInsecure = allowInsecure
        self.showStoreMessagesAutomatically = showStoreMessagesAutomatically
    }

    private enum CodingKeys: String, CodingKey {
        case apiKey, baseURL, customerId, transactionFinisher, allowInsecure
        case showStoreMessagesAutomatically
    }

    // A configuration encoded before showStoreMessagesAutomatically existed
    // still decodes.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            apiKey: try container.decode(String.self, forKey: .apiKey),
            baseURL: try container.decode(URL.self, forKey: .baseURL),
            customerId: try container.decodeIfPresent(String.self, forKey: .customerId),
            transactionFinisher: try container.decode(
                RevFoxTransactionFinisher.self,
                forKey: .transactionFinisher
            ),
            allowInsecure: try container.decode(Bool.self, forKey: .allowInsecure),
            showStoreMessagesAutomatically: try container.decodeIfPresent(
                Bool.self,
                forKey: .showStoreMessagesAutomatically
            ) ?? true
        )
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
