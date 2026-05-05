//
//  RevFoxError.swift
//  RevFox
//
//  Created by Nurettin Resul Tanyıldızı on 6.05.2026.
//

public struct RevFoxError: Error, Sendable, Codable, Hashable {
    public let code: String
    public let message: String
    public let userInfo: [String: String]

    public init(code: String, message: String, userInfo: [String: String] = [:])
    {
        self.code = code
        self.message = message
        self.userInfo = userInfo
    }
}
