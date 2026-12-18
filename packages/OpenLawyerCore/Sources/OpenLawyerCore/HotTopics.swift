import Foundation

public struct HotTopicItem: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let platform: String
    public let platformName: String
    public let title: String
    public let snippet: String
    public let url: String

    public init(
        id: String,
        platform: String,
        platformName: String,
        title: String,
        snippet: String = "",
        url: String = ""
    ) {
        self.id = id
        self.platform = platform
        self.platformName = platformName
        self.title = title
        self.snippet = snippet
        self.url = url
    }
}

public struct HotTopicsResponse: Codable, Sendable {
    public let ok: Bool
    public let text: String
    public let hotTopics: [HotTopicItem]
    public let message: String

    public init(ok: Bool, text: String = "", hotTopics: [HotTopicItem] = [], message: String = "") {
        self.ok = ok
        self.text = text
        self.hotTopics = hotTopics
        self.message = message
    }
}

public enum HotTopicPlatform: String, CaseIterable, Identifiable, Sendable {
    case douyin
    case xiaohongshu
    case wechat
    case kuaishou

    public var id: String { rawValue }

    public var name: String {
        switch self {
        case .douyin: return "抖音"
        case .xiaohongshu: return "小红书"
        case .wechat: return "视频号"
        case .kuaishou: return "快手"
        }
    }

    public static let defaultKeys: [String] = HotTopicPlatform.allCases.map(\.rawValue)
}

public enum HotTopicsFetcher {
    private struct Candidate {
        var key: String
        var platform: HotTopicPlatform
        var title: String
        var snippet: String
        var url: String
        var count: Int
        var firstIndex: Int
    }

    private static func normalize(_ value: String) -> String {
        value.lowercased()
            .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
            .replacingOccurrences(of: "[，,。！!？?：:；;、\\-—_|｜（）()【】\\[\\]“”\"'·]", with: "", options: .regularExpression)
    }

    /// 抓取所选平台的公开热榜/热点搜索结果。结果不限于法律行业，最多返回 limit 条。
    public static func fetch(platforms keys: [String], range: String, limit: Int) async -> [HotTopicItem] {
        let selected = HotTopicPlatform.allCases.filter { keys.contains($0.rawValue) }
        let effectivePlatforms = selected.isEmpty ? HotTopicPlatform.allCases : selected
        let effectiveLimit = min(max(limit, 1), 20)
        let isToday = range == "today"
        let rangeLabel = isToday ? "今天 今日" : "本周 最近7天"
        let dateText = Date().formatted(.dateTime.year().month().day())
        var candidates: [Candidate] = []
        var order = 0

        for platform in effectivePlatforms {
            let queries = [
                "\(platform.name) 热榜 \(rangeLabel) 热点",
                "\(platform.name) 热门话题 \(rangeLabel) \(dateText)"
            ]
            var platformResults: [WebSearchResult] = []
            for query in queries {
                let results = await WebSearch.search(query, limit: max(6, min(effectiveLimit + 4, 12)))
                platformResults.append(contentsOf: results)
            }
            for result in platformResults {
                let cleanedTitle = result.title
                    .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                guard cleanedTitle.count >= 4 else { continue }
                // 排除明显的平台首页/下载页等非热点结果。
                let excludeWords = ["下载", "官网", "登录", "电脑版", "客户端", "app下载", "安装"]
                if excludeWords.contains(where: { cleanedTitle.contains($0) }) && cleanedTitle.count < 18 { continue }
                let key = normalize(cleanedTitle)
                guard key.count >= 3 else { continue }
                if let index = candidates.firstIndex(where: { $0.key == key }) {
                    candidates[index].count += 1
                    if candidates[index].snippet.isEmpty { candidates[index].snippet = result.snippet }
                } else {
                    order += 1
                    candidates.append(Candidate(
                        key: key,
                        platform: platform,
                        title: cleanedTitle,
                        snippet: String(result.snippet.prefix(180)),
                        url: result.url,
                        count: 1,
                        firstIndex: order
                    ))
                }
            }
        }

        let platformRank: [HotTopicPlatform: Int] = Dictionary(
            uniqueKeysWithValues: effectivePlatforms.enumerated().map { ($0.element, $0.offset) }
        )
        let sorted = candidates.sorted { lhs, rhs in
            if lhs.count != rhs.count { return lhs.count > rhs.count }
            let lRank = platformRank[lhs.platform] ?? 99
            let rRank = platformRank[rhs.platform] ?? 99
            if lRank != rRank { return lRank < rRank }
            return lhs.firstIndex < rhs.firstIndex
        }
        return sorted.prefix(effectiveLimit).enumerated().map { index, item in
            HotTopicItem(
                id: "\(index + 1)-\(item.platform.rawValue)-\(abs(item.key.hashValue))",
                platform: item.platform.rawValue,
                platformName: item.platform.name,
                title: item.title,
                snippet: item.snippet,
                url: item.url
            )
        }
    }
}
