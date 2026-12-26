import Foundation

/// 法源与案例来源快照：从生成文本/底稿中提取引用的法条与案号，记录来源等级与核验状态，
/// 并生成可直接插入交付文档开头的来源声明。
public struct LegalSourceItem: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var kind: String        // "law" | "case"
    public var citation: String    // 例如《民法典》第五百六十三条 / （2021）最高法民申123号
    public var sourceType: String  // 案件材料引用 / 模型整理 / 离线法规库 / 裁判文书网
    public var verificationStatus: String
    public var note: String

    public init(id: String = UUID().uuidString, kind: String, citation: String, sourceType: String, verificationStatus: String, note: String = "") {
        self.id = id; self.kind = kind; self.citation = citation
        self.sourceType = sourceType; self.verificationStatus = verificationStatus; self.note = note
    }
}

public struct LegalSourceSnapshot: Codable, Hashable, Sendable {
    public var generatedAt: Date
    public var declaration: String
    public var items: [LegalSourceItem]

    public var laws: [LegalSourceItem] { items.filter { $0.kind == "law" } }
    public var cases: [LegalSourceItem] { items.filter { $0.kind == "case" } }

    /// 生成插入在文书最前面的“法源与案例来源声明”。
    public static func declarationMarkdown(laws: [LegalSourceItem], cases: [LegalSourceItem]) -> String {
        var lines: [String] = []
        lines.append("**法源与案例来源声明**")
        lines.append("本文件引用法源 \(laws.count) 项、案例 \(cases.count) 项。以下来源按当前材料整理并标注来源等级与核验状态；尚未核验的条文/案例不得作为确定结论引用，正式提交前请以现行有效文本及裁判文书原文核对。")
        if !laws.isEmpty {
            lines.append("")
            lines.append("法源：")
            for item in laws.prefix(12) {
                lines.append("- \(item.citation)【\(item.verificationStatus)】")
            }
        }
        if !cases.isEmpty {
            lines.append("")
            lines.append("案例：")
            for item in cases.prefix(12) {
                lines.append("- \(item.citation)【\(item.verificationStatus)】")
            }
        }
        return lines.joined(separator: "\n")
    }

    /// 本地法规库命中结果：供快照核验使用。
    public struct LegalLawVerification: Sendable {
        public let lawName: String
        public let articleNo: String
        public let text: String
        public let status: String

        public init(lawName: String, articleNo: String, text: String, status: String) {
            self.lawName = lawName
            self.articleNo = articleNo
            self.text = text
            self.status = status
        }
    }

    /// 用本地法规库核验快照中的法条引用：命中则标记“已核验”，未命中保留“待核验”，案例仍要求以原文核对。
    public static func verify(_ snapshot: LegalSourceSnapshot, lookup: (String, String) -> LegalLawVerification?) -> LegalSourceSnapshot {
        var items: [LegalSourceItem] = []
        for var item in snapshot.items {
            if item.kind == "law" {
                let parsed = parseLawCitation(item.citation)
                if let lawName = parsed.lawName, let article = parsed.articleNo,
                   let hit = lookup(lawName, article) {
                    let statusText = hit.status.trimmingCharacters(in: .whitespacesAndNewlines)
                    item.sourceType = "离线法规库"
                    item.verificationStatus = statusText.isEmpty ? "已核验 · 现行有效" : "已核验 · \(statusText)"
                    let snippet = hit.text.replacingOccurrences(of: "\n", with: " ").prefix(120)
                    item.note = "本地法规库命中：\(hit.lawName) \(hit.articleNo)；\(snippet)"
                } else {
                    item.sourceType = "离线法规库"
                    item.verificationStatus = "未核验 · 本地法规库未命中"
                    item.note = "本地法规库未检索到该条文，引用前必须以现行有效文本核对；不得作为确定结论引用"
                }
            }
            items.append(item)
        }
        let laws = items.filter { $0.kind == "law" }
        let cases = items.filter { $0.kind == "case" }
        return LegalSourceSnapshot(
            generatedAt: snapshot.generatedAt,
            declaration: declarationMarkdown(laws: laws, cases: cases),
            items: items
        )
    }

    public static func parseLawCitation(_ citation: String) -> (lawName: String?, articleNo: String?) {
        let raw = citation.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let regex = try? NSRegularExpression(pattern: #"^《([^》]+)》\s*(第[一二三四五六七八九十百千零0-9]+条(?:第[一二三四五六七八九十0-9]+款)?)"#, options: []),
              let match = regex.firstMatch(in: raw, range: NSRange(location: 0, length: (raw as NSString).length)) else {
            return (nil, nil)
        }
        let ns = raw as NSString
        return (ns.substring(with: match.range(at: 1)), ns.substring(with: match.range(at: 2)))
    }

    public static func extract(from text: String) -> LegalSourceSnapshot {
        var laws: [LegalSourceItem] = []
        var cases: [LegalSourceItem] = []
        var seenLaws = Set<String>()
        var seenCases = Set<String>()

        // 法条：《法律名》第X条（可带款）
        if let lawRegex = try? NSRegularExpression(pattern: #"《([^》]{2,36})》\s*(第[一二三四五六七八九十百千零0-9]+条(?:第[一二三四五六七八九十0-9]+款)?)"#, options: []) {
            let ns = text as NSString
            for match in lawRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let lawName = ns.substring(with: match.range(at: 1))
                let article = ns.substring(with: match.range(at: 2))
                let citation = "《\(lawName)》\(article)"
                guard seenLaws.insert(citation).inserted else { continue }
                laws.append(LegalSourceItem(
                    kind: "law",
                    citation: citation,
                    sourceType: "案件材料/模型整理",
                    verificationStatus: "待法源库核验",
                    note: "引用前请以现行有效文本核对条文序号、内容与效力状态；未核验不得直接写成确定结论"
                ))
            }
        }

        // 案例：常见案号格式 （2021）最高法民申123号 / (2021)鲁02民终123号
        if let caseRegex = try? NSRegularExpression(pattern: #"[（(]\s*\d{4}\s*[）)]\s*[\u4e00-\u9fa5A-Za-z0-9]{1,18}?(?:民|刑|行|执|知|破|商|仲)[\u4e00-\u9fa5A-Za-z0-9]{0,16}?号"#, options: []) {
            let ns = text as NSString
            for match in caseRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let citation = ns.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
                guard seenCases.insert(citation).inserted else { continue }
                cases.append(LegalSourceItem(
                    kind: "case",
                    citation: citation,
                    sourceType: "案件材料/检索结果",
                    verificationStatus: "待裁判文书原文核验",
                    note: "引用前须以裁判文书原文核对裁判要点、审级与终局性"
                ))
            }
        }

        let declaration = declarationMarkdown(laws: laws, cases: cases)
        return LegalSourceSnapshot(generatedAt: Date(), declaration: declaration, items: laws + cases)
    }

    public func lawsJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(laws), let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }

    public func casesJSON() -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(cases), let text = String(data: data, encoding: .utf8) else { return "[]" }
        return text
    }
}
