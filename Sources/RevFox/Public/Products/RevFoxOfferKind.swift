//
//  RevFoxOfferKind.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 5.05.2026.
//

public enum RevFoxOfferKind: String, Sendable, Codable {
    case introductory = "INTRODUCTORY"
    case promotional = "PROMOTIONAL"
    /// For customers whose subscription lapsed. iOS 18 and later.
    case winBack = "WIN_BACK"
}
