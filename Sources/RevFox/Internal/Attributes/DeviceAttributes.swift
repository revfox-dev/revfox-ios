//
//  DeviceAttributes.swift
//  RevFox
//

import Foundation
import StoreKit

#if canImport(UIKit)
    import UIKit
#endif

/// What the SDK reports about the device and app on its own. Only things the
/// platform hands over without asking the user — nothing here needs a
/// permission prompt.
protocol DeviceAttributesProviding: Sendable {
    func collect() async -> [String: String]
}

struct SystemDeviceAttributes: DeviceAttributesProviding {

    private let storefront = StorefrontLookup()

    func collect() async -> [String: String] {
        var attributes: [String: String] = [
            AttributeKey.deviceManufacturer: "Apple",
            AttributeKey.deviceModel: Self.deviceModel,
            AttributeKey.locale: Locale.current.identifier,
            AttributeKey.timezone: TimeZone.current.identifier,
            AttributeKey.installSource: Self.installSource,
        ]

        attributes[AttributeKey.sdkVersion] = Self.sdkVersion(PlatformInfoStore.shared.info)

        let info = Bundle.main.infoDictionary
        if let version = info?["CFBundleShortVersionString"] as? String {
            attributes[AttributeKey.appVersion] = version
        }
        if let build = info?["CFBundleVersion"] as? String {
            attributes[AttributeKey.appBuild] = build
        }

        if let storefront = await storefront.countryCode() {
            attributes[AttributeKey.storefront] = storefront
        }

        attributes.merge(await Self.platformAttributes()) { _, platform in
            platform
        }
        return attributes
    }

    #if canImport(UIKit)
        @MainActor
        private static func platformAttributes() -> [String: String] {
            let device = UIDevice.current
            var attributes = [
                AttributeKey.platform: platform(idiom: device.userInterfaceIdiom),
                AttributeKey.osVersion: osVersion(
                    device.systemVersion,
                    described: ProcessInfo.processInfo.operatingSystemVersionString
                ),
            ]
            if let idfv = device.identifierForVendor?.uuidString {
                attributes[AttributeKey.idfv] = idfv
            }
            return attributes
        }

        private static func platform(idiom: UIUserInterfaceIdiom) -> String {
            #if targetEnvironment(macCatalyst)
                return "macos"
            #else
                if ProcessInfo.processInfo.isiOSAppOnMac { return "macos" }
                return idiom == .pad ? "ipados" : "ios"
            #endif
        }
    #else
        private static func platformAttributes() async -> [String: String] {
            let version = ProcessInfo.processInfo.operatingSystemVersion
            return [
                AttributeKey.platform: "macos",
                AttributeKey.osVersion: osVersion(
                    "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)",
                    described: ProcessInfo.processInfo.operatingSystemVersionString
                ),
            ]
        }
    #endif

    /// The SDK the app is built with: this one's version, or a wrapper's name
    /// and version, `flutter 0.2.0`. A wrapper's release pins the version of
    /// this SDK it ships, so its own version says which this is too.
    static func sdkVersion(_ platform: RevFoxPlatformInfo?) -> String {
        guard let platform else { return RevFox.sdkVersion }
        return "\(platform.flavor) \(platform.version)"
    }

    /// The OS version with its build, `26.5.2 (Build 23F84)`, the form
    /// RevenueCat's `$deviceVersion` is imported in. The build comes from
    /// `operatingSystemVersionString` (`Version 26.5.2 (Build 23F84)`); the
    /// version alone is kept when it names none.
    static func osVersion(_ version: String, described: String) -> String {
        guard
            let start = described.range(of: "(Build "),
            let end = described[start.upperBound...].firstIndex(of: ")")
        else { return version }
        let build = described[start.upperBound..<end].trimmingCharacters(in: .whitespaces)
        return build.isEmpty ? version : "\(version) (Build \(build))"
    }

    /// The hardware identifier, such as `iPhone16,2`. The simulator reports
    /// the host's architecture instead, so ask it which device it is imitating.
    private static var deviceModel: String {
        #if targetEnvironment(simulator)
            if let model = ProcessInfo.processInfo
                .environment["SIMULATOR_MODEL_IDENTIFIER"]
            {
                return model
            }
        #endif
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafeBytes(of: &systemInfo.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// Where this build came from: `app_store`, `testflight` or `xcode`.
    ///
    /// `AppTransaction.environment` is the documented answer, but it can put
    /// an App Store sign-in in front of the user (see `BundleStoreEnvironment`).
    /// A development or ad hoc build carries its provisioning profile, and only
    /// TestFlight and development builds get a sandbox receipt.
    private static var installSource: String {
        #if targetEnvironment(simulator)
            return "xcode"
        #else
            if Bundle.main.path(
                forResource: "embedded",
                ofType: "mobileprovision"
            ) != nil {
                return "xcode"
            }
            if Bundle.main.appStoreReceiptURL?.lastPathComponent
                == "sandboxReceipt"
            {
                return "testflight"
            }
            return "app_store"
        #endif
    }
}

/// `Storefront.current` can take seconds when nobody is signed in to the App
/// Store, and every customer sync waits on attribute collection. Waits a
/// bounded time, and remembers the answer so only the first lookup can be slow.
/// A lookup that misses the deadline still lands in the cache for the next
/// sync.
final class StorefrontLookup: @unchecked Sendable {

    init(timeout: Duration = .seconds(1)) {
        self.timeout = timeout
    }

    func countryCode() async -> String? {
        if let cached = lock.withLock({ cached }) { return cached }

        return await withCheckedContinuation { continuation in
            let once = Once(continuation)
            Task {
                let code = await Storefront.current?.countryCode
                self.lock.withLock { self.cached = code }
                once.resume(code)
            }
            Task {
                try? await Task.sleep(for: self.timeout)
                once.resume(nil)
            }
        }
    }

    /// Resumes a continuation with whichever answer comes first.
    private final class Once: @unchecked Sendable {
        init(_ continuation: CheckedContinuation<String?, Never>) {
            self.continuation = continuation
        }

        func resume(_ value: String?) {
            let continuation = lock.withLock { () -> CheckedContinuation<String?, Never>? in
                defer { self.continuation = nil }
                return self.continuation
            }
            continuation?.resume(returning: value)
        }

        private var continuation: CheckedContinuation<String?, Never>?
        private let lock = NSLock()
    }

    private let timeout: Duration
    private var cached: String?
    private let lock = NSLock()
}
