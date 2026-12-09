import Foundation

private final class AsyncFileLogger: @unchecked Sendable {
    static let shared = AsyncFileLogger()

    private let queue = DispatchQueue(label: "com.opensource.hypermac.logger", qos: .utility)
    private let maxLogBytes: UInt64 = 1_048_576 // 1 MB cap
    private let logURL: URL
    private let backupURL: URL

    private init() {
        let fm = FileManager.default
        let logsDir = fm.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Logs/HyperMac", isDirectory: true)
        try? fm.createDirectory(at: logsDir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        self.logURL = logsDir.appendingPathComponent("hypermac.log")
        self.backupURL = logsDir.appendingPathComponent("hypermac.prev.log")
    }

    func log(_ message: String) {
        let timestamp = Date()
        let line = "[\(timestamp)] \(message)\n"
        queue.async { [logURL, backupURL, maxLogBytes] in
            let fm = FileManager.default
            if let attrs = try? fm.attributesOfItem(atPath: logURL.path),
               let size = attrs[.size] as? UInt64,
               size >= maxLogBytes {
                try? fm.removeItem(at: backupURL)
                try? fm.moveItem(at: logURL, to: backupURL)
            }
            guard let data = line.data(using: .utf8) else { return }
            if fm.fileExists(atPath: logURL.path),
               let handle = try? FileHandle(forWritingTo: logURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: logURL, options: .atomic)
            }
        }
    }
}

public func appLog(_ message: String) {
    AsyncFileLogger.shared.log(message)
}
