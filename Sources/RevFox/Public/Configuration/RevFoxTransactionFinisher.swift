//
//  RevFoxTransactionFinisher.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

public enum RevFoxTransactionFinisher: String, Sendable, Codable {
    case automatic = "AUTOMATIC"  // managed mode — SDK calls Apple's Transaction.finish()
    case manual = "MANUAL"  // observer mode — consumer calls finish themselves
}
