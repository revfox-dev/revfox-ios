//
//  Log.swift
//  RevFox
//

import OSLog

/// Internal diagnostics. Nothing here is part of the public surface — consumers
/// observe state through `customerUpdates` and typed `RevFoxError`s.
let log = Logger(subsystem: "com.revfox.sdk", category: "RevFox")
