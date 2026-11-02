//
//  RevFoxRefundRequestStatus.swift
//  RevFox
//

import Foundation

/// What the customer did on the refund request sheet.
public enum RevFoxRefundRequestStatus: String, Sendable, Codable {
    /// The request was sent to Apple, which decides the refund.
    case success = "SUCCESS"
    case userCancelled = "USER_CANCELLED"
}
