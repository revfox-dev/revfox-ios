//
//  RevFox+Attributes.swift
//  RevFox
//

import Foundation

/// Attributes describe a customer on the dashboard. RevFox reports the device,
/// app and locale on its own; everything personal comes from these setters and
/// is never collected without them.
///
/// Values are saved straight away and sent with the next customer sync, which
/// starts immediately once RevFox is initialized. Nothing is lost offline —
/// unsent values go out on a later launch or foreground. They can be set
/// before ``initialize(_:)``.
///
/// Passing `nil` clears a value. Personal values — email, name, phone number
/// and custom attributes — belong to the current customer and are dropped when
/// ``clearCustomer()`` signs them out or ``setCustomer(id:)`` switches to
/// someone else. Push token, advertising and attribution values describe the
/// install and are kept.
extension RevFox {

    /// Sets custom attributes. Keys starting with `$` are reserved for RevFox
    /// and are ignored; use the dedicated setters for those.
    public func setAttributes(_ attributes: [String: String?]) {
        var accepted: [String: String?] = [:]
        for (key, value) in attributes {
            guard !key.hasPrefix(AttributeKey.reservedPrefix) else {
                log.warn("ignoring reserved attribute key \(key)")
                continue
            }
            accepted[key] = value
        }
        setAttributeValues(accepted)
    }

    public func setEmail(_ email: String?) {
        setAttributeValues([AttributeKey.email: email])
    }

    /// The name shown as the customer's profile title.
    public func setDisplayName(_ displayName: String?) {
        setAttributeValues([AttributeKey.displayName: displayName])
    }

    /// In E.164 format, such as `+905551234567`.
    public func setPhoneNumber(_ phoneNumber: String?) {
        setAttributeValues([AttributeKey.phoneNumber: phoneNumber])
    }

    /// The APNs device token, as handed to
    /// `application(_:didRegisterForRemoteNotificationsWithDeviceToken:)`.
    public func setPushToken(_ deviceToken: Data?) {
        setAttributeValues([
            AttributeKey.pushToken: deviceToken.map { token in
                token.map { String(format: "%02x", $0) }.joined()
            }
        ])
    }

    /// The IDFA. Only set this once App Tracking Transparency is authorized.
    public func setAdvertisingIdentifier(_ idfa: String?) {
        setAttributeValues([AttributeKey.idfa: idfa])
    }

    public func setTrackingAuthorizationStatus(
        _ status: RevFoxTrackingAuthorizationStatus
    ) {
        setAttributeValues([AttributeKey.attStatus: status.rawValue])
    }

    /// The attribution network or channel, for example from AppsFlyer or
    /// Adjust.
    public func setMediaSource(_ mediaSource: String?) {
        setAttributeValues([AttributeKey.mediaSource: mediaSource])
    }

    public func setCampaign(_ campaign: String?) {
        setAttributeValues([AttributeKey.campaign: campaign])
    }

    /// The attribution ad group or ad set.
    public func setAdGroup(_ adGroup: String?) {
        setAttributeValues([AttributeKey.adGroup: adGroup])
    }

    /// The attribution ad or creative.
    public func setAd(_ ad: String?) {
        setAttributeValues([AttributeKey.ad: ad])
    }

    /// The attribution creative.
    public func setCreative(_ creative: String?) {
        setAttributeValues([AttributeKey.creative: creative])
    }

    /// The attribution keyword, for example from Apple Search Ads.
    public func setKeyword(_ keyword: String?) {
        setAttributeValues([AttributeKey.keyword: keyword])
    }

    /// `nil` is stored as an empty string, which is how the backend clears a
    /// value.
    func setAttributeValues(_ values: [String: String?]) {
        guard !values.isEmpty else { return }
        let customerId = currentCustomerId
        for (key, value) in values {
            attributeStore.set(value ?? "", for: key, customerId: customerId)
        }
        syncAttributes()
    }
}
