//
//  RevFoxLogLevel.swift
//  RevFox
//

/// How much the SDK logs. Messages below the current level are dropped before
/// they are built. Set it before `initialize` to capture startup:
///
/// ```swift
/// RevFox.logLevel = .debug
/// ```
public enum RevFoxLogLevel: Int, Sendable, Comparable, CaseIterable,
    CustomStringConvertible
{
    /// Everything, including high-volume tracing.
    case verbose = 0
    /// Network requests and responses, state transitions. Use while integrating.
    case debug = 1
    /// Notable events that are part of normal operation.
    case info = 2
    /// Recoverable problems worth looking at.
    case warn = 3
    /// Failures.
    case error = 4

    public static func < (lhs: Self, rhs: Self) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var description: String {
        switch self {
        case .verbose: "VERBOSE"
        case .debug: "DEBUG"
        case .info: "INFO"
        case .warn: "WARN"
        case .error: "ERROR"
        }
    }
}

/// Receives every message at or above `RevFox.logLevel`. Replaces the default
/// handler, which writes to the unified logging system (Console / Xcode).
public typealias RevFoxLogHandler = @Sendable (
    _ level: RevFoxLogLevel, _ message: String
) -> Void
