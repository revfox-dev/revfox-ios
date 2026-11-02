//
//  RevFox+AppTransaction.swift
//  RevFox
//

import Foundation
import StoreKit

extension RevFox {

    /// When and in which version this Apple ID first got the app, from
    /// Apple's signed app transaction. iOS 16 and later.
    ///
    /// Only call it when you need it: the first read can show an App Store
    /// sign-in, which is why RevFox never reads it on its own. A signature
    /// that doesn't verify is refreshed from the App Store once.
    ///
    /// - Throws: ``RevFoxError`` with `app_transaction_unavailable` before
    ///   iOS 16 or when the App Store can't be reached, or
    ///   `transaction_unverified` when Apple's signature doesn't verify.
    public func appTransaction() async throws -> RevFoxAppTransaction {
        try ensureInitialized()
        return try await appTransactionSource()
    }
}

/// Reads `AppTransaction.shared`, refreshing it once when it doesn't verify.
@Sendable
func systemAppTransaction() async throws -> RevFoxAppTransaction {
    guard #available(iOS 16.0, macOS 13.0, *) else {
        throw RevFoxError(
            code: "app_transaction_unavailable",
            message: "The app transaction needs iOS 16 or later."
        )
    }
    do {
        if case let .verified(transaction) = try await AppTransaction.shared {
            return RevFoxAppTransaction(transaction)
        }
        if case let .verified(transaction) = try await AppTransaction.refresh() {
            return RevFoxAppTransaction(transaction)
        }
    } catch {
        throw RevFoxError(
            code: "app_transaction_unavailable",
            message: "Could not load the app transaction from the App Store.",
            userInfo: ["underlyingError": String(describing: error)]
        )
    }
    throw RevFoxError(
        code: "transaction_unverified",
        message: "Apple's signature on the app transaction did not verify."
    )
}

@available(iOS 16.0, macOS 13.0, *)
extension RevFoxAppTransaction {
    init(_ transaction: AppTransaction) {
        self.init(
            originalAppVersion: transaction.originalAppVersion,
            originalPurchaseDate: transaction.originalPurchaseDate,
            appVersion: transaction.appVersion,
            environment: RevFoxEnvironment(storeKit: transaction.environment.rawValue)
        )
    }
}
