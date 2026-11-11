//
//  RevFoxPeriodType.swift
//  RevFox
//

import Foundation

/// The pricing phase of a purchase's latest period.
public enum RevFoxPeriodType: String, Sendable, Codable, Hashable {
    /// Full price, or a one-time purchase.
    case normal = "NORMAL"
    /// A free trial.
    case trial = "TRIAL"
    /// An introductory price.
    case intro = "INTRO"
    /// A promotional offer, offer code or win-back offer, or access granted
    /// from the RevFox panel or server API.
    case promotional = "PROMOTIONAL"
    /// A Google Play prepaid plan, for a customer who also buys on Android.
    case prepaid = "PREPAID"

    /// A value this SDK does not know yet is treated as full price.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = RevFoxPeriodType(rawValue: raw.uppercased()) ?? .normal
    }
}
