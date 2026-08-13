//
//  StoreEnvironment.swift
//  RevFox
//

import Foundation

/// Which store this build talks to.
///
/// The backend returns production and sandbox entitlements together unless a
/// `CUSTOMER` event scopes the request, so the SDK has to know which one it is
/// before it has seen a single transaction.
protocol StoreEnvironmentProviding: Sendable {
    var current: RevFoxEnvironment { get }
}

/// Reads the receipt Apple placed in the bundle.
///
/// `AppTransaction.shared` is the documented answer, but it is async, can reach
/// the network and can put an App Store sign-in in front of someone who has not
/// bought anything yet. The receipt's filename answers the same question with no
/// prompt and no call, which is what an SDK is entitled to do at launch.
struct BundleStoreEnvironment: StoreEnvironmentProviding {
    var current: RevFoxEnvironment {
        // Also the answer under Xcode and in the simulator, which the backend
        // stores as sandbox anyway: it treats everything that is not
        // PRODUCTION as SANDBOX.
        guard
            Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        else {
            return .production
        }
        return .sandbox
    }
}
