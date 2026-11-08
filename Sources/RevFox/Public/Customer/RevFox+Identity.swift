//
//  RevFox+Identity.swift
//  RevFox
//

import Foundation

extension RevFox {

    /// Tells RevFox which of your customers is using the app.
    ///
    /// Call this when someone signs in. If the app has been running
    /// anonymously — because nobody had signed in yet when `initialize(_:)`
    /// ran — anything bought during that time is carried over to the customer
    /// you name here.
    ///
    /// The change is only made once the backend has accepted it. If this
    /// throws, RevFox is still running as whoever it was before, so calling it
    /// again later carries the same purchases over; nothing is lost by a
    /// failure, and nothing needs to be retried by hand beyond the call itself.
    /// Purchases that could not be moved yet, because the backend could not be
    /// reached, are moved on the next launch or return to the foreground.
    ///
    /// - Returns: The customer as the backend sees them, including everything
    ///   they are entitled to.
    /// - Throws: ``RevFoxError`` if the id is empty, or if the backend could
    ///   not be reached or refused the change.
    @discardableResult
    public func setCustomer(id: String) async throws -> RevFoxCustomer {
        try ensureInitialized()

        let id = id.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else {
            throw RevFoxError(
                code: "invalid_customer_id",
                message: "A customer id cannot be empty."
            )
        }

        guard let current = currentIdentity() else {
            throw RevFoxError(
                code: "not_initialized",
                message: "Call RevFox.shared.initialize(_:) first."
            )
        }

        let transition = identityStore.identified(as: id, from: current)

        if case .unchanged = transition {
            // The cache, not `currentCustomer`: after a failed sync the latter
            // is only what StoreKit showed, and the backend still has to answer.
            if cachedCustomer != nil, let current = currentCustomer { return current }
            let customer = try await requestCustomer(transition)
            apply(customer)
            return customer
        }

        // Deliberately before `persist`: until the backend has taken the
        // change, staying as we are is what lets a later call merge the same
        // purchases. Writing the new id down first would strand them.
        let customer = try await requestCustomer(transition)

        persist(transition)
        apply(customer)
        return await carryOverPurchases(for: transition.identity) ?? customer
    }

    /// Signs the current customer out, leaving RevFox running anonymously
    /// again.
    ///
    /// Anything the previous customer was entitled to stops being reported
    /// immediately, so a paywall observing ``customerUpdates`` locks without
    /// waiting for the network. Purchases made from here on belong to a new
    /// anonymous customer until you call ``setCustomer(id:)`` again.
    ///
    /// - Throws: ``RevFoxError`` if nobody is signed in.
    public func clearCustomer() throws {
        try ensureInitialized()

        guard let current = currentIdentity() else {
            throw RevFoxError(
                code: "not_initialized",
                message: "Call RevFox.shared.initialize(_:) first."
            )
        }

        guard !current.isAnonymous else {
            // Minting a second anonymous identity would orphan whatever the
            // first one bought, with nothing left pointing at it.
            throw RevFoxError(
                code: "already_anonymous",
                message: "There is no signed-in customer to clear."
            )
        }

        let transition = identityStore.signedOut()
        persist(transition)
        // Replaces the cached snapshot as well as feeding the update stream,
        // so nothing is left describing the customer who just signed out.
        apply(
            RevFoxCustomer(
                id: transition.identity.id,
                isAnonymous: true,
                benefits: [],
                purchases: []
            )
        )
    }
}
