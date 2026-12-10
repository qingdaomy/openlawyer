import Foundation

enum DouyinBridge {
    static func account() async -> String? {
        guard let url = URL(string: "http://127.0.0.1:19422/api/status") else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 4

        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let accounts = root["accounts"] as? [String: Any],
              let douyin = accounts["douyin"] as? [[String: Any]],
              let first = douyin.first,
              let account = first["account"] as? String,
              !account.isEmpty else {
            return nil
        }
        return account
    }
}
