//
//  RevFoxSubscriptionPeriod.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 5.05.2026.
//

public struct RevFoxSubscriptionPeriod: Sendable, Codable, Hashable {
    public let unit: RevFoxPeriodUnit
    public let value: Int

    public init(unit: RevFoxPeriodUnit, value: Int) {
        self.unit = unit
        self.value = value
    }
}

public enum RevFoxPeriodUnit: String, Sendable, Codable {
    case day = "DAY"
    case week = "WEEK"
    case month = "MONTH"
    case year = "YEAR"
}
