import Foundation
import AppKit

enum DouyinCLIError: Error, LocalizedError {
    case notInstalled
    case timeout
    case failed(String)
    case notLoggedIn

    var errorDescription: String? {
        switch self {
        case .notInstalled:
            return "未找到抖音 CLI。请先运行 tools/install-douyin-cli.sh，或在设置中配置路径。"
        case .timeout:
            return "抖音 CLI 执行超时，请重试。"
        case .failed(let message):
            return message.isEmpty ? "抖音 CLI 执行失败。" : message
        case .notLoggedIn:
            return "扫码后仍未取得登录态，请重新生成二维码。"
        }
    }
}

enum DouyinCLI {
    static func rootURL() -> URL? {
        if let custom = UserDefaults.standard.string(forKey: "douyin_cli_path"),
           !custom.isEmpty {
            let url = URL(fileURLWithPath: custom)
            if FileManager.default.fileExists(atPath: url.appendingPathComponent("bin/dy.js").path) {
                return url
            }
        }

        var candidates: [URL] = []
        if let installed = Toolbox.url("douyin-open-cli") { candidates.append(installed) }
        candidates += [
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/OpenLawyer/douyin-open-cli"),
            URL(fileURLWithPath: "/Users/Apple/Desktop/OpenLawyer/tools/douyin-open-cli"),
            FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Desktop/OpenLawyer/tools/douyin-open-cli")
        ]
        return candidates.first {
            FileManager.default.fileExists(atPath: $0.appendingPathComponent("bin/dy.js").path)
        }
    }

    static func homeURL() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let directory = base.appendingPathComponent("OpenLawyer/dy", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    static func qrURL() -> URL {
        homeURL().appendingPathComponent("qr.png")
    }

    @discardableResult
    static func run(_ arguments: [String], timeout: TimeInterval = 120) throws -> String {
        guard let root = rootURL() else { throw DouyinCLIError.notInstalled }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", root.appendingPathComponent("bin/dy.js").path] + arguments
        process.currentDirectoryURL = root

        var environment = ProcessInfo.processInfo.environment
        environment["DY_HOME"] = homeURL().path
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment

        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr

        let semaphore = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in semaphore.signal() }

        try process.run()
        if semaphore.wait(timeout: .now() + timeout) == .timedOut {
            process.terminate()
            throw DouyinCLIError.timeout
        }

        let output = String(data: stdout.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
        let errorOutput = String(data: stderr.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""

        appendLog("args=\(arguments.joined(separator: " ")) status=\(process.terminationStatus) stderr=\(errorOutput)")

        if process.terminationStatus != 0 {
            throw DouyinCLIError.failed(errorOutput.isEmpty ? output : errorOutput)
        }
        return output
    }

    static func logURL() -> URL {
        homeURL().appendingPathComponent("cli.log")
    }

    private static func appendLog(_ line: String) {
        let url = logURL()
        let text = "[\(Date().formatted(date: .numeric, time: .standard))] \(line)\n"
        guard let data = text.data(using: .utf8) else { return }
        if FileManager.default.fileExists(atPath: url.path),
           let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            handle.write(data)
            try? handle.close()
        } else {
            try? data.write(to: url)
        }
    }

    static func me() throws -> [String: Any]? {
        let text = try run(["me"], timeout: 30)
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let nickname = object["nickname"] as? String,
              !nickname.isEmpty else {
            return nil
        }
        return object
    }

    static func loginQR() throws -> URL {
        _ = try run(["login", "qr"], timeout: 60)
        let url = qrURL()
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw DouyinCLIError.failed("二维码没有生成，请检查抖音 CLI。")
        }
        return url
    }

    static func importCookie(_ cookie: String) throws -> String {
        let trimmed = cookie.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw DouyinCLIError.failed("Cookie 为空。")
        }

        let file = homeURL().appendingPathComponent("cookie.txt")
        try trimmed.write(to: file, atomically: true, encoding: .utf8)
        _ = try run(["login", "import", file.path], timeout: 30)

        guard let profile = try me(),
              let nickname = profile["nickname"] as? String else {
            throw DouyinCLIError.failed("Cookie 导入后仍未取得登录态，可能已过期或不是完整 Cookie。")
        }
        return nickname
    }

    static func loginAndWait() async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            var lastReason = "timeout"

            for attempt in 0..<3 {
                let output = try run(["login", "poll"], timeout: 120)
                if let data = output.data(using: .utf8),
                   let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    if let ok = object["ok"] as? Bool, ok {
                        lastReason = ""
                        break
                    }
                    lastReason = (object["reason"] as? String) ?? "unknown"
                }

                if lastReason == "expired" {
                    throw DouyinCLIError.failed("二维码已过期，请重新生成。")
                }
                if lastReason == "risk_control" {
                    throw DouyinCLIError.failed("抖音风控拦截（4031）：当前网络被判定存在安全风险，已阻止登录。\n请换用手机热点或其他网络后重试，或使用下方「导入 Cookie」。")
                }
                if lastReason != "timeout" {
                    throw DouyinCLIError.failed("登录失败：\(lastReason)")
                }
                if attempt == 2 {
                    throw DouyinCLIError.failed("等待扫码超时（约 4 分钟），请重新生成二维码并尽快扫码。")
                }
            }

            try? await Task.sleep(nanoseconds: 1_000_000_000)

            guard let profile = try me(),
                  let nickname = profile["nickname"] as? String else {
                let status = (try? run(["login", "status"])) ?? ""
                throw DouyinCLIError.failed("扫码后仍未取得登录态。\(status)")
            }
            return nickname
        }.value
    }
}
