//
//  StoreKitTestHarness.swift
//  RevFoxExample
//

import Foundation

#if STOREKIT_TEST_HARNESS && targetEnvironment(simulator)
    import StoreKitTest
#endif

/// Configures a local StoreKit store from inside the app.
///
/// Xcode normally does this from the scheme, which means a purchase can only be
/// exercised by running the app from the IDE. Setting the same configuration up
/// here instead lets the whole flow — real products, a real `Product.purchase()`
/// with a real window scene, real signed transactions — be driven from the
/// command line:
///
/// ```
/// SIMCTL_CHILD_REVFOX_STOREKIT_TEST=1 \
/// SIMCTL_CHILD_REVFOX_AUTO_PURCHASE=example_pro_monthly \
///   xcrun simctl launch <device> com.revfox.example
/// ```
///
/// Debug simulator builds only. The framework is weak-linked and the code is
/// compiled out everywhere else.
enum StoreKitTestHarness {

    static func startIfRequested() -> String {
        guard Launch.value("REVFOX_STOREKIT_TEST") != nil else {
            return "StoreKit test session not requested."
        }

        #if STOREKIT_TEST_HARNESS && targetEnvironment(simulator)
            guard
                let url = Bundle.main.url(
                    forResource: "Products",
                    withExtension: "storekit"
                )
            else {
                return "Products.storekit is missing from the app bundle."
            }

            do {
                let session = try SKTestSession(contentsOf: url)
                session.disableDialogs = true
                session.askToBuyEnabled = false
                // Only wipe the store when the run asks for a clean slate.
                // Keeping transactions across launches is what makes the
                // unfinished-transaction replay observable at all.
                if Launch.value("REVFOX_RESET") != nil {
                    session.clearTransactions()
                }
                Self.session = session
                return "StoreKit test session active."
            } catch {
                return "StoreKit test session failed: \(error)"
            }
        #else
            return "StoreKit test harness is not compiled into this build."
        #endif
    }

    #if STOREKIT_TEST_HARNESS && targetEnvironment(simulator)
        /// Held for the process lifetime — the store reverts when it is released.
        private nonisolated(unsafe) static var session: SKTestSession?
    #endif
}
