import Foundation
import OpenLawyerCore

struct PlatformSession: Codable {
    let platform: PlatformTarget
    let loggedIn: Bool
    let reason: String
    let url: String
    let checkedAt: Date
}

enum PlatformSessionChecker {
    static func check(_ target: PlatformTarget, interactive: Bool = false) async -> PlatformSession {
        guard let key = target.adapterKey else {
            return PlatformSession(platform: target, loggedIn: false,
                                   reason: "adapter_missing", url: "", checkedAt: Date())
        }

        let browser = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let result = PlatformAdapter.run(
                    arguments: ["--platform", key, "--check"],
                    noLaunch: !interactive,
                    timeout: 150
                )
                var loggedIn = false
                var reason = result.code == 0 ? "ok" : "check_failed"
                var url = ""
                if let json = PlatformAdapter.lastJSON(result.output) {
                    loggedIn = json["loggedIn"] as? Bool ?? false
                    reason = json["reason"] as? String ?? (json["error"] as? String ?? reason)
                    url = json["url"] as? String ?? ""
                    if let message = json["message"] as? String, !message.isEmpty {
                        reason = reason == "ok" ? message : reason
                    }
                } else if result.output.contains("CDP unavailable") || result.output.contains("browser_unavailable") {
                    reason = "browser_unavailable"
                } else if result.code == 2 {
                    reason = "environment_not_ready"
                }
                continuation.resume(returning: PlatformSession(
                    platform: target,
                    loggedIn: loggedIn,
                    reason: reason,
                    url: url,
                    checkedAt: Date()
                ))
            }
        }

        if browser.loggedIn { return browser }
        if target == .douyin {
            let official = DouyinOfficialCLI.status()
            if official.loggedIn {
                return PlatformSession(platform: target, loggedIn: true,
                                       reason: "official_ok", url: browser.url,
                                       checkedAt: Date())
            }
        }
        return browser
    }

    static func checkAll(interactive: Bool = false) async -> [String: PlatformSession] {
        if interactive {
            // 交互检测按顺序执行：第一个平台检测时启动专用浏览器会话，
            // 后续平台复用同一个 CDP 会话，避免并发启动多个浏览器进程。
            var result: [String: PlatformSession] = [:]
            for target in PlatformTarget.allCases {
                result[target.rawValue] = await check(target, interactive: true)
            }
            return result
        }
        return await withTaskGroup(of: (String, PlatformSession).self) { group in
            for target in PlatformTarget.allCases {
                group.addTask {
                    (target.rawValue, await check(target, interactive: false))
                }
            }
            var result: [String: PlatformSession] = [:]
            for await (key, session) in group {
                result[key] = session
            }
            return result
        }
    }
}
