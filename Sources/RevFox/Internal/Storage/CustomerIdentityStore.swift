//
//  CustomerIdentityStore.swift
//  RevFox
//

import Foundation

/// Who this install is running as, and the only thing that decides when that
/// changes.
///
/// The id outlives the process — every backend call is keyed on it — so it
/// lives in the keychain, where it also survives a reinstall. Whether it is
/// anonymous is a separate fact the keychain has no room for, so it sits in
/// preferences beside it.
///
/// Deciding an identity and committing one are deliberately separate here:
/// `setCustomer(id:)` has to know what the identity *would* become in order to
/// tell the backend, and must not write it down until the backend agrees.
final class CustomerIdentityStore: @unchecked Sendable {

    /// Who we are. Not how we got here — that is ``Transition``.
    struct Identity: Sendable, Equatable {
        let id: String
        let isAnonymous: Bool
    }

    /// How the identity we had relates to the identity we now have.
    ///
    /// Every way of changing customer — launching, signing in, signing out —
    /// produces one of these three, and both questions that follow from a
    /// change are answered by the case alone: what to tell the backend, and
    /// whether what we cached still describes anybody.
    enum Transition: Sendable, Equatable {
        /// The same customer as before. Everything cached still applies.
        case unchanged(Identity)
        /// An anonymous session became this customer. The backend is told to
        /// alias the two; the cached snapshot described the session, not the
        /// customer, so it goes.
        case merged(Identity, previousId: String)
        /// Somebody else, or nobody before. Nothing carries over.
        case replaced(Identity)

        var identity: Identity {
            switch self {
            case let .unchanged(identity),
                let .merged(identity, _),
                let .replaced(identity):
                identity
            }
        }

        /// The id the backend is told to merge from, and the only case that
        /// has one.
        var previousId: String? {
            guard case let .merged(_, previousId) = self else { return nil }
            return previousId
        }

        /// Whether a customer cached under the old identity still describes
        /// this one.
        var discardsCachedCustomer: Bool {
            guard case .unchanged = self else { return true }
            return false
        }
    }

    init(keychain: KeychainStoring, preferences: PreferencesStoring) {
        self.keychain = keychain
        self.preferences = preferences
    }

    /// Which customer this launch belongs to, from the id the app configured
    /// and the one earlier launches left behind.
    func resolve(configuredId: String?) -> Transition {
        let stored = storedIdentity()

        guard let configuredId else {
            // Bare UUID so the same value can be handed to Apple as an
            // appAccountToken later on.
            guard let stored else {
                return .replaced(Identity(id: UUID().uuidString, isAnonymous: true))
            }
            return .unchanged(stored)
        }

        return transition(
            to: Identity(id: configuredId, isAnonymous: false),
            from: stored
        )
    }

    /// What signing in as `id` does. Not written down — the caller commits it
    /// only once the backend has accepted it.
    func identified(as id: String, from current: Identity) -> Transition {
        transition(to: Identity(id: id, isAnonymous: false), from: current)
    }

    /// What signing out does. Always a new anonymous customer: reusing the
    /// previous one would hand the next person their purchases.
    func signedOut() -> Transition {
        .replaced(Identity(id: UUID().uuidString, isAnonymous: true))
    }

    func persist(_ identity: Identity) {
        do {
            try keychain.write(key: KeychainKey.customerId, value: identity.id)
        } catch {
            // A customer id that cannot be persisted means the next launch
            // starts over as a new anonymous customer.
            log.error(
                "failed to persist customer id: \(String(describing: error))"
            )
        }
        preferences.write(
            key: PreferencesKey.isAnonymous,
            value: identity.isAnonymous ? "1" : "0"
        )
    }

    func clear() {
        try? keychain.delete(key: KeychainKey.customerId)
        preferences.delete(key: PreferencesKey.isAnonymous)
    }

    /// The one rule, in the one place every caller reaches it through.
    private func transition(to next: Identity, from current: Identity?) -> Transition {
        guard let current else { return .replaced(next) }
        // `current`, not `next`: nothing is being committed, so an id the app
        // names that happens to equal the anonymous one stays anonymous.
        guard current.id != next.id else { return .unchanged(current) }
        // The backend aliases whatever previous id it is handed, without
        // checking whether it was anonymous, so sending a real one would move
        // that customer's purchases onto this one.
        guard current.isAnonymous else { return .replaced(next) }
        return .merged(next, previousId: current.id)
    }

    private func storedIdentity() -> Identity? {
        guard let id = storedCustomerId() else { return nil }
        return Identity(
            id: id,
            isAnonymous: preferences.read(key: PreferencesKey.isAnonymous) == "1"
        )
    }

    private func storedCustomerId() -> String? {
        do {
            return try keychain.read(key: KeychainKey.customerId)
        } catch {
            log.error(
                "failed to read stored customer id: \(String(describing: error))"
            )
            return nil
        }
    }

    private let keychain: KeychainStoring
    private let preferences: PreferencesStoring
}
