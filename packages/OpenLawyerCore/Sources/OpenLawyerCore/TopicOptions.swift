import Foundation

/// 今日选题中的单个可选题。
public struct TopicOption: Identifiable, Hashable, Sendable {
    public let id: Int
    /// 例如“选题一”“选题二”。
    public let indexLabel: String
    /// 从“- 标题：xxx”抽取的标题；没有时为空。
    public let title: String
    /// 该选题完整原文块。
    public let text: String

    public init(id: Int, indexLabel: String, title: String, text: String) {
        self.id = id
        self.indexLabel = indexLabel
        self.title = title
        self.text = text
    }

    public var shortLabel: String {
        title.isEmpty ? indexLabel : "\(indexLabel)：\(title)"
    }
}

/// 从模型生成的今日选题文本中解析出“选题一 / 选题二 / 选题三”等可选项，供律师点选后转助理。
public enum ContentTopicParser {
    private static let headingPattern = try? NSRegularExpression(
        pattern: #"(?m)^[ \t]*(?:#{1,4}[ \t]*)?(?:[0-9]+[.、)）][ \t]*)?(?:\*\*|__)?[ \t]*选题[ \t]*([一二三四五六七八九十0-9]+)"#,
        options: []
    )
    private static let fallbackPattern = try? NSRegularExpression(
        pattern: #"选题[ \t]*([一二三四五六七八九十0-9]+)"#,
        options: []
    )
    private static let titlePattern = try? NSRegularExpression(
        pattern: #"(?m)^[ \t]*(?:[-*•·][ \t]*)?(?:\*\*)?标题(?:\*\*)?[ \t]*[：:][ \t]*(.+)$"#,
        options: []
    )

    public static func parse(_ content: String) -> [TopicOption] {
        let text = content.replacingOccurrences(of: "\r\n", with: "\n")
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [] }
        var matches: [NSTextCheckingResult] = (headingPattern ?? fallbackPattern)?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
        if matches.count < 2 {
            matches = fallbackPattern?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
        }
        guard !matches.isEmpty else { return [] }
        // 去掉重叠匹配，只保留每个位置的第一个
        var deduped: [NSTextCheckingResult] = []
        for m in matches {
            if let last = deduped.last, m.range.location <= last.range.location { continue }
            deduped.append(m)
        }
        var options: [TopicOption] = []
        for (index, match) in deduped.enumerated() {
            let start = match.range.location
            let end = index + 1 < deduped.count ? deduped[index + 1].range.location : (text as NSString).length
            let ns = text as NSString
            let blockRange = NSRange(location: start, length: max(0, end - start))
            let rawBlock = ns.substring(with: blockRange).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawBlock.isEmpty else { continue }
            let numText = match.numberOfRanges > 1 ? ns.substring(with: match.range(at: 1)) : "\(index + 1)"
            let label = "选题\(chineseNumber(numText, fallback: index + 1))"
            let title = extractTitle(from: rawBlock)
            options.append(TopicOption(id: options.count + 1, indexLabel: label, title: title, text: rawBlock))
        }
        return options
    }

    private static func extractTitle(from block: String) -> String {
        guard let regex = titlePattern else { return "" }
        let ns = block as NSString
        if let match = regex.firstMatch(in: block, range: NSRange(location: 0, length: ns.length)),
           match.numberOfRanges > 1 {
            var title = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
            title = title.replacingOccurrences(of: "**", with: "")
            title = title.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"“”《》"))
            return String(title.prefix(40))
        }
        // 没有“标题：”时，取标题行后的第一行正文
        let lines = block.components(separatedBy: .newlines)
        for line in lines.dropFirst() {
            let cleaned = line
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "**", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: "-*•· \t"))
            if !cleaned.isEmpty { return String(cleaned.prefix(40)) }
        }
        return ""
    }

    private static func chineseNumber(_ raw: String, fallback: Int) -> String {
        let mapping: [String: String] = [
            "1": "一", "2": "二", "3": "三", "4": "四", "5": "五",
            "6": "六", "7": "七", "8": "八", "9": "九", "10": "十"
        ]
        if let mapped = mapping[raw] { return mapped }
        return mapping["\(fallback)"] ?? raw
    }
}
