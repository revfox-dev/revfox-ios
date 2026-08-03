import CryptoKit
import Foundation

public final class RevFox: @unchecked Sendable {
    public static let shared = RevFox()

    public func initialize(_ configuration: RevFoxConfiguration) throws {
        guard self.configuration == nil else {
            throw RevFoxError(
                code: "already_initialized",
                message: "RevFox is already initialized."
            )
        }

        try configuration.validate()

        self.configuration = configuration

        backendClient.initialize(configuration)

        // An API key identifies an app, not a rotatable secret. A different key
        // means a different app, so nothing cached for the previous one applies.
        let hash = configuration.apiKey.sha256
        if preferences.read(key: PreferencesKey.apiKeyHash) != hash {
            wipeCache()
            preferences.write(key: PreferencesKey.apiKeyHash, value: hash)
        }

        let identity = resolveIdentity(configuration: configuration)
        persist(identity)

        if let cached = customerCache.read() {
            emitCustomer(cached)
        }

        syncCustomer(identity)
    }

    public var currentCustomerId: String? {
        stateLock.withLock { identity?.id }
    }

    public var currentCustomer: RevFoxCustomer? {
        stateLock.withLock { customer }
    }

    public var customerUpdates: AsyncStream<RevFoxCustomer> {
        AsyncStream { continuation in
            let id = UUID()
            let cached = stateLock.withLock { () -> RevFoxCustomer? in
                continuations[id] = continuation
                return customer
            }

            if let cached {
                continuation.yield(cached)
            }

            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.stateLock.withLock { self.continuations[id] = nil }
            }
        }
    }

    /// Decides which customer this launch belongs to, based on the identity
    /// passed in the configuration and the one persisted by earlier launches.
    private func resolveIdentity(
        configuration: RevFoxConfiguration
    ) -> Identity {
        let storedId: String?
        do {
            storedId = try keychain.read(key: KeychainKey.customerId)
        } catch {
            storedId = nil
            log.error(
                "failed to read stored customer id: \(String(describing: error))"
            )
        }
        let storedIsAnonymous =
            preferences.read(key: PreferencesKey.isAnonymous) == "1"

        switch (configuration.customerId, storedId) {
        case let (configuredId?, storedId?) where configuredId != storedId:
            // The app identified a different customer than the one we ran as
            // last time. The backend aliases the previous id and reports
            // whether it owned purchases worth transferring.
            return Identity(
                id: configuredId,
                isAnonymous: false,
                previousId: storedId
            )
        case let (configuredId?, _):
            return Identity(id: configuredId, isAnonymous: false)
        case let (nil, storedId?):
            return Identity(id: storedId, isAnonymous: storedIsAnonymous)
        case (nil, nil):
            // Bare UUID so the same value can be handed to Apple as an
            // appAccountToken later on.
            return Identity(id: UUID().uuidString, isAnonymous: true)
        }
    }

    private func persist(_ identity: Identity) {
        if identity.previousId != nil {
            customerCache.clear()
        }

        do {
            try keychain.write(
                key: KeychainKey.customerId,
                value: identity.id
            )
        } catch {
            // A customer id that cannot be persisted means the next launch
            // starts over as a new anonymous customer.
            log.error(
                "failed to persist customer id: \(String(describing: error))"
            )
        }
        preferences.write(
            key: PreferencesKey.isAnonymous,
            value: identity.isAnonymous ? "1" : "0"
        )

        stateLock.withLock {
            self.identity = identity
            if identity.previousId != nil {
                customer = nil
            }
        }
    }

    private func syncCustomer(_ identity: Identity) {
        Task {
            do {
                let response = try await self.backendClient.sendCustomerEvent(
                    customerId: identity.id,
                    previousId: identity.previousId,
                    attributes: ["anonymous": identity.isAnonymous ? "1" : "0"]
                )
                let customer = response.toPublic(
                    isAnonymous: identity.isAnonymous
                )
                self.customerCache.write(customer)
                self.emitCustomer(customer)
            } catch {
                // Offline or backend failure is not fatal — the cached snapshot
                // stays in place and the backend catches up on a later sync.
                // TODO(resultanyildizi): queue the event for retry
                log.error(
                    "customer sync failed: \(String(describing: error))"
                )
            }
        }
    }

    private func emitCustomer(_ customer: RevFoxCustomer) {
        let continuations = stateLock.withLock { () -> [Continuation] in
            self.customer = customer
            return Array(self.continuations.values)
        }

        for continuation in continuations {
            continuation.yield(customer)
        }
    }

    private func wipeCache() {
        customerCache.clear()
        preferences.delete(key: PreferencesKey.apiKeyHash)
        preferences.delete(key: PreferencesKey.isAnonymous)
        try? keychain.delete(key: KeychainKey.customerId)

        stateLock.withLock {
            customer = nil
            identity = nil
        }
    }

    public var isInitialized: Bool {
        configuration != nil
    }

    func ensureInitialized() throws {
        guard isInitialized else {
            throw RevFoxError(
                code: "not_initialized",
                message: "Call RevFox.shared.initialize(_:) first."
            )
        }
    }

    private struct Identity {
        let id: String
        let isAnonymous: Bool
        var previousId: String?
    }

    private typealias Continuation = AsyncStream<RevFoxCustomer>.Continuation

    private var configuration: RevFoxConfiguration?
    let backendClient: BackendClient
    private let keychain: KeychainStoring
    private let preferences: PreferencesStoring
    private let customerCache: CustomerCaching

    private var identity: Identity?
    private var customer: RevFoxCustomer?
    private var continuations: [UUID: Continuation] = [:]
    private let stateLock = NSLock()

    private init() {
        let preferences = SystemPreferencesStorage()
        self.preferences = preferences
        keychain = SystemKeychainStorage()
        backendClient = SystemBackendClient()
        customerCache = PreferencesCustomerCache(preferences: preferences)
    }

}
