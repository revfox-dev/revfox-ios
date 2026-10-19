//
//  RevFox+AdServices.swift
//  RevFox
//

import Foundation

#if canImport(AdServices)
    import AdServices
#endif

extension RevFox {

    /// Turns on Apple Search Ads attribution, as RevenueCat's
    /// `enableAdServicesAttributionTokenCollection()` does.
    ///
    /// Once per install, RevFox gets an attribution token from Apple's
    /// AdServices framework and sends it to the backend, which asks Apple which
    /// Apple Search Ads campaign, ad group and keyword brought the install and
    /// records them on the customer. Enable Apple Search Ads under
    /// Integrations on the dashboard for that to happen.
    ///
    /// No App Tracking Transparency consent is needed. Call it once at
    /// launch, before or after ``initialize(_:)``. Apple only keeps the
    /// token's record for 24 hours, so call it on the first launch rather
    /// than later.
    public func enableAdServicesAttributionTokenCollection() {
        guard preferences.read(key: PreferencesKey.adServicesTokenCollected) == nil
        else { return }
        let source = adServicesTokenSource
        // The framework can block for a while; keep it off the caller's thread.
        Task.detached(priority: .utility) { [weak self] in
            let token: String?
            do {
                token = try source()
            } catch {
                log.warn("could not get the AdServices attribution token: \(error)")
                return
            }
            guard let self, let token, !token.isEmpty else { return }
            self.preferences.write(
                key: PreferencesKey.adServicesTokenCollected,
                value: "true"
            )
            self.attributeStore.set(
                token,
                for: AttributeKey.adServicesToken,
                customerId: self.currentCustomerId
            )
            self.syncAttributes()
        }
    }
}

/// Apple's AdServices attribution token, or `nil` where the framework is not
/// available.
@Sendable
func systemAdServicesToken() throws -> String? {
    #if canImport(AdServices)
        return try AAAttribution.attributionToken()
    #else
        return nil
    #endif
}
