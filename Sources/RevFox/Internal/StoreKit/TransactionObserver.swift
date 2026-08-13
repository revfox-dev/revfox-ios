//
//  TransactionObserver.swift
//  RevFox
//

import Foundation

/// Watches the store for transactions that arrive without anyone calling
/// `purchase(_:)`, and replays the ones an earlier run could not report.
///
/// This is what makes Apple's unfinished-transaction list usable as a retry
/// queue. Renewals, Ask to Buy approvals, purchases made on another device and
/// refunds all surface here, as does anything left unfinished because the
/// backend was unreachable at the time.
actor TransactionObserver {

    /// Who a transaction belongs to right now, and whether this SDK is the one
    /// finishing transactions. Read per transaction rather than captured once,
    /// because identity can change while the observer is running.
    struct Context: Sendable {
        let customerId: String
        let isAnonymous: Bool
        let environment: RevFoxEnvironment
        let finishesTransactions: Bool
    }

    init(
        feed: TransactionFeeding,
        submitter: TransactionSubmitter,
        context: @escaping @Sendable () -> Context?,
        onCustomer: @escaping @Sendable (RevFoxCustomer) -> Void
    ) {
        self.feed = feed
        self.submitter = submitter
        self.context = context
        self.onCustomer = onCustomer
    }

    func start() {
        guard listener == nil else { return }

        listener = Task { [feed] in
            for await result in feed.updates {
                guard !Task.isCancelled else { break }
                await self.handle(result, source: "updates")
            }
        }
    }

    /// Reports everything Apple still considers unfinished.
    ///
    /// Skipped in observer mode: an unfinished transaction there is the host
    /// app's, deliberately held open until their own backend delivers whatever
    /// it grants. Reporting is harmless but reaching into that backlog is not
    /// this SDK's business.
    func drainUnfinished() async {
        guard let context = context(), context.finishesTransactions else { return }

        let pending = await feed.unfinished()
        guard !pending.isEmpty else { return }

        log.notice("replaying \(pending.count) unfinished transaction(s)")
        for result in pending {
            await handle(result, source: "unfinished")
        }
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handle(_ result: StoreTransactionResult, source: String) async {
        guard let context = context() else {
            // Not initialized, or identity not resolved yet. Apple will offer
            // the transaction again, so dropping it here loses nothing.
            return
        }

        switch result {
        case let .unverified(productId, transactionId, reason):
            // Apple's own signature check failed. Posting it would ask the
            // backend to trust something the device already knows is broken,
            // and finishing it would discard a purchase that may yet turn out
            // to be genuine, so it is left exactly as it is.
            log.error(
                """
                ignoring unverified transaction \(transactionId) for \
                \(productId) from \(source): \(reason)
                """
            )

        case let .verified(transaction):
            let outcome = await submitter.submit(
                transaction,
                customerId: context.customerId,
                isAnonymous: context.isAnonymous,
                finishesTransactions: context.finishesTransactions
            )

            switch outcome {
            case let .recorded(_, customer), let .unconfirmed(customer):
                onCustomer(customer)
            case .rejected, .deferred, .alreadyRecorded:
                break
            }
        }
    }

    private let feed: TransactionFeeding
    private let submitter: TransactionSubmitter
    private let context: @Sendable () -> Context?
    private let onCustomer: @Sendable (RevFoxCustomer) -> Void
    private var listener: Task<Void, Never>?
}
