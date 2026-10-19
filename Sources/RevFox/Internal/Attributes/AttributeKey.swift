//
//  AttributeKey.swift
//  RevFox
//

/// Reserved customer attribute keys. The dashboard groups and labels these;
/// anything without a `$` is shown as a custom attribute.
enum AttributeKey {
    static let reservedPrefix = "$"

    // Collected by the SDK.
    static let anonymous = "$anonymous"
    static let platform = "$platform"
    static let osVersion = "$os_version"
    static let deviceModel = "$device_model"
    static let deviceManufacturer = "$device_manufacturer"
    static let appVersion = "$app_version"
    static let appBuild = "$app_build"
    static let sdkVersion = "$sdk_version"
    static let locale = "$locale"
    static let timezone = "$timezone"
    static let storefront = "$storefront"
    static let installSource = "$install_source"
    static let ip = "$ip"
    /// Sent once the app opts in with ``RevFox/collectDeviceIdentifiers()``;
    /// the others above are always sent.
    static let deviceDetails: Set<String> = [deviceModel, osVersion, deviceManufacturer]
    /// Apple's AdServices attribution token, once
    /// ``RevFox/enableAdServicesAttributionTokenCollection()`` is called. The
    /// backend exchanges it with Apple for the Apple Search Ads campaign.
    static let adServicesToken = "$ad_services_token"

    // Handed over by the app. The SDK never collects these itself.
    static let pushToken = "$push_token"
    static let email = "$email"
    static let displayName = "$display_name"
    static let phoneNumber = "$phone_number"
    static let idfa = "$idfa"
    /// `identifierForVendor`, once the app calls
    /// ``RevFox/collectDeviceIdentifiers()``.
    static let idfv = "$idfv"
    static let attStatus = "$att_status"
    static let mediaSource = "$media_source"
    static let campaign = "$campaign"
    static let adGroup = "$ad_group"
    static let ad = "$ad"
    static let keyword = "$keyword"
    static let creative = "$creative"

    // Identifiers in other tools, for their integrations.
    static let adjustId = "$adjust_id"
    static let appsflyerId = "$appsflyer_id"
    static let appstackId = "$appstack_id"
    static let fbAnonId = "$fb_anon_id"
    static let firebaseAppInstanceId = "$firebase_app_instance_id"
    static let kochavaDeviceId = "$kochava_device_id"
    static let singularDeviceId = "$singular_device_id"
    static let tenjinId = "$tenjin_id"
    static let airshipChannelId = "$airship_channel_id"
    static let amplitudeDeviceId = "$amplitude_device_id"
    static let amplitudeUserId = "$amplitude_user_id"
    static let mixpanelDistinctId = "$mixpanel_distinct_id"
    static let mparticleId = "$mparticle_id"
    static let onesignalId = "$onesignal_id"
    static let onesignalUserId = "$onesignal_user_id"
    static let clevertapId = "$clevertap_id"
    static let posthogUserId = "$posthog_user_id"
    static let customerioId = "$customerio_id"
    static let iterableUserId = "$iterable_user_id"
    static let iterableCampaignId = "$iterable_campaign_id"
    static let iterableTemplateId = "$iterable_template_id"
    static let brazeAliasName = "$braze_alias_name"
    static let brazeAliasLabel = "$braze_alias_label"

    /// App-set keys that describe this install rather than the person using
    /// it, so they survive sign-out. Every other app-set key — including all
    /// custom ones — belongs to the customer it was set for.
    static let deviceScoped: Set<String> = [
        pushToken, idfa, idfv, ip, attStatus, mediaSource, campaign, adGroup, ad, keyword,
        adServicesToken, creative,
        adjustId, appsflyerId, appstackId, fbAnonId, firebaseAppInstanceId, kochavaDeviceId, singularDeviceId, tenjinId, airshipChannelId, amplitudeDeviceId,
    ]
}
