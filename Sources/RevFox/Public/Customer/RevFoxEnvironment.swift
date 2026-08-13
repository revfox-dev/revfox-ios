//
//  RevFoxEnvironment.swift
//  RevFox
//

/// Which App Store a purchase was made against.
///
/// Xcode and TestFlight builds both verify as ``sandbox``, so this is a
/// two-value question rather than a description of how the app was built.
public enum RevFoxEnvironment: String, Sendable, Codable {
    case production = "PRODUCTION"
    case sandbox = "SANDBOX"
}

extension RevFoxEnvironment {
    /// StoreKit also reports `XCODE`, which the backend stores as sandbox:
    /// anything that is not production is.
    init(storeKit value: String) {
        self = value.uppercased() == "PRODUCTION" ? .production : .sandbox
    }
}
