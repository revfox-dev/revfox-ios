//
//  PreferencesStorage.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import Foundation

protocol PreferencesStoring {
    func read(key: String) -> String?
    func write(key: String, value: String)
    func delete(key: String)
}

final class SystemPreferencesStorage: PreferencesStoring {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func read(key: String) -> String? {
        return defaults.string(forKey: key)
    }

    func write(key: String, value: String) {
        defaults.set(value, forKey: key)
    }

    func delete(key: String) {
        defaults.removeObject(forKey: key)
    }
}
