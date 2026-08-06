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

        let identity = store.resolve(configuredId: nil)

        #expect(identity.isAnonymous)
        #expect(identity.previousId == nil)
        // Bare UUID, so it can be handed to Apple as an appAccountToken.
        #expect(UUID(uuidString: identity.id) != nil)
    }

    @Test("A first launch with a configured id starts identified")
    func freshInstallWithConfiguredId() {
        let (store, _, _) = makeStore()

        let identity = store.resolve(configuredId: "alice")

        #expect(identity.id == "alice")
        #expect(!identity.isAnonymous)
        // Nothing was stored before, so there is nothing to merge from.
        #expect(identity.previousId == nil)
    }

    @Test("A later launch reuses the stored id and its anonymity")
    func storedIdentityIsReused() {
        let (store, _, _) = makeStore()
        let first = store.resolve(configuredId: nil)
        store.persist(first)

        let second = store.resolve(configuredId: nil)

        #expect(second.id == first.id)
        #expect(second.isAnonymous)
        #expect(second.previousId == nil)
    }

    @Test("A configured id that differs from the stored one carries it forward")
    func configuredIdDiffersFromStored() {
        let (store, _, _) = makeStore()
        let anonymous = store.resolve(configuredId: nil)
        store.persist(anonymous)

        let identity = store.resolve(configuredId: "alice")

        #expect(identity.id == "alice")
        #expect(!identity.isAnonymous)
        #expect(identity.previousId == anonymous.id)
    }

    @Test("A configured id matching the stored one has nothing to merge")
    func configuredIdMatchesStored() {
        let (store, _, _) = makeStore()
        store.persist(
            CustomerIdentityStore.Identity(id: "alice", isAnonymous: false)
        )

        let identity = store.resolve(configuredId: "alice")

        #expect(identity.id == "alice")
        #expect(identity.previousId == nil)
    }

    @Test("Signing in from an anonymous identity carries it forward")
    func identifiedFromAnonymousMerges() {
        let (store, _, _) = makeStore()
        let anonymous = CustomerIdentityStore.Identity(
            id: "anon-1",
            isAnonymous: true
        )

        let next = store.identified(as: "alice", from: anonymous)

        #expect(next.id == "alice")
        #expect(!next.isAnonymous)
        #expect(next.previousId == "anon-1")
    }

    @Test("Switching between two real customers carries nothing forward")
    func identifiedFromIdentifiedDoesNotMerge() {
        let (store, _, _) = makeStore()
        let alice = CustomerIdentityStore.Identity(
            id: "alice",
            isAnonymous: false
        )

        let next = store.identified(as: "bob", from: alice)

        #expect(next.id == "bob")
        // The backend aliases whatever it is handed. Sending alice here would
        // give bob her purchases.
        #expect(next.previousId == nil)
    }

    @Test("Signing out mints a new anonymous identity each time")
    func anonymousMintsFreshIds() {
        let (store, _, _) = makeStore()

        let first = store.anonymous()
        let second = store.anonymous()

        #expect(first.id != second.id)
        #expect(first.isAnonymous)
        #expect(UUID(uuidString: first.id) != nil)
    }

    @Test("A persisted identity survives into the next resolve")
    func persistRoundTrips() throws {
        let (store, keychain, preferences) = makeStore()

        store.persist(
            CustomerIdentityStore.Identity(id: "alice", isAnonymous: false)
        )

        #expect(try keychain.read(key: KeychainKey.customerId) == "alice")
        #expect(preferences.read(key: PreferencesKey.isAnonymous) == "0")
    }

    @Test("Clearing forgets the identity entirely")
    func clearForgetsEverything() throws {
        let (store, keychain, preferences) = makeStore()
        store.persist(
            CustomerIdentityStore.Identity(id: "alice", isAnonymous: false)
        )

        store.clear()

        #expect(try keychain.read(key: KeychainKey.customerId) == nil)
        #expect(preferences.read(key: PreferencesKey.isAnonymous) == nil)
        // With nothing stored, the next launch starts over as a new anonymous.
        #expect(store.resolve(configuredId: nil).isAnonymous)
    }
}
