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
        let session = await BuiltInSocial.checkLogin(target, interactive: interactive)
        if session.loggedIn { return session }
        if target == .douyin {
            let official = await Task.detached(priority: .utility) { DouyinOfficialCLI.status() }.value
            if official.loggedIn {
                return PlatformSession(platform: target, loggedIn: true,
                                       reason: "official_ok", url: session.url,
                                       checkedAt: Date())
            }
        }
        return session
    }

    static func checkAll(interactive: Bool = false) async -> [String: PlatformSession] {
        var result: [String: PlatformSession] = [:]
        for target in PlatformTarget.allCases {
            result[target.rawValue] = await check(target, interactive: interactive)
        }
        return result
    }
}
