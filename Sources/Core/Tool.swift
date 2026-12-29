import Foundation

/// Runs git and gh.
enum Tool {
    // /usr/bin/git is left out: without developer tools it opens an install window instead of running.
    static let git = first(["/opt/homebrew/bin/git", "/usr/local/bin/git", "/Library/Developer/CommandLineTools/usr/bin/git",
                            "/Applications/Xcode.app/Contents/Developer/usr/bin/git"])
    // The app does not inherit the terminal's PATH.
    static let gh = first(["/opt/homebrew/bin/gh", "/usr/local/bin/gh"] + (ProcessInfo.processInfo.environment["PATH"] ?? "")
        .split(separator: ":").filter { $0.hasPrefix("/") }.map { "\($0)/gh" })

    private static func first(_ paths: [String]) -> String? { paths.first(where: FileManager.default.isExecutableFile) }

    /// A repository is not trusted: reading it must not make git fetch, which runs programs the repository names.
    /// Git settings from the caller, such as GIT_DIR inside a hook, would point git at another repository.
    static func environment(_ inherited: [String: String]) -> [String: String] {
        inherited.filter { !$0.key.hasPrefix("GIT_") || ["GIT_CONFIG_GLOBAL", "GIT_CONFIG_SYSTEM"].contains($0.key) }
            .merging(["GIT_NO_LAZY_FETCH": "1",
                      "GIT_ALLOW_PROTOCOL": "none", // for git older than 2.45, which does not know the line above
                      "GIT_OPTIONAL_LOCKS": "0", "GIT_TERMINAL_PROMPT": "0", "GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1", "NO_COLOR": "1"]) { $1 }
    }

    /// The program's output, or nil if it fails or takes too long.
    static func run(_ program: String, _ arguments: [String], timeout: TimeInterval = 30) -> Data? {
        let process = Process(), output = Pipe()
        process.executableURL = URL(fileURLWithPath: program)
        process.arguments = arguments
        process.environment = environment(ProcessInfo.processInfo.environment)
        process.standardInput = FileHandle.nullDevice
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        guard (try? process.run()) != nil else { return nil }
        let timer = DispatchSource.makeTimerSource(queue: .global())
        timer.schedule(deadline: .now() + timeout)
        timer.setEventHandler { process.terminate() }
        timer.resume()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        timer.cancel()
        return process.terminationReason == .exit && process.terminationStatus == 0 ? data : nil
    }
}
