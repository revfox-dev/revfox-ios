//
//  StoreTransaction.swift
//  RevFox
//

import Foundation
import StoreKit

/// The parts of a `StoreKit.Transaction` this SDK acts on.
///
/// `StoreKit.Transaction` cannot be constructed outside the store, so every
/// decision that depends on one — post it, finish it, derive benefits from it —
/// would be untestable if taken against the concrete type. Everything below the
/// public surface works through this protocol instead.
protocol StoreTransactionRepresenting: Sendable {
    var id: UInt64 { get }
    var originalId: UInt64 { get }
    var productId: String { get }
    var purchasedAt: Date { get }
    var expiresAt: Date? { get }
    var revokedAt: Date? { get }
    var isUpgraded: Bool { get }
    var ownership: RevFoxOwnershipKind { get }
    /// The pricing phase the transaction paid for, labelled as the backend
    /// labels it: a free introductory offer is a trial.
    var periodType: RevFoxPeriodType { get }
    /// `PRODUCTION`, `SANDBOX` or `XCODE`, matching the backend's vocabulary.
    var environment: String { get }
    var appAccountToken: UUID? { get }
    /// The signed representation the backend verifies. This is the only field
    /// that leaves the device.
    var jws: String { get }
    func finish() async
}

/// A transaction as StoreKit handed it over, carrying whether the signature
/// checked out on-device.
enum StoreTransactionResult: Sendable {
    case verified(any StoreTransactionRepresenting)
    /// Apple's signature check failed here. The transaction is never posted and
    /// never finished — see `RevFox+Purchase.swift` for why.
    case unverified(productId: String, transactionId: UInt64, reason: String)

    var verified: (any StoreTransactionRepresenting)? {
        guard case let .verified(transaction) = self else { return nil }
        return transaction
    }
}

/// Where transactions come from. The real implementation is StoreKit; tests
/// supply their own so the recovery paths can be driven deterministically.
protocol TransactionFeeding: Sendable {
    /// Transactions that arrive outside a purchase call: renewals, Ask to Buy
    /// approvals, purchases made on another device, refunds.
    var updates: AsyncStream<StoreTransactionResult> { get }
    /// Everything Apple still considers unfinished. This is the retry queue.
    func unfinished() async -> [StoreTransactionResult]
    /// What the customer currently owns, per Apple.
    func currentEntitlements() async -> [StoreTransactionResult]
    /// The most recent transaction for a product on this Apple ID, including
    /// ones `currentEntitlements` leaves out: expired, revoked or upgraded.
    func latest(for productId: String) async -> StoreTransactionResult?
    /// Forces a refresh against the App Store. Shows an App Store credentials
    /// prompt, so it is only worth reaching for when there is nothing else to
    /// show the customer.
    func sync() async throws
}

// MARK: - StoreKit-backed implementation

struct SystemStoreTransaction: StoreTransactionRepresenting {
    let underlying: StoreKit.Transaction
    let jws: String

    var id: UInt64 { underlying.id }
    var originalId: UInt64 { underlying.originalID }
    var productId: String { underlying.productID }
    var purchasedAt: Date { underlying.purchaseDate }
    var expiresAt: Date? { underlying.expirationDate }
    var revokedAt: Date? { underlying.revocationDate }
    var isUpgraded: Bool { underlying.isUpgraded }

    var ownership: RevFoxOwnershipKind {
        switch underlying.ownershipType {
        case .familyShared: .familyShared
        default: .purchased
        }
    }

    var periodType: RevFoxPeriodType {
        if #available(iOS 17.2, macOS 14.2, *) {
            guard let offer = underlying.offer else { return .normal }
            switch offer.type {
            case .introductory: return offer.paymentMode == .freeTrial ? .trial : .intro
            default: return .promotional
            }
        }
        switch underlying.offerType {
        case .none: return .normal
        case .introductory?: return underlying.price == 0 ? .trial : .intro
        default: return .promotional
        }
    }

    var environment: String {
        if #available(iOS 16.0, macOS 13.0, *) {
            return underlying.environment.rawValue.uppercased()
        }
        // iOS 15 only has the string form, deprecated since but with the same values.
        return underlying.environmentStringRepresentation.uppercased()
    }

    var appAccountToken: UUID? { underlying.appAccountToken }

    func finish() async {
        await underlying.finish()
    }
}

struct SystemTransactionFeed: TransactionFeeding {
    var updates: AsyncStream<StoreTransactionResult> {
        AsyncStream { continuation in
            let task = Task {
                for await result in StoreKit.Transaction.updates {
                    continuation.yield(result.toStoreTransactionResult())
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func unfinished() async -> [StoreTransactionResult] {
        await collect(StoreKit.Transaction.unfinished)
    }

    func currentEntitlements() async -> [StoreTransactionResult] {
        await collect(StoreKit.Transaction.currentEntitlements)
    }

    func latest(for productId: String) async -> StoreTransactionResult? {
        await StoreKit.Transaction.latest(for: productId)?.toStoreTransactionResult()
    }

    func sync() async throws {
        try await AppStore.sync()
    }

    private func collect<S: AsyncSequence & Sendable>(
        _ sequence: S
    ) async -> [StoreTransactionResult]
    where S.Element == VerificationResult<StoreKit.Transaction> {
        var results: [StoreTransactionResult] = []
        // `Transaction.unfinished` and friends can throw on some OS versions;
        // a partial list beats no list, so stop at the first failure.
        do {
            for try await result in sequence {
                results.append(result.toStoreTransactionResult())
            }
        } catch {
            log.error(
                "failed while reading store transactions: \(String(describing: error))"
            )
        }
        return results
    }
}

extension VerificationResult<StoreKit.Transaction> {
    func toStoreTransactionResult() -> StoreTransactionResult {
        switch self {
        case let .verified(transaction):
            return .verified(
                SystemStoreTransaction(
                    underlying: transaction,
                    jws: jwsRepresentation
                )
            )
        case let .unverified(transaction, error):
            return .unverified(
                productId: transaction.productID,
                transactionId: transaction.id,
                reason: String(describing: error)
            )
        }
    }
}
