//
//  RevFox+Logging.swift
//  RevFox
//

extension RevFox {
    /// Minimum level the SDK logs at. Defaults to `.info`; set `.debug` while
    /// integrating to see every request and response.
    public static var logLevel: RevFoxLogLevel {
        get { log.level }
        set { log.level = newValue }
    }

    /// Routes SDK log output somewhere other than the unified logging system,
    /// such as your own logger or crash reporter. Set `nil` to restore the
    /// default.
    public static var logHandler: RevFoxLogHandler? {
        get { log.handler }
        set { log.handler = newValue }
    }
}
