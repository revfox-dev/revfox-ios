//
//  RevFoxPurchaseResult.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

public enum RevFoxPurchaseResult: Sendable {
    case success(transaction: RevFoxTransaction, customer: RevFoxCustomer)
    case userCancelled
    case pending
}
