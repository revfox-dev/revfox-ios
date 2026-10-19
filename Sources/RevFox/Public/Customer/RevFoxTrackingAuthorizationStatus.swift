//
//  RevFoxTrackingAuthorizationStatus.swift
//  RevFox
//

/// The App Tracking Transparency answer, as reported by
/// `ATTrackingManager.trackingAuthorizationStatus`. RevFox does not link
/// AppTrackingTransparency itself; ``RevFox/collectDeviceIdentifiers()`` reads
/// it when the app links the framework, or the app maps its own value over.
public enum RevFoxTrackingAuthorizationStatus: String, Sendable, CaseIterable {
    case authorized
    case denied
    case restricted
    case notDetermined = "not_determined"
}
