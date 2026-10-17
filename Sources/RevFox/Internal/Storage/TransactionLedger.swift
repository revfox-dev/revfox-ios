//
//  TransactionLedger.swift
//  RevFox
//

import Foundation

/// Remembers which store transactions the backend has already accepted.
///
/// Apple redelivers every unfinished transaction on each launch, which is what
/// makes it a durable retry queue. The cost of that guarantee is duplicates: a
/// transaction we posted successfully but could not finish comes back anyway.
/// This ledger is the dedupe side of that trade — it holds no payload, only the
/// customer a transaction was posted for and whether the backend confirmed it.
protocol TransactionLedgering: Sendable {
    func entry(for transactionId: UInt64) -> TransactionLedgerEntry?
    func markPending(
        transactionId: UInt64,
        customerId: String,
        packageId: String?
    )
    func markSynced(transactionId: UInt64)
    func forget(transactionId: UInt64)
    func clear()
}

extension TransactionLedgering {
    func markPending(transactionId: UInt64, customerId: String) {
        markPending(
            transactionId: transactionId,
            customerId: customerId,
            packageId: nil
        )
    }
}

struct TransactionLedgerEntry: Codable, Sendable, Hashable {
    /// Who owned the purchase when it was first seen. A transaction posted
    /// while anonymous must not be replayed under a later identity.
    let customerId: String
    var isSynced: Bool
    /// The package the product was bought from, so a post retried on a later
    /// launch still reports it.
    var packageId: String? = nil
}

final class PreferencesTransactionLedger: TransactionLedgering, @unchecked Sendable {

    init(preferences: PreferencesStoring) {
        self.preferences = preferences
        entries = Self.load(from: preferences)
    }

    func entry(for transactionId: UInt64) -> TransactionLedgerEntry? {
        lock.withLock { entries[String(transactionId)] }
    }

    func markPending(
        transactionId: UInt64,
        customerId: String,
        packageId: String?
    ) {
        mutate { entries in
            let key = String(transactionId)
            // A transaction already confirmed for this customer stays confirmed;
            // re-posting it would be harmless but pointless.
            if var existing = entries[key], existing.customerId == customerId {
                if existing.packageId == nil, let packageId {
                    existing.packageId = packageId
                    entries[key] = existing
                }
                return
            }
            entries[key] = TransactionLedgerEntry(
                customerId: customerId,
                isSynced: false,
                packageId: packageId
            )
        }
    }

    func markSynced(transactionId: UInt64) {
        mutate { entries in
            let key = String(transactionId)
            guard var entry = entries[key] else { return }
            entry.isSynced = true
            entries[key] = entry
        }
    }

    func forget(transactionId: UInt64) {
        mutate { $0.removeValue(forKey: String(transactionId)) }
    }

    func clear() {
        lock.withLock {
            entries = [:]
            preferences.delete(key: PreferencesKey.transactionLedger)
        }
    }

    private func mutate(
        _ body: (inout [String: TransactionLedgerEntry]) -> Void
    ) {
        lock.withLock {
            var copy = entries
            body(&copy)
            guard copy != entries else { return }
            entries = copy
            persist(copy)
        }
    }

    /// Called with `lock` held.
    private func persist(_ entries: [String: TransactionLedgerEntry]) {
        guard let data = try? Self.encoder.encode(entries),
            let json = String(data: data, encoding: .utf8)
        else { return }
        preferences.write(key: PreferencesKey.transactionLedger, value: json)
    }

    private static func load(
        from preferences: PreferencesStoring
    ) -> [String: TransactionLedgerEntry] {
        guard
            let json = preferences.read(key: PreferencesKey.transactionLedger),
            let data = json.data(using: .utf8),
            let decoded = try? decoder.decode(
                [String: TransactionLedgerEntry].self,
                from: data
            )
        else { return [:] }
        return decoded
    }

    private let preferences: PreferencesStoring
    private var entries: [String: TransactionLedgerEntry]
    private let lock = NSLock()

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()
}
