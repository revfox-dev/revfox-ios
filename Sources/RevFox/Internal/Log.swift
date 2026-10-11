//
//  Log.swift
//  RevFox
//

import Foundation
import OSLog

/// Internal diagnostics. Consumers control verbosity through `RevFox.logLevel`
/// and can redirect output with `RevFox.logHandler`; state itself is observed
/// through `customerUpdates` and typed `RevFoxError`s.
let log = SDKLogger()

final class SDKLogger: @unchecked Sendable {
    static let defaultLevel: RevFoxLogLevel = .info

    private static let osLogger = Logger(
        subsystem: "com.revfox.sdk",
        category: "RevFox"
    )

    static let defaultHandler: RevFoxLogHandler = { level, message in
        let type: OSLogType =
            switch level {
            case .verbose, .debug: .debug
            case .info: .info
            case .warn: .default
            case .error: .error
            }
        // The consumer opted into this level, so don't redact the message.
        osLogger.log(level: type, "\(message, privacy: .public)")
    }

    private let lock = NSLock()
    private var _level: RevFoxLogLevel = SDKLogger.defaultLevel
    private var _handler: RevFoxLogHandler?

    var level: RevFoxLogLevel {
        get { lock.withLock { _level } }
        set { lock.withLock { _level = newValue } }
    }

    /// `nil` means the default handler.
    var handler: RevFoxLogHandler? {
        get { lock.withLock { _handler } }
        set { lock.withLock { _handler = newValue } }
    }

    func verbose(_ message: @autoclosure () -> String) {
        emit(.verbose, message)
    }

    func debug(_ message: @autoclosure () -> String) {
        emit(.debug, message)
    }

    func info(_ message: @autoclosure () -> String) {
        emit(.info, message)
    }

    func warn(_ message: @autoclosure () -> String) {
        emit(.warn, message)
    }

    func error(_ message: @autoclosure () -> String) {
        emit(.error, message)
    }

    private func emit(
        _ level: RevFoxLogLevel,
        _ message: () -> String
    ) {
        let (current, handler) = lock.withLock { (_level, _handler) }
        guard level >= current else { return }
        (handler ?? Self.defaultHandler)(level, message())
    }
}
