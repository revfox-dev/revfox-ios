import CryptoKit
import Foundation

#if canImport(UIKit)
    import UIKit
#endif

public final class RevFox: @unchecked Sendable {
    public static let shared = RevFox()

    /// Reported to the backend as `$sdk_version`. Keep in step with the
    /// podspec.
    static let sdkVersion = "0.1.0"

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

        let transition = identityStore.resolve(
            configuredId: configuration.customerId
        )
        persist(transition)

        if let cached = customerCache.read() {
            emitCustomer(cached.expired(at: Date()))
        }

        syncCustomer(transition)
        startObservingTransactions()
        startObservingForeground()
        startObservingPurchaseIntents()
        startObservingStoreMessages(
            automatically: configuration.showStoreMessagesAutomatically
        )
    }

    /// Whether setting an install's ID in an attribution tool, such as
    /// ``setAdjustID(_:)`` or ``setAppsflyerID(_:)``, also sends the device's
    /// IDFV, as ``collectDeviceIdentifiers()`` does. Those tools match
    /// purchases to installs by device ID. On by default; turn it off to keep
    /// Device ID out of your app's privacy label.
    public var automaticDeviceIdentifierCollectionEnabled: Bool {
        get { stateLock.withLock { automaticDeviceIdentifierCollection } }
        set { stateLock.withLock { automaticDeviceIdentifierCollection = newValue } }
    }

    public var currentCustomerId: String? {
        stateLock.withLock { identity?.id }
    }

    func currentIdentity() -> CustomerIdentityStore.Identity? {
        stateLock.withLock { identity }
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

    func persist(_ transition: CustomerIdentityStore.Transition) {
        let identity = transition.identity

        if transition.discardsCachedCustomer {
            customerCache.clear()
        }

        identityStore.persist(identity)
        attributeStore.adopt(
            customerId: identity.id,
            previousId: transition.previousId
        )

        // Remembered until it succeeds, so purchases an anonymous session made
        // cannot be stranded by a sign-in that happened offline.
        switch transition {
        case let .merged(_, previousId):
            preferences.write(key: PreferencesKey.carryOverFrom, value: previousId)
        case .replaced:
            preferences.delete(key: PreferencesKey.carryOverFrom)
        case .unchanged:
            break
        }

        stateLock.withLock {
            self.identity = identity
            if transition.discardsCachedCustomer {
                customer = nil
            }
        }
    }

    /// Tells the backend who this install is running as, and returns the
    /// customer it answers with.
    func requestCustomer(
        _ transition: CustomerIdentityStore.Transition
    ) async throws -> RevFoxCustomer {
        let identity = transition.identity
        let attributes = await pendingAttributes(for: transition)
        let response = try await backendClient.sendCustomerEvent(
            customerId: identity.id,
            environment: storeEnvironment.current,
            attributes: attributes.isEmpty ? nil : attributes
        )
        attributeStore.markSynced(attributes, customerId: identity.id)
        return response.toPublic(isAnonymous: identity.isAnonymous)
    }

    /// The attributes the backend has not yet accepted for this customer.
    func pendingAttributes(
        for transition: CustomerIdentityStore.Transition
    ) async -> [String: String] {
        let identity = transition.identity
        var collected = await deviceAttributes.collect()
        if preferences.read(key: PreferencesKey.deviceIdentifiersCollected) == nil {
            collected = collected.filter { !AttributeKey.deviceDetails.contains($0.key) }
        }
        collected[AttributeKey.anonymous] = identity.isAnonymous ? "true" : "false"
        return attributeStore.pending(
            collected: collected,
            customerId: identity.id,
            previousId: transition.previousId
        )
    }

    /// Sends attributes the app just set. Calls that arrive while a send is in
    /// flight are folded into one more send once it lands, so a burst of
    /// setters costs at most two requests.
    func syncAttributes() {
        guard isInitialized else { return }
        let starts = stateLock.withLock { () -> Bool in
            guard !isSyncingAttributes else {
                attributeSyncQueued = true
                return false
            }
            isSyncingAttributes = true
            return true
        }
        guard starts else { return }

        Task {
            repeat {
                guard let identity = self.currentIdentity() else { break }
                let transition = CustomerIdentityStore.Transition.unchanged(identity)
                guard await !self.pendingAttributes(for: transition).isEmpty
                else { continue }
                do {
                    self.apply(
                        try await self.requestCustomer(transition),
                        for: identity
                    )
                } catch {
                    // Still pending; the next launch or foreground sends it.
                    log.warn(
                        "attribute sync failed: \(String(describing: error))"
                    )
                }
            } while self.stateLock.withLock { () -> Bool in
                guard attributeSyncQueued else {
                    isSyncingAttributes = false
                    return false
                }
                attributeSyncQueued = false
                return true
            }
        }
    }

    private func syncCustomer(_ transition: CustomerIdentityStore.Transition) {
        Task {
            do {
                self.apply(
                    try await self.requestCustomer(transition),
                    for: transition.identity
                )
            } catch {
                // Offline or backend failure is not fatal. The device still
                // knows what StoreKit says it owns, which is the answer until
                // the backend catches up on a later sync.
                log.error("customer sync failed: \(String(describing: error))")
                await self.showLocalCustomer(for: transition.identity)
                return
            }
            await self.carryOverPurchases(for: transition.identity)
        }
    }

    /// Moves what an anonymous session bought onto the customer it became, and
    /// returns the customer read back afterwards — or `nil` when nothing moved.
    @discardableResult
    func carryOverPurchases(
        for identity: CustomerIdentityStore.Identity
    ) async -> RevFoxCustomer? {
        guard let previousId = preferences.read(key: PreferencesKey.carryOverFrom),
            let context = currentContext(),
            context.customerId == identity.id
        else { return nil }

        let result = await purchaseRestorer.carryOver(
            from: previousId,
            context: context
        )
        if result.isComplete,
            currentIdentity()?.id == identity.id,
            preferences.read(key: PreferencesKey.carryOverFrom) == previousId
        {
            preferences.delete(key: PreferencesKey.carryOverFrom)
        }
        guard result.linked > 0 else { return nil }

        do {
            let customer = try await requestCustomer(.unchanged(identity))
            apply(customer, for: identity)
            return customer
        } catch {
            log.error(
                "could not read the customer back after carrying purchases over: \(String(describing: error))"
            )
            return nil
        }
    }

    /// Shows what the device can prove without caching it, so the next launch
    /// still starts from the backend's last answer.
    private func showLocalCustomer(for identity: CustomerIdentityStore.Identity) async {
        let local = await localCustomer(
            customerId: identity.id,
            isAnonymous: identity.isAnonymous
        )
        guard currentIdentity()?.id == identity.id, currentCustomer != local else {
            return
        }
        emitCustomer(local)
    }

    /// The customer as StoreKit sees them, on top of the last snapshot.
    ///
    /// A product the snapshot lists but `currentEntitlements` does not is looked
    /// up on its own: an upgraded, expired or refunded transaction is left out
    /// of the entitlements, and only its latest transaction says so. A product
    /// with no transaction on this Apple ID, bought elsewhere, keeps its row.
    func localCustomer(
        customerId: String,
        isAnonymous: Bool,
        including extra: (any StoreTransactionRepresenting)? = nil
    ) async -> RevFoxCustomer {
        let cached = cachedCustomer
        var local = await transactionFeed.currentEntitlements().compactMap(\.verified)
        if let extra { local.append(extra) }

        let known = Set(local.map(\.productId))
        let unexplained = Set(
            (cached?.purchases ?? [])
                .filter { $0.store == "APP_STORE" && !known.contains($0.productId) }
                .map(\.productId)
        )
        for productId in unexplained.sorted() {
            if let latest = await transactionFeed.latest(for: productId)?.verified {
                local.append(latest)
            }
        }

        return OfflineCustomerBuilder(benefitMap: benefitMap).build(
            customerId: customerId,
            isAnonymous: isAnonymous,
            cached: cached,
            entitlements: local
        )
    }

    /// Re-reads the customer every time the app comes back to the foreground.
    ///
    /// Renewals, expiries, refunds and purchases made on another device all
    /// land on the backend while this process is asleep. Without this, the
    /// snapshot cached at launch is the only thing a paywall ever sees.
    private func startObservingForeground() {
        #if canImport(UIKit)
            foregroundObserver = notificationCenter.addObserver(
                forName: UIApplication.didBecomeActiveNotification,
                object: nil,
                queue: nil
            ) { [weak self] _ in
                self?.refreshCustomer()
            }
        #endif
    }

    func refreshCustomer() {
        guard let identity = currentIdentity() else { return }
        // `.unchanged`, never `.merged`: a refresh reports who we already are.
        syncCustomer(.unchanged(identity))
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

    /// Applies a customer only while it still describes who we are.
    ///
    /// The launch sync runs detached and can finish after `setCustomer(id:)`
    /// has already moved on. Applying its answer then would put the previous
    /// customer's entitlements back.
    func apply(
        _ customer: RevFoxCustomer,
        for identity: CustomerIdentityStore.Identity
    ) {
        let currentId = currentIdentity()?.id
        guard currentId == identity.id else {
            log.info(
                "discarding a customer for \(identity.id); the current customer is now \(currentId ?? "none")"
            )
            return
        }
        apply(customer)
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
        preferences.delete(key: PreferencesKey.carryOverFrom)
        identityStore.clear()
        // Only what was sent. Values the app set — possibly before
        // `initialize(_:)`, on a first launch — still apply.
        attributeStore.resetSync()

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
                environment: storeEnvironment.current,
                finishesTransactions: configuration.transactionFinisher
                    == .automatic
            )
        }
    }

    private typealias Continuation = AsyncStream<RevFoxCustomer>.Continuation

    private var configuration: RevFoxConfiguration?
    let backendClient: BackendClient
    let identityStore: CustomerIdentityStore
    let preferences: PreferencesStoring
    /// Where the app transaction comes from; replaced in tests.
    var appTransactionSource: @Sendable () async throws -> RevFoxAppTransaction = systemAppTransaction
    /// Where the AdServices attribution token comes from; replaced in tests.
    var adServicesTokenSource: @Sendable () throws -> String? = systemAdServicesToken
    /// Where the IDFA and the tracking answer come from; replaced in tests.
    var advertisingIdentifierSource: @Sendable () -> String? = { AdvertisingIdentifier.idfa() }
    var trackingStatusSource: @Sendable () -> RevFoxTrackingAuthorizationStatus? = {
        AdvertisingIdentifier.trackingStatus()
    }
    /// Where the IDFV comes from; replaced in tests, which also run on macOS.
    var vendorIdentifierSource: @MainActor @Sendable () -> String? = {
        #if canImport(UIKit)
            UIDevice.current.identifierForVendor?.uuidString
        #else
            nil
        #endif
    }
    private let notificationCenter: NotificationCenter
    private let storeEnvironment: StoreEnvironmentProviding
    private let deviceAttributes: DeviceAttributesProviding
    let attributeStore: AttributeStoring
    private let customerCache: CustomerCaching
    let transactionLedger: TransactionLedgering
    let benefitMap: BenefitMapStoring
    let transactionFeed: TransactionFeeding
    let transactionSubmitter: TransactionSubmitter
    let purchaseIntentRelay = PurchaseIntentRelay()
    let storeMessageQueue = StoreMessageQueue()
    /// Implicitly unwrapped so `self` becomes available before it is built —
    /// the observer's callbacks need it. Assigned at the end of `init` and
    /// never read before then.
    private(set) var transactionObserver: TransactionObserver!
    private(set) var purchaseRestorer: PurchaseRestorer!

    private var foregroundObserver: NSObjectProtocol?

    private var identity: CustomerIdentityStore.Identity?
    private var customer: RevFoxCustomer?
    private var continuations: [UUID: Continuation] = [:]
    private var isSyncingAttributes = false
    private var attributeSyncQueued = false
    private var automaticDeviceIdentifierCollection = true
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
        transactionFeed: TransactionFeeding,
        notificationCenter: NotificationCenter = .default,
        storeEnvironment: StoreEnvironmentProviding = BundleStoreEnvironment(),
        deviceAttributes: DeviceAttributesProviding = SystemDeviceAttributes()
    ) {
        self.preferences = preferences
        self.storeEnvironment = storeEnvironment
        self.deviceAttributes = deviceAttributes
        attributeStore = PreferencesAttributeStore(preferences: preferences)
        self.notificationCenter = notificationCenter
        identityStore = CustomerIdentityStore(
            keychain: keychain,
            preferences: preferences
        )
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

        purchaseRestorer = PurchaseRestorer(
            feed: transactionFeed,
            linker: TransactionLinker(
                backendClient: backendClient,
                submitter: submitter
            ),
            backendClient: backendClient,
            ledger: transactionLedger,
            context: { [weak self] in self?.currentContext() }
        )
    }
}
