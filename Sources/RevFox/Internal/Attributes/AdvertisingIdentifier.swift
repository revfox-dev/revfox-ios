//
//  AdvertisingIdentifier.swift
//  RevFox
//

import Foundation

/// Reads the IDFA and the App Tracking Transparency answer when the app links
/// AdSupport and AppTrackingTransparency. Both are looked up by name at run
/// time, so the SDK links neither and an app without them is unaffected.
enum AdvertisingIdentifier {

    private static let zero = "00000000-0000-0000-0000-000000000000"

    /// The IDFA, or `nil` without AdSupport or when the user has not allowed
    /// tracking (Apple then answers all zeros).
    static func idfa() -> String? {
        guard
            let managerClass = NSClassFromString("ASIdentifierManager") as? NSObject.Type,
            managerClass.responds(to: NSSelectorFromString("sharedManager")),
            let manager = managerClass.perform(NSSelectorFromString("sharedManager"))?
                .takeUnretainedValue() as? NSObject,
            let identifier = manager.value(forKey: "advertisingIdentifier") as? UUID
        else { return nil }
        let value = identifier.uuidString
        return value == zero ? nil : value
    }

    /// The App Tracking Transparency answer, or `nil` without the framework.
    static func trackingStatus() -> RevFoxTrackingAuthorizationStatus? {
        let selector = NSSelectorFromString("trackingAuthorizationStatus")
        guard
            let managerClass: AnyClass = NSClassFromString("ATTrackingManager"),
            let method = class_getClassMethod(managerClass, selector)
        else { return nil }
        typealias Getter = @convention(c) (AnyClass, Selector) -> UInt
        let status = unsafeBitCast(method_getImplementation(method), to: Getter.self)(managerClass, selector)
        // ATTrackingManager.AuthorizationStatus raw values.
        switch status {
        case 0: return .notDetermined
        case 1: return .restricted
        case 2: return .denied
        case 3: return .authorized
        default: return nil
        }
    }
}
