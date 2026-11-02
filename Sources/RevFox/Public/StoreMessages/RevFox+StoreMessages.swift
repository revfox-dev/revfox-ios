//
//  RevFox+StoreMessages.swift
//  RevFox
//

import Foundation
import StoreKit

#if os(iOS)
    import UIKit
#endif

extension RevFox {

    #if os(iOS)
        /// Shows the StoreKit messages held because
        /// ``RevFoxConfiguration/showStoreMessagesAutomatically`` is `false`,
        /// oldest first. Messages of other types stay held. iOS 16 and later.
        @MainActor
        public func showStoreMessages(
            types: Set<RevFoxStoreMessageType> = Set(RevFoxStoreMessageType.allCases),
            in scene: UIWindowScene
        ) {
            guard #available(iOS 16.0, *) else { return }
            for case let message as Message in storeMessageQueue.take(types) {
                do {
                    try message.display(in: scene)
                } catch {
                    log.warn("could not show a StoreKit message: \(String(describing: error))")
                }
            }
        }
    #endif

    /// Listening to `Message.messages` is what stops iOS showing them on its
    /// own, so this only listens when the app asked to hold them.
    func startObservingStoreMessages(automatically: Bool) {
        #if os(iOS)
            guard !automatically, #available(iOS 16.0, *) else { return }
            Task { [weak self] in
                for await message in Message.messages {
                    self?.storeMessageQueue.add(message, type: RevFoxStoreMessageType(message.reason))
                }
            }
        #endif
    }
}

#if os(iOS)
    @available(iOS 16.0, *)
    extension RevFoxStoreMessageType {
        init(_ reason: Message.Reason) {
            if reason == .priceIncreaseConsent {
                self = .priceIncreaseConsent
            } else if #available(iOS 16.4, *), reason == .billingIssue {
                self = .billingIssue
            } else if #available(iOS 18.0, *), reason == .winBackOffer {
                self = .winBackOffer
            } else {
                self = .generic
            }
        }
    }
#endif
