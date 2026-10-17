//
//  TransactionSubmitter.swift
//  RevFox
//

import Foundation

/// Posts verified store transactions to the backend and decides, from the
/// answer, whether Apple may be told the transaction is done with.
///
/// Finishing is the irreversible step. Once `finish()` is called Apple stops
/// redelivering the transaction, so anything the backend has not durably
/// recorded by then is lost for good. Every branch below exists to keep that
/// from happening while still guaranteeing a transaction cannot replay forever.
actor TransactionSubmitter {

    enum Outcome: Sendable {
        /// Backend accepted and echoed the transaction back.
        case recorded(RevFoxTransaction, RevFoxCustomer)
        /// Backend accepted but did not confirm this specific transaction, so
        /// it stays unfinished and will be offered again next launch.
        case unconfirmed(RevFoxCustomer)
        /// Backend refused the payload. Finished, because retrying cannot help.
        case rejected(RevFoxError)
        /// Backend could not be reached, or failed. Left unfinished on purpose.
        case deferred(RevFoxError)
        /// Already confirmed on an earlier run; nothing was sent.
        case alreadyRecorded
    }

    init(
        backendClient: BackendClient,
        ledger: TransactionLedgering,
        benefitMap: BenefitMapStoring
    ) {
        self.backendClient = backendClient
        self.ledger = ledger
        self.benefitMap = benefitMap
    }

    /// Remembers the package of a purchase StoreKit left pending (Ask to Buy,
    /// a payment the customer still has to confirm). Its transaction arrives
    /// later through `Transaction.updates`, and is reported with the package
    /// when it does, while the app keeps running.
    func notePendingPurchase(productId: String, packageId: String?) {
        pendingPackages[productId] = packageId
    }

    /// - Parameter presentedPackageId: The package the app showed the product
    ///   in, for a purchase made through ``RevFox/purchase(_:offer:appAccountToken:)``.
    func submit(
        _ transaction: any StoreTransactionRepresenting,
        customerId: String,
        isAnonymous: Bool,
        finishesTransactions: Bool,
        ignoringLedger: Bool = false,
        presentedPackageId: String? = nil
    ) async -> Outcome {
        if !ignoringLedger,
            let entry = ledger.entry(for: transaction.id),
            entry.isSynced,
            entry.customerId == customerId
        {
            // Apple keeps offering transactions we already reported when a
            // previous run confirmed them but could not finish them.
            await finishIfAllowed(transaction, finishesTransactions)
            return .alreadyRecorded
        }

        // A retry on a later launch finds the package in the ledger, and a
        // pending purchase that went through in the one it was noted for.
        var packageId = presentedPackageId ?? ledger.entry(for: transaction.id)?.packageId
        if packageId == nil, transaction.id == transaction.originalId {
            packageId = pendingPackages.removeValue(forKey: transaction.productId)
        }

        ledger.markPending(
            transactionId: transaction.id,
            customerId: customerId,
            packageId: packageId
        )

        let response: PurchaseResponseBody
        do {
            response = try await backendClient.sendPurchaseEvent(
                customerId: customerId,
                jws: transaction.jws,
                presentedPackageId: packageId
            )
        } catch let error as RevFoxError {
            return await handle(
                failure: error,
                for: transaction,
                finishesTransactions: finishesTransactions
            )
        } catch {
            return .deferred(.networkFailure(underlying: error))
        }

        learnBenefits(from: response)

        let customer = RevFoxCustomer(
            id: response.customerId,
            isAnonymous: isAnonymous,
            benefits: response.benefits ?? [],
            purchases: (response.purchases ?? []).map { $0.toPublic() }
        )

        guard confirms(response, transaction) else {
            // A success that does not mention the transaction we just sent is
            // not evidence it was stored. Leaving it unfinished costs one
            // redelivery; finishing it could cost the customer their purchase.
            log.error(
                """
                backend accepted transaction \(transaction.id) but echoed \
                \(response.transaction.id) — leaving it unfinished
                """
            )
            return .unconfirmed(customer)
        }

        ledger.markSynced(transactionId: transaction.id)
        await finishIfAllowed(transaction, finishesTransactions)

        return .recorded(
            response.transaction.toPublic(jws: transaction.jws),
            customer
        )
    }

    private func handle(
        failure error: RevFoxError,
        for transaction: any StoreTransactionRepresenting,
        finishesTransactions: Bool
    ) async -> Outcome {
        guard error.isPermanentRejection else {
            // 5xx, timeout, airplane mode, or a 4xx that did not identify
            // itself as final. Apple still holds the transaction, so a later
            // launch gets another chance at it.
            log.error(
                """
                transaction \(transaction.id) could not be reported \
                (\(error.code)); will retry on a later launch
                """
            )
            return .deferred(error)
        }

        // The backend looked at this payload and refused it. Redelivering it
        // every launch forever helps nobody, so let Apple close it out.
        log.error(
            """
            backend rejected transaction \(transaction.id) (\(error.code): \
            \(error.message)); finishing so it stops replaying
            """
        )
        ledger.forget(transactionId: transaction.id)
        await finishIfAllowed(transaction, finishesTransactions)
        return .rejected(error)
    }

    /// Did the backend confirm *this* transaction?
    ///
    /// The response echoes the stored transaction. App Store ids are numeric
    /// and arrive as strings, and a renewal chain is identified by its original
    /// id, so either field matching either of ours counts as confirmation.
    private func confirms(
        _ response: PurchaseResponseBody,
        _ transaction: any StoreTransactionRepresenting
    ) -> Bool {
        let echoed: Set<String> = [
            response.transaction.id,
            response.transaction.originalTransactionId,
        ]
        let ours: Set<String> = [
            String(transaction.id),
            String(transaction.originalId),
        ]
        return !echoed.intersection(ours).isEmpty
    }

    /// Every confirmed purchase teaches the device what a product unlocks, so
    /// the same purchase made later without a backend can still be described.
    private func learnBenefits(from response: PurchaseResponseBody) {
        var learned: [String: [String]] = [:]

        if let benefits = response.transaction.benefits {
            learned[response.transaction.productId] = benefits
        }
        for purchase in response.purchases ?? [] {
            guard let benefits = purchase.benefits else { continue }
            learned[purchase.productId] = benefits
        }

        benefitMap.merge(learned)
    }

    private func finishIfAllowed(
        _ transaction: any StoreTransactionRepresenting,
        _ finishesTransactions: Bool
    ) async {
        // Observer mode: the host app owns finishing. Finishing here could cut
        // short a grant their own server has not delivered yet.
        guard finishesTransactions else { return }
        await transaction.finish()
    }

    private let backendClient: BackendClient
    private let ledger: TransactionLedgering
    private let benefitMap: BenefitMapStoring
    private var pendingPackages: [String: String] = [:]
}
