//
//  RevFoxError+StoreKit.swift
//  RevFox
//

import Foundation
import StoreKit

extension RevFoxError {

    /// A StoreKit failure as a code an app can act on. Errors StoreKit gives no
    /// detail for keep `fallbackCode`.
    static func storeKit(
        _ error: Error,
        fallbackCode: String,
        message: String,
        userInfo: [String: String] = [:]
    ) -> RevFoxError {
        var info = userInfo
        info["underlyingError"] = String(describing: error)
        let (code, reason) = storeKitCode(error) ?? (fallbackCode, message)
        return RevFoxError(code: code, message: reason, userInfo: info)
    }

    private static func storeKitCode(_ error: Error) -> (String, String)? {
        if let error = error as? Product.PurchaseError {
            switch error {
            case .purchaseNotAllowed:
                return ("purchase_not_allowed", "Purchases are turned off on this device, for example by Screen Time.")
            case .productUnavailable:
                return ("product_unavailable", "The product isn't available to this customer.")
            case .ineligibleForOffer:
                return ("offer_ineligible", "The customer isn't eligible for the offer.")
            case .invalidOfferIdentifier, .invalidOfferPrice, .invalidOfferSignature, .missingOfferParameters:
                return ("invalid_offer", "The App Store refused the offer: its identifier, price or signature is wrong.")
            default:
                return nil
            }
        }
        if let error = error as? StoreKitError {
            switch error {
            case .networkError:
                return ("network_failure", "The App Store could not be reached.")
            case .notAvailableInStorefront:
                return ("product_unavailable", "The product isn't sold in the customer's App Store country.")
            case .systemError, .notEntitled, .unknown:
                return ("store_problem", "The App Store had a problem. Try again later.")
            default:
                return nil
            }
        }
        return nil
    }

    /// Whether StoreKit threw because the customer dismissed its sheet, which
    /// is an answer rather than a failure.
    static func isStoreKitCancellation(_ error: Error) -> Bool {
        if let error = error as? StoreKitError, case .userCancelled = error {
            return true
        }
        return false
    }
}
