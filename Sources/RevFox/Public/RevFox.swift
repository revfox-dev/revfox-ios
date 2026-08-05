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

        stateLock.withLock { self.configuration = configuration }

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
        startObservingTransactions()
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
                self.apply(customer)
            } catch {
                // Offline or backend failure is not fatal — the cached snapshot
                // stays in place and the backend catches up on a later sync.
                log.error(
                    "customer sync failed: \(String(describing: error))"
                )
            }
        }
    }

    /// Begins watching the store and replays anything an earlier run could not
    /// report. Both run for the life of the process.
    private func startObservingTransactions() {
        guard let observer = transactionObserver else { return }
        Task {
            await observer.start()
            await observer.drainUnfinished()
        }
    }

    func apply(_ customer: RevFoxCustomer) {
        customerCache.write(customer)
        emitCustomer(customer)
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
        transactionLedger.clear()
        benefitMap.clear()
        preferences.delete(key: PreferencesKey.apiKeyHash)
        preferences.delete(key: PreferencesKey.isAnonymous)
        try? keychain.delete(key: KeychainKey.customerId)

        stateLock.withLock {
            customer = nil
            identity = nil
        }
    }

    public var isInitialized: Bool {
        stateLock.withLock { configuration != nil }
    }

    func ensureInitialized() throws {
        guard isInitialized else {
            throw RevFoxError(
                code: "not_initialized",
                message: "Call RevFox.shared.initialize(_:) first."
            )
        }
    }

    /// Snapshot of everything the purchase paths need about the current run.
    /// `nil` before `initialize(_:)` resolves an identity.
    func currentContext() -> TransactionObserver.Context? {
        stateLock.withLock {
            guard let identity, let configuration else { return nil }
            return TransactionObserver.Context(
                customerId: identity.id,
                isAnonymous: identity.isAnonymous,
                finishesTransactions: configuration.transactionFinisher
                    == .automatic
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
    let transactionLedger: TransactionLedgering
    let benefitMap: BenefitMapStoring
    let transactionFeed: TransactionFeeding
    let transactionSubmitter: TransactionSubmitter
    /// Implicitly unwrapped so `self` becomes available before it is built —
    /// the observer's callbacks need it. Assigned at the end of `init` and
    /// never read before then.
    private(set) var transactionObserver: TransactionObserver!

    private var identity: Identity?
    private var customer: RevFoxCustomer?
    private var continuations: [UUID: Continuation] = [:]
    private let stateLock = NSLock()

    var cachedCustomer: RevFoxCustomer? { customerCache.read() }

    private convenience init() {
        let preferences = SystemPreferencesStorage()
        self.init(
            preferences: preferences,
            keychain: SystemKeychainStorage(),
            backendClient: SystemBackendClient(),
            customerCache: PreferencesCustomerCache(preferences: preferences),
            transactionLedger: PreferencesTransactionLedger(
                preferences: preferences
            ),
            benefitMap: PreferencesBenefitMapStore(preferences: preferences),
            transactionFeed: SystemTransactionFeed()
        )
    }

    init(
        preferences: PreferencesStoring,
        keychain: KeychainStoring,
        backendClient: BackendClient,
        customerCache: CustomerCaching,
        transactionLedger: TransactionLedgering,
        benefitMap: BenefitMapStoring,
        transactionFeed: TransactionFeeding
    ) {
        self.preferences = preferences
        self.keychain = keychain
        self.backendClient = backendClient
        self.customerCache = customerCache
        self.transactionLedger = transactionLedger
        self.benefitMap = benefitMap
        self.transactionFeed = transactionFeed

        let submitter = TransactionSubmitter(
            backendClient: backendClient,
            ledger: transactionLedger,
            benefitMap: benefitMap
        )
        transactionSubmitter = submitter

        // Weakly, because this object owns the observer — a strong capture here
        // would close the ring and neither would ever be released.
        transactionObserver = TransactionObserver(
            feed: transactionFeed,
            submitter: submitter,
            context: { [weak self] in self?.currentContext() },
            onCustomer: { [weak self] customer in self?.apply(customer) }
        )
    }
}
