import OSLog
import RevFox
import Security
import SwiftUI

/// Lets the harness be driven from `xcrun simctl launch --setenv`, so the flows
/// below can be exercised without tapping through the UI.
enum Launch {
    static let log = Logger(
        subsystem: "com.revfox.example",
        category: "Harness"
    )

    static func value(_ key: String) -> String? {
        guard let value = ProcessInfo.processInfo.environment[key],
            !value.isEmpty
        else { return nil }
        return value
    }
}

struct ContentView: View {
    @State private var baseURL = Launch.value("REVFOX_BASE_URL")
        ?? "http://127.0.0.1:8081"
    @State private var apiKey = Launch.value("REVFOX_API_KEY")
        ?? "rf_ios_dev_local"
    @State private var customerId = Launch.value("REVFOX_CUSTOMER_ID") ?? ""
    @State private var status = "Not initialized."
    @State private var customer: RevFoxCustomer?
    @State private var packageId = Launch.value("REVFOX_PACKAGE_ID") ?? "pro"
    @State private var package: RevFoxPackage?
    @State private var packageStatus = "No package loaded."

    var body: some View {
        NavigationStack {
            Form {
                Section("Configuration") {
                    LabeledContent("Base URL") {
                        TextField("Base URL", text: $baseURL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("API key") {
                        TextField("API key", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Customer ID") {
                        TextField("anonymous", text: $customerId)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }
                }

                Section {
                    Button("Initialize", action: initialize)
                    Button("Reset local state", role: .destructive) {
                        resetLocalState()
                    }
                } footer: {
                    Text(
                        "Reset clears the stored anonymous ID, API key hash and cached customer. Relaunch the app afterwards — initialize only runs once per process."
                    )
                }

                Section("Status") {
                    Text(status)
                        .font(.footnote.monospaced())
                    LabeledContent(
                        "isInitialized",
                        value: "\(RevFox.shared.isInitialized)"
                    )
                    LabeledContent(
                        "currentCustomerId",
                        value: RevFox.shared.currentCustomerId ?? "—"
                    )
                }

                Section("Package") {
                    LabeledContent("Identifier") {
                        TextField("pro", text: $packageId)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .multilineTextAlignment(.trailing)
                    }
                    Button("Fetch package") {
                        Task { await fetchPackage() }
                    }
                    Text(packageStatus)
                        .font(.footnote.monospaced())
                }

                if let package {
                    Section(
                        "Products in \(package.displayName ?? package.id)"
                    ) {
                        ForEach(package.products, id: \.id) { product in
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(product.title).bold()
                                    Spacer()
                                    Text(product.displayPrice)
                                }
                                Text(product.description)
                                    .font(.caption)
                                if let period = product.subscriptionPeriod {
                                    Text(
                                        "every \(period.value) \(period.unit.rawValue.lowercased())"
                                    )
                                    .font(.caption)
                                }
                                if let offer = product.introductoryOffer {
                                    Text(
                                        "intro: \(offer.paymentMode.rawValue) · \(offer.periodCount)×\(offer.period.value) \(offer.period.unit.rawValue.lowercased())"
                                    )
                                    .font(.caption)
                                }
                            }
                        }
                    }
                }

                if let customer {
                    Section("Customer") {
                        LabeledContent("id", value: customer.id)
                        LabeledContent(
                            "isAnonymous",
                            value: "\(customer.isAnonymous)"
                        )
                        LabeledContent(
                            "benefits",
                            value: customer.benefits.isEmpty
                                ? "—" : customer.benefits.joined(separator: ", ")
                        )
                    }

                    Section("Purchases (\(customer.purchases.count))") {
                        ForEach(customer.purchases, id: \.id) { purchase in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(purchase.productId).bold()
                                Text(
                                    "\(purchase.store) · active: \(purchase.isActive) · renews: \(purchase.willRenew)"
                                )
                                .font(.caption)
                                Text(
                                    "expires: \(purchase.expiresAt?.formatted() ?? "never")"
                                )
                                .font(.caption)
                            }
                        }
                    }
                }
            }
            .navigationTitle("RevFox Example")
        }
        .task {
            if Launch.value("REVFOX_RESET") != nil {
                resetLocalState()
            }
            if Launch.value("REVFOX_AUTO_INITIALIZE") != nil {
                initialize()
            }
            if Launch.value("REVFOX_AUTO_FETCH_PACKAGE") != nil {
                await fetchPackage()
            }

            for await update in RevFox.shared.customerUpdates {
                customer = update
                status = "Customer update received."
                Launch.log.notice(
                    """
                    customer update id=\(update.id, privacy: .public) \
                    anonymous=\(update.isAnonymous, privacy: .public) \
                    benefits=\(update.benefits.joined(separator: ","), privacy: .public) \
                    purchases=\(update.purchases.count, privacy: .public)
                    """
                )
            }
        }
    }

    private func initialize() {
        guard let url = URL(string: baseURL) else {
            status = "Invalid base URL."
            return
        }

        do {
            try RevFox.shared.initialize(
                RevFoxConfiguration(
                    apiKey: apiKey,
                    baseURL: url,
                    customerId: customerId.isEmpty ? nil : customerId,
                    allowInsecure: true
                )
            )
            status = "Initialized. Waiting for backend sync…"
        } catch let error as RevFoxError {
            status = "Failed: \(error.code) — \(error.message)"
        } catch {
            status = "Failed: \(error)"
        }
    }

    private func fetchPackage() async {
        packageStatus = "Fetching \(packageId)…"
        do {
            let fetched = try await RevFox.shared.fetchPackage(id: packageId)
            package = fetched
            packageStatus = "Loaded \(fetched.products.count) product(s)."
            Launch.log.notice(
                """
                package id=\(fetched.id, privacy: .public) \
                products=\(fetched.products.map(\.id).joined(separator: ","), privacy: .public) \
                prices=\(fetched.products.map(\.displayPrice).joined(separator: ","), privacy: .public)
                """
            )
        } catch let error as RevFoxError {
            package = nil
            packageStatus = "Failed: \(error.code) — \(error.message)"
            Launch.log.error(
                "package fetch failed: \(error.code, privacy: .public) \(error.message, privacy: .public)"
            )
        } catch {
            package = nil
            packageStatus = "Failed: \(error)"
        }
    }

    /// Wipes what the SDK persists, so an anonymous first launch can be
    /// reproduced without reinstalling the app.
    private func resetLocalState() {
        let defaults = UserDefaults.standard
        for key in defaults.dictionaryRepresentation().keys
        where key.hasPrefix("revfox.") {
            defaults.removeObject(forKey: key)
        }

        SecItemDelete(
            [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: "com.revfox.sdk",
            ] as CFDictionary
        )

        customer = nil
        status = "Local state cleared. Relaunch the app to initialize again."
    }
}
