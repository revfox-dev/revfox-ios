//
//  RevFoxAppTransaction.swift
//  RevFox
//

import Foundation

/// Apple's signed record of this Apple ID getting the app.
public struct RevFoxAppTransaction: Sendable, Codable, Hashable {
    /// The `CFBundleVersion` the customer first downloaded. Apps that moved
    /// from paid to subscriptions compare it to keep paying customers' access.
    /// In the sandbox it is always `"1.0"`.
    public let originalAppVersion: String
    public let originalPurchaseDate: Date
    /// The `CFBundleVersion` installed now.
    public let appVersion: String
    public let environment: RevFoxEnvironment

    public init(
        originalAppVersion: String,
        originalPurchaseDate: Date,
        appVersion: String,
        environment: RevFoxEnvironment
    ) {
        self.originalAppVersion = originalAppVersion
        self.originalPurchaseDate = originalPurchaseDate
        self.appVersion = appVersion
        self.environment = environment
    }
}
