import Foundation
import CoreGraphics

// MARK: - 原诉讼可视化数据模型（结构化底稿）

public struct VizEvent: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var date: String
    public var title: String
    public var detail: String
    public var source: String
    public var disputed: Bool
    public init(id: String = "", date: String = "", title: String = "", detail: String = "", source: String = "", disputed: Bool = false) {
        self.id = id; self.date = date; self.title = title; self.detail = detail; self.source = source; self.disputed = disputed
    }
    enum CodingKeys: String, CodingKey { case id, date, title, detail, source, disputed }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        date = (try? c.decodeIfPresent(String.self, forKey: .date)) ?? ""
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        detail = (try? c.decodeIfPresent(String.self, forKey: .detail)) ?? ""
        source = (try? c.decodeIfPresent(String.self, forKey: .source)) ?? ""
        disputed = (try? c.decodeIfPresent(Bool.self, forKey: .disputed)) ?? false
    }
}

public struct VizParty: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var role: String
    public var note: String
    public init(id: String = "", name: String = "", role: String = "", note: String = "") {
        self.id = id; self.name = name; self.role = role; self.note = note
    }
    enum CodingKeys: String, CodingKey { case id, name, role, note }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? ""
        role = (try? c.decodeIfPresent(String.self, forKey: .role)) ?? ""
        note = (try? c.decodeIfPresent(String.self, forKey: .note)) ?? ""
    }
}

public struct VizRelation: Codable, Hashable, Sendable {
    public var from: String
    public var to: String
    public var label: String
    public var source: String
    public init(from: String = "", to: String = "", label: String = "", source: String = "") {
        self.from = from; self.to = to; self.label = label; self.source = source
    }
    enum CodingKeys: String, CodingKey { case from, to, label, source }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        from = (try? c.decodeIfPresent(String.self, forKey: .from)) ?? ""
        to = (try? c.decodeIfPresent(String.self, forKey: .to)) ?? ""
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        source = (try? c.decodeIfPresent(String.self, forKey: .source)) ?? ""
    }
}

public struct VizClaim: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var issue: String
    public var claimant: String
    public var claim: String
    public var defense: String
    public var courtView: String
    public var basis: String
    public var source: String
    public init(id: String = "", issue: String = "", claimant: String = "", claim: String = "", defense: String = "", courtView: String = "", basis: String = "", source: String = "") {
        self.id = id; self.issue = issue; self.claimant = claimant; self.claim = claim
        self.defense = defense; self.courtView = courtView; self.basis = basis; self.source = source
    }
    enum CodingKeys: String, CodingKey { case id, issue, claimant, claim, defense, courtView, basis, source }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        issue = (try? c.decodeIfPresent(String.self, forKey: .issue)) ?? ""
        claimant = (try? c.decodeIfPresent(String.self, forKey: .claimant)) ?? ""
        claim = (try? c.decodeIfPresent(String.self, forKey: .claim)) ?? ""
        defense = (try? c.decodeIfPresent(String.self, forKey: .defense)) ?? ""
        courtView = (try? c.decodeIfPresent(String.self, forKey: .courtView)) ?? ""
        basis = (try? c.decodeIfPresent(String.self, forKey: .basis)) ?? ""
        source = (try? c.decodeIfPresent(String.self, forKey: .source)) ?? ""
    }
}

public struct VizFact: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var date: String
    public var fact: String
    public var source: String
    public var dispute: String
    public var disputed: Bool
    public init(id: String = "", date: String = "", fact: String = "", source: String = "", dispute: String = "", disputed: Bool = false) {
        self.id = id; self.date = date; self.fact = fact; self.source = source; self.dispute = dispute; self.disputed = disputed
    }
    enum CodingKeys: String, CodingKey { case id, date, fact, source, dispute, disputed }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        date = (try? c.decodeIfPresent(String.self, forKey: .date)) ?? ""
        fact = (try? c.decodeIfPresent(String.self, forKey: .fact)) ?? ""
        source = (try? c.decodeIfPresent(String.self, forKey: .source)) ?? ""
        dispute = (try? c.decodeIfPresent(String.self, forKey: .dispute)) ?? ""
        disputed = (try? c.decodeIfPresent(Bool.self, forKey: .disputed)) ?? false
    }
}

public struct VizStatItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var label: String
    public var value: Double
    public init(id: String = "", label: String = "", value: Double = 0) {
        self.id = id; self.label = label; self.value = value
    }
    enum CodingKeys: String, CodingKey { case id, label, value }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(String.self, forKey: .id)) ?? ""
        label = (try? c.decodeIfPresent(String.self, forKey: .label)) ?? ""
        if let d = try? c.decodeIfPresent(Double.self, forKey: .value) { value = d }
        else if let s = try? c.decodeIfPresent(String.self, forKey: .value) { value = Double(s.trimmingCharacters(in: .whitespaces)) ?? 0 }
        else { value = 0 }
    }
}

public struct VizStats: Codable, Hashable, Sendable {
    public var title: String
    public var unit: String
    public var items: [VizStatItem]
    public init(title: String = "", unit: String = "", items: [VizStatItem] = []) {
        self.title = title; self.unit = unit; self.items = items
    }
    enum CodingKeys: String, CodingKey { case title, unit, items }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        unit = (try? c.decodeIfPresent(String.self, forKey: .unit)) ?? ""
        items = (try? c.decodeIfPresent([VizStatItem].self, forKey: .items)) ?? []
    }
}

public struct VizCaseData: Codable, Hashable, Sendable {
    public var caseName: String
    public var cause: String
    public var summary: String
    public var events: [VizEvent]
    public var parties: [VizParty]
    public var relations: [VizRelation]
    public var claims: [VizClaim]
    public var facts: [VizFact]
    public var stats: VizStats

    public init(
        caseName: String = "", cause: String = "", summary: String = "",
        events: [VizEvent] = [], parties: [VizParty] = [], relations: [VizRelation] = [],
        claims: [VizClaim] = [], facts: [VizFact] = [], stats: VizStats = VizStats()
    ) {
        self.caseName = caseName; self.cause = cause; self.summary = summary
        self.events = events; self.parties = parties; self.relations = relations
        self.claims = claims; self.facts = facts; self.stats = stats
    }

    enum CodingKeys: String, CodingKey {
        case caseName, cause, summary, events, parties, relations, claims, facts, stats
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        caseName = (try? c.decodeIfPresent(String.self, forKey: .caseName)) ?? ""
        cause = (try? c.decodeIfPresent(String.self, forKey: .cause)) ?? ""
        summary = (try? c.decodeIfPresent(String.self, forKey: .summary)) ?? ""
        events = (try? c.decodeIfPresent([VizEvent].self, forKey: .events)) ?? []
        parties = (try? c.decodeIfPresent([VizParty].self, forKey: .parties)) ?? []
        relations = (try? c.decodeIfPresent([VizRelation].self, forKey: .relations)) ?? []
        claims = (try? c.decodeIfPresent([VizClaim].self, forKey: .claims)) ?? []
        facts = (try? c.decodeIfPresent([VizFact].self, forKey: .facts)) ?? []
        stats = (try? c.decodeIfPresent(VizStats.self, forKey: .stats)) ?? VizStats()
        normalizeIDs()
    }

    public init?(caseName: String? = nil, rawJSON: String) {
        guard let data = VizCaseDataParser.extractJSON(from: rawJSON)?.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(VizCaseData.self, from: data) else { return nil }
        self = decoded
        normalizeIDs()
    }

    public mutating func normalizeIDs() {
        for i in events.indices { if events[i].id.trimmingCharacters(in: .whitespaces).isEmpty { events[i].id = "E\(i + 1)" } }
        for i in parties.indices { if parties[i].id.trimmingCharacters(in: .whitespaces).isEmpty { parties[i].id = "P\(i + 1)" } }
        for i in claims.indices { if claims[i].id.trimmingCharacters(in: .whitespaces).isEmpty { claims[i].id = "C\(i + 1)" } }
        for i in facts.indices { if facts[i].id.trimmingCharacters(in: .whitespaces).isEmpty { facts[i].id = "F\(i + 1)" } }
        for i in stats.items.indices { if stats.items[i].id.trimmingCharacters(in: .whitespaces).isEmpty { stats.items[i].id = "S\(i + 1)" } }
    }
}

public enum VizCaseDataParser {
    public static func extractJSON(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = text.range(of: "```") {
            var inside = String(text[start.upperBound...])
            if let end = inside.range(of: "```") { inside = String(inside[..<end.lowerBound]) }
            inside = inside.trimmingCharacters(in: .whitespacesAndNewlines)
            if inside.lowercased().hasPrefix("json") {
                inside = String(inside.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            text = inside
        }
        guard let first = text.firstIndex(of: "{") else { return nil }
        // 提取第一个完整的 JSON 对象（按字符串/转义/括号深度配对），避免末尾说明文字干扰
        var depth = 0
        var inString = false
        var escaped = false
        var index = first
        while index < text.endIndex {
            let ch = text[index]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else {
                if ch == "\"" { inString = true }
                else if ch == "{" { depth += 1 }
                else if ch == "}" {
                    depth -= 1
                    if depth == 0 { return String(text[first...index]) }
                }
            }
            index = text.index(after: index)
        }
        // 括号未闭合时退回最后 } 截取，交给修复/重试逻辑
        guard let last = text.lastIndex(of: "}"), first <= last else { return nil }
        return String(text[first...last])
    }

    /// 修复模型 JSON 中常见的小问题：字符串内裸换行、未转义的英文引号、尾随逗号。
    public static func repair(_ json: String) -> String {
        var output = ""
        var inString = false
        var escaped = false
        let chars = Array(json)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inString {
                if escaped {
                    output.append(ch)
                    escaped = false
                    i += 1
                    continue
                }
                if ch == "\\" {
                    output.append(ch)
                    escaped = true
                    i += 1
                    continue
                }
                if ch == "\n" || ch == "\r" || ch == "\t" {
                    output.append(" ")
                    i += 1
                    continue
                }
                if ch == "\"" {
                    // 判断该引号是字符串结束还是正文里的未转义引号：向后看下一个有效字符
                    var j = i + 1
                    while j < chars.count && (chars[j] == " " || chars[j] == "\n" || chars[j] == "\r" || chars[j] == "\t") { j += 1 }
                    let next: Character? = j < chars.count ? chars[j] : nil
                    if let next, next == "," || next == "}" || next == "]" || next == ":" || next == " " || next == "\n" || next == "\r" || next == "\t" {
                        output.append(ch)
                        inString = false
                    } else {
                        output.append("\\\"")
                    }
                    i += 1
                    continue
                }
                output.append(ch)
                i += 1
            } else {
                if ch == "\"" {
                    inString = true
                    output.append(ch)
                } else {
                    output.append(ch)
                }
                i += 1
            }
        }
        // 去除 } / ] 前的尾随逗号
        var cleaned = output
        if let regex = try? NSRegularExpression(pattern: #",\s*([}\]])"#, options: []) {
            let ns = cleaned as NSString
            cleaned = regex.stringByReplacingMatches(in: cleaned, range: NSRange(location: 0, length: ns.length), withTemplate: "$1")
        }
        return cleaned
    }

    public static func parse(_ raw: String) -> VizCaseData? {
        guard let json = extractJSON(from: raw), let data = json.data(using: .utf8) else { return nil }
        if var result = try? JSONDecoder().decode(VizCaseData.self, from: data) {
            result.normalizeIDs()
            return result
        }
        let repaired = repair(json)
        guard let repairedData = repaired.data(using: .utf8) else { return nil }
        guard var result = try? JSONDecoder().decode(VizCaseData.self, from: repairedData) else { return nil }
        result.normalizeIDs()
        return result
    }
}

// MARK: - 提示词（模型只输出结构化 JSON，渲染由本机确定性代码完成）

public enum NativeVisualizationPrompt {
    public static func system(moduleID: String) -> String {
        let focus: String
        switch moduleID.uppercased() {
        case "V2": focus = "重点完整提取 events（按时间顺序的案件事件），每条标明出处 source（材料文件名/段落原文摘录）。"
        case "V3": focus = "重点提取 parties（主体）与 relations（关系，from/to 用主体名称），并给出 source。"
        case "V4": focus = "重点提取 facts（案件事实大事记），每条含 date、fact、source；有冲突写进 dispute 并 disputed=true。"
        case "V5": focus = "重点提取 claims（每个争点：claimant 主张、claim 内容、defense 对方抗辩、courtView 法院审查/裁判观点、basis 依据、source 出处）。"
        case "V6": focus = "重点提取 stats（统计口径 title、unit 单位、items 每项 label 与 value 数值）；不得编造数字，无法统计则留空并在 summary 说明。"
        case "V8": focus = "全面提取 events、facts、parties、claims；对各方材料说法不一致的地方，把冲突写进对应 fact 的 dispute 并标 disputed=true，不替律师擅自选定。"
        case "V0": focus = "梳理摘要、主体、事件、争点与事实，作为出图方案底稿。"
        default: focus = "全面提取主体、事件、事实与争点，用于重画为规范诉讼图。"
        }
        return """
        你是一名严谨的中国诉讼可视化律师助理。把律师提供的案件材料整理成结构化的案件底稿 JSON，供本机确定性渲染为诉讼可视化图表/看板。
        只输出一个严格合法的 JSON 对象，不要 Markdown 代码块，不要解释，不要任何前后缀。字段结构：
        {"caseName":"案件名称","cause":"案由","summary":"三句话以内概述","events":[{"id":"E1","date":"YYYY-MM-DD或原文表述","title":"事件标题","detail":"经过","source":"出处原文摘录","disputed":false}],"parties":[{"id":"P1","name":"名称","role":"原告/被告/第三人等","note":""}],"relations":[{"from":"主体名","to":"主体名","label":"关系或标的","source":"出处"}],"claims":[{"id":"C1","issue":"争点","claimant":"主张方","claim":"主张内容","defense":"对方抗辩","courtView":"法院审查/裁判观点","basis":"依据","source":"出处"}],"facts":[{"id":"F1","date":"日期","fact":"事实","source":"出处","dispute":"存在分歧的各方说法，没有留空","disputed":false}],"stats":{"title":"统计标题","unit":"条/元/%","items":[{"label":"类别","value":1}]}}
        要求：
        1. \(focus)
        2. 只依据律师提供的材料，不得编造日期、金额、当事人、案号、事实或法条；材料未提供的填“待补充/待核实”或在 summary 说明。
        3. source 尽量照录原文片段（不超过 60 字），便于溯源；不要改写原文意思。
        4. 日期尽量统一为 YYYY-MM-DD，原文只有年月日或表述不清时保留原文写法。
        5. 没有数据的数组输出 []，不要省略字段；数字字段必须是数字。
        6. 这份底稿会直接渲染给律师和法院使用，必须克制、准确、不写情绪化或代理立场评价。
        7. 必须输出完整闭合的合法 JSON：字符串内不要出现未转义的英文双引号（需要引用时用中文引号“”或「」），不要输出尾随逗号或注释；内容较长也要保证所有方括号/花括号成对闭合。
        """
    }

    public static func user(materials: String, instruction: String) -> String {
        """
        律师补充要求：\(instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "（无，按常规诉讼可视化规范整理）" : instruction)

        案件材料：
        \(String(materials.prefix(40_000)))
        """
    }
}

// MARK: - 确定性渲染（SVG / HTML / Markdown）

public enum NativeVisualizationRenderer {
    public struct Output: Sendable {
        public let fileName: String
        public let content: String
        public let kindLabel: String
        public init(fileName: String, content: String, kindLabel: String) {
            self.fileName = fileName; self.content = content; self.kindLabel = kindLabel
        }
    }

    public static func render(moduleID: String, data: VizCaseData) -> [Output] {
        var outputs: [Output] = []
        outputs.append(Output(fileName: "案件底稿.json", content: encodeBase(data), kindLabel: "JSON 底稿"))
        outputs.append(Output(fileName: "案件底稿.md", content: markdownBase(data), kindLabel: "Markdown 底稿"))
        switch moduleID.uppercased() {
        case "V8":
            outputs.append(Output(fileName: "案件看板.html", content: caseBoardHTML(data), kindLabel: "HTML 案件看板"))
        case "V2":
            outputs.append(Output(fileName: "时间轴.svg", content: timelineSVG(data), kindLabel: "SVG 时间轴"))
            outputs.append(Output(fileName: "时间轴溯源索引.md", content: timelineTraceMarkdown(data), kindLabel: "Markdown 溯源索引"))
        case "V4":
            outputs.append(Output(fileName: "大事记.html", content: chronicleHTML(data), kindLabel: "HTML 大事记"))
            outputs.append(Output(fileName: "大事记.md", content: chronicleMarkdown(data), kindLabel: "Markdown 大事记"))
        case "V3":
            outputs.append(Output(fileName: "法律关系图.svg", content: relationSVG(data), kindLabel: "SVG 法律关系图"))
        case "V5":
            outputs.append(Output(fileName: "庭审对抗图.svg", content: confrontationSVG(data), kindLabel: "SVG 庭审对抗图"))
        case "V6":
            outputs.append(Output(fileName: "法律图表.svg", content: chartSVG(data), kindLabel: "SVG 统计图"))
        case "V7":
            outputs.append(Output(fileName: "法律课件.html", content: coursewareHTML(data), kindLabel: "HTML 课件"))
        case "V1":
            outputs.append(Output(fileName: "诉讼可视化重画.svg", content: relationSVG(data), kindLabel: "SVG 诉讼图"))
        default: // V0
            outputs.append(Output(fileName: "出图方案.md", content: specPlanMarkdown(data), kindLabel: "Markdown 出图方案"))
        }
        return outputs
    }

    // MARK: Helpers

    static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    static func encodeBase(_ data: VizCaseData) -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(data), let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }

    static func truncate(_ s: String, _ n: Int) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.count <= n ? t : String(t.prefix(n)) + "…"
    }

    static func wrapLines(_ text: String, perLine: Int = 26, maxLines: Int = 4) -> [String] {
        let trimmed = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var lines: [String] = []
        var current = ""
        for ch in trimmed {
            current.append(ch)
            if current.count >= perLine {
                lines.append(current)
                current = ""
                if lines.count == maxLines { break }
            }
        }
        if lines.count < maxLines, !current.isEmpty { lines.append(current) }
        if lines.count == maxLines && trimmed.count > perLine * maxLines {
            lines[maxLines - 1] = String(lines[maxLines - 1].dropLast()) + "…"
        }
        return lines
    }

    public static func sortedEvents(_ data: VizCaseData) -> [VizEvent] {
        data.events.sorted { a, b in
            let da = a.date.trimmingCharacters(in: .whitespaces)
            let db = b.date.trimmingCharacters(in: .whitespaces)
            if da == db { return false }
            if da.count >= 4 && db.count >= 4 { return da < db }
            return false
        }
    }

    static func caseTitle(_ data: VizCaseData) -> String {
        let name = data.caseName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? "案件可视化底稿" : name
    }

    // MARK: 时间轴 SVG

    public static func timelineSVG(_ data: VizCaseData) -> String {
        let events = sortedEvents(data)
        let width = 1100
        let cardX = 230
        let cardW = 810
        let titleLines = wrapLines(caseTitle(data) + " · 案件时间轴", perLine: 38, maxLines: 2)
        let summaryLines = wrapLines(data.summary, perLine: 80, maxLines: 2)
        let headerHeight = 82 + CGFloat(titleLines.count) * 22 + CGFloat(summaryLines.count) * 15
        let top: CGFloat = max(110, headerHeight + 18)
        var y: CGFloat = top
        var cards: [String] = []
        if events.isEmpty {
            cards.append("<text x=\"550\" y=\"180\" text-anchor=\"middle\" font-size=\"18\" fill=\"#64748b\">材料中暂无可提取的时间事件，请补充案件材料</text>")
            y = 220
        } else {
            for (i, event) in events.enumerated() {
                let detailLines = wrapLines(event.detail, perLine: 42, maxLines: 3)
                let titleLines = wrapLines(event.title.isEmpty ? "事件" : event.title, perLine: 24, maxLines: 2)
                let sourceLines = wrapLines(event.source, perLine: 48, maxLines: 1)
                let linesCount = titleLines.count + detailLines.count + sourceLines.count
                let cardH = max(74, CGFloat(38 + linesCount * 18))
                let centerY = y + cardH / 2
                let accent = event.disputed ? "#dc2626" : "#2563eb"
                cards.append("<circle cx=\"70\" cy=\"\(fmt(centerY))\" r=\"8\" fill=\"\(accent)\"/>")
                cards.append("<text x=\"94\" y=\"\(fmt(centerY + 5))\" font-size=\"14\" font-weight=\"700\" fill=\"#1e293b\">\(esc(event.date.isEmpty ? "时间待核" : event.date))</text>")
                cards.append("<line x1=\"70\" y1=\"\(fmt(centerY))\" x2=\"\(cardX)\" y2=\"\(fmt(centerY))\" stroke=\"#cbd5e1\" stroke-width=\"1.5\"/>")
                cards.append("<rect x=\"\(cardX)\" y=\"\(fmt(y))\" width=\"\(cardW)\" height=\"\(fmt(cardH))\" rx=\"10\" fill=\"\(event.disputed ? "#fef2f2" : "#ffffff")\" stroke=\"\(event.disputed ? "#fca5a5" : "#cbd5e1")\"/>")
                var textY = y + 24
                for line in titleLines {
                    cards.append("<text x=\"\(cardX + 16)\" y=\"\(fmt(textY))\" font-size=\"15\" font-weight=\"700\" fill=\"#0f172a\">\(esc(line))</text>")
                    textY += 19
                }
                for line in detailLines {
                    cards.append("<text x=\"\(cardX + 16)\" y=\"\(fmt(textY))\" font-size=\"12\" fill=\"#334155\">\(esc(line))</text>")
                    textY += 17
                }
                if let firstSource = sourceLines.first {
                    cards.append("<text x=\"\(cardX + 16)\" y=\"\(fmt(textY + 2))\" font-size=\"10.5\" fill=\"#64748b\">出处：\(esc(firstSource))</text>")
                }
                if event.disputed {
                    cards.append("<text x=\"\(cardX + cardW - 14)\" y=\"\(fmt(y + 20))\" text-anchor=\"end\" font-size=\"10.5\" fill=\"#dc2626\" font-weight=\"700\">有争议</text>")
                }
                cards.append("<text x=\"\(cardX + cardW - 14)\" y=\"\(fmt(y + cardH - 10))\" text-anchor=\"end\" font-size=\"10\" fill=\"#94a3b8\">\(esc(event.id)) · \(i + 1)/\(events.count)</text>")
                y += cardH + 16
            }
            y += 10
        }
        let height = Int(y + 30)
        var headerText = ""
        var headerY: CGFloat = 42
        for line in titleLines {
            headerText += "<text x=\"40\" y=\"\(fmt(headerY))\" font-size=\"21\" font-weight=\"800\" fill=\"#0f172a\">\(esc(line))</text>\n"
            headerY += 23
        }
        headerY += 4
        headerText += "<text x=\"40\" y=\"\(fmt(headerY))\" font-size=\"12.5\" fill=\"#475569\">案由：\(esc(data.cause.isEmpty ? "待核实" : data.cause))　共 \(events.count) 个时间事件　日期存疑或存在争议的节点以红色标示</text>\n"
        headerY += 19
        for line in summaryLines {
            headerText += "<text x=\"40\" y=\"\(fmt(headerY))\" font-size=\"11.5\" fill=\"#64748b\">\(esc(line))</text>\n"
            headerY += 15
        }
        return """
        <svg xmlns="http://www.w3.org/2000/svg" width="\(width)" height="\(height)" viewBox="0 0 \(width) \(height)">
        <style>text{font-family:"Songti SC","STSong","Noto Serif CJK SC","PingFang SC",serif;}</style>
        <rect width="100%" height="100%" fill="#f8fafc"/>
        \(headerText)
        <line x1="70" y1="\(fmt(top - 12))" x2="70" y2="\(fmt(y - 6))" stroke="#94a3b8" stroke-width="2"/>
        \(cards.joined(separator: "\n"))
        </svg>
        """
    }

    static func fmt(_ value: CGFloat) -> String { String(format: "%.1f", value) }

    // MARK: 大事记

    static func chronicleRows(_ data: VizCaseData) -> [(date: String, fact: String, source: String, dispute: String, disputed: Bool)] {
        if !data.facts.isEmpty {
            return data.facts.map { ($0.date, $0.fact, $0.source, $0.dispute, $0.disputed) }
        }
        return data.events.map { ($0.date, ($0.title.isEmpty ? "" : $0.title + "：") + $0.detail, $0.source, "", $0.disputed) }
    }

    public static func chronicleMarkdown(_ data: VizCaseData) -> String {
        let rows = chronicleRows(data)
        var lines: [String] = ["# \(caseTitle(data)) · 大事记", "", "案由：\(data.cause.isEmpty ? "待核实" : data.cause)", ""]
        if rows.isEmpty { lines.append("（材料中暂无可提取的事实）") }
        for (i, row) in rows.enumerated() {
            lines.append("\(i + 1). **\(row.date.isEmpty ? "时间待核" : row.date)**　\(row.fact)\(row.disputed ? "【存在争议】" : "")")
            if !row.source.isEmpty { lines.append("   出处：\(row.source)") }
            if !row.dispute.isEmpty { lines.append("   争议：\(row.dispute)") }
        }
        return lines.joined(separator: "\n")
    }

    public static func chronicleHTML(_ data: VizCaseData) -> String {
        let rows = chronicleRows(data)
        let body: String
        if rows.isEmpty {
            body = "<tr><td colspan=\"5\" class=\"empty\">材料中暂无可提取的事实</td></tr>"
        } else {
            body = rows.enumerated().map { i, row in
                """
                <tr class="\(row.disputed ? "disputed" : "")">
                  <td class="num">\(i + 1)</td>
                  <td class="date">\(esc(row.date.isEmpty ? "时间待核" : row.date))</td>
                  <td>\(esc(row.fact))\(row.disputed ? " <span class=\"tag\">存在争议</span>" : "")</td>
                  <td class="source">\(esc(row.source))</td>
                  <td class="dispute">\(esc(row.dispute))</td>
                </tr>
                """
            }.joined(separator: "\n")
        }
        return htmlPage(title: "\(caseTitle(data)) · 大事记", body: """
        <header><h1>\(esc(caseTitle(data)))</h1><p>大事记表　·　案由：\(esc(data.cause.isEmpty ? "待核实" : data.cause))　·　共 \(rows.count) 条</p><p class="sub">\(esc(data.summary))</p></header>
        <table><thead><tr><th>序号</th><th>日期</th><th>事实经过</th><th>材料出处</th><th>说法不一/待审</th></tr></thead><tbody>\(body)</tbody></table>
        <footer>本表由 OpenLawyer 依据律师提供材料整理，每项事实均标注出处；引用前请核对原件。</footer>
        """)
    }

    // MARK: 法律关系图 SVG

    static func resolveParty(_ name: String, in data: VizCaseData) -> VizParty? {
        let target = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if let byName = data.parties.first(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) == target || $0.id == target }) {
            return byName
        }
        return nil
    }

    private static func relationTint(_ role: String) -> (stroke: String, soft: String, label: String) {
        let r = role.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["原告", "申请人", "上诉人", "债权人", "买方", "委托方", "发包方", "出租方"].contains(where: { r.contains($0) }) {
            return ("#2563eb", "#eff6ff", "#1d4ed8")
        }
        if ["被告", "被申请人", "被上诉人", "债务人", "卖方", "受托方", "承包方", "承租方"].contains(where: { r.contains($0) }) {
            return ("#b45309", "#fff7ed", "#b45309")
        }
        return ("#0f766e", "#f0fdfa", "#0f766e")
    }

    private static func edgeAnchor(frame: CGRect, toward target: CGPoint, horizontal: Bool) -> CGPoint {
        if horizontal {
            return CGPoint(x: target.x >= frame.midX ? frame.maxX : frame.minX, y: frame.midY)
        }
        return CGPoint(x: frame.midX, y: target.y >= frame.midY ? frame.maxY : frame.minY)
    }

    public static func relationSVG(_ data: VizCaseData) -> String {
        let parties = data.parties
        let width: CGFloat = 1100
        let boxW: CGFloat = 268
        let boxH: CGFloat = 96
        let top: CGFloat = 156
        let rowGap: CGFloat = 74
        let colGap: CGFloat = 196
        let leftX: CGFloat = 72
        let rightX: CGFloat = width - 72 - boxW

        func isLeft(_ p: VizParty) -> Bool {
            let r = p.role
            return ["原告", "申请人", "上诉人", "债权人", "买方", "委托方", "发包方", "出租方"].contains { r.contains($0) }
        }
        func isRight(_ p: VizParty) -> Bool {
            let r = p.role
            return ["被告", "被申请人", "被上诉人", "债务人", "卖方", "受托方", "承包方", "承租方", "第三人"].contains { r.contains($0) }
        }

        var frames: [String: CGRect] = [:]
        var centers: [String: CGPoint] = [:]
        var leftColumn: [VizParty] = []
        var rightColumn: [VizParty] = []

        let hasClearSides = parties.contains(where: isLeft) && parties.contains(where: isRight)
        if parties.count == 1 {
            let p = parties[0]
            let frame = CGRect(x: (width - boxW) / 2, y: top + 30, width: boxW, height: boxH)
            frames[p.id] = frame
            centers[p.id] = CGPoint(x: frame.midX, y: frame.midY)
        } else if hasClearSides {
            leftColumn = parties.filter(isLeft)
            rightColumn = parties.filter { !isLeft($0) }
        } else {
            // 没有明确原被告角色时按左右两列交错排列，保证列间有足够空间放关系标签
            for (i, p) in parties.enumerated() {
                if i % 2 == 0 { leftColumn.append(p) } else { rightColumn.append(p) }
            }
        }

        if !leftColumn.isEmpty || !rightColumn.isEmpty {
            let maxRows = max(leftColumn.count, rightColumn.count)
            let columnHeight = CGFloat(maxRows) * boxH + CGFloat(max(0, maxRows - 1)) * rowGap
            let leftHeight = CGFloat(leftColumn.count) * boxH + CGFloat(max(0, leftColumn.count - 1)) * rowGap
            let rightHeight = CGFloat(rightColumn.count) * boxH + CGFloat(max(0, rightColumn.count - 1)) * rowGap
            let baseY = top + max(0, (columnHeight - max(leftHeight, rightHeight)) / 2)
            for (i, p) in leftColumn.enumerated() {
                let offset = (columnHeight - leftHeight) / 2
                let frame = CGRect(x: leftX, y: baseY + offset + CGFloat(i) * (boxH + rowGap), width: boxW, height: boxH)
                frames[p.id] = frame
                centers[p.id] = CGPoint(x: frame.midX, y: frame.midY)
            }
            for (i, p) in rightColumn.enumerated() {
                let offset = (columnHeight - rightHeight) / 2
                let frame = CGRect(x: rightX, y: baseY + offset + CGFloat(i) * (boxH + rowGap), width: boxW, height: boxH)
                frames[p.id] = frame
                centers[p.id] = CGPoint(x: frame.midX, y: frame.midY)
            }
        }

        let maxY = frames.values.map(\.maxY).max() ?? (top + boxH)
        let relationSourceLines: [String] = data.relations.enumerated().map { i, rel in
            let from = resolveParty(rel.from, in: data)?.name ?? rel.from
            let to = resolveParty(rel.to, in: data)?.name ?? rel.to
            let label = rel.label.trimmingCharacters(in: .whitespacesAndNewlines)
            let source = rel.source.trimmingCharacters(in: .whitespacesAndNewlines)
            var line = "\(i + 1). \(from) → \(to)\(label.isEmpty ? "" : "：\(label)")"
            if !source.isEmpty { line += "（出处：\(source)）" }
            return line
        }
        let footnoteH: CGFloat = data.relations.isEmpty ? 0 : 34 + CGFloat(data.relations.count) * 17
        let height = max(420, Int(maxY + 54 + footnoteH))

        var parts: [String] = []
        parts.append("<defs><marker id=\"relArrow\" viewBox=\"0 0 10 10\" refX=\"8.5\" refY=\"5\" markerWidth=\"7\" markerHeight=\"7\" orient=\"auto-start-reverse\"><path d=\"M 0 0 L 10 5 L 0 10 z\" fill=\"#64748b\"/></marker></defs>")
        parts.append("<rect width=\"100%\" height=\"100%\" fill=\"#f8fafc\"/>")
        parts.append("<text x=\"40\" y=\"44\" font-size=\"21\" font-weight=\"800\" fill=\"#0f172a\">\(esc(truncate(caseTitle(data), 44))) · 法律关系图</text>")
        parts.append("<text x=\"40\" y=\"70\" font-size=\"12.5\" fill=\"#475569\">案由：\(esc(data.cause.isEmpty ? "待核实" : data.cause))　主体 \(parties.count) 个　关系 \(data.relations.count) 条</text>")
        let summaryLine = esc(truncate(data.summary, 84))
        if !summaryLine.isEmpty {
            parts.append("<text x=\"40\" y=\"92\" font-size=\"11.5\" fill=\"#64748b\">\(summaryLine)</text>")
        }

        if parties.isEmpty {
            parts.append("<text x=\"550\" y=\"260\" text-anchor=\"middle\" font-size=\"16\" fill=\"#64748b\">材料中暂未提取出明确主体与法律关系</text>")
        } else {
            // 先画关系线，再画主体卡片，避免线条压住卡片文字
            var labelChips: [String] = []
            for (i, rel) in data.relations.enumerated() {
                guard let from = resolveParty(rel.from, in: data), let to = resolveParty(rel.to, in: data),
                      let aFrame = frames[from.id], let bFrame = frames[to.id] else { continue }
                let aCenter = CGPoint(x: aFrame.midX, y: aFrame.midY)
                let bCenter = CGPoint(x: bFrame.midX, y: bFrame.midY)
                let dx = bCenter.x - aCenter.x
                let dy = bCenter.y - aCenter.y
                let horizontal = abs(dx) >= abs(dy)
                let useSideRoute = abs(dx) < 40 // 同一列上下关系：走卡片外侧弧线
                let start: CGPoint
                let end: CGPoint
                let c1: CGPoint
                let c2: CGPoint
                var labelPoint: CGPoint
                if useSideRoute {
                    let sideX = max(aFrame.maxX, bFrame.maxX) + 62 + CGFloat(i % 2) * 18
                    start = CGPoint(x: aFrame.maxX, y: aFrame.midY)
                    end = CGPoint(x: bFrame.maxX, y: bFrame.midY)
                    c1 = CGPoint(x: sideX, y: start.y)
                    c2 = CGPoint(x: sideX, y: end.y)
                    labelPoint = CGPoint(x: sideX + 4, y: (start.y + end.y) / 2)
                } else if horizontal {
                    start = edgeAnchor(frame: aFrame, toward: bCenter, horizontal: true)
                    end = edgeAnchor(frame: bFrame, toward: aCenter, horizontal: true)
                    let bow = CGFloat(i % 3 - 1) * 18
                    c1 = CGPoint(x: start.x + (end.x - start.x) * 0.42, y: start.y + bow)
                    c2 = CGPoint(x: start.x + (end.x - start.x) * 0.58, y: end.y + bow)
                    labelPoint = CGPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2 + bow * 0.75)
                } else {
                    start = edgeAnchor(frame: aFrame, toward: bCenter, horizontal: false)
                    end = edgeAnchor(frame: bFrame, toward: aCenter, horizontal: false)
                    let bow = CGFloat(i % 2 == 0 ? 1 : -1) * 46
                    c1 = CGPoint(x: start.x + bow, y: start.y + (end.y - start.y) * 0.35)
                    c2 = CGPoint(x: end.x + bow, y: start.y + (end.y - start.y) * 0.65)
                    labelPoint = CGPoint(x: (start.x + end.x) / 2 + bow * 0.75, y: (start.y + end.y) / 2)
                }
                parts.append("<path d=\"M \(fmt(start.x)) \(fmt(start.y)) C \(fmt(c1.x)) \(fmt(c1.y)) \(fmt(c2.x)) \(fmt(c2.y)) \(fmt(end.x)) \(fmt(end.y))\" fill=\"none\" stroke=\"#64748b\" stroke-width=\"1.7\" marker-end=\"url(#relArrow)\"/>")
                let label = rel.label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "关系" : truncate(rel.label, 16)
                let chipW = CGFloat(label.count) * 12.2 + 20
                let chipH: CGFloat = 24
                labelChips.append("<rect x=\"\(fmt(labelPoint.x - chipW / 2))\" y=\"\(fmt(labelPoint.y - chipH / 2))\" width=\"\(fmt(chipW))\" height=\"\(fmt(chipH))\" rx=\"7\" fill=\"#ffffff\" stroke=\"#cbd5e1\"/>")
                labelChips.append("<text x=\"\(fmt(labelPoint.x))\" y=\"\(fmt(labelPoint.y + 4.2))\" text-anchor=\"middle\" font-size=\"11.5\" font-weight=\"600\" fill=\"#334155\">\(esc(label))</text>")
            }
            // 主体卡片
            for party in parties {
                guard let frame = frames[party.id] else { continue }
                let tint = relationTint(party.role)
                let role = party.role.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "主体" : party.role
                parts.append("<rect x=\"\(fmt(frame.minX))\" y=\"\(fmt(frame.minY))\" width=\"\(fmt(frame.width))\" height=\"\(fmt(frame.height))\" rx=\"12\" fill=\"#ffffff\" stroke=\"\(tint.stroke)\" stroke-width=\"1.6\"/>")
                parts.append("<path d=\"M \(fmt(frame.minX + 12)) \(fmt(frame.minY)) H \(fmt(frame.maxX - 12)) Q \(fmt(frame.maxX)) \(fmt(frame.minY)) \(fmt(frame.maxX)) \(fmt(frame.minY + 12)) V \(fmt(frame.minY + 28)) H \(fmt(frame.minX)) V \(fmt(frame.minY + 12)) Q \(fmt(frame.minX)) \(fmt(frame.minY)) \(fmt(frame.minX + 12)) \(fmt(frame.minY)) Z\" fill=\"\(tint.soft)\"/>")
                parts.append("<text x=\"\(fmt(frame.minX + 13))\" y=\"\(fmt(frame.minY + 19))\" font-size=\"11.5\" font-weight=\"700\" fill=\"\(tint.label)\">\(esc(role)) · \(esc(party.id))</text>")
                parts.append("<text x=\"\(fmt(frame.minX + 13))\" y=\"\(fmt(frame.minY + 55))\" font-size=\"15\" font-weight=\"700\" fill=\"#0f172a\">\(esc(truncate(party.name, 18)))</text>")
                if !party.note.isEmpty {
                    parts.append("<text x=\"\(fmt(frame.minX + 13))\" y=\"\(fmt(frame.minY + 77))\" font-size=\"10.5\" fill=\"#64748b\">\(esc(truncate(party.note, 26)))</text>")
                }
            }
            // 关系标签放在最上层，带白色底板，避免被线条/卡片遮挡
            parts.append(contentsOf: labelChips)

            if !relationSourceLines.isEmpty {
                let fy = maxY + 44
                parts.append("<line x1=\"40\" y1=\"\(fmt(fy - 22))\" x2=\"\(fmt(width - 40))\" y2=\"\(fmt(fy - 22))\" stroke=\"#e2e8f0\" stroke-width=\"1\"/>")
                parts.append("<text x=\"40\" y=\"\(fmt(fy))\" font-size=\"11\" font-weight=\"700\" fill=\"#64748b\">出处索引</text>")
                for (i, line) in relationSourceLines.enumerated() {
                    parts.append("<text x=\"40\" y=\"\(fmt(fy + 20 + CGFloat(i) * 17))\" font-size=\"10.5\" fill=\"#475569\">\(esc(truncate(line, 96)))</text>")
                }
            }
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(Int(width))\" height=\"\(height)\" viewBox=\"0 0 \(Int(width)) \(height)\"><style>text{font-family:\"Songti SC\",\"STSong\",\"Noto Serif CJK SC\",\"PingFang SC\",serif;}</style>\(parts.joined(separator: "\n"))</svg>"
    }

    // MARK: 庭审对抗图 SVG

    public static func confrontationSVG(_ data: VizCaseData) -> String {
        let claims = data.claims
        let width = 1120
        let rowH: CGFloat = 150
        let top: CGFloat = 110
        let height = max(480, Int(top + CGFloat(max(1, claims.count)) * (rowH + 14) + 60))
        var parts: [String] = []
        parts.append("<rect width=\"100%\" height=\"100%\" fill=\"#f8fafc\"/>")
        parts.append("<text x=\"40\" y=\"44\" font-size=\"23\" font-weight=\"800\" fill=\"#0f172a\">\(esc(caseTitle(data))) · 庭审对抗图</text>")
        parts.append("<text x=\"40\" y=\"70\" font-size=\"12.5\" fill=\"#475569\">主张 · 抗辩 · 法院审查　共 \(claims.count) 个争点</text>")
        let cols: [CGFloat] = [40, 410, 770]
        let colW: CGFloat = 340
        let headers = ["主张（谁主张什么）", "对方抗辩", "法院审查 / 依据"]
        for (i, h) in headers.enumerated() {
            parts.append("<rect x=\"\(cols[i])\" y=\"88\" width=\"\(colW)\" height=\"28\" rx=\"7\" fill=\"#1e293b\"/>")
            parts.append("<text x=\"\(cols[i] + 12)\" y=\"107\" font-size=\"12.5\" font-weight=\"700\" fill=\"#ffffff\">\(h)</text>")
        }
        if claims.isEmpty {
            parts.append("<text x=\"560\" y=\"250\" text-anchor=\"middle\" font-size=\"17\" fill=\"#64748b\">材料中暂未提取出明确争点与抗辩</text>")
        } else {
            for (i, claim) in claims.enumerated() {
                let y = top + CGFloat(i) * (rowH + 14)
                parts.append("<rect x=\"40\" y=\"\(fmt(y))\" width=\"1040\" height=\"\(fmt(rowH))\" rx=\"10\" fill=\"#ffffff\" stroke=\"#cbd5e1\"/>")
                parts.append("<rect x=\"40\" y=\"\(fmt(y))\" width=\"1040\" height=\"28\" rx=\"10\" fill=\"#f1f5f9\"/>")
                parts.append("<text x=\"54\" y=\"\(fmt(y + 19))\" font-size=\"12.5\" font-weight=\"700\" fill=\"#0f172a\">争点 \(claim.id)：\(esc(truncate(claim.issue.isEmpty ? "争点待归纳" : claim.issue, 54)))</text>")
                let blocks: [(x: CGFloat, text: String, color: String)] = [
                    (cols[0] + 12, (claim.claimant.isEmpty ? "" : "【\(claim.claimant)】") + claim.claim, "#0f172a"),
                    (cols[1] + 12, claim.defense, "#7c2d12"),
                    (cols[2] + 12, [claim.courtView, claim.basis.isEmpty ? "" : "依据：\(claim.basis)"].filter { !$0.isEmpty }.joined(separator: "\n"), "#14532d")
                ]
                for block in blocks {
                    let lines = wrapLines(block.text.isEmpty ? "待补充" : block.text, perLine: 27, maxLines: 5)
                    var textY = y + 52
                    for line in lines {
                        parts.append("<text x=\"\(fmt(block.x))\" y=\"\(fmt(textY))\" font-size=\"11.5\" fill=\"\(block.color)\">\(esc(line))</text>")
                        textY += 17
                    }
                }
                if !claim.source.isEmpty {
                    parts.append("<text x=\"54\" y=\"\(fmt(y + rowH - 10))\" font-size=\"10\" fill=\"#94a3b8\">出处：\(esc(truncate(claim.source, 90)))</text>")
                }
            }
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(width)\" height=\"\(height)\" viewBox=\"0 0 \(width) \(height)\"><style>text{font-family:\"Songti SC\",\"STSong\",\"PingFang SC\",serif;}</style>\(parts.joined(separator: "\n"))</svg>"
    }

    // MARK: 法律图表 SVG

    public static func chartSVG(_ data: VizCaseData) -> String {
        let items = data.stats.items.filter { $0.label.trimmingCharacters(in: .whitespaces).count > 0 }
        let width = 1000
        let rowH: CGFloat = 44
        let top: CGFloat = 120
        let height = max(360, Int(top + CGFloat(max(1, items.count)) * rowH + 70))
        let maxValue = max(items.map(\.value).max() ?? 0, 1)
        var parts: [String] = []
        parts.append("<rect width=\"100%\" height=\"100%\" fill=\"#f8fafc\"/>")
        parts.append("<text x=\"40\" y=\"44\" font-size=\"23\" font-weight=\"800\" fill=\"#0f172a\">\(esc(data.stats.title.isEmpty ? "\(caseTitle(data)) · 数据图表" : data.stats.title))</text>")
        parts.append("<text x=\"40\" y=\"70\" font-size=\"12\" fill=\"#475569\">单位：\(esc(data.stats.unit.isEmpty ? "（未注明）" : data.stats.unit))　数据项 \(items.count) 个（数值均取自案件底稿，可复算）</text>")
        if items.isEmpty {
            parts.append("<text x=\"500\" y=\"220\" text-anchor=\"middle\" font-size=\"17\" fill=\"#64748b\">材料中暂无可统计的数据项；请补充数据或指定统计口径</text>")
        } else {
            for (i, item) in items.enumerated() {
                let y = top + CGFloat(i) * rowH
                let ratio = max(0, min(1, item.value / maxValue))
                let barW = CGFloat(600) * CGFloat(ratio)
                parts.append("<text x=\"40\" y=\"\(fmt(y + 24))\" font-size=\"12.5\" fill=\"#1e293b\">\(esc(truncate(item.label, 18)))</text>")
                parts.append("<rect x=\"230\" y=\"\(fmt(y + 6))\" width=\"600\" height=\"24\" rx=\"6\" fill=\"#e2e8f0\"/>")
                parts.append("<rect x=\"230\" y=\"\(fmt(y + 6))\" width=\"\(fmt(barW))\" height=\"24\" rx=\"6\" fill=\"#2563eb\"/>")
                let valueText = item.value.rounded() == item.value ? String(format: "%.0f", item.value) : String(format: "%.2f", item.value)
                parts.append("<text x=\"\(fmt(230 + barW + 10))\" y=\"\(fmt(y + 23))\" font-size=\"12\" font-weight=\"700\" fill=\"#0f172a\">\(valueText)\(esc(data.stats.unit))</text>")
            }
            parts.append("<text x=\"40\" y=\"\(fmt(top + CGFloat(items.count) * rowH + 28))\" font-size=\"10.5\" fill=\"#94a3b8\">提示：数值来源见案件底稿；正式提交前请核对原始材料与统计口径。</text>")
        }
        return "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(width)\" height=\"\(height)\" viewBox=\"0 0 \(width) \(height)\"><style>text{font-family:\"Songti SC\",\"STSong\",\"PingFang SC\",serif;}</style>\(parts.joined(separator: "\n"))</svg>"
    }

    // MARK: 案件看板 HTML

    public static func caseBoardHTML(_ data: VizCaseData) -> String {
        let events = sortedEvents(data)
        let timelineButtons = events.enumerated().map { i, e in
            """
            <button class="event \(e.disputed ? "disputed" : "")" data-event="\(esc(e.id))" onclick="focusEvent('\(esc(e.id))')">
              <span class="dot"></span>
              <span class="date">\(esc(e.date.isEmpty ? "时间待核" : e.date))</span>
              <span class="etitle">\(esc(e.title.isEmpty ? "事件" : e.title))</span>
              <span class="edetail">\(esc(e.detail))</span>
              <span class="src">\(esc(e.source))</span>
            </button>
            """
        }.joined(separator: "\n")
        let factRows = data.facts.enumerated().map { i, f in
            """
            <tr class="\(f.disputed ? "disputed" : "")" data-fact="\(esc(f.id))" data-event="\(esc(i < events.count ? events[i].id : ""))">
              <td class="num">\(i + 1)</td><td class="date">\(esc(f.date.isEmpty ? "时间待核" : f.date))</td>
              <td>\(esc(f.fact))\(f.disputed ? " <span class=\"tag\">待律师裁决</span>" : "")</td>
              <td class="source">\(esc(f.source))</td><td class="dispute">\(esc(f.dispute))</td>
            </tr>
            """
        }.joined(separator: "\n")
        let partyList = data.parties.map { "<span class=\"party\"><b>\(esc($0.role.isEmpty ? "主体" : $0.role))</b> \(esc($0.name))</span>" }.joined(separator: " ")
        let claimList = data.claims.map { c in
            "<div class=\"claim\"><div class=\"ci\">\(esc(c.issue.isEmpty ? "争点" : c.issue))</div><div class=\"cg\"><span class=\"lbl c1\">主张</span>\(esc(c.claimant.isEmpty ? "" : "【\(c.claimant)】")+esc(c.claim.isEmpty ? "待补充" : c.claim))</div><div class=\"cg\"><span class=\"lbl c2\">抗辩</span>\(esc(c.defense.isEmpty ? "待补充" : c.defense))</div><div class=\"cg\"><span class=\"lbl c3\">法院审查</span>\(esc(c.courtView.isEmpty ? "待补充" : c.courtView))\(c.basis.isEmpty ? "" : "（依据：\(esc(c.basis))）")</div></div>"
        }.joined(separator: "\n")
        let script = """
        function focusEvent(id){
          document.querySelectorAll('.event').forEach(function(el){el.classList.toggle('active', el.dataset.event===id);});
          document.querySelectorAll('tr[data-fact]').forEach(function(tr){tr.classList.toggle('active', tr.dataset.event===id);});
        }
        """
        return htmlPage(title: "\(caseTitle(data)) · 案件看板", body: """
        <header><h1>\(esc(caseTitle(data)))</h1><p>案件看板　·　案由：\(esc(data.cause.isEmpty ? "待核实" : data.cause))</p><p class="sub">\(esc(data.summary))</p><div class="meta">\(partyList)</div></header>
        <section><h2>时间线</h2><div class="timeline">\(timelineButtons.isEmpty ? "<p class='empty'>暂无时间事件</p>" : timelineButtons)</div></section>
        <section><h2>事实列表 <small>点击上方时间线事件可联动高亮；说法不一的事实并列待审</small></h2>
        <table><thead><tr><th>序号</th><th>日期</th><th>事实</th><th>材料出处</th><th>说法不一 / 待审</th></tr></thead><tbody>\(factRows.isEmpty ? "<tr><td colspan='5' class='empty'>暂无事实条目</td></tr>" : factRows)</tbody></table></section>
        <section><h2>争点与对抗</h2>\(claimList.isEmpty ? "<p class='empty'>暂无争点</p>" : claimList)</section>
        <footer>本看板由 OpenLawyer 依据律师材料本地生成；每个事实标注出处，存在冲突的记载并排列出，不替律师裁决。不联网、可直接打印。</footer>
        <script>\(script)</script>
        """, extraCSS: """
        .timeline{display:grid;grid-template-columns:repeat(auto-fill,minmax(260px,1fr));gap:10px}
        .event{text-align:left;border:1px solid #cbd5e1;border-radius:10px;padding:10px 12px;background:#fff;cursor:pointer;display:flex;flex-direction:column;gap:4px;font:inherit}
        .event.active{border-color:#2563eb;box-shadow:0 0 0 2px rgba(37,99,235,.16)}
        .event.disputed{border-color:#fca5a5;background:#fef2f2}
        .event .date{font-size:11px;color:#2563eb;font-weight:700}
        .event .etitle{font-size:13px;font-weight:700;color:#0f172a}
        .event .edetail{font-size:11.5px;color:#475569}
        .event .src{font-size:10px;color:#94a3b8}
        tr.active{background:#eff6ff !important}
        tr.disputed{background:#fef2f2}
        .claim{border:1px solid #cbd5e1;border-radius:10px;padding:10px 12px;margin-bottom:8px;background:#fff}
        .claim .ci{font-weight:700;margin-bottom:4px}
        .lbl{display:inline-block;font-size:10px;padding:1px 6px;border-radius:5px;margin-right:5px}
        .lbl.c1{background:#eff6ff;color:#2563eb}.lbl.c2{background:#fff7ed;color:#c2410c}.lbl.c3{background:#f0fdf4;color:#15803d}
        .cg{margin:3px 0;font-size:12px;line-height:1.6}
        .party{display:inline-block;margin:2px 8px 2px 0;font-size:11.5px;color:#334155}
        """)
    }

    // MARK: 法律课件 HTML

    public static func coursewareHTML(_ data: VizCaseData) -> String {
        let events = sortedEvents(data)
        var slides: [String] = []
        slides.append("<section class=\"slide\"><h1>\(esc(caseTitle(data)))</h1><p class=\"big\">\(esc(data.cause.isEmpty ? "案件分析" : data.cause))</p><p>\(esc(data.summary))</p></section>")
        if !events.isEmpty {
            slides.append("<section class=\"slide\"><h2>案件时间线</h2><ol>\(events.map { "<li><b>\(esc($0.date))</b>　\(esc($0.title))：\(esc(truncate($0.detail, 70)))</li>" }.joined())</ol></section>")
        }
        if !data.parties.isEmpty {
            slides.append("<section class=\"slide\"><h2>主体与关系</h2><ul>\(data.parties.map { "<li><b>\(esc($0.role))</b>：\(esc($0.name)) \(esc($0.note))</li>" }.joined())</ul></section>")
        }
        if !data.claims.isEmpty {
            slides.append("<section class=\"slide\"><h2>争议焦点</h2><ul>\(data.claims.map { "<li><b>\(esc($0.issue))</b><br>主张：\(esc(truncate($0.claim, 80)))<br>抗辩：\(esc(truncate($0.defense, 80)))<br>法院审查：\(esc(truncate($0.courtView, 90)))</li>" }.joined())</ul></section>")
        }
        if !data.stats.items.isEmpty {
            slides.append("<section class=\"slide\"><h2>\(esc(data.stats.title))</h2><ul>\(data.stats.items.map { "<li>\(esc($0.label))：<b>\($0.value.rounded() == $0.value ? String(format: "%.0f", $0.value) : String(format: "%.2f", $0.value))\(esc(data.stats.unit))</b></li>" }.joined())</ul></section>")
        }
        slides.append("<section class=\"slide\"><h2>提示</h2><p>本课件由 OpenLawyer 依据案件底稿生成，数据与出处详见底稿 JSON/Markdown；正式授课前请核对原件。</p></section>")
        return htmlPage(title: "\(caseTitle(data)) · 法律课件", body: slides.joined(separator: "\n"), extraCSS: """
        .slide{min-height:70vh;margin:18px auto;max-width:920px;border:1px solid #cbd5e1;border-radius:14px;background:#fff;padding:36px 44px;display:flex;flex-direction:column;justify-content:center;page-break-after:always}
        .slide h1{font-size:34px;margin:0 0 14px}.slide h2{font-size:24px;margin:0 0 16px;color:#1e3a8a}
        .slide p,.slide li{font-size:16px;line-height:1.8;color:#334155}.slide .big{font-size:20px;color:#2563eb;font-weight:700}
        """)
    }

    // MARK: 底稿 Markdown & 出图方案

    public static func timelineTraceMarkdown(_ data: VizCaseData) -> String {
        let events = sortedEvents(data)
        var lines = ["# \(caseTitle(data)) · 时间轴溯源索引", ""]
        for (i, e) in events.enumerated() {
            lines.append("\(i + 1). \(e.id)　\(e.date.isEmpty ? "时间待核" : e.date)　\(e.title)\(e.disputed ? "【有争议】" : "")")
            lines.append("   内容：\(e.detail)")
            lines.append("   出处：\(e.source.isEmpty ? "待补充" : e.source)")
        }
        if events.isEmpty { lines.append("（材料中暂无可提取的时间事件）") }
        return lines.joined(separator: "\n")
    }

    public static func specPlanMarkdown(_ data: VizCaseData) -> String {
        """
        # \(caseTitle(data)) · 出图方案

        - 案由：\(data.cause.isEmpty ? "待核实" : data.cause)
        - 概述：\(data.summary)
        - 可提取要素：时间事件 \(data.events.count) 条 / 主体 \(data.parties.count) 个 / 关系 \(data.relations.count) 条 / 事实 \(data.facts.count) 条 / 争点 \(data.claims.count) 个 / 统计项 \(data.stats.items.count) 项

        ## 推荐模块与红线
        1. 先做 V8 案件看板：把各方材料拼成经过并标出说法不一之处，由律师逐条裁决。
        2. 再按需求做 V2 时间轴 / V4 大事记 / V3 法律关系图 / V5 庭审对抗图。
        3. 红线：只画材料中已有的事实，照录原文、不改写；存在冲突并排列出不替律师选；日期/金额/主体存疑标注待核；不得编造。
        """
    }

    public static func markdownBase(_ data: VizCaseData) -> String {
        var lines: [String] = ["# \(caseTitle(data)) · 案件底稿", "", "案由：\(data.cause.isEmpty ? "待核实" : data.cause)", "", data.summary, ""]
        lines.append("## 时间事件（\(data.events.count)）")
        for e in sortedEvents(data) { lines.append("- \(e.date.isEmpty ? "时间待核" : e.date)　\(e.title)：\(e.detail)（出处：\(e.source.isEmpty ? "待补充" : e.source)）") }
        lines.append("\n## 主体（\(data.parties.count)）")
        for p in data.parties { lines.append("- \(p.role)：\(p.name) \(p.note)") }
        lines.append("\n## 关系（\(data.relations.count)）")
        for r in data.relations { lines.append("- \(r.from) → \(r.to)：\(r.label)（出处：\(r.source)）") }
        lines.append("\n## 事实（\(data.facts.count)）")
        for f in data.facts { lines.append("- \(f.date)　\(f.fact)\(f.disputed ? "【存在争议：\(f.dispute)】" : "")（出处：\(f.source)）") }
        lines.append("\n## 争点（\(data.claims.count)）")
        for c in data.claims { lines.append("- \(c.issue)：主张[\(c.claimant)]\(c.claim) / 抗辩：\(c.defense) / 法院审查：\(c.courtView)") }
        if !data.stats.items.isEmpty {
            lines.append("\n## 统计数据（\(data.stats.title)）")
            for item in data.stats.items { lines.append("- \(item.label)：\(item.value)\(data.stats.unit)") }
        }
        return lines.joined(separator: "\n")
    }

    static func htmlPage(title: String, body: String, extraCSS: String = "") -> String {
        """
        <!doctype html>
        <html lang="zh-CN"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
        <title>\(esc(title))</title>
        <style>
        :root{color-scheme:light}
        *{box-sizing:border-box}
        body{margin:0;background:#f8fafc;color:#0f172a;font-family:"Songti SC","STSong","Noto Serif CJK SC","PingFang SC",serif;line-height:1.65}
        header{padding:26px 34px 18px;background:#fff;border-bottom:1px solid #cbd5e1}
        header h1{margin:0 0 6px;font-size:26px}
        header p{margin:2px 0;color:#475569;font-size:13px}
        header .sub{color:#64748b;font-size:12.5px}
        header .meta{margin-top:8px}
        section{max-width:1180px;margin:20px auto;padding:0 24px}
        section h2{font-size:18px;margin:0 0 10px}
        section h2 small{font-weight:400;font-size:11.5px;color:#64748b;margin-left:8px}
        table{width:100%;border-collapse:collapse;background:#fff;border:1px solid #cbd5e1;border-radius:10px;overflow:hidden}
        th,td{padding:9px 10px;border-bottom:1px solid #e2e8f0;text-align:left;vertical-align:top;font-size:12.5px}
        th{background:#f1f5f9;font-weight:700}
        td.num{width:42px;color:#94a3b8}.date{white-space:nowrap;color:#1e40af;font-weight:600}
        .source{color:#64748b;font-size:11.5px}.dispute{color:#b45309;font-size:11.5px}
        .tag{display:inline-block;background:#fee2e2;color:#b91c1c;font-size:10px;padding:1px 5px;border-radius:4px;margin-left:4px}
        .empty{color:#64748b;text-align:center;padding:26px}
        footer{max-width:1180px;margin:18px auto 34px;padding:0 24px;color:#94a3b8;font-size:11px}
        @media print{body{background:#fff} section{margin:10px auto} .event{break-inside:avoid} tr{break-inside:avoid}}
        \(extraCSS)
        </style></head><body>\(body)</body></html>
        """
    }
}
