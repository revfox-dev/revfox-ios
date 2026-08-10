//
//  CustomerIdentityStoreTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// The customer id is what every backend call is keyed on, so getting it wrong
/// at launch means reporting a real customer's purchases against the wrong
/// account. None of these branches had coverage before.
@Suite("Customer identity store")
struct CustomerIdentityStoreTests {

    private typealias Identity = CustomerIdentityStore.Identity

    private func makeStore() -> (CustomerIdentityStore, InMemoryKeychain, InMemoryPreferences) {
        let keychain = InMemoryKeychain()
        let preferences = InMemoryPreferences()
        return (
            CustomerIdentityStore(keychain: keychain, preferences: preferences),
            keychain,
            preferences
        )
    }

    @Test("A first launch with no configured id is anonymous")
    func freshInstallIsAnonymous() {
        let (store, _, _) = makeStore()

        let transition = store.resolve(configuredId: nil)

        #expect(transition.identity.isAnonymous)
        #expect(transition.previousId == nil)
        // Bare UUID, so it can be handed to Apple as an appAccountToken.
        #expect(UUID(uuidString: transition.identity.id) != nil)
    }

    @Test("A first launch with a configured id starts identified")
    func freshInstallWithConfiguredId() {
        let (store, _, _) = makeStore()

        let transition = store.resolve(configuredId: "alice")

        // Nothing was stored before, so there is nothing to merge from.
        #expect(transition == .replaced(Identity(id: "alice", isAnonymous: false)))
    }

    @Test("A later launch reuses the stored id and its anonymity")
    func storedIdentityIsReused() {
        let (store, _, _) = makeStore()
        let first = store.resolve(configuredId: nil).identity
        store.persist(first)

        let transition = store.resolve(configuredId: nil)

        #expect(transition == .unchanged(first))
    }

    @Test("A configured id that differs from a stored anonymous one merges it")
    func configuredIdDiffersFromStoredAnonymous() {
        let (store, _, _) = makeStore()
        let anonymous = store.resolve(configuredId: nil).identity
        store.persist(anonymous)

        let transition = store.resolve(configuredId: "alice")

        #expect(
            transition == .merged(
                Identity(id: "alice", isAnonymous: false),
                previousId: anonymous.id
            )
        )
    }

    @Test("A launch under a different real customer carries nothing forward")
    func configuredIdDiffersFromAStoredRealCustomer() {
        let (store, _, _) = makeStore()
        store.persist(Identity(id: "alice", isAnonymous: false))

        let transition = store.resolve(configuredId: "bob")

        // Alice was a real customer, not an anonymous session. Handing her id
        // to the backend as a merge source would give bob her purchases.
        #expect(transition == .replaced(Identity(id: "bob", isAnonymous: false)))
    }

    @Test("A configured id matching the stored one has nothing to merge")
    func configuredIdMatchesStored() {
        let (store, _, _) = makeStore()
        let alice = Identity(id: "alice", isAnonymous: false)
        store.persist(alice)

        let transition = store.resolve(configuredId: "alice")

        #expect(transition == .unchanged(alice))
    }

    @Test("Signing in from an anonymous identity carries it forward")
    func identifiedFromAnonymousMerges() {
        let (store, _, _) = makeStore()
        let anonymous = Identity(id: "anon-1", isAnonymous: true)

        let transition = store.identified(as: "alice", from: anonymous)

        #expect(
            transition == .merged(
                Identity(id: "alice", isAnonymous: false),
                previousId: "anon-1"
            )
        )
    }

    @Test("Switching between two real customers carries nothing forward")
    func identifiedFromIdentifiedDoesNotMerge() {
        let (store, _, _) = makeStore()
        let alice = Identity(id: "alice", isAnonymous: false)

        let transition = store.identified(as: "bob", from: alice)

        // The backend aliases whatever it is handed. Sending alice here would
        // give bob her purchases.
        #expect(transition == .replaced(Identity(id: "bob", isAnonymous: false)))
    }

    @Test("Signing in as the customer already signed in changes nothing")
    func identifiedAsTheSameCustomer() {
        let (store, _, _) = makeStore()
        let alice = Identity(id: "alice", isAnonymous: false)

        #expect(store.identified(as: "alice", from: alice) == .unchanged(alice))
    }

    @Test("Signing out mints a new anonymous identity each time")
    func signedOutMintsFreshIds() {
        let (store, _, _) = makeStore()

        let first = store.signedOut()
        let second = store.signedOut()

        #expect(first.identity.id != second.identity.id)
        #expect(first.identity.isAnonymous)
        #expect(UUID(uuidString: first.identity.id) != nil)
    }

    @Test("Only staying the same customer keeps what was cached")
    func onlyUnchangedKeepsTheCachedCustomer() {
        let (store, _, _) = makeStore()
        let anonymous = Identity(id: "anon-1", isAnonymous: true)
        let alice = Identity(id: "alice", isAnonymous: false)

        #expect(!store.identified(as: "alice", from: alice).discardsCachedCustomer)
        // A merge keeps the purchases but not the snapshot: it described the
        // anonymous session, and only the backend knows what alice has now.
        #expect(store.identified(as: "alice", from: anonymous).discardsCachedCustomer)
        #expect(store.identified(as: "bob", from: alice).discardsCachedCustomer)
        #expect(store.signedOut().discardsCachedCustomer)
    }

    @Test("A persisted identity survives into the next resolve")
    func persistRoundTrips() throws {
        let (store, keychain, preferences) = makeStore()

        store.persist(Identity(id: "alice", isAnonymous: false))

        #expect(try keychain.read(key: KeychainKey.customerId) == "alice")
        #expect(preferences.read(key: PreferencesKey.isAnonymous) == "0")
    }

    @Test("Clearing forgets the identity entirely")
    func clearForgetsEverything() throws {
        let (store, keychain, preferences) = makeStore()
        store.persist(Identity(id: "alice", isAnonymous: false))

        store.clear()

        #expect(try keychain.read(key: KeychainKey.customerId) == nil)
        #expect(preferences.read(key: PreferencesKey.isAnonymous) == nil)
        // With nothing stored, the next launch starts over as a new anonymous.
        #expect(store.resolve(configuredId: nil).identity.isAnonymous)
    }
}
