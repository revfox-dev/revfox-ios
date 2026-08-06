//
//  RevFoxError+HTTP.swift
//  RevFox
//

import Foundation

extension RevFoxError {
    static let httpStatusKey = "httpStatus"

    /// The status the backend answered with, or `nil` when the request never
    /// got an answer at all.
    var httpStatus: Int? {
        userInfo[Self.httpStatusKey].flatMap(Int.init)
    }

    /// Codes that mean the payload itself will never be accepted, no matter
    /// how often it is sent.
    ///
    /// The backend does not emit these yet — see the note below — so today only
    /// a 422 reaches the same conclusion.
    static let permanentRejectionCodes: Set<String> = [
        "receipt_invalid",
        "receipt_malformed",
        "receipt_expired",
        "transaction_not_found",
        "store_mismatch",
        "product_not_configured",
    ]

    /// Whether this transaction is worth finishing, which is to say: throwing
    /// away.
    ///
    /// Finishing is irreversible. Apple stops redelivering a finished
    /// transaction, so anything the backend has not stored by then is gone —
    /// while the opposite mistake, refusing to finish something the backend
    /// will never accept, only costs one redelivery per launch and shows up in
    /// the log. The two errors are not remotely equal, so the bar for calling
    /// something permanent is deliberately high.
    ///
    /// A bare 4xx does not clear that bar. The RevFox backend currently answers
    /// `400 app store IAP credentials are required` when it has no App Store
    /// credentials configured — a server-side setup problem wearing a client
    /// error's status code. Treating every 4xx as final would destroy every
    /// purchase made against a half-configured install.
    ///
    /// So a rejection has to say so explicitly: either a `422`, or an error
    /// code from `permanentRejectionCodes`. Anything else is retried.
    var isPermanentRejection: Bool {
        guard let httpStatus, (400..<500).contains(httpStatus) else {
            return false
        }
        return httpStatus == 422 || Self.permanentRejectionCodes.contains(code)
    }

    /// The shape a failure takes when the backend never answered at all —
    /// no HTTP status, so `isPermanentRejection` is false and the caller
    /// retries.
    static func networkFailure(underlying: any Error) -> RevFoxError {
        RevFoxError(
            code: "network_failure",
            message: "Could not reach the RevFox backend.",
            userInfo: ["underlyingError": String(describing: underlying)]
        )
    }
}
