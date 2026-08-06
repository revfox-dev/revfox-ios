//
//  CustomerIdentityStore.swift
//  RevFox
//

import Foundation

/// Who this install is running as, and the only thing that writes that down.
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

    struct Identity: Sendable, Equatable {
        let id: String
        let isAnonymous: Bool
        /// The id this install used to run as, when the backend has not yet
        /// been told the two belong together.
        var previousId: String?
    }

    init(keychain: KeychainStoring, preferences: PreferencesStoring) {
        self.keychain = keychain
        self.preferences = preferences
    }

    /// Decides which customer this launch belongs to, from the id the app
    /// configured and the one earlier launches left behind.
    func resolve(configuredId: String?) -> Identity {
        let storedId = storedCustomerId()
        let storedIsAnonymous =
            preferences.read(key: PreferencesKey.isAnonymous) == "1"

        switch (configuredId, storedId) {
        case let (configuredId?, storedId?) where configuredId != storedId:
            return Identity(
                id: configuredId,
                isAnonymous: false,
                previousId: storedId
            )
        case let (configuredId?, _):
            return Identity(id: configuredId, isAnonymous: false)
        case let (nil, storedId?):
            return Identity(id: storedId, isAnonymous: storedIsAnonymous)
        case (nil, nil):
            // Bare UUID so the same value can be handed to Apple as an
            // appAccountToken later on.
            return Identity(id: UUID().uuidString, isAnonymous: true)
        }
    }

    /// What the identity becomes on signing in as `id`. Not written down — the
    /// caller commits it only once the backend has accepted it.
    func identified(as id: String, from current: Identity) -> Identity {
        Identity(
            id: id,
            isAnonymous: false,
            // Only an anonymous id is ours to merge. The backend aliases
            // whatever previous id it is handed, without checking whether it
            // was anonymous, so sending a real one would move that customer's
            // purchases onto this one.
            previousId: current.isAnonymous ? current.id : nil
        )
    }

    /// A fresh anonymous identity, for signing out.
    func anonymous() -> Identity {
        Identity(id: UUID().uuidString, isAnonymous: true)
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
