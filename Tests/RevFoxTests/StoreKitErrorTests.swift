//
//  StoreKitErrorTests.swift
//  RevFoxTests
//

import Foundation
import StoreKit
import Testing

@testable import RevFox

/// Apps choose what to tell the customer, and what to report, from the code.
/// "Purchases are turned off" and "try again later" need different words.
@Suite("StoreKit error codes")
struct StoreKitErrorTests {

    private func code(_ error: Error) -> String {
        RevFoxError.storeKit(error, fallbackCode: "purchase_failed", message: "failed").code
    }

    @Test(
        "Each StoreKit purchase error has its own code",
        arguments: [
            (Product.PurchaseError.purchaseNotAllowed, "purchase_not_allowed"),
            (Product.PurchaseError.productUnavailable, "product_unavailable"),
            (Product.PurchaseError.ineligibleForOffer, "offer_ineligible"),
            (Product.PurchaseError.invalidOfferIdentifier, "invalid_offer"),
            (Product.PurchaseError.invalidOfferPrice, "invalid_offer"),
            (Product.PurchaseError.invalidOfferSignature, "invalid_offer"),
            (Product.PurchaseError.missingOfferParameters, "invalid_offer"),
            (Product.PurchaseError.invalidQuantity, "purchase_failed"),
        ]
    )
    func purchaseErrors(error: Product.PurchaseError, expected: String) {
        #expect(code(error) == expected)
    }

    @Test("StoreKit's own errors map to network, storefront and store problems")
    func storeKitErrors() {
        #expect(code(StoreKitError.networkError(URLError(.notConnectedToInternet))) == "network_failure")
        #expect(code(StoreKitError.notAvailableInStorefront) == "product_unavailable")
        #expect(code(StoreKitError.systemError(URLError(.unknown))) == "store_problem")
        if #available(iOS 15.4, macOS 12.3, *) {
            #expect(code(StoreKitError.notEntitled) == "store_problem")
        }
        #expect(code(StoreKitError.unknown) == "store_problem")
    }

    @Test("Errors StoreKit gives no detail for keep the fallback code and the cause")
    func unknownErrorsFallBack() {
        let error = RevFoxError.storeKit(
            URLError(.badServerResponse),
            fallbackCode: "store_products_unavailable",
            message: "Could not load products from the App Store.",
            userInfo: ["productId": "pro_monthly"]
        )

        #expect(error.code == "store_products_unavailable")
        #expect(error.message == "Could not load products from the App Store.")
        #expect(error.userInfo["productId"] == "pro_monthly")
        #expect(error.userInfo["underlyingError"] != nil)
    }

    @Test("A sheet the customer dismissed is a cancellation, not a failure")
    func cancellationIsRecognised() {
        #expect(RevFoxError.isStoreKitCancellation(StoreKitError.userCancelled))
        #expect(!RevFoxError.isStoreKitCancellation(StoreKitError.unknown))
        #expect(!RevFoxError.isStoreKitCancellation(Product.PurchaseError.purchaseNotAllowed))
    }
}
