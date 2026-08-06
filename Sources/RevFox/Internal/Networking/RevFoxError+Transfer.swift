//
//  RevFoxError+Transfer.swift
//  RevFox
//

import Foundation

extension RevFoxError {

    /// The two answers a `TRANSFER` gives that are not failures.
    enum TransferRejection: Sendable, Hashable {
        /// The backend holds no transaction with this id, so there is nothing
        /// to move ownership of yet.
        case transactionNotFound
        /// The current customer already owns it.
        case alreadyOwned
    }

    /// Both outcomes arrive as plain-text 400 bodies, which `mapErrorResponse`
    /// cannot decode into a code — so the message text is the only signal
    /// available. The strings come from `errors.New` in the backend's
    /// `sqlstore.go`; `TransferRejectionTests` pins them.
    var transferRejection: TransferRejection? {
        guard httpStatus == 400 else { return nil }

        let text = message.lowercased()
        if text.contains("transaction not found") {
            return .transactionNotFound
        }
        if text.contains("already belongs to customer") {
            return .alreadyOwned
        }
        return nil
    }
}
