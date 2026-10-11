//
//  LogLevelTests.swift
//  RevFoxTests
//

import Foundation
import Testing

@testable import RevFox

/// Messages below the configured level are dropped without being built, so
/// debug-only payload dumps cost nothing in production.
@Suite("Log level")
struct LogLevelTests {

    private final class Recorder: @unchecked Sendable {
        private let lock = NSLock()
        private var _entries: [(RevFoxLogLevel, String)] = []

        var entries: [(RevFoxLogLevel, String)] { lock.withLock { _entries } }

        func record(_ level: RevFoxLogLevel, _ message: String) {
            lock.withLock { _entries.append((level, message)) }
        }
    }

    private func makeLogger(level: RevFoxLogLevel) -> (SDKLogger, Recorder) {
        let logger = SDKLogger()
        let recorder = Recorder()
        logger.level = level
        logger.handler = { recorder.record($0, $1) }
        return (logger, recorder)
    }

    @Test func defaultsToInfo() {
        #expect(SDKLogger().level == .info)
    }

    @Test func dropsMessagesBelowTheLevel() {
        let (logger, recorder) = makeLogger(level: .info)

        logger.verbose("verbose")
        logger.debug("debug")
        logger.info("info")
        logger.warn("warn")
        logger.error("error")

        #expect(recorder.entries.map(\.0) == [.info, .warn, .error])
        #expect(recorder.entries.map(\.1) == ["info", "warn", "error"])
    }

    @Test func emitsDebugWhenEnabled() {
        let (logger, recorder) = makeLogger(level: .debug)

        logger.verbose("verbose")
        logger.debug("debug")

        #expect(recorder.entries.map(\.1) == ["debug"])
    }

    @Test func doesNotBuildDroppedMessages() {
        let (logger, _) = makeLogger(level: .error)
        var built = false

        logger.debug({ built = true; return "payload" }())

        #expect(!built)
    }
}
