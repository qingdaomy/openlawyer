import Foundation

public struct EvidenceReportCompleteness: Sendable, Equatable {
    public let isComplete: Bool
    public let charCount: Int
    public let missingSections: [String]
    public let endsAbruptly: Bool
    public let summary: String

    public init(
        isComplete: Bool,
        charCount: Int,
        missingSections: [String],
        endsAbruptly: Bool,
        summary: String
    ) {
        self.isComplete = isComplete
        self.charCount = charCount
        self.missingSections = missingSections
        self.endsAbruptly = endsAbruptly
        self.summary = summary
    }
}

public struct EvidencePreservationReport: Sendable, Equatable {
    public let headingRatio: Double
    public let lineRatio: Double
    public let lengthRatio: Double
    public let isPreserved: Bool
    public let missingHeadings: [String]

    public init(headingRatio: Double, lineRatio: Double, lengthRatio: Double, isPreserved: Bool, missingHeadings: [String]) {
        self.headingRatio = headingRatio
        self.lineRatio = lineRatio
        self.lengthRatio = lengthRatio
        self.isPreserved = isPreserved
        self.missingHeadings = missingHeadings
    }
}

/// 阅卷分析完整性检查与追问“追加保留原文”校验。
public enum EvidenceReviewCompleteness {
    private static func normalized(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .replacingOccurrences(of: "\u{00a0}", with: " ")
            .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func compact(_ text: String) -> String {
        text.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
    }

    public static func endsAbruptly(_ text: String) -> Bool {
        let trimmed = normalized(text)
        guard let last = trimmed.last else { return true }
        let allowed = CharacterSet(charactersIn: "。！？；：.!?;:）)】]》”’\"'`|")
        if let scalar = last.unicodeScalars.first, allowed.contains(scalar) { return false }
        if last.isNumber { return true }
        if "年月日第".contains(last) { return true }
        if last == "-" || last == "*" || last == "、" || last == "，" || last == "," || last == "/" || last == "…" || last == "：" || last == ":" {
            return true
        }
        return false
    }

    public static func requiredSections(caseType: String) -> [(String, [String])] {
        switch caseType.lowercased() {
        case "criminal", "刑事", "刑事案件":
            return [
                ("证据清单/概览", ["证据清单", "证据概览", "材料与证据清单"]),
                ("事实时间线", ["时间线", "时间轴", "事实经过"]),
                ("争议焦点", ["争议焦点", "控辩焦点"]),
                ("证据三性/质证", ["三性", "质证", "证明力", "合法性"]),
                ("法律适用/定罪量刑", ["法律适用", "定罪", "量刑", "处理意见"]),
                ("下一步建议", ["下一步", "补充", "建议"])
            ]
        case "admin", "行政", "行政案件":
            return [
                ("证据清单/概览", ["证据清单", "证据概览", "材料与证据清单"]),
                ("时间线", ["时间线", "时间轴", "程序时间线"]),
                ("争议焦点", ["争议焦点", "主张"]),
                ("证据三性/质证", ["三性", "质证", "证明力"]),
                ("合法性审查", ["合法性", "主体职权", "法定程序", "明显不当"]),
                ("下一步建议", ["下一步", "补充", "建议"])
            ]
        default:
            return [
                ("证据清单/概览", ["证据清单", "证据概览", "材料与证据清单"]),
                ("事实时间线", ["时间线", "时间轴", "事实经过"]),
                ("争议焦点", ["争议焦点", "诉辩"]),
                ("证据三性/质证", ["三性", "质证", "证明力"]),
                ("法律适用/责任", ["法律适用", "责任承担", "请求权", "抗辩"]),
                ("下一步建议", ["下一步", "补充", "建议"])
            ]
        }
    }

    /// 检查汇总报告是否完整：长度、必要章节、结尾是否被截断。
    public static func assessAggregate(_ text: String, caseType: String = "civil") -> EvidenceReportCompleteness {
        let clean = normalized(text)
        let chars = clean.count
        let missing = requiredSections(caseType: caseType).compactMap { title, keywords -> String? in
            keywords.contains(where: { clean.contains($0) }) ? nil : title
        }
        let abrupt = endsAbruptly(clean)
        let minChars = 300
        let isComplete = chars >= minChars && missing.count <= 1 && !abrupt
        let short = String(clean.replacingOccurrences(of: "\n", with: " ").prefix(90))
        let summary = "\(chars) 字；缺失：\(missing.isEmpty ? "无" : missing.joined(separator: "、"))；结尾：\(abrupt ? "疑似截断" : "完整")；开头：\(short)"
        return EvidenceReportCompleteness(
            isComplete: isComplete,
            charCount: chars,
            missingSections: missing,
            endsAbruptly: abrupt,
            summary: summary
        )
    }

    /// 检查深度阅卷最终合并结果是否包含全部核心交付物且未被截断。
    public static func assessDeepFinal(_ text: String, caseType: String = "civil") -> EvidenceReportCompleteness {
        let clean = normalized(text)
        let chars = clean.count
        let defense = caseType.lowercased().contains("criminal") || caseType.contains("刑事") ? "辩护词" : (caseType.lowercased().contains("admin") || caseType.contains("行政") ? "行政诉讼代理词" : "代理词")
        var missing: [String] = []
        if !clean.contains("阅卷分析汇总") { missing.append("阅卷分析汇总") }
        if !clean.contains(defense) { missing.append(defense) }
        if !clean.contains("质证意见") { missing.append("证据质证意见") }
        if !clean.contains("法庭辩论意见") { missing.append("法庭辩论意见") }
        let abrupt = endsAbruptly(clean)
        let isComplete = chars >= 1500 && missing.count <= 1 && !abrupt
        let summary = "\(chars) 字；缺失：\(missing.isEmpty ? "无" : missing.joined(separator: "、"))；结尾：\(abrupt ? "疑似截断" : "完整")"
        return EvidenceReportCompleteness(
            isComplete: isComplete,
            charCount: chars,
            missingSections: missing,
            endsAbruptly: abrupt,
            summary: summary
        )
    }

    private static func headings(of text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines)
        let patterns = [
            #"^#{1,4}\s*.+"#,
            #"^[一二三四五六七八九十百]+[、.．]\s*.+"#,
            #"^[（(][一二三四五六七八九十百]+[）)]\s*.+"#,
            #"^第[一二三四五六七八九十百零0-9]+[章节部分]\s*.+"#
        ]
        let regexes = patterns.compactMap { try? NSRegularExpression(pattern: $0) }
        var result: [String] = []
        var seen = Set<String>()
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty, line.count <= 70 else { continue }
            let ns = line as NSString
            let range = NSRange(location: 0, length: ns.length)
            let matched = regexes.contains { $0.firstMatch(in: line, range: range) != nil }
            guard matched else { continue }
            let key = compact(line.replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression))
            guard !key.isEmpty, seen.insert(key).inserted else { continue }
            result.append(key)
        }
        return result
    }

    private static func significantLines(of text: String) -> [String] {
        let lines = text.components(separatedBy: .newlines)
        var result: [String] = []
        var seen = Set<String>()
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard line.count >= 12 else { continue }
            let stripped = line.replacingOccurrences(of: "[-•·*|`#>\\s]+", with: "", options: .regularExpression)
            guard stripped.count >= 10 else { continue }
            guard seen.insert(stripped).inserted else { continue }
            result.append(stripped)
        }
        return result
    }

    /// 判断追问更新是否保留了原报告内容（不会把原报告整体改掉/丢失）。
    public static func preservation(of old: String, in new: String) -> EvidencePreservationReport {
        let oldNorm = normalized(old)
        let newNorm = normalized(new)
        guard !oldNorm.isEmpty else {
            return EvidencePreservationReport(headingRatio: 1, lineRatio: 1, lengthRatio: 1, isPreserved: !newNorm.isEmpty, missingHeadings: [])
        }
        guard !newNorm.isEmpty else {
            return EvidencePreservationReport(headingRatio: 0, lineRatio: 0, lengthRatio: 0, isPreserved: false, missingHeadings: headings(of: oldNorm))
        }
        let compactNew = compact(newNorm)
        // 行级比对同时忽略 Markdown 标记（表格竖线、列表符、标题 # 等），否则含表格/列表的报告行保留率会被误判。
        let plainNew = compactNew.replacingOccurrences(of: "[-•·*|`#>]+", with: "", options: .regularExpression)
        let oldHeadings = headings(of: oldNorm)
        let missingHeadings = oldHeadings.filter {
            let h = $0.replacingOccurrences(of: "[-•·*|`#>]+", with: "", options: .regularExpression)
            return !plainNew.contains(h)
        }
        let headingRatio = oldHeadings.isEmpty ? 1.0 : Double(oldHeadings.count - missingHeadings.count) / Double(oldHeadings.count)
        let oldLines = significantLines(of: oldNorm)
        let preservedLines = oldLines.filter { plainNew.contains($0) }
        let lineRatio = oldLines.isEmpty ? 1.0 : Double(preservedLines.count) / Double(oldLines.count)
        let lengthRatio = Double(newNorm.count) / Double(max(1, oldNorm.count))
        let isPreserved = headingRatio >= 0.8 && lineRatio >= 0.6 && lengthRatio >= 0.75
        return EvidencePreservationReport(
            headingRatio: headingRatio,
            lineRatio: lineRatio,
            lengthRatio: lengthRatio,
            isPreserved: isPreserved,
            missingHeadings: missingHeadings
        )
    }

    /// 律师明确要求删除/只保留/重写时才允许破坏性修改原文。
    public static func allowsDestructiveRewrite(question: String) -> Bool {
        let q = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let markers = ["只保留", "只留下", "删除", "删掉", "移除", "去掉", "重写", "重新写", "重新生成", "精简", "压缩", "从头写", "重新整理全文"]
        return markers.contains { q.contains($0) }
    }

    /// 生成用于测试/日志的简短内容摘要。
    public static func summarize(_ text: String) -> String {
        let clean = normalized(text)
        let headings = headings(of: clean)
        let firstLine = clean.components(separatedBy: .newlines).first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) ?? ""
        return "共 \(clean.count) 字，\(headings.count) 个章节标题；开头：\(String(firstLine.prefix(60)))；结尾：\(String(clean.suffix(60)))"
    }
}
