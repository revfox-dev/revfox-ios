//
//  TransactionLinker.swift
//  RevFox
//

import Foundation

/// Attaches a purchase Apple says the customer owns to the customer this
/// install is running as.
///
/// The backend links a purchase to a customer one of two ways: by aliasing a
/// previous customer id on a `CUSTOMER` event, or — when there is no previous
/// id to alias, which is exactly the case after a reinstall or on a new
/// device — by the receipt itself, through `TRANSFER`. This is the second way.
///
/// A `TRANSFER` needs something to transfer. When the backend has never seen
/// the transaction there is nothing to move, so the purchase is reported as new
/// instead.
actor TransactionLinker {

    enum Outcome: Sendable {
        /// The purchase is attached to this customer, one way or another.
        case linked
        /// The backend refused it and will keep refusing it.
        case rejected(RevFoxError)
        /// The backend could not be reached or did not answer.
        case deferred(RevFoxError)
    }

    init(backendClient: BackendClient, submitter: TransactionSubmitter) {
        self.backendClient = backendClient
        self.submitter = submitter
    }

    func link(
        _ transaction: any StoreTransactionRepresenting,
        customerId: String,
        isAnonymous: Bool
    ) async -> Outcome {
        do {
            _ = try await backendClient.sendTransferEvent(
                customerId: customerId,
                jws: transaction.jws
            )
            return .linked
        } catch let error as RevFoxError {
            switch error.transferRejection {
            case .alreadyOwned:
                return .linked

            case .transactionNotFound:
                return await report(
                    transaction,
                    customerId: customerId,
                    isAnonymous: isAnonymous
                )

            case nil:
                return error.isPermanentRejection
                    ? .rejected(error)
                    : .deferred(error)
            }
        } catch {
            return .deferred(.networkFailure(underlying: error))
        }
    }

    private func report(
        _ transaction: any StoreTransactionRepresenting,
        customerId: String,
        isAnonymous: Bool
    ) async -> Outcome {
        let outcome = await submitter.submit(
            transaction,
            customerId: customerId,
            isAnonymous: isAnonymous,
            // Never finishes, in either mode — restore does not own any
            // transaction's lifecycle, so the caller's mode must not reach
            // this call.
            finishesTransactions: false,
            // The backend has just answered that this transaction does not
            // exist, which outranks a local ledger claiming it was synced. The
            // ledger is wiped on an api key change but not on a base url one,
            // so pointing a build at another backend leaves exactly that lie
            // behind — and honouring it would skip the only event that
            // records the purchase.
            ignoringLedger: true
        )

        switch outcome {
        case .recorded, .unconfirmed, .alreadyRecorded:
            return .linked
        case let .rejected(error):
            return .rejected(error)
        case let .deferred(error):
            return .deferred(error)
        }
    }

    private let backendClient: BackendClient
    private let submitter: TransactionSubmitter
}
