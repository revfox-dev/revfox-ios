//
//  String+SHA256.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

import CryptoKit
import Foundation

extension String {
    var sha256: String {
        return SHA256.hash(data: Data(self.utf8)).map {
            String(format: "%02x", $0)
        }.joined()
    }
}
