import Foundation

/// L1 争点级规划：先从 L2 中性蒸馏底稿识别核心争点，再按争点做 Map-Reduce。
public enum EvidenceDisputePlanner {
    public struct Dispute: Identifiable, Hashable, Sendable {
        public var id: String { title }
        public var title: String
        public var keywords: [String]
        public init(title: String, keywords: [String]) {
            self.title = title
            self.keywords = keywords
        }
    }

    public static func systemPrompt(caseTypeRaw: String) -> String {
        """
        你是严谨的中国执业律师证据蒸馏助手，当前是【L1 争点识别阶段】。案件类型：\(caseTypeRaw.lowercased())。
        请从 L2 中性事实蒸馏底稿中识别本案的核心争议焦点（通常 4–12 个，避免把泛泛主题当争点）。每个争点包含：
        - title：一句话争点（例如“借款本金100000元是否已实际交付”）；
        - keywords：2–6 个用于匹配 L2 任务的关键词。
        只输出严格 JSON 数组，例如：[{"title":"...","keywords":["..."]}]，不要输出解释、Markdown 代码块以外的内容。
        不得编造材料中不存在的争点；无法确认的事实留给后续【待核实】。
        """
    }

    public static func userPrompt(caseTypeTitle: String, facts: String, units: [L2DistilledUnit]) -> String {
        let abstracts = units.map { unit -> String in
            let compact = unit.distilledText.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            return "- [\(unit.taskID)｜\(unit.pageRanges.joined(separator: "；"))] \(String(compact.prefix(420)))"
        }.joined(separator: "\n")
        return """
        案件类型：\(caseTypeTitle)
        案情说明（节选）：
        \(String(facts.prefix(2500)))

        L2 中性蒸馏摘要（共 \(units.count) 个任务）：
        \(abstracts)

        请输出本案核心争点 JSON 数组（4–12 个），不要 Markdown 代码块以外文字。
        """
    }

    public static func parse(_ response: String) -> [Dispute] {
        var text = response.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = text.range(of: "["), let end = text.range(of: "]", options: .backwards) {
            text = String(text[start.lowerBound..<end.upperBound])
        }
        if let data = text.data(using: .utf8),
           let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            let disputes = array.compactMap { item -> Dispute? in
                let title = (item["title"] as? String ?? item["dispute"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard title.count >= 3 else { return nil }
                let keywords = (item["keywords"] as? [String] ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                return Dispute(title: title, keywords: keywords)
            }
            if !disputes.isEmpty { return Array(disputes.prefix(12)) }
        }
        // 兼容模型输出编号列表
        var result: [Dispute] = []
        for raw in response.components(separatedBy: .newlines) {
            var line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            line = line.replacingOccurrences(of: #"^[0-9一二三四五六七八九十]+[.、．)）]\s*"#, with: "", options: .regularExpression)
            line = line.replacingOccurrences(of: #"^[-*•]\s*"#, with: "", options: .regularExpression)
            line = line.replacingOccurrences(of: "**", with: "")
            guard line.count >= 4, line.count <= 80 else { continue }
            let title = line.components(separatedBy: CharacterSet(charactersIn: "：:；;")).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? line
            if !result.contains(where: { $0.title == title }) { result.append(Dispute(title: title, keywords: [])) }
            if result.count >= 12 { break }
        }
        return result
    }

    public static func fallbackDisputes(units: [L2DistilledUnit]) -> [Dispute] {
        var order: [String] = []
        var grouped: [String: [L2DistilledUnit]] = [:]
        for unit in units {
            let category = EvidenceLedgerBuilder.category(for: unit.volumeTitle, text: unit.distilledText)
            if grouped[category] == nil { order.append(category) }
            grouped[category, default: []].append(unit)
        }
        return order.map { category in
            Dispute(title: "\(category)相关争议焦点", keywords: [category])
        }
    }

    /// 按争点关键词/双字重合选择最相关的 L2 任务；没有命中时回退全部任务，避免争点漏读。
    public static func selectUnits(for dispute: Dispute, from units: [L2DistilledUnit]) -> [L2DistilledUnit] {
        let tokens = Set(([dispute.title] + dispute.keywords).flatMap { tokenize($0) })
        guard !tokens.isEmpty else { return units }
        var scored: [(L2DistilledUnit, Int)] = []
        for unit in units {
            let hay = (unit.volumeTitle + " " + unit.distilledText).lowercased()
            var score = 0
            for token in tokens where hay.contains(token) { score += 1 }
            if score > 0 { scored.append((unit, score)) }
        }
        if scored.isEmpty { return units }
        let selected = scored.sorted { $0.1 > $1.1 }.map(\.0)
        return selected.isEmpty ? units : selected
    }

    private static func tokenize(_ text: String) -> [String] {
        let clean = text.lowercased().replacingOccurrences(of: "[\\s，。；：、,.!?！？（）()【】《》\"“”]+", with: " ", options: .regularExpression)
        var tokens: [String] = []
        for part in clean.split(separator: " ").map(String.init) {
            if part.count <= 2 { if part.count >= 2 { tokens.append(part) }; continue }
            let chars = Array(part)
            for i in 0..<(chars.count - 1) { tokens.append(String(chars[i...i+1])) }
        }
        return tokens
    }

    public static func mapUserPrompt(dispute: Dispute, draft: String, caseTypeTitle: String) -> String {
        """
        案件类型：\(caseTypeTitle)
        争议焦点：\(dispute.title)
        本批 L2 中性蒸馏底稿（Map 阶段）：
        \(String(draft.prefix(45_000)))

        请只围绕该争点抽取本批材料中的要点（不超过 3,000 字）：支持我方事实、不利事实、矛盾/证据缺口、待核实事项，每条尽量附 L2 任务号/文件名/页码坐标；不得编造或扩散到无关争点。
        """
    }

    public static func directUserPrompt(dispute: Dispute, draft: String, caseTypeTitle: String) -> String {
        """
        案件类型：\(caseTypeTitle)
        争议焦点：\(dispute.title)
        L2 中性事实蒸馏底稿：
        \(String(draft.prefix(70_000)))

        请输出该争点的 L1 分类摘要（不超过 3,000 字），必须分四节：① 支持我方/有利事实；② 不利事实与对方可能抗辩；③ 矛盾与证据缺口；④ 待核实事项。每条保留证据坐标（任务号/文件名/页码），不得编造。
        """
    }

    public static func reduceUserPrompt(dispute: Dispute, batchSummaries: [String], caseTypeTitle: String) -> String {
        """
        案件类型：\(caseTypeTitle)
        争议焦点：\(dispute.title)
        以下是同一争点分批 Map 的摘要，请归并去重为一份完整 L1 争点摘要（不超过 3,000 字，保留坐标、支持/不利/矛盾缺口/待核实四节，不得丢失关键事实）：
        \(batchSummaries.enumerated().map { "【批次\($0.offset + 1)】\n\($0.element)" }.joined(separator: "\n\n"))
        """
    }
}
