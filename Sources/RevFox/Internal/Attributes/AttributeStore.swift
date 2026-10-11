//
//  AttributeStore.swift
//  RevFox
//

import Foundation

protocol AttributeStoring: Sendable {
    /// Records a value the app set. Takes effect on the next customer sync.
    func set(_ value: String, for key: String, customerId: String?)

    /// Everything that differs from what the backend last accepted for
    /// `customerId`, given what the SDK collected itself. `previousId` is the
    /// anonymous customer being merged in, whose app-set values carry over.
    func pending(
        collected: [String: String],
        customerId: String,
        previousId: String?
    ) -> [String: String]

    /// The backend accepted `attributes` for `customerId`.
    func markSynced(_ attributes: [String: String], customerId: String)

    /// The install is now running as `customerId`. App-set values that belong
    /// to anybody else are dropped, so they cannot follow a sign-out or a
    /// switch to another customer.
    func adopt(customerId: String, previousId: String?)

    /// Forgets what the backend has been sent, so everything goes again.
    func resetSync()
}

/// The backend merges attributes into the customer on every event, so the SDK
/// only sends what changed. That needs two things to outlive the process: what
/// the app has set, and what the backend has already accepted.
final class PreferencesAttributeStore: AttributeStoring, @unchecked Sendable {

    private struct State: Codable {
        /// App-set values for this install. Survive sign-out.
        var device: [String: String] = [:]
        /// App-set values for one customer, `owner`.
        var customer: [String: String] = [:]
        /// `nil` when they were set before any identity was resolved — they
        /// belong to whoever the install turns out to be.
        var owner: String?
        /// What the backend last accepted, and for whom.
        var syncedCustomerId: String?
        var synced: [String: String] = [:]
    }

    init(preferences: PreferencesStoring) {
        self.preferences = preferences
    }

    func set(_ value: String, for key: String, customerId: String?) {
        update { state in
            if AttributeKey.deviceScoped.contains(key) {
                state.device[key] = value
                return
            }
            if let customerId, state.owner != customerId {
                state.customer = [:]
                state.owner = customerId
            }
            state.customer[key] = value
        }
    }

    func pending(
        collected: [String: String],
        customerId: String,
        previousId: String?
    ) -> [String: String] {
        let state = lock.withLock { read() }

        var desired = collected.merging(state.device) { _, app in app }
        if owns(state, customerId: customerId, previousId: previousId) {
            desired.merge(state.customer) { _, app in app }
        }

        let synced =
            state.syncedCustomerId == customerId ? state.synced : [:]
        return desired.filter { synced[$0.key] != $0.value }
    }

    func markSynced(_ attributes: [String: String], customerId: String) {
        update { state in
            if state.syncedCustomerId != customerId {
                state.syncedCustomerId = customerId
                state.synced = [:]
            }
            state.synced.merge(attributes) { _, sent in sent }
        }
    }

    func adopt(customerId: String, previousId: String?) {
        update { state in
            if !owns(state, customerId: customerId, previousId: previousId) {
                state.customer = [:]
            }
            state.owner = customerId
        }
    }

    func resetSync() {
        update { state in
            state.syncedCustomerId = nil
            state.synced = [:]
        }
    }

    private func owns(
        _ state: State,
        customerId: String,
        previousId: String?
    ) -> Bool {
        guard let owner = state.owner else { return true }
        return owner == customerId || owner == previousId
    }

    private func update(_ change: (inout State) -> Void) {
        lock.withLock {
            var state = read()
            change(&state)
            write(state)
        }
    }

    private func read() -> State {
        guard
            let json = preferences.read(key: PreferencesKey.attributes),
            let state = try? JSONDecoder().decode(
                State.self,
                from: Data(json.utf8)
            )
        else { return State() }
        return state
    }

    private func write(_ state: State) {
        guard let data = try? JSONEncoder().encode(state) else { return }
        preferences.write(
            key: PreferencesKey.attributes,
            value: String(decoding: data, as: UTF8.self)
        )
    }

    private let preferences: PreferencesStoring
    private let lock = NSLock()
}
