//
//  Fakes.swift
//  RevFoxTests
//

import Foundation
import StoreKit

@testable import RevFox

// MARK: - Storage

final class InMemoryPreferences: PreferencesStoring, @unchecked Sendable {
    func read(key: String) -> String? {
        lock.withLock { values[key] }
    }

    func write(key: String, value: String) {
        lock.withLock { values[key] = value }
    }

    func delete(key: String) {
        _ = lock.withLock { values.removeValue(forKey: key) }
    }

    private var values: [String: String] = [:]
    private let lock = NSLock()
}

final class InMemoryKeychain: KeychainStoring, @unchecked Sendable {
    func read(key: String) throws -> String? {
        lock.withLock { values[key] }
    }

    func write(key: String, value: String) throws {
        lock.withLock { values[key] = value }
    }

    func delete(key: String) throws {
        _ = lock.withLock { values.removeValue(forKey: key) }
    }

    private var values: [String: String] = [:]
    private let lock = NSLock()
}

final class InMemoryCustomerCache: CustomerCaching, @unchecked Sendable {
    init(seed: RevFoxCustomer? = nil) {
        customer = seed
    }

    func read() -> RevFoxCustomer? {
        lock.withLock { customer }
    }

    func write(_ customer: RevFoxCustomer) {
        lock.withLock { self.customer = customer }
    }

    func clear() {
        lock.withLock { customer = nil }
    }

    private var customer: RevFoxCustomer?
    private let lock = NSLock()
}

// MARK: - Store transactions

/// A transaction the tests can construct, which `StoreKit.Transaction` cannot be.
final class FakeStoreTransaction: StoreTransactionRepresenting, @unchecked Sendable {
    let id: UInt64
    let originalId: UInt64
    let productId: String
    let purchasedAt: Date
    let expiresAt: Date?
    let revokedAt: Date?
    let isUpgraded: Bool
    let ownership: RevFoxOwnershipKind
    let periodType: RevFoxPeriodType
    let environment: String
    let appAccountToken: UUID?
    let jws: String

    init(
        id: UInt64,
        originalId: UInt64? = nil,
        productId: String = "pro_monthly",
        purchasedAt: Date = Date(timeIntervalSince1970: 1_000_000),
        expiresAt: Date? = nil,
        revokedAt: Date? = nil,
        isUpgraded: Bool = false,
        ownership: RevFoxOwnershipKind = .purchased,
        periodType: RevFoxPeriodType = .normal,
        environment: String = "XCODE",
        appAccountToken: UUID? = nil,
        jws: String = "signed-payload"
    ) {
        self.id = id
        self.originalId = originalId ?? id
        self.productId = productId
        self.purchasedAt = purchasedAt
        self.expiresAt = expiresAt
        self.revokedAt = revokedAt
        self.isUpgraded = isUpgraded
        self.ownership = ownership
        self.periodType = periodType
        self.environment = environment
        self.appAccountToken = appAccountToken
        self.jws = jws
    }

    private(set) var finishCount = 0
    var didFinish: Bool { lock.withLock { finishCount > 0 } }

    func finish() async {
        lock.withLock { finishCount += 1 }
    }

    private let lock = NSLock()
}

final class FakeTransactionFeed: TransactionFeeding, @unchecked Sendable {

    init(
        pending: [StoreTransactionResult] = [],
        owned: [StoreTransactionResult] = [],
        streamed: [StoreTransactionResult] = [],
        ownedAfterSync: [StoreTransactionResult]? = nil,
        syncError: Error? = nil,
        latest: [String: StoreTransactionResult] = [:]
    ) {
        self.pending = pending
        self.owned = owned
        self.latestByProduct = latest
        self.streamed = streamed
        self.ownedAfterSync = ownedAfterSync
        self.syncError = syncError
    }

    var pending: [StoreTransactionResult]
    var streamed: [StoreTransactionResult]
    /// What a refresh turns up, when the first read found nothing.
    var ownedAfterSync: [StoreTransactionResult]?
    var syncError: Error?

    private(set) var syncCount = 0

    var updates: AsyncStream<StoreTransactionResult> {
        AsyncStream { [streamed] continuation in
            for result in streamed {
                continuation.yield(result)
            }
            continuation.finish()
        }
    }

    func unfinished() async -> [StoreTransactionResult] { pending }

    func currentEntitlements() async -> [StoreTransactionResult] {
        lock.withLock { owned }
    }

    /// The latest transaction per product, for products `owned` leaves out.
    var latestByProduct: [String: StoreTransactionResult]

    func latest(for productId: String) async -> StoreTransactionResult? {
        lock.withLock { latestByProduct[productId] }
    }

    func setOwned(_ results: [StoreTransactionResult]) {
        lock.withLock { owned = results }
    }

    func sync() async throws {
        lock.withLock { syncCount += 1 }
        if let syncError { throw syncError }
        if let ownedAfterSync {
            lock.withLock { owned = ownedAfterSync }
        }
    }

    private var owned: [StoreTransactionResult]
    private let lock = NSLock()
}

struct FakeStoreEnvironment: StoreEnvironmentProviding {
    var current: RevFoxEnvironment = .production
}

// MARK: - Store products

/// A product the tests can construct, which `StoreKit.Product` cannot be.
struct FakeStoreProduct: StoreProductRepresenting {
    var id: String = "pro_monthly"
    var type: Product.ProductType = .autoRenewable
    var displayName: String = "Pro Monthly"
    var description: String = "Everything, every month"
    var price: Decimal = 9.99
    var displayPrice: String = "$9.99"
    var priceFormatStyle: Decimal.FormatStyle.Currency = .init(
        code: "USD",
        locale: Locale(identifier: "en_US")
    )
    var isFamilyShareable: Bool = false
    var subscription: FakeStoreSubscription?

    var subscriptionInfo: (any StoreSubscriptionRepresenting)? { subscription }

    init(
        id: String = "pro_monthly",
        type: Product.ProductType = .autoRenewable,
        displayName: String = "Pro Monthly",
        description: String = "Everything, every month",
        price: Decimal = 9.99,
        displayPrice: String = "$9.99",
        priceFormatStyle: Decimal.FormatStyle.Currency = .init(
            code: "USD",
            locale: Locale(identifier: "en_US")
        ),
        isFamilyShareable: Bool = false,
        subscriptionInfo: FakeStoreSubscription? = nil
    ) {
        self.id = id
        self.type = type
        self.displayName = displayName
        self.description = description
        self.price = price
        self.displayPrice = displayPrice
        self.priceFormatStyle = priceFormatStyle
        self.isFamilyShareable = isFamilyShareable
        subscription = subscriptionInfo
    }
}

struct FakeStoreSubscription: StoreSubscriptionRepresenting {
    var groupId: String = "group-1"
    var periodUnit: Product.SubscriptionPeriod.Unit = .month
    var periodValue: Int = 1
    var introductoryOffer: FakeStoreOffer?
    var promotionalOffers: [FakeStoreOffer] = []

    var winBackOffers: [FakeStoreOffer] = []

    var introductory: (any StoreOfferRepresenting)? { introductoryOffer }
    var promotional: [any StoreOfferRepresenting] { promotionalOffers }
    var winBack: [any StoreOfferRepresenting] { winBackOffers }

    init(
        groupId: String = "group-1",
        periodUnit: Product.SubscriptionPeriod.Unit = .month,
        periodValue: Int = 1,
        introductory: FakeStoreOffer? = nil,
        promotional: [FakeStoreOffer] = [],
        winBack: [FakeStoreOffer] = []
    ) {
        self.groupId = groupId
        self.periodUnit = periodUnit
        self.periodValue = periodValue
        introductoryOffer = introductory
        promotionalOffers = promotional
        winBackOffers = winBack
    }
}

struct FakeStoreOffer: StoreOfferRepresenting {
    var id: String?
    var type: Product.SubscriptionOffer.OfferType = .promotional
    var paymentMode: Product.SubscriptionOffer.PaymentMode = .payUpFront
    var price: Decimal = 4.99
    var displayPrice: String = "$4.99"
    var periodUnit: Product.SubscriptionPeriod.Unit = .month
    var periodValue: Int = 1
    var periodCount: Int = 1
}

// MARK: - Backend

/// Answers purchase events with whatever the test queued, and records what it
/// was asked.
final class FakeBackendClient: BackendClient, @unchecked Sendable {

    enum PurchaseAnswer {
        case success(PurchaseResponseBody)
        case failure(RevFoxError)
    }

    enum CustomerAnswer {
        case success(CustomerResponseBody)
        case failure(RevFoxError)
    }

    enum TransferAnswer {
        case success(TransferResponseBody)
        case failure(RevFoxError)
    }

    init(
        purchaseAnswer: PurchaseAnswer = .failure(.offline),
        transferAnswer: TransferAnswer = .failure(.offline)
    ) {
        _purchaseAnswer = purchaseAnswer
        _transferAnswer = transferAnswer
    }

    var purchaseAnswer: PurchaseAnswer {
        get { lock.withLock { _purchaseAnswer } }
        set { lock.withLock { _purchaseAnswer = newValue } }
    }

    /// The package each purchase request reported, in order.
    var purchasePackageIds: [String?] {
        lock.withLock { _purchasePackageIds }
    }

    var purchaseRequests: [(customerId: String, jws: String)] {
        lock.withLock { _purchaseRequests }
    }

    var customerAnswer: CustomerAnswer {
        get { lock.withLock { _customerAnswer } }
        set { lock.withLock { _customerAnswer = newValue } }
    }

    var customerRequests:
        [(customerId: String, environment: String)]
    {
        lock.withLock { _customerRequests }
    }

    /// What each customer event carried, in arrival order. `nil` when it
    /// carried nothing.
    var customerAttributes: [[String: String]?] {
        lock.withLock { _customerAttributes }
    }

    var transferAnswer: TransferAnswer {
        get { lock.withLock { _transferAnswer } }
        set { lock.withLock { _transferAnswer = newValue } }
    }

    var transferRequests: [(customerId: String, jws: String)] {
        lock.withLock { _transferRequests }
    }

    /// Answers consumed one per call, for tests that need transfers to differ.
    /// Falls back to `transferAnswer` once exhausted.
    var transferAnswerSequence: [TransferAnswer] {
        get { lock.withLock { _transferAnswerSequence } }
        set { lock.withLock { _transferAnswerSequence = newValue } }
    }

    /// Suspends until at least `count` customer events have arrived.
    ///
    /// `initialize(_:)` fires one on a detached task, so a test that asserts on
    /// requests it triggered itself has to let that one land first, or the two
    /// race. Sleeps rather than yields: `Task.yield()` does not suspend, so
    /// under a loaded suite a spin loop can exhaust its iterations without the
    /// other task ever being scheduled. Bounded so a wrong expectation fails
    /// the test rather than hanging it.
    func waitForCustomerRequests(_ count: Int) async {
        for _ in 0..<2000 where customerRequests.count < count {
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
    }

    var packagesAnswer: PackagesResponseBody?

    func initialize(_ configuration: RevFoxConfiguration) {}

    func sendCustomerEvent(
        customerId: String,
        environment: RevFoxEnvironment,
        attributes: [String: String]?
    ) async throws -> CustomerResponseBody {
        let answer = lock.withLock { () -> CustomerAnswer in
            _customerRequests.append(
                (customerId, environment.rawValue)
            )
            _customerAttributes.append(attributes)
            return _customerAnswer
        }

        switch answer {
        case let .success(body): return body
        case let .failure(error): throw error
        }
    }

    func sendTransferEvent(customerId: String, jws: String) async throws
        -> TransferResponseBody
    {
        let answer = lock.withLock { () -> TransferAnswer in
            _transferRequests.append((customerId, jws))
            if !_transferAnswerSequence.isEmpty {
                return _transferAnswerSequence.removeFirst()
            }
            return _transferAnswer
        }

        switch answer {
        case let .success(body): return body
        case let .failure(error): throw error
        }
    }

    func sendPurchaseEvent(
        customerId: String,
        jws: String,
        presentedPackageId: String?
    ) async throws -> PurchaseResponseBody {
        let answer = lock.withLock { () -> PurchaseAnswer in
            _purchaseRequests.append((customerId, jws))
            _purchasePackageIds.append(presentedPackageId)
            return _purchaseAnswer
        }

        switch answer {
        case let .success(body): return body
        case let .failure(error): throw error
        }
    }

    func sendPackagesEvent(ids: [String]) async throws -> PackagesResponseBody {
        guard let packagesAnswer else { throw RevFoxError.offline }
        return packagesAnswer
    }

    /// What signing a promotional offer answers; `nil` behaves as offline.
    var promotionalOfferAnswer: PromotionalOfferResponseBody? {
        get { lock.withLock { _promotionalOfferAnswer } }
        set { lock.withLock { _promotionalOfferAnswer = newValue } }
    }

    var promotionalOfferRequests:
        [(customerId: String, productId: String, offerId: String, appAccountToken: UUID?)]
    {
        lock.withLock { _promotionalOfferRequests }
    }

    func sendPromotionalOfferEvent(
        customerId: String,
        productId: String,
        offerId: String,
        appAccountToken: UUID?
    ) async throws -> PromotionalOfferResponseBody {
        let answer = lock.withLock { () -> PromotionalOfferResponseBody? in
            _promotionalOfferRequests.append((customerId, productId, offerId, appAccountToken))
            return _promotionalOfferAnswer
        }
        guard let answer else { throw RevFoxError.offline }
        return answer
    }

    private var _promotionalOfferAnswer: PromotionalOfferResponseBody?
    private var _promotionalOfferRequests:
        [(customerId: String, productId: String, offerId: String, appAccountToken: UUID?)] = []

    private var _purchaseAnswer: PurchaseAnswer
    private var _purchaseRequests: [(customerId: String, jws: String)] = []
    private var _purchasePackageIds: [String?] = []
    private var _customerAnswer: CustomerAnswer = .failure(.offline)
    private var _customerRequests:
        [(customerId: String, environment: String)] = []
    private var _customerAttributes: [[String: String]?] = []
    private var _transferAnswer: TransferAnswer
    private var _transferRequests: [(customerId: String, jws: String)] = []
    private var _transferAnswerSequence: [TransferAnswer] = []
    private let lock = NSLock()
}

// MARK: - Builders

extension RevFoxError {
    /// No HTTP response at all — the shape a network failure takes.
    static let offline = RevFoxError(
        code: "network_failure",
        message: "offline"
    )

    static func http(_ status: Int) -> RevFoxError {
        RevFoxError(
            code: "http_\(status)",
            message: "HTTP \(status)",
            userInfo: [RevFoxError.httpStatusKey: "\(status)"]
        )
    }

    /// The shape the backend's plain-text validation failures arrive in, once
    /// `mapErrorResponse` has failed to decode them as JSON.
    static func badRequest(_ message: String) -> RevFoxError {
        RevFoxError(
            code: "http_400",
            message: message,
            userInfo: [RevFoxError.httpStatusKey: "400"]
        )
    }
}

extension TransactionResponseBody {
    static func stub(
        id: String,
        originalTransactionId: String? = nil,
        customerId: String = "customer-1",
        productId: String = "pro_monthly",
        benefits: [String]? = ["pro"]
    ) -> TransactionResponseBody {
        TransactionResponseBody(
            id: id,
            originalTransactionId: originalTransactionId ?? id,
            customerId: customerId,
            ownerId: customerId,
            accountId: nil,
            environment: "XCODE",
            store: "APP_STORE",
            productId: productId,
            productDisplayName: "Pro Monthly",
            country: "US",
            purchasedAtMs: 1_000_000_000,
            expiresAtMs: nil,
            price: 9.99,
            priceInPurchasedCurrency: 9.99,
            amountPaid: 9.99,
            currency: "USD",
            type: "NEW_SUB",
            renewalNumber: 1,
            commissionPercentage: 0.3,
            taxPercentage: 0,
            benefits: benefits
        )
    }
}

extension CustomerResponseBody {
    static func stub(
        customerId: String = "customer-1",
        hadPurchases: Bool? = nil,
        benefits: [String]? = nil,
        purchases: [PurchaseStatusResponseBody]? = nil
    ) -> CustomerResponseBody {
        CustomerResponseBody(
            success: true,
            eventType: "CUSTOMER",
            customerId: customerId,
            hadPurchases: hadPurchases,
            benefits: benefits,
            purchases: purchases
        )
    }
}

extension TransferResponseBody {
    static func stub(
        customerId: String = "customer-2",
        from: String = "customer-1"
    ) -> TransferResponseBody {
        TransferResponseBody(
            success: true,
            eventType: "TRANSFER",
            customerId: customerId,
            transfer: TransferRecordResponseBody(
                id: "transfer-1",
                projectId: "project-1",
                transferedFrom: from,
                transferedTo: customerId,
                date: 1_000_000_000
            )
        )
    }
}

extension PurchaseResponseBody {
    static func stub(
        customerId: String = "customer-1",
        transaction: TransactionResponseBody,
        benefits: [String]? = ["pro"],
        purchases: [PurchaseStatusResponseBody]? = nil
    ) -> PurchaseResponseBody {
        PurchaseResponseBody(
            success: true,
            eventType: "PURCHASE",
            customerId: customerId,
            transaction: transaction,
            benefits: benefits,
            purchases: purchases
        )
    }
}

extension PurchaseStatusResponseBody {
    static func stub(
        id: String,
        productId: String = "pro_monthly",
        environment: String? = "PRODUCTION",
        benefits: [String]? = ["pro"],
        isActive: Bool = true
    ) -> PurchaseStatusResponseBody {
        PurchaseStatusResponseBody(
            id: id,
            store: "APP_STORE",
            productId: productId,
            environment: environment,
            benefits: benefits,
            isActive: isActive,
            willRenew: true,
            inGracePeriod: false,
            ownership: .purchased,
            purchasedAtMs: 1_000_000_000,
            renewedAtMs: nil,
            expiresAtMs: nil,
            unsubscribedAtMs: nil,
            billingIssueDetectedAtMs: nil
        )
    }
}

extension RevFoxCustomer {
    static func stub(
        id: String = "customer-1",
        benefits: [String] = [],
        purchases: [RevFoxPurchaseStatus] = []
    ) -> RevFoxCustomer {
        RevFoxCustomer(
            id: id,
            isAnonymous: false,
            benefits: benefits,
            purchases: purchases
        )
    }
}

extension RevFoxPurchaseStatus {
    static func stub(
        id: String,
        productId: String = "pro_monthly",
        benefits: [String] = ["pro"],
        isActive: Bool = true,
        willRenew: Bool = true,
        inGracePeriod: Bool = false,
        environment: RevFoxEnvironment = .production,
        expiresAt: Date? = nil
    ) -> RevFoxPurchaseStatus {
        RevFoxPurchaseStatus(
            id: id,
            productId: productId,
            store: "APP_STORE",
            environment: environment,
            benefits: benefits,
            isActive: isActive,
            willRenew: willRenew,
            inGracePeriod: inGracePeriod,
            ownership: .purchased,
            purchasedAt: Date(timeIntervalSince1970: 1_000_000),
            renewedAt: nil,
            expiresAt: expiresAt,
            unsubscribedAt: nil,
            billingIssueDetectedAt: nil
        )
    }
}

// MARK: - Assembly

struct SubmitterHarness {
    let backend: FakeBackendClient
    let ledger: PreferencesTransactionLedger
    let benefitMap: PreferencesBenefitMapStore
    let submitter: TransactionSubmitter

    init(purchaseAnswer: FakeBackendClient.PurchaseAnswer) {
        let preferences = InMemoryPreferences()
        backend = FakeBackendClient(purchaseAnswer: purchaseAnswer)
        ledger = PreferencesTransactionLedger(preferences: preferences)
        benefitMap = PreferencesBenefitMapStore(preferences: preferences)
        submitter = TransactionSubmitter(
            backendClient: backend,
            ledger: ledger,
            benefitMap: benefitMap
        )
    }
}

struct LinkerHarness {
    let backend: FakeBackendClient
    let ledger: PreferencesTransactionLedger
    let benefitMap: PreferencesBenefitMapStore
    let submitter: TransactionSubmitter
    let linker: TransactionLinker

    init(
        transferAnswer: FakeBackendClient.TransferAnswer,
        purchaseAnswer: FakeBackendClient.PurchaseAnswer = .failure(.offline)
    ) {
        let preferences = InMemoryPreferences()
        backend = FakeBackendClient(
            purchaseAnswer: purchaseAnswer,
            transferAnswer: transferAnswer
        )
        ledger = PreferencesTransactionLedger(preferences: preferences)
        benefitMap = PreferencesBenefitMapStore(preferences: preferences)
        submitter = TransactionSubmitter(
            backendClient: backend,
            ledger: ledger,
            benefitMap: benefitMap
        )
        linker = TransactionLinker(backendClient: backend, submitter: submitter)
    }
}

// MARK: - Attributes

/// Answers at once. The real collector asks StoreKit for the storefront, which
/// a test host without an App Store account can take seconds to answer.
struct FakeDeviceAttributes: DeviceAttributesProviding {
    var attributes: [String: String] = [AttributeKey.platform: "ios"]

    func collect() async -> [String: String] { attributes }
}
