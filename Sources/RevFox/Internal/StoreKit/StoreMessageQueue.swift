//
//  StoreMessageQueue.swift
//  RevFox
//

import Foundation

/// StoreKit messages held for the app to show. `Message` only exists from
/// iOS 16, so the queue keeps them type-erased.
final class StoreMessageQueue: @unchecked Sendable {

    func add(_ message: any Sendable, type: RevFoxStoreMessageType) {
        lock.withLock { messages.append((type, message)) }
    }

    /// Removes and returns the held messages of `types`, oldest first.
    func take(_ types: Set<RevFoxStoreMessageType>) -> [any Sendable] {
        lock.withLock {
            let taken = messages.filter { types.contains($0.type) }.map(\.message)
            messages.removeAll { types.contains($0.type) }
            return taken
        }
    }

    private var messages: [(type: RevFoxStoreMessageType, message: any Sendable)] = []
    private let lock = NSLock()
}
