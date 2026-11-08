//
//  PurchaseRestorer.swift
//  RevFox
//

import Foundation

/// Answers "I already paid for this" by asking Apple what the customer owns and
/// attaching each of those purchases to the customer this install runs as.
///
/// Unlike the purchase flow, this has no safety net. `currentEntitlements`
/// returns transactions Apple has already finished, so nothing is redelivered
/// and no later launch quietly catches up — which is why a restore that
/// achieved nothing is reported as a failure rather than swallowed.
actor PurchaseRestorer {

    init(
        feed: TransactionFeeding,
        linker: TransactionLinker,
        backendClient: BackendClient,
        ledger: TransactionLedgering,
        context: @escaping @Sendable () -> TransactionObserver.Context?
    ) {
        self.feed = feed
        self.linker = linker
        self.backendClient = backendClient
        self.ledger = ledger
        self.context = context
    }

    struct CarryOverResult: Sendable, Equatable {
        let linked: Int
        /// `false` when something should be tried again on a later sync.
        let isComplete: Bool
    }

    func restore() async throws -> RevFoxCustomer {
        guard let context = context() else {
            throw RevFoxError(
                code: "not_initialized",
                message: "Call RevFox.shared.initialize(_:) first."
            )
        }

        let result = await link(restorable(await entitlements()), context)

        if result.linked == 0, let lastFailure = result.lastFailure {
            throw lastFailure
        }

        return try await readCustomerBack(context)
    }

    /// Moves what an anonymous session bought onto the customer it signed in
    /// as.
    ///
    /// Only purchases that provably belong to `previousId` move: the ones
    /// bought with it as their app account token, and the ones this install
    /// reported for it. The Apple ID may also hold purchases of somebody else
    /// who signed in on this device, and those stay theirs.
    func carryOver(
        from previousId: String,
        context: TransactionObserver.Context
    ) async -> CarryOverResult {
        let token = UUID(uuidString: previousId)
        let owned = restorable(verified(await feed.currentEntitlements()))
            .filter { transaction in
                (token != nil && transaction.appAccountToken == token)
                    || ledger.entry(for: transaction.id)?.customerId == previousId
            }
        guard !owned.isEmpty else {
            return CarryOverResult(linked: 0, isComplete: true)
        }

        log.info(
            "carrying \(owned.count) purchase(s) over from \(previousId) to \(context.customerId)"
        )
        let result = await link(owned, context)
        return CarryOverResult(
            linked: result.linked,
            isComplete: !result.hasDeferred
        )
    }

    private struct LinkResult {
        var linked = 0
        var lastFailure: RevFoxError?
        var hasDeferred = false
    }

    private func link(
        _ transactions: [any StoreTransactionRepresenting],
        _ context: TransactionObserver.Context
    ) async -> LinkResult {
        var result = LinkResult()

        for transaction in transactions {
            let outcome = await linker.link(
                transaction,
                customerId: context.customerId,
                isAnonymous: context.isAnonymous
            )

            switch outcome {
            case .linked:
                result.linked += 1
            case let .rejected(error):
                result.lastFailure = error
                logFailure(transaction, error)
            case let .deferred(error):
                result.lastFailure = error
                result.hasDeferred = true
                logFailure(transaction, error)
            }
        }

        return result
    }

    private func logFailure(
        _ transaction: any StoreTransactionRepresenting,
        _ error: RevFoxError
    ) {
        log.error(
            """
            could not link transaction \(transaction.id): \
            \(error.code) \(error.message)
            """
        )
    }

    /// Apple's list, with a refresh as a second attempt when it is empty.
    private func entitlements() async -> [any StoreTransactionRepresenting] {
        let first = verified(await feed.currentEntitlements())
        guard first.isEmpty else { return first }

        do {
            try await feed.sync()
        } catch {
            // Usually the customer dismissing the App Store prompt. They asked
            // to restore, not to sign in, so this is not a failure — there is
            // simply nothing more to find.
            log.info(
                "store refresh did not complete: \(String(describing: error))"
            )
            return []
        }

        return verified(await feed.currentEntitlements())
    }

    /// A purchase shared through Family Sharing has more than one legitimate
    /// holder, but the backend records exactly one owner per transaction and a
    /// `TRANSFER` moves the whole renewal chain. Restoring one here would take
    /// the subscription off the person who actually bought it, and their only
    /// recovery would be to yank it back. Left alone until the backend can
    /// model a shared entitlement.
    private func restorable(
        _ transactions: [any StoreTransactionRepresenting]
    ) -> [any StoreTransactionRepresenting] {
        transactions.filter { transaction in
            guard transaction.ownership == .familyShared else { return true }
            log.info(
                """
                not restoring family-shared transaction \(transaction.id) for \
                \(transaction.productId)
                """
            )
            return false
        }
    }

    private func verified(
        _ results: [StoreTransactionResult]
    ) -> [any StoreTransactionRepresenting] {
        results.compactMap { result in
            switch result {
            case let .verified(transaction):
                return transaction
            case let .unverified(productId, transactionId, reason):
                // The device already knows this signature is broken, so asking
                // the backend to trust it would be asking for trouble.
                log.error(
                    """
                    ignoring unverified transaction \(transactionId) for \
                    \(productId): \(reason)
                    """
                )
                return nil
            }
        }
    }

    /// `TRANSFER` answers with a transfer record and nothing else, so the
    /// benefits it produced have to be asked for separately.
    private func readCustomerBack(
        _ context: TransactionObserver.Context
    ) async throws -> RevFoxCustomer {
        let response = try await backendClient.sendCustomerEvent(
            customerId: context.customerId,
            environment: context.environment,
            attributes: nil
        )
        return response.toPublic(isAnonymous: context.isAnonymous)
    }

    private let feed: TransactionFeeding
    private let linker: TransactionLinker
    private let backendClient: BackendClient
    private let ledger: TransactionLedgering
    private let context: @Sendable () -> TransactionObserver.Context?
}
