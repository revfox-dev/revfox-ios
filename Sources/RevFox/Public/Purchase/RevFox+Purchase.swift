//
//  RevFox+Purchase.swift
//  RevFox
//

import Foundation
import StoreKit

extension RevFox {

    /// Buys a product and reports it to the backend.
    ///
    /// Apple is the authority on whether a purchase happened. Once the store
    /// approves one, this returns `.success` even if the backend could not be
    /// reached — the customer that comes back is then derived from what the
    /// device can prove, and the transaction stays unfinished so a later launch
    /// can report it. A purchase is never reported as failed because of a
    /// network problem.
    ///
    /// - Parameters:
    ///   - product: A product from `fetchProducts(ids:)` or `fetchPackage(id:)`.
    ///   - offer: A promotional offer signed by your server, if you are
    ///     applying one.
    ///   - winBackOffer: One of ``eligibleWinBackOffers(for:)``, iOS 18 and
    ///     later. Can't be combined with `offer`.
    ///   - appAccountToken: Ties the purchase to your own account identifier.
    ///     Defaults to the current customer id when that id is one this SDK
    ///     generated, since those are UUIDs precisely so they can be used here.
    /// - Throws: ``RevFoxError`` when the store fails, when the signature on
    ///   the resulting transaction does not verify, or when the backend refuses
    ///   the purchase outright.
    public func purchase(
        _ product: RevFoxProduct,
        offer: RevFoxPromoOffer? = nil,
        winBackOffer: RevFoxOffer? = nil,
        appAccountToken: UUID? = nil
    ) async throws -> RevFoxPurchaseResult {
        try ensureInitialized()

        if offer != nil, winBackOffer != nil {
            throw RevFoxError(
                code: "conflicting_offers",
                message: "A purchase can apply a promotional offer or a win-back offer, not both."
            )
        }

        guard let context = currentContext() else {
            throw RevFoxError(
                code: "not_initialized",
                message: "Call RevFox.shared.initialize(_:) first."
            )
        }

        guard context.finishesTransactions else {
            throw RevFoxError(
                code: "purchase_unavailable",
                message: """
                    purchase(_:) drives StoreKit itself, which conflicts with \
                    transactionFinisher: .manual. Run your own purchase flow \
                    and report the result with submitTransaction(_:).
                    """
            )
        }

        let storeProduct = try await storeProduct(id: product.id)
        var options = purchaseOptions(
            offer: offer,
            appAccountToken: appAccountToken,
            context: context
        )
        if let winBackOffer {
            options.insert(try winBackOption(winBackOffer, on: storeProduct))
        }

        let result: Product.PurchaseResult
        do {
            result = try await storeProduct.purchase(options: options)
        } catch {
            throw RevFoxError(
                code: "purchase_failed",
                message: "The App Store could not complete the purchase.",
                userInfo: [
                    "productId": product.id,
                    "underlyingError": String(describing: error),
                ]
            )
        }

        switch result {
        case .userCancelled:
            return .userCancelled

        case .pending:
            // Ask to Buy, or a payment that needs the customer to act. The
            // transaction arrives later through Transaction.updates.
            await transactionSubmitter.notePendingPurchase(
                productId: product.id,
                packageId: product.packageId
            )
            return .pending

        case let .success(verification):
            return try await record(
                verification,
                context: context,
                presentedPackageId: product.packageId
            )

        @unknown default:
            throw RevFoxError(
                code: "purchase_failed",
                message: "The App Store returned an unrecognized result.",
                userInfo: ["result": String(describing: result)]
            )
        }
    }

    /// Reports a transaction your own code obtained from StoreKit.
    ///
    /// This is the observer-mode entry point, for apps that keep their existing
    /// purchase flow and want RevFox to verify and record the result. It never
    /// finishes the transaction — that stays your call.
    ///
    /// It is also callable in managed mode, for transactions that arrive
    /// outside `purchase(_:)` and that you happen to handle yourself.
    ///
    /// - Returns: The customer as the backend sees them after the transaction
    ///   is recorded.
    @discardableResult
    public func submitTransaction(
        _ verification: VerificationResult<StoreKit.Transaction>
    ) async throws -> RevFoxCustomer {
        try ensureInitialized()

        guard let context = currentContext() else {
            throw RevFoxError(
                code: "not_initialized",
                message: "Call RevFox.shared.initialize(_:) first."
            )
        }

        guard let transaction = verification.toStoreTransactionResult().verified
        else {
            throw unverifiedError(verification)
        }

        let outcome = await transactionSubmitter.submit(
            transaction,
            customerId: context.customerId,
            isAnonymous: context.isAnonymous,
            // Deliberately never finishes here, in either mode. The caller
            // already owns this transaction's lifecycle.
            finishesTransactions: false
        )

        switch outcome {
        case let .recorded(_, customer), let .unconfirmed(customer):
            apply(customer)
            return customer

        case let .rejected(error):
            throw error

        case let .deferred(error):
            throw error

        case .alreadyRecorded:
            if let currentCustomer { return currentCustomer }
            return await offlineCustomer(context: context, including: transaction)
        }
    }

    // MARK: - Internals

    private func record(
        _ verification: VerificationResult<StoreKit.Transaction>,
        context: TransactionObserver.Context,
        presentedPackageId: String?
    ) async throws -> RevFoxPurchaseResult {
        guard let transaction = verification.toStoreTransactionResult().verified
        else {
            // Apple's own signature check failed. The money may well have moved,
            // but nothing here can be trusted enough to grant access on, and
            // finishing it would throw away a purchase that might yet prove
            // genuine — so it is left for Apple to offer again.
            throw unverifiedError(verification)
        }

        let outcome = await transactionSubmitter.submit(
            transaction,
            customerId: context.customerId,
            isAnonymous: context.isAnonymous,
            finishesTransactions: context.finishesTransactions,
            presentedPackageId: presentedPackageId
        )

        switch outcome {
        case let .recorded(recorded, customer):
            apply(customer)
            return .success(transaction: recorded, customer: customer)

        case let .unconfirmed(customer):
            apply(customer)
            return .success(
                transaction: localTransaction(transaction, context: context),
                customer: customer
            )

        case let .rejected(error):
            // The backend looked at this purchase and refused it. Reporting
            // success would grant access the server will never agree to.
            throw error

        case .deferred:
            let customer = await offlineCustomer(
                context: context,
                including: transaction
            )
            apply(customer)
            return .success(
                transaction: localTransaction(transaction, context: context),
                customer: customer
            )

        case .alreadyRecorded:
            let customer: RevFoxCustomer
            if let currentCustomer {
                customer = currentCustomer
            } else {
                customer = await offlineCustomer(context: context, including: transaction)
            }
            return .success(
                transaction: localTransaction(transaction, context: context),
                customer: customer
            )
        }
    }

    private func localTransaction(
        _ transaction: any StoreTransactionRepresenting,
        context: TransactionObserver.Context
    ) -> RevFoxTransaction {
        RevFoxTransaction(
            local: transaction,
            customerId: context.customerId,
            benefits: benefitMap.benefits(forProductId: transaction.productId)
        )
    }

    private func offlineCustomer(
        context: TransactionObserver.Context,
        including transaction: any StoreTransactionRepresenting
    ) async -> RevFoxCustomer {
        await localCustomer(
            customerId: context.customerId,
            isAnonymous: context.isAnonymous,
            including: transaction
        )
    }

    /// The `appAccountToken` a purchase carries. An anonymous id is generated as
    /// a bare UUID so it can travel to Apple here, which is what lets a purchase
    /// be matched back to this install.
    func purchaseAppAccountToken(
        _ appAccountToken: UUID?,
        context: TransactionObserver.Context
    ) -> UUID? {
        appAccountToken
            ?? (context.isAnonymous ? UUID(uuidString: context.customerId) : nil)
    }

    private func purchaseOptions(
        offer: RevFoxPromoOffer?,
        appAccountToken: UUID?,
        context: TransactionObserver.Context
    ) -> Set<Product.PurchaseOption> {
        var options: Set<Product.PurchaseOption> = []

        if let token = purchaseAppAccountToken(appAccountToken, context: context) {
            options.insert(.appAccountToken(token))
        }

        if let offer {
            options.insert(
                .promotionalOffer(
                    offerID: offer.id,
                    keyID: offer.keyId,
                    nonce: offer.nonce,
                    signature: offer.signature,
                    timestamp: offer.timestamp
                )
            )
        }

        return options
    }

    private func winBackOption(
        _ offer: RevFoxOffer,
        on product: Product
    ) throws -> Product.PurchaseOption {
        if #available(iOS 18.0, macOS 15.0, *),
            let storeOffer = product.subscription?.winBackOffers.first(where: {
                $0.id == offer.id
            })
        {
            return .winBackOffer(storeOffer)
        }
        throw RevFoxError(
            code: "offer_not_found",
            message: "\"\(product.id)\" has no win-back offer \"\(offer.id ?? "")\".",
            userInfo: ["productId": product.id, "offerId": offer.id ?? ""]
        )
    }

    func storeProduct(id: String) async throws -> Product {
        let products: [Product]
        do {
            products = try await Product.products(for: [id])
        } catch {
            throw RevFoxError(
                code: "store_products_unavailable",
                message: "Could not load products from the App Store.",
                userInfo: [
                    "productId": id,
                    "underlyingError": String(describing: error),
                ]
            )
        }

        guard let product = products.first(where: { $0.id == id }) else {
            throw RevFoxError(
                code: "product_not_found",
                message: "The App Store does not know a product \"\(id)\".",
                userInfo: ["productId": id]
            )
        }

        return product
    }

    private func unverifiedError(
        _ verification: VerificationResult<StoreKit.Transaction>
    ) -> RevFoxError {
        guard
            case let .unverified(transaction, verificationError) = verification
        else {
            return RevFoxError(
                code: "transaction_unverified",
                message: "The store transaction could not be verified."
            )
        }

        return RevFoxError(
            code: "transaction_unverified",
            message: """
                The App Store signature on transaction \(transaction.id) did \
                not verify. It has been left open for the store to offer again.
                """,
            userInfo: [
                "transactionId": String(transaction.id),
                "productId": transaction.productID,
                "underlyingError": String(describing: verificationError),
            ]
        )
    }
}
