//
//  RevFox+IntegrationIDs.swift
//  RevFox
//

/// The customer's or install's ID in other tools — attribution, analytics and
/// messaging — so their integrations can send purchase events to the right
/// person. Passing `nil` clears a value.
///
/// IDs of the install in attribution tools, such as Adjust, AppsFlyer and
/// Firebase, are kept when the customer signs out. IDs of the user in
/// analytics and messaging tools, such as Amplitude, Mixpanel and OneSignal,
/// belong to the current customer, like email.
extension RevFox {

    /// The Adjust device ID (`Adjust.adid`).
    public func setAdjustID(_ adjustID: String?) {
        setAttributeValues([AttributeKey.adjustId: adjustID])
    }

    /// The AppsFlyer ID (`AppsFlyerLib.getAppsFlyerUID`).
    public func setAppsflyerID(_ appsflyerID: String?) {
        setAttributeValues([AttributeKey.appsflyerId: appsflyerID])
    }

    /// The Appstack ID.
    public func setAppstackID(_ appstackID: String?) {
        setAttributeValues([AttributeKey.appstackId: appstackID])
    }

    /// The Facebook SDK's anonymous ID (`AppEvents.anonymousID`).
    public func setFBAnonymousID(_ fbAnonymousID: String?) {
        setAttributeValues([AttributeKey.fbAnonId: fbAnonymousID])
    }

    /// The Firebase Analytics app instance ID.
    public func setFirebaseAppInstanceID(_ firebaseAppInstanceID: String?) {
        setAttributeValues([AttributeKey.firebaseAppInstanceId: firebaseAppInstanceID])
    }

    /// The Kochava device ID.
    public func setKochavaDeviceID(_ kochavaDeviceID: String?) {
        setAttributeValues([AttributeKey.kochavaDeviceId: kochavaDeviceID])
    }

    /// The Singular device ID.
    public func setSingularDeviceID(_ singularDeviceID: String?) {
        setAttributeValues([AttributeKey.singularDeviceId: singularDeviceID])
    }

    /// The Tenjin analytics installation ID.
    public func setTenjinAnalyticsInstallationID(_ tenjinAnalyticsInstallationID: String?) {
        setAttributeValues([AttributeKey.tenjinId: tenjinAnalyticsInstallationID])
    }

    /// The Airship channel ID.
    public func setAirshipChannelID(_ airshipChannelID: String?) {
        setAttributeValues([AttributeKey.airshipChannelId: airshipChannelID])
    }

    /// The Amplitude device ID.
    public func setAmplitudeDeviceID(_ amplitudeDeviceID: String?) {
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
}
