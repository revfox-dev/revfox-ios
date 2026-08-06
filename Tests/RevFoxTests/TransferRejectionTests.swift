//
//  TransferRejectionTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// The backend reports these two outcomes as prose, so this classification is
/// only as stable as the wording. Every string below is copied from
/// `errors.New` calls in the backend's `sqlstore.go`; if one of these tests
/// starts failing, the backend changed its wording and restore is broken.
@Suite("Transfer rejection classification")
struct TransferRejectionTests {

    @Test("A transaction the backend has never seen is recognised")
    func unknownTransaction() {
        let error = RevFoxError.badRequest("transaction not found")
        #expect(error.transferRejection == .transactionNotFound)
    }

    @Test("A transaction we already own is recognised")
    func alreadyOwned() {
        let error = RevFoxError.badRequest(
            "transaction already belongs to customer"
        )
        #expect(error.transferRejection == .alreadyOwned)
    }

    @Test("Wording is matched without regard to case")
    func caseInsensitive() {
        #expect(
            RevFoxError.badRequest("Transaction Not Found").transferRejection
                == .transactionNotFound
        )
    }

    @Test("Any other 400 is not a transfer rejection")
    func otherBadRequest() {
        #expect(
            RevFoxError.badRequest("receipt is required").transferRejection
                == nil
        )
    }

    @Test("The same wording on a 5xx is not a transfer rejection")
    func serverError() {
        let error = RevFoxError(
            code: "http_500",
            message: "transaction not found",
            userInfo: [RevFoxError.httpStatusKey: "500"]
        )
        #expect(error.transferRejection == nil)
    }

    @Test("An error with no response at all is not a transfer rejection")
    func offline() {
        #expect(RevFoxError.offline.transferRejection == nil)
    }
}
