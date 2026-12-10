import Foundation

struct DouyinOfficialStatus {
    let loggedIn: Bool
    let openID: String?
    let expiresAt: String?
}

enum DouyinOfficialCLI {
    static func binary() -> String? {
        let candidates = [
            "\(NSHomeDirectory())/.local/bin/douyin-open-cli",
            "/usr/local/bin/douyin-open-cli",
            "/opt/homebrew/bin/douyin-open-cli"
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static func run(_ arguments: [String], timeout: TimeInterval = 20) -> String? {
        guard let binary = binary() else { return nil }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = arguments

        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment

        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()

        do {
            try process.run()
        } catch {
            return nil
        }
        process.waitUntilExit()

        return String(data: output.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8)
    }

    static func status() -> DouyinOfficialStatus {
        guard let text = run(["auth", "status"]),
              let data = text.data(using: .utf8),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let payload = root["data"] as? [String: Any],
              let loggedIn = payload["logged_in"] as? Bool else {
            return DouyinOfficialStatus(loggedIn: false, openID: nil, expiresAt: nil)
        }

        return DouyinOfficialStatus(
            loggedIn: loggedIn,
            openID: payload["open_id"] as? String,
            expiresAt: payload["expires_at"] as? String
        )
    }
}
