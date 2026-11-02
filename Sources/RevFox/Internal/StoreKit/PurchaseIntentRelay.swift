//
//  PurchaseIntentRelay.swift
//  RevFox
//

import Foundation

/// Hands App Store purchase intents to the app. One can arrive at launch,
/// before the app listens, so intents nobody heard are kept for the first
/// listener, and given to it only, so the same purchase isn't started twice.
final class PurchaseIntentRelay: @unchecked Sendable {

    func stream() -> AsyncStream<RevFoxPurchaseIntent> {
        AsyncStream { continuation in
            let id = UUID()
            let waiting = lock.withLock { () -> [RevFoxPurchaseIntent] in
                continuations[id] = continuation
                defer { pending = [] }
                return pending
            }
            for intent in waiting {
                continuation.yield(intent)
            }
            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.lock.withLock { self.continuations[id] = nil }
            }
        }
    }

    func deliver(_ intent: RevFoxPurchaseIntent) {
        let listeners = lock.withLock { () -> [AsyncStream<RevFoxPurchaseIntent>.Continuation] in
            if continuations.isEmpty {
                pending.append(intent)
            }
            return Array(continuations.values)
        }
        for listener in listeners {
            listener.yield(intent)
        }
    }

    private var pending: [RevFoxPurchaseIntent] = []
    private var continuations: [UUID: AsyncStream<RevFoxPurchaseIntent>.Continuation] = [:]
    private let lock = NSLock()
}
