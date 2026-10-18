//
//  RevFoxPlatformInfo.swift
//  RevFox
//

import Foundation

/// The SDK an app is built with when it is not this one directly, such as the
/// RevFox Flutter plugin wrapping it.
///
/// A wrapper sets it with ``RevFox/setPlatformInfo(_:)`` before
/// ``RevFox/initialize(_:)``, so customers report the wrapper as their
/// `$sdk_version`, such as `flutter 0.2.0`.
public struct RevFoxPlatformInfo: Sendable, Hashable {
    /// The wrapper's name, such as `flutter`.
    public let flavor: String
    /// The wrapper's own version.
    public let version: String

    public init(flavor: String, version: String) {
        self.flavor = flavor
        self.version = version
    }
}

extension RevFox {
    /// Names the wrapper this SDK runs under. Call it before
    /// ``initialize(_:)``; apps using RevFox directly never need it.
    public static func setPlatformInfo(_ info: RevFoxPlatformInfo?) {
        PlatformInfoStore.shared.info = info
    }
}

final class PlatformInfoStore: @unchecked Sendable {
    static let shared = PlatformInfoStore()

    var info: RevFoxPlatformInfo? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }

    private var stored: RevFoxPlatformInfo?
    private let lock = NSLock()
}
