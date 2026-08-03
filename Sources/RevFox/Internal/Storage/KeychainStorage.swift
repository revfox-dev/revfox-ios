//
//  KeychainStorage.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation
import Security

protocol KeychainStoring {
    func read(key: String) throws -> String?
    func write(key: String, value: String) throws
    func delete(key: String) throws
}

final class SystemKeychainStorage: KeychainStoring {

    func read(key: String) throws -> String? {
        var query = getQuery(key: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: AnyObject?

        let status = SecItemCopyMatching(query as CFDictionary, &result)
        switch status {
        case errSecSuccess:
            guard let data = result as? Data else { return nil }
            return String(data: data, encoding: .utf8)
        case errSecItemNotFound:
            return nil
        default:
            throw RevFoxError.init(
                code: "keychain_error",
                message: "Couldn't read from keychain",
                userInfo: ["status": String(status)]
            )
        }
    }

    func write(key: String, value: String) throws {
        var query = getQuery(key: key)
        query[kSecValueData as String] = Data(value.utf8)

        let status = SecItemAdd(query as CFDictionary, nil)
        switch status {
        case errSecSuccess:
            return  // success
        case errSecDuplicateItem:
            return try update(key: key, value: value)
        default:
            throw RevFoxError.init(
                code: "keychain_error",
                message: "Couldn't write to keychain",
                userInfo: ["status": String(status)]
            )
        }
    }

    func delete(key: String) throws {
        let query = getQuery(key: key)

        let status = SecItemDelete(query as CFDictionary)
        switch status {
        case errSecSuccess, errSecItemNotFound:
            return  // success
        default:
            throw RevFoxError.init(
                code: "keychain_error",
                message: "Couldn't delete from keychain",
                userInfo: ["status": String(status)]
            )

        }
    }

    private func update(key: String, value: String) throws {
        let query = getQuery(key: key)
        
        let attributes: [String: Any] = [
            kSecValueData as String: Data(value.utf8)
        ]
        
        let status = SecItemUpdate(
            query as CFDictionary,
            attributes as CFDictionary
        )
        guard status == errSecSuccess else {
            throw RevFoxError.init(
                code: "keychain_error",
                message: "Couldn't update keychain entry",
                userInfo: ["status": String(status)]
            )
        }
    }

    private func getQuery(key: String) -> [String: Any] {
        return [
            kSecAttrService as String: "com.revfox.sdk",
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrAccount as String: key,
        ]
    }
}
