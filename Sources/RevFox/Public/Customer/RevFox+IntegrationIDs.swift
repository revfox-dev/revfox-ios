//
//  RevFox+IntegrationIDs.swift
//  RevFox
//

/// The customer's or install's ID in other tools — attribution, analytics and
/// messaging — so their integrations can send purchase events to the right
/// person. Passing `nil` clears a value.
///
/// IDs of the install in attribution tools, such as Adjust, AppsFlyer and
/// Firebase, are kept when the customer signs out, and setting one also sends
/// the IDFV unless ``RevFox/automaticDeviceIdentifierCollectionEnabled`` is
/// off. IDs of the user in
/// analytics and messaging tools, such as Amplitude, Mixpanel and OneSignal,
/// belong to the current customer, like email.
extension RevFox {

    /// The Adjust device ID (`Adjust.adid`).
    public func setAdjustID(_ adjustID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.adjustId: adjustID])
    }

    /// The AppsFlyer ID (`AppsFlyerLib.getAppsFlyerUID`).
    public func setAppsflyerID(_ appsflyerID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.appsflyerId: appsflyerID])
    }

    /// The Appstack ID.
    public func setAppstackID(_ appstackID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.appstackId: appstackID])
    }

    /// The Facebook SDK's anonymous ID (`AppEvents.anonymousID`).
    public func setFBAnonymousID(_ fbAnonymousID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.fbAnonId: fbAnonymousID])
    }

    /// The Firebase Analytics app instance ID.
    public func setFirebaseAppInstanceID(_ firebaseAppInstanceID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.firebaseAppInstanceId: firebaseAppInstanceID])
    }

    /// The Kochava device ID.
    public func setKochavaDeviceID(_ kochavaDeviceID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.kochavaDeviceId: kochavaDeviceID])
    }

    /// The Singular device ID.
    public func setSingularDeviceID(_ singularDeviceID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.singularDeviceId: singularDeviceID])
    }

    /// The Tenjin analytics installation ID.
    public func setTenjinAnalyticsInstallationID(_ tenjinAnalyticsInstallationID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.tenjinId: tenjinAnalyticsInstallationID])
    }

    /// The Airship channel ID.
    public func setAirshipChannelID(_ airshipChannelID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.airshipChannelId: airshipChannelID])
    }

    /// The Amplitude device ID.
    public func setAmplitudeDeviceID(_ amplitudeDeviceID: String?) {
        collectDeviceIdentifiersAutomatically()
        setAttributeValues([AttributeKey.amplitudeDeviceId: amplitudeDeviceID])
    }

    /// The Amplitude user ID.
    public func setAmplitudeUserID(_ amplitudeUserID: String?) {
        setAttributeValues([AttributeKey.amplitudeUserId: amplitudeUserID])
    }

    /// The Mixpanel distinct ID.
    public func setMixpanelDistinctID(_ mixpanelDistinctID: String?) {
        setAttributeValues([AttributeKey.mixpanelDistinctId: mixpanelDistinctID])
    }

    /// The mParticle ID (MPID).
    public func setMparticleID(_ mparticleID: String?) {
        setAttributeValues([AttributeKey.mparticleId: mparticleID])
    }

    /// The OneSignal ID.
    public func setOnesignalID(_ onesignalID: String?) {
        setAttributeValues([AttributeKey.onesignalId: onesignalID])
    }

    /// The OneSignal external user ID.
    public func setOnesignalUserID(_ onesignalUserID: String?) {
        setAttributeValues([AttributeKey.onesignalUserId: onesignalUserID])
    }

    /// The CleverTap ID.
    public func setCleverTapID(_ cleverTapID: String?) {
        setAttributeValues([AttributeKey.clevertapId: cleverTapID])
    }

    /// The PostHog distinct ID.
    public func setPostHogUserID(_ postHogUserID: String?) {
        setAttributeValues([AttributeKey.posthogUserId: postHogUserID])
    }

    /// The Customer.io ID.
    public func setCustomerioID(_ customerioID: String?) {
        setAttributeValues([AttributeKey.customerioId: customerioID])
    }

    /// The Iterable user ID.
    public func setIterableUserID(_ iterableUserID: String?) {
        setAttributeValues([AttributeKey.iterableUserId: iterableUserID])
    }

    /// The Iterable campaign that led to the purchase.
    public func setIterableCampaignID(_ iterableCampaignID: String?) {
        setAttributeValues([AttributeKey.iterableCampaignId: iterableCampaignID])
    }

    /// The Iterable template that led to the purchase.
    public func setIterableTemplateID(_ iterableTemplateID: String?) {
        setAttributeValues([AttributeKey.iterableTemplateId: iterableTemplateID])
    }

    /// The Braze user alias name; set with ``setBrazeAliasLabel``.
    public func setBrazeAliasName(_ brazeAliasName: String?) {
        setAttributeValues([AttributeKey.brazeAliasName: brazeAliasName])
    }

    /// The Braze user alias label; set with ``setBrazeAliasName``.
    public func setBrazeAliasLabel(_ brazeAliasLabel: String?) {
        setAttributeValues([AttributeKey.brazeAliasLabel: brazeAliasLabel])
    }
    /// Sends the IDFV along with an attribution tool's install ID, which that
    /// tool needs to match purchases to the install.
    private func collectDeviceIdentifiersAutomatically() {
        if automaticDeviceIdentifierCollectionEnabled {
            collectDeviceIdentifiers()
        }
    }
}
