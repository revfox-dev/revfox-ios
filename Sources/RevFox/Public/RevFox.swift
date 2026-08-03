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

        // get the cached api key and user id
        // if there is no api key and no user id in the cache
        // it means we need to create a new customer and send
        // it to the backend. then we need to cache everything.
        let hash = configuration.apiKey.sha256
        let storedHash = preferences.read(key: PreferencesKey.apiKeyHash)
        
        let customerId = configuration.customerId ?? anonId
        let isAnonymous = configuration.customerId == nil

        if storedHash != hash {
            wipeCache()

            preferences.write(key: PreferencesKey.apiKeyHash, value: hash)
            try keychain.write(key: KeychainKey.customerId, value: customerId)
            preferences.write(
                key: PreferencesKey.isAnonymous,
                value: isAnonymous ? "1" : "0"
            )

            syncCustomer(
                id: customerId,
                previousId: nil,
                isAnonymous: isAnonymous
            )
        } else {
            let cachedCustomerId = try keychain.read(
                key: KeychainKey.customerId
            )
            let cachedIsAnonymous =
                preferences.read(key: PreferencesKey.isAnonymous) == "1"

            if cachedCustomerId == customerId {
                if let customer = customerCache.read() {
                    emitCustomer(customer)
                }
                syncCustomer(
                    id: customerId,
                    previousId: nil,
                    isAnonymous: cachedIsAnonymous
                )
            } else {
                // TODO(resultanyildizi): identity transition (setCustomer / alias)
                assert(false)
            }
        }

        // TODO(resultanyildizi): read user from file storage
    }

    public var customerUpdates: AsyncStream<RevFoxCustomer> {
        AsyncStream { continuation in
            let id = UUID()
            continuationLock.lock()
            continuations[id] = continuation
            continuationLock.unlock()

            if let cached = customerCache.read() {
                continuation.yield(cached)
            }

            continuation.onTermination = { [weak self] _ in
                guard let self else { return }
                self.continuationLock.lock()
                self.continuations[id] = nil
                self.continuationLock.unlock()
            }
        }
    }

    private func syncCustomer(
        id: String,
        previousId: String?,
        isAnonymous: Bool
    ) {
        Task {
            do {
                let response = try await self.backendClient.sendCustomerEvent(
                    customerId: id,
                    previousId: previousId,
                    attributes: ["anonymous": isAnonymous ? "1" : "0"]
                )
                let customer = response.toPublic(isAnonymous: isAnonymous)
                self.customerCache.write(customer)
                self.emitCustomer(customer)
            } catch {
                // TODO(resultanyildizi): queue for retry (offline behavior)
                assert(false)
            }
        }
    }

    private func emitCustomer(_ customer: RevFoxCustomer) {
        continuationLock.lock()
        let snapshot = Array(continuations.values)
        continuationLock.unlock()
        for continuation in snapshot {
            continuation.yield(customer)
        }
    }

    private var configuration: RevFoxConfiguration?
    private let backendClient: BackendClient
    private let keychain: KeychainStoring
    private let preferences: PreferencesStoring
    private let customerCache: CustomerCaching

    private var continuations:
        [UUID: AsyncStream<RevFoxCustomer>.Continuation] = [:]
    private let continuationLock = NSLock()

    private var anonId: String {
        return UUID().uuidString
    }

    public var isInitialized: Bool {
        configuration != nil
    }

    private func wipeCache() {
        customerCache.clear()
        preferences.delete(key: PreferencesKey.apiKeyHash)
        preferences.delete(key: PreferencesKey.isAnonymous)
        try? keychain.delete(key: KeychainKey.customerId)
    }

    private init() {
        let preferences = SystemPreferencesStorage()
        self.preferences = preferences
        keychain = SystemKeychainStorage()
        backendClient = SystemBackendClient()
        customerCache = PreferencesCustomerCache(preferences: preferences)
    }

}
