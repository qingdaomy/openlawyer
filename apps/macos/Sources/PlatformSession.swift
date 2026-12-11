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
    static func check(_ target: PlatformTarget) async -> PlatformSession {
        guard let key = target.adapterKey else {
            return PlatformSession(platform: target, loggedIn: false,
                                   reason: "adapter_missing", url: "", checkedAt: Date())
        }

        let browser = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                let result = PlatformAdapter.run(arguments: ["--platform", key, "--check"])
                var loggedIn = false
                var reason = result.code == 0 ? "ok" : "check_failed"
                var url = ""
                if let data = result.output.data(using: .utf8),
                   let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    loggedIn = json["loggedIn"] as? Bool ?? false
                    reason = json["reason"] as? String ?? reason
                    url = json["url"] as? String ?? ""
                } else if result.output.contains("CDP unavailable") {
                    reason = "browser_unavailable"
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

        if target == .douyin {
            let official = DouyinOfficialCLI.status()
            if official.loggedIn {
                return PlatformSession(platform: target, loggedIn: true,
                                       reason: "official_ok", url: browser.url,
                                       checkedAt: Date())
            }
            if browser.loggedIn {
                return browser
            }
            return PlatformSession(platform: target, loggedIn: false,
                                   reason: browser.reason == "ok" ? "login_required" : browser.reason,
                                   url: browser.url, checkedAt: Date())
        }
        return browser
    }

    static func checkAll() async -> [String: PlatformSession] {
        await withTaskGroup(of: (String, PlatformSession).self) { group in
            for target in PlatformTarget.allCases {
                group.addTask {
                    (target.rawValue, await check(target))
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
