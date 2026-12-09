import Foundation

/// Run a process directly without spawning a shell, reading stdout+stderr safely BEFORE waitUntilExit
/// to prevent pipe-buffer deadlocks, with an optional timeout.
@discardableResult
public func runProcess(
    _ executablePath: String,
    arguments: [String] = [],
    timeout: TimeInterval = 15
) -> (output: String, exitCode: Int32) {
    let process = Process()
    let pipe = Pipe()

    process.executableURL = URL(fileURLWithPath: executablePath)
    process.arguments = arguments
    process.standardOutput = pipe
    process.standardError = pipe
    process.standardInput = FileHandle.nullDevice

    var timedOut = false
    var timeoutWork: DispatchWorkItem?
    if timeout > 0 {
        let work = DispatchWorkItem {
            if process.isRunning {
                timedOut = true
                process.terminate()
            }
        }
        timeoutWork = work
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout, execute: work)
    }

    do {
        try process.run()
    } catch {
        timeoutWork?.cancel()
        try? pipe.fileHandleForReading.close()
        return ("Error: \(error.localizedDescription)", -1)
    }

    // Read pipe BEFORE waitUntilExit to avoid 64KB kernel pipe buffer deadlock.
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    try? pipe.fileHandleForReading.close()
    process.waitUntilExit()
    timeoutWork?.cancel()

    let output = String(data: data, encoding: .utf8) ?? ""
    let trimmed = output.trimmingCharacters(in: .whitespacesAndNewlines)
    if timedOut {
        return (trimmed.isEmpty ? "Error: Process timed out" : trimmed, -2)
    }
    return (trimmed, process.terminationStatus)
}

/// Run a shell command synchronously and return output + exit code.
@discardableResult
public func shell(_ command: String, timeout: TimeInterval = 15) -> (output: String, exitCode: Int32) {
    runProcess("/bin/zsh", arguments: ["-c", command], timeout: timeout)
}

/// Locate m1ddc binary in common Homebrew paths.
public func findM1DDCPath() -> String? {
    let candidates = [
        "/opt/homebrew/bin/m1ddc",
        "/usr/local/bin/m1ddc",
    ]
    for path in candidates where FileManager.default.fileExists(atPath: path) {
        return path
    }
    return nil
}

/// Locate betterdisplaycli binary in common Homebrew paths.
public func findBetterDisplayCLIPath() -> String? {
    let candidates = [
        "/opt/homebrew/bin/betterdisplaycli",
        "/usr/local/bin/betterdisplaycli",
    ]
    for path in candidates where FileManager.default.fileExists(atPath: path) {
        return path
    }
    return nil
}
