import Foundation
import os

enum Log {
    private static let subsystem = Bundle.main.bundleIdentifier ?? "io.github.kumiko42.neohyperswitch"
    private static let logger = Logger(subsystem: subsystem, category: "NeoHyperSwitch")

    static func debug(_ message: String) {
        logger.debug("\(message, privacy: .public)")
    }

    static func info(_ message: String) {
        logger.info("\(message, privacy: .public)")
        FileLogger.shared.write("INFO  \(message)")
    }

    static func error(_ message: String) {
        logger.error("\(message, privacy: .public)")
        FileLogger.shared.write("ERROR \(message)")
    }
}

/// A deliberately small rotating file log. It is useful when the app is
/// launched from Finder and there is no terminal attached to read stderr.
final class FileLogger: @unchecked Sendable {
    static let shared = FileLogger()

    private let queue = DispatchQueue(label: "io.github.kumiko42.neohyperswitch.file-log", qos: .utility)
    private let crashLock = NSLock()
    private let fileURL: URL
    private let maxBytes = 1_024 * 1_024

    private init() {
        let base = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library")
        let directory = base.appendingPathComponent("Logs/NeoHyperSwitch", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("NeoHyperSwitch.log")
    }

    func write(_ message: String) {
        queue.async { [fileURL, maxBytes] in
            let timestamp = ISO8601DateFormatter().string(from: Date())
            let line = "[\(timestamp)] \(message)\n"
            guard let data = line.data(using: .utf8) else { return }

            let manager = FileManager.default
            if let attributes = try? manager.attributesOfItem(atPath: fileURL.path),
               let size = attributes[.size] as? NSNumber,
               size.intValue > maxBytes {
                let old = fileURL.appendingPathExtension("old")
                try? manager.removeItem(at: old)
                try? manager.moveItem(at: fileURL, to: old)
            }

            if !manager.fileExists(atPath: fileURL.path) {
                manager.createFile(atPath: fileURL.path, contents: nil)
            }

            if let handle = try? FileHandle(forWritingTo: fileURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            }
        }
    }

    func writeCrash(_ message: String) {
        // The crash path must not wait on the normal logging queue; if the
        // crash happened while that queue was busy, queue.sync could deadlock.
        crashLock.lock()
        defer { crashLock.unlock() }

        let timestamp = ISO8601DateFormatter().string(from: Date())
        let line = "[\(timestamp)] CRASH \(message)\n"
        guard let data = line.data(using: .utf8) else { return }
        if !FileManager.default.fileExists(atPath: fileURL.path) {
            FileManager.default.createFile(atPath: fileURL.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: fileURL) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        }
    }
}

enum CrashReporter {
    static func install() {
        NSSetUncaughtExceptionHandler { exception in
            let reason = exception.reason ?? "(no reason)"
            let stack = exception.callStackSymbols.joined(separator: "\n")
            FileLogger.shared.writeCrash(
                "Uncaught Objective-C exception \(exception.name.rawValue): \(reason)\n\(stack)"
            )
        }
    }
}
