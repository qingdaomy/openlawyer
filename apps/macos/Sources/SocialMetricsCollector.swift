import Foundation

enum SocialMetricsCollector {
    static func collect() -> Bool {
        let script = "/Users/Apple/Desktop/OpenLawyer/tools/publisher/collect-social.mjs"
        guard FileManager.default.fileExists(atPath: script) else { return false }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", script]
        process.currentDirectoryURL = URL(fileURLWithPath: script).deletingLastPathComponent()
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
