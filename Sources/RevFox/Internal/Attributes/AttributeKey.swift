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
    static let idfv = "$idfv"
    static let installSource = "$install_source"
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
    static let attStatus = "$att_status"
    static let mediaSource = "$media_source"
    static let campaign = "$campaign"
    static let adGroup = "$ad_group"
    static let ad = "$ad"
    static let keyword = "$keyword"

    /// App-set keys that describe this install rather than the person using
    /// it, so they survive sign-out. Every other app-set key — including all
    /// custom ones — belongs to the customer it was set for.
    static let deviceScoped: Set<String> = [
        pushToken, idfa, attStatus, mediaSource, campaign, adGroup, ad, keyword,
        adServicesToken,
    ]
}
