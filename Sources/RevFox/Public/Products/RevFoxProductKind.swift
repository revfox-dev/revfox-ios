//
//  RevFoxProductKind.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

public enum RevFoxProductKind: String, Sendable, Codable {
    case consumable = "CONSUMABLE"
    case nonConsumable = "NON_CONSUMABLE"
    case autoRenewableSubscription = "AUTO_RENEWABLE_SUBSCRIPTION"
    case nonRenewableSubscription = "NON_RENEWABLE_SUBSCRIPTION"
}
