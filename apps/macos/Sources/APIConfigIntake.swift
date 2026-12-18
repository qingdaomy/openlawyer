import Foundation

struct ComfyConnectionInfo: Equatable {
    let endpoint: String
    let apiKey: String
}

struct ReferenceStyleBrief: Equatable {
    let stylePrompt: String
    let negativePrompt: String
    let title: String
    let subtitle: String

    static func fallback(request: String) -> ReferenceStyleBrief {
        let wantsCover = request.contains("封面") || request.contains("海报") || request.contains("标题")
        let cleaned = request
            .replacingOccurrences(of: "照着这个风格", with: "")
            .replacingOccurrences(of: "照这个风格", with: "")
            .replacingOccurrences(of: "参考这张图", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return ReferenceStyleBrief(
            stylePrompt: "保持参考图的整体色调、光线、构图和画面质感，表现主题：\(cleaned.isEmpty ? "法律服务" : cleaned)。纯视觉画面，画面中不得出现任何文字、汉字、字母、数字、标志、水印。",
            negativePrompt: "文字, 汉字, 字母, 数字, logo, 水印, 低清晰度, 变形, 血腥",
            title: wantsCover ? "封面" : "",
            subtitle: ""
        )
    }
}

/// 从律师粘贴的任意一段接入信息中自动提取 ComfyUI API 地址和密钥。
/// 支持纯地址、中文标签、环境变量写法、JSON 片段以及服务商说明文字。
enum ComfyConfigParser {
    static func parse(_ raw: String) -> ComfyConnectionInfo? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        guard let endpoint = firstURL(in: text) else { return nil }
        let apiKey = extractAPIKey(from: text, endpoint: endpoint)
        return ComfyConnectionInfo(endpoint: endpoint, apiKey: apiKey)
    }

    private static func firstURL(in text: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: "https?://[^\\s，,；;、\"'<>）)]+", options: [.caseInsensitive]) else {
            return nil
        }
        let ns = text as NSString
        guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
            // 兼容没有写 http:// 的地址，例如 100.118.184.70:8189
            let barePattern = "(?:(?:\\d{1,3}\\.){3}\\d{1,3}|[A-Za-z0-9-]+(?:\\.[A-Za-z0-9-]+)+):\\d+(?:/[^\\s，,；;、\"'<>）)]*)?"
            guard let bare = try? NSRegularExpression(pattern: barePattern),
                  let bareMatch = bare.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else {
                return nil
            }
            var raw = ns.substring(with: bareMatch.range)
            while let last = raw.last, [".", "。", ",", "，", ")", "）"].contains(String(last)) {
                raw.removeLast()
            }
            let value = ("http://" + raw).replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
            guard let url = URL(string: value), let host = url.host, !host.isEmpty else { return nil }
            return value
        }
        var value = ns.substring(with: match.range)
        while let last = value.last, [".", "。", ",", "，", ")", "）"].contains(String(last)) {
            value.removeLast()
        }
        value = value.replacingOccurrences(of: "/+$", with: "", options: .regularExpression)
        guard let url = URL(string: value), let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https", let host = url.host, !host.isEmpty else {
            return nil
        }
        return value
    }

    private static func extractAPIKey(from text: String, endpoint: String) -> String {
        let withoutURL = text.replacingOccurrences(of: endpoint, with: " ")
        let patterns = [
            "(?i)(?:api[\\s_-]?key|apikey|access[\\s_-]?token|token|secret|密钥|秘钥|令牌|密码)[\"']?\\s*[:：=]?\\s*[\"']?([A-Za-z0-9._\\-]{6,})",
            "(?i)bearer\\s+([A-Za-z0-9._\\-]{6,})",
            "(?i)(sk-[A-Za-z0-9._\\-]{6,})"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(in: withoutURL, range: NSRange(withoutURL.startIndex..<withoutURL.endIndex, in: withoutURL)),
               match.numberOfRanges > 1,
               let range = Range(match.range(at: 1), in: withoutURL) {
                let value = String(withoutURL[range]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { return value }
            }
        }
        // 兜底：没有标签但有明显长 token（例如服务商只发了地址 + 一串密钥）。
        if let regex = try? NSRegularExpression(pattern: "[A-Za-z0-9._\\-]{12,}") {
            let ns = withoutURL as NSString
            let matches = regex.matches(in: withoutURL, range: NSRange(location: 0, length: ns.length))
            let exclude = ["comfyui", "openlawyer", "application", "authorization", "content-type"]
            for match in matches {
                let token = ns.substring(with: match.range)
                if !exclude.contains(token.lowercased()) { return token }
            }
        }
        return ""
    }
}
