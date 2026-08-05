//
//  RevFoxTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

@Suite("Backend error classification")
struct BackendErrorClassificationTests {

    @Test("A 422 says the payload itself is wrong")
    func unprocessableEntityIsPermanent() {
        #expect(RevFoxError.http(422).isPermanentRejection)
    }

    @Test("A named permanent failure is final whatever the 4xx status")
    func knownCodesArePermanent() {
        let error = RevFoxError(
            code: "receipt_invalid",
            message: "bad receipt",
            userInfo: [RevFoxError.httpStatusKey: "400"]
        )
        #expect(error.isPermanentRejection)
    }

    @Test(
        "An unexplained 4xx is retried rather than thrown away",
        arguments: [400, 401, 403, 404, 429]
    )
    func unexplainedClientErrorsAreNotPermanent(status: Int) {
        // The RevFox backend answers `400 app store IAP credentials are
        // required` when it has no store credentials configured. Reading that
        // as "this purchase is invalid" would finish the transaction and
        // destroy a real purchase, so a bare 4xx is never enough.
        #expect(!RevFoxError.http(status).isPermanentRejection)
    }

    @Test(
        "A 5xx says nothing about the payload",
        arguments: [500, 501, 502, 503]
    )
    func serverErrorsAreNotPermanent(status: Int) {
        #expect(!RevFoxError.http(status).isPermanentRejection)
    }

    @Test("An error with no response at all is not a rejection")
    func networkFailuresAreNotPermanent() {
        #expect(!RevFoxError.offline.isPermanentRejection)
        #expect(RevFoxError.offline.httpStatus == nil)
    }
}

@Suite("Transaction ledger")
struct TransactionLedgerTests {

    @Test("A pending transaction is not yet synced")
    func pendingIsNotSynced() {
        let ledger = PreferencesTransactionLedger(
            preferences: InMemoryPreferences()
        )
        ledger.markPending(transactionId: 1, customerId: "customer-1")

        #expect(ledger.entry(for: 1)?.isSynced == false)
        #expect(ledger.entry(for: 1)?.customerId == "customer-1")
    }

    @Test("Sync state survives a relaunch")
    func stateIsPersisted() {
        // The whole point of the ledger is to still be there next launch, when
        // Apple offers the transaction again.
        let preferences = InMemoryPreferences()
        let first = PreferencesTransactionLedger(preferences: preferences)
        first.markPending(transactionId: 1, customerId: "customer-1")
        first.markSynced(transactionId: 1)

        let second = PreferencesTransactionLedger(preferences: preferences)
        #expect(second.entry(for: 1)?.isSynced == true)
    }

    @Test("Marking pending again does not undo a confirmation")
    func pendingDoesNotClobberSynced() {
        let ledger = PreferencesTransactionLedger(
            preferences: InMemoryPreferences()
        )
        ledger.markPending(transactionId: 1, customerId: "customer-1")
        ledger.markSynced(transactionId: 1)
        ledger.markPending(transactionId: 1, customerId: "customer-1")

        #expect(ledger.entry(for: 1)?.isSynced == true)
    }

    @Test("A new owner resets the transaction's sync state")
    func differentCustomerResetsEntry() {
        let ledger = PreferencesTransactionLedger(
            preferences: InMemoryPreferences()
        )
        ledger.markPending(transactionId: 1, customerId: "customer-1")
        ledger.markSynced(transactionId: 1)
        ledger.markPending(transactionId: 1, customerId: "customer-2")

        #expect(ledger.entry(for: 1)?.isSynced == false)
        #expect(ledger.entry(for: 1)?.customerId == "customer-2")
    }

    @Test("Clearing forgets everything")
    func clearRemovesEntries() {
        let preferences = InMemoryPreferences()
        let ledger = PreferencesTransactionLedger(preferences: preferences)
        ledger.markPending(transactionId: 1, customerId: "customer-1")
        ledger.clear()

        #expect(ledger.entry(for: 1) == nil)
        #expect(
            PreferencesTransactionLedger(preferences: preferences)
                .entry(for: 1) == nil
        )
    }
}

@Suite("Benefit map")
struct BenefitMapStoreTests {

    @Test("What a product unlocks survives a relaunch")
    func mapIsPersisted() {
        let preferences = InMemoryPreferences()
        PreferencesBenefitMapStore(preferences: preferences)
            .merge(["pro_monthly": ["pro"]])

        #expect(
            PreferencesBenefitMapStore(preferences: preferences)
                .benefits(forProductId: "pro_monthly") == ["pro"]
        )
    }

    @Test("An empty list does not erase what we already knew")
    func emptyListDoesNotClobber() {
        // A response that omits benefits is silence, not a statement that the
        // product grants nothing.
        let store = PreferencesBenefitMapStore(
            preferences: InMemoryPreferences()
        )
        store.merge(["pro_monthly": ["pro"]])
        store.merge(["pro_monthly": []])

        #expect(store.benefits(forProductId: "pro_monthly") == ["pro"])
    }

    @Test("An empty list is still recorded for an unknown product")
    func emptyListIsStoredWhenNothingKnown() {
        let store = PreferencesBenefitMapStore(
            preferences: InMemoryPreferences()
        )
        store.merge(["freebie": []])

        #expect(store.benefits(forProductId: "freebie").isEmpty)
    }

    @Test("A later answer replaces an earlier one")
    func newValueWins() {
        let store = PreferencesBenefitMapStore(
            preferences: InMemoryPreferences()
        )
        store.merge(["pro_monthly": ["pro"]])
        store.merge(["pro_monthly": ["pro", "cloud"]])

        #expect(store.benefits(forProductId: "pro_monthly") == ["pro", "cloud"])
    }

    @Test("An unknown product grants nothing")
    func unknownProductIsEmpty() {
        let store = PreferencesBenefitMapStore(
            preferences: InMemoryPreferences()
        )
        #expect(store.benefits(forProductId: "nope").isEmpty)
    }
}
