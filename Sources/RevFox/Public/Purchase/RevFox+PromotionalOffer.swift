//
//  RevFox+PromotionalOffer.swift
//  RevFox
//

import Foundation

extension RevFox {

    /// Buys a product with one of its ``RevFoxProduct/promotionalOffers``,
    /// signed by the RevFox backend with the app's In-App Purchase key, so
    /// the app needs no server of its own.
    ///
    /// The signature covers the purchase's `appAccountToken`, so it is
    /// requested for exactly the token this purchase sends. Each signature is
    /// good for one attempt, so every call asks for a new one.
    ///
    /// - Throws: ``RevFoxError`` with `offer_not_found` when `offer` is not one
    ///   of the product's promotional offers, the backend's error when it can't
    ///   sign (for example `http_400` when the app has no In-App Purchase key),
    ///   or what ``purchase(_:offer:appAccountToken:)`` throws.
    public func purchase(
        _ product: RevFoxProduct,
        promotionalOffer offer: RevFoxOffer,
        appAccountToken: UUID? = nil
    ) async throws -> RevFoxPurchaseResult {
        try ensureInitialized()
        guard let context = currentContext() else {
            throw RevFoxError(
                code: "not_initialized",
                message: "Call RevFox.shared.initialize(_:) first."
            )
        }
        guard let offerId = offer.id, offer.kind == .promotional,
            product.promotionalOffers.contains(where: { $0.id == offerId })
        else {
            throw RevFoxError(
                code: "offer_not_found",
                message: "\"\(product.id)\" has no promotional offer \"\(offer.id ?? "")\".",
                userInfo: ["productId": product.id, "offerId": offer.id ?? ""]
            )
        }

        let token = purchaseAppAccountToken(appAccountToken, context: context)
        let signed = try await signedPromotionalOffer(
            offerId: offerId,
            productId: product.id,
            appAccountToken: token,
            context: context
        )
        return try await purchase(product, offer: signed, appAccountToken: token)
    }

    private func signedPromotionalOffer(
        offerId: String,
        productId: String,
        appAccountToken: UUID?,
        context: TransactionObserver.Context
    ) async throws -> RevFoxPromoOffer {
        let response = try await backendClient.sendPromotionalOfferEvent(
            customerId: context.customerId,
            productId: productId,
            offerId: offerId,
            appAccountToken: appAccountToken
        )
        guard let body = response.promotionalOffer,
            let nonce = UUID(uuidString: body.nonce),
            let signature = Data(base64Encoded: body.signature)
        else {
            throw RevFoxError(
                code: "invalid_response",
                message: "The backend did not return a usable promotional offer signature.",
                userInfo: ["productId": productId, "offerId": offerId]
            )
        }
        return RevFoxPromoOffer(
            id: body.offerId,
            keyId: body.keyId,
            nonce: nonce,
            signature: signature,
            timestamp: body.timestamp
        )
    }
}
