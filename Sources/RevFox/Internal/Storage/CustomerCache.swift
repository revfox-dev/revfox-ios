import Foundation

protocol CustomerCaching {
    func read() -> RevFoxCustomer?
    func write(_ customer: RevFoxCustomer)
    func clear()
}

final class PreferencesCustomerCache: CustomerCaching {
    private let preferences: PreferencesStoring

    init(preferences: PreferencesStoring) {
        self.preferences = preferences
    }

    func read() -> RevFoxCustomer? {
        guard let json = preferences.read(key: PreferencesKey.cachedCustomer),
            let data = json.data(using: .utf8)
        else { return nil }
        return try? Self.decoder.decode(RevFoxCustomer.self, from: data)
    }

    func write(_ customer: RevFoxCustomer) {
        guard let data = try? Self.encoder.encode(customer),
            let json = String(data: data, encoding: .utf8)
        else { return }
        preferences.write(key: PreferencesKey.cachedCustomer, value: json)
    }

    func clear() {
        preferences.delete(key: PreferencesKey.cachedCustomer)
    }

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()
}
