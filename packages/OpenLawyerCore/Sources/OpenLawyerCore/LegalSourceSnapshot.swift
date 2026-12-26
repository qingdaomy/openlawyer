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
    /// 来源层级：L1 离线法规库 / L2 本地快照缓存 / L3 官方在线源 / L4 待原文核验
    public var sourceLevel: String = ""
    /// 法规版本日期或快照日期（未知时标注待核验）
    public var versionDate: String = ""
    /// 现行有效 / 已废止 / 尚未生效 / 待核验
    public var validity: String = ""
    public var sourceURL: String = ""
    public var retrievedAt: Date?

    public init(
        id: String = UUID().uuidString,
        kind: String,
        citation: String,
        sourceType: String,
        verificationStatus: String,
        note: String = "",
        sourceLevel: String = "",
        versionDate: String = "",
        validity: String = "",
        sourceURL: String = "",
        retrievedAt: Date? = nil
    ) {
        self.id = id; self.kind = kind; self.citation = citation
        self.sourceType = sourceType; self.verificationStatus = verificationStatus; self.note = note
        self.sourceLevel = sourceLevel
        self.versionDate = versionDate
        self.validity = validity
        self.sourceURL = sourceURL
        self.retrievedAt = retrievedAt
    }
}

public struct LegalSourceSnapshot: Codable, Hashable, Sendable {
    public var generatedAt: Date
    public var declaration: String
    public var items: [LegalSourceItem]
    public var regionCode: String? = nil
    public var regionName: String? = nil

    public init(generatedAt: Date, declaration: String, items: [LegalSourceItem], regionCode: String? = nil, regionName: String? = nil) {
        self.generatedAt = generatedAt
        self.declaration = declaration
        self.items = items
        self.regionCode = regionCode
        self.regionName = regionName
    }

    public var laws: [LegalSourceItem] { items.filter { $0.kind == "law" } }
    public var cases: [LegalSourceItem] { items.filter { $0.kind == "case" } }

    /// 生成插入在文书最前面的“法源与案例来源声明”。
    public static func declarationMarkdown(laws: [LegalSourceItem], cases: [LegalSourceItem], regionName: String? = nil) -> String {
        var lines: [String] = []
        lines.append("**法源与案例来源声明**")
        if let regionName, !regionName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("适用法域：\(regionName)。本法源声明仅针对该法域；未在该法域本地法规库/案例快照中核验的引用不得作为确定结论使用。")
        }
        lines.append("本文件引用法源 \(laws.count) 项、案例 \(cases.count) 项。以下来源按当前材料整理并标注来源等级与核验状态；尚未核验的条文/案例不得作为确定结论引用，正式提交前请以现行有效文本及裁判文书原文核对。")
        if !laws.isEmpty {
            lines.append("")
            lines.append("法源：")
            for item in laws.prefix(12) {
                let extra = [item.sourceLevel, item.validity, item.versionDate].filter { !$0.isEmpty }.joined(separator: " · ")
                lines.append("- \(item.citation)【\(item.verificationStatus)】\(extra.isEmpty ? "" : "（\(extra)）")")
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
        public let sourceLevel: String
        public let versionDate: String
        public let validity: String
        public let sourceURL: String

        public init(
            lawName: String,
            articleNo: String,
            text: String,
            status: String,
            sourceLevel: String = "L1 离线法规库",
            versionDate: String = "版本日期待核验",
            validity: String = "",
            sourceURL: String = ""
        ) {
            self.lawName = lawName
            self.articleNo = articleNo
            self.text = text
            self.status = status
            self.sourceLevel = sourceLevel
            self.versionDate = versionDate
            self.validity = validity.isEmpty ? status : validity
            self.sourceURL = sourceURL
        }
    }

    public struct LegalCaseVerification: Sendable {
        public let citation: String
        public let caseName: String
        public let court: String
        public let decisionDate: String
        public let summary: String
        public let sourceURL: String
        public let status: String
        public let sourceLevel: String

        public init(citation: String, caseName: String = "", court: String = "", decisionDate: String = "", summary: String = "", sourceURL: String = "", status: String = "现行有效", sourceLevel: String = "L2 本地案例快照") {
            self.citation = citation
            self.caseName = caseName
            self.court = court
            self.decisionDate = decisionDate
            self.summary = summary
            self.sourceURL = sourceURL
            self.status = status
            self.sourceLevel = sourceLevel
        }
    }

    /// 案例来源快照核验：命中本地/官方快照则标注已核验及来源信息，否则保留待原文核验。
    public static func verifyCases(_ snapshot: LegalSourceSnapshot, lookup: (String) -> LegalCaseVerification?) -> LegalSourceSnapshot {
        var items: [LegalSourceItem] = []
        for var item in snapshot.items {
            if item.kind == "case" {
                if let hit = lookup(item.citation) {
                    item.sourceType = hit.sourceLevel
                    item.verificationStatus = "已核验 · \(hit.status)"
                    item.sourceLevel = hit.sourceLevel
                    item.versionDate = hit.decisionDate.isEmpty ? "裁判日期待核验" : hit.decisionDate
                    item.validity = hit.status
                    item.sourceURL = hit.sourceURL
                    item.retrievedAt = Date()
                    let parts = [hit.caseName, hit.court, hit.decisionDate, hit.summary].filter { !$0.isEmpty }
                    item.note = "案例快照：\(parts.joined(separator: "；"))"
                } else {
                    item.sourceType = "待裁判文书原文核验"
                    item.verificationStatus = "未核验 · 本地案例快照未命中"
                    item.sourceLevel = "L4 待裁判文书原文核验"
                    item.versionDate = "待核验"
                    item.validity = "待核验"
                    item.note = "引用前须以裁判文书原文核对裁判要点、审级与终局性；可在内置浏览器打开裁判文书网核对后写入本地案例快照。"
                }
            }
            items.append(item)
        }
        let laws = items.filter { $0.kind == "law" }
        let cases = items.filter { $0.kind == "case" }
        return LegalSourceSnapshot(
            generatedAt: snapshot.generatedAt,
            declaration: declarationMarkdown(laws: laws, cases: cases, regionName: snapshot.regionName),
            items: items,
            regionCode: snapshot.regionCode ?? LegalRegions.defaultCode,
            regionName: snapshot.regionName
        )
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
                    let validityText = hit.validity.trimmingCharacters(in: .whitespacesAndNewlines)
                    item.sourceType = hit.sourceLevel.isEmpty ? "离线法规库" : hit.sourceLevel
                    if validityText.contains("废止") {
                        item.verificationStatus = "已核验 · 已废止"
                    } else {
                        item.verificationStatus = statusText.isEmpty ? "已核验 · 现行有效" : "已核验 · \(statusText)"
                    }
                    item.sourceLevel = hit.sourceLevel
                    item.versionDate = hit.versionDate
                    item.validity = validityText.isEmpty ? statusText : validityText
                    item.sourceURL = hit.sourceURL
                    item.retrievedAt = Date()
                    let snippet = hit.text.replacingOccurrences(of: "\n", with: " ").prefix(120)
                    item.note = "来源：\(hit.sourceLevel)；\(hit.lawName) \(hit.articleNo)；版本：\(hit.versionDate)；\(snippet)"
                } else {
                    let regionName = snapshot.regionName ?? LegalRegions.region(code: snapshot.regionCode).name
                    item.sourceType = "本地法规库/缓存未命中"
                    item.verificationStatus = (snapshot.regionCode ?? "cn") == "cn" ? "未核验 · 本地法规库/缓存未命中" : "未核验 · \(regionName)本地法规库尚未导入"
                    item.sourceLevel = "L4 待原文核验"
                    item.versionDate = "未知"
                    item.validity = "待核验"
                    item.note = (snapshot.regionCode ?? "cn") == "cn" ? "本地法规库与本地快照缓存均未检索到该条文，引用前必须以官方现行有效文本核对；不得作为确定结论引用" : "本案适用法域为\(item.sourceType.contains(regionName ?? "") ? "" : (snapshot.regionName ?? LegalRegions.region(code: snapshot.regionCode).name))；该法域本地法规库尚未导入或未命中，引用前必须以当地官方法律文本核对，不得默认改用中国大陆法条"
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
        if let regex = try? NSRegularExpression(pattern: #"^《([^》]+)》\s*(第[一二三四五六七八九十百千零0-9]+条(?:第[一二三四五六七八九十0-9]+款)?)"#, options: []),
           let match = regex.firstMatch(in: raw, range: NSRange(location: 0, length: (raw as NSString).length)) {
            let ns = raw as NSString
            return (ns.substring(with: match.range(at: 1)), ns.substring(with: match.range(at: 2)))
        }
        if let english = try? NSRegularExpression(pattern: #"(?i)^\s*(Section|s\.|Article|Art\.)\s*(\d+[A-Za-z]*(?:\s*\([^)]+\))?)\s+of\s+(?:the\s+)?(.+?)\s*$"#, options: []),
           let match = english.firstMatch(in: raw, range: NSRange(location: 0, length: (raw as NSString).length)) {
            let ns = raw as NSString
            let prefixRaw = ns.substring(with: match.range(at: 1)).lowercased()
            let prefix = prefixRaw.hasPrefix("s") ? "Section" : "Article"
            let number = ns.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces)
            let law = ns.substring(with: match.range(at: 3)).trimmingCharacters(in: CharacterSet(charactersIn: " .,;"))
            return (law, "\(prefix) \(number)")
        }
        return (nil, nil)
    }

    public static func extract(from text: String, regionCode: String? = nil) -> LegalSourceSnapshot {
        let region = LegalRegions.region(code: regionCode ?? LegalRegions.currentCode)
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
                let foreignNote = region.code == "cn" ? "引用前请以现行有效文本核对条文序号、内容与效力状态；未核验不得直接写成确定结论" : "本案适用法域为\(region.name)，引用前须以\(region.name)官方法律文本核对；未核验不得写成确定结论，也不得改用中国大陆法条替代"
                laws.append(LegalSourceItem(
                    kind: "law",
                    citation: citation,
                    sourceType: "案件材料/模型整理",
                    verificationStatus: "待法源库核验",
                    note: foreignNote,
                    sourceLevel: "待核验",
                    versionDate: "待核验",
                    validity: "待核验"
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
                    note: region.code == "cn" ? "引用前须以裁判文书原文核对裁判要点、审级与终局性" : "引用前须以\(region.name)法院/裁判机构原文核对裁判要点、审级与终局性",
                    sourceLevel: "L4 待裁判文书原文核验",
                    versionDate: "待核验",
                    validity: "待核验"
                ))
            }
        }

        // 普通法/境外法域：额外识别 Section/Article ... Act/Ordinance 及常见判例引注格式
        if region.code != "cn" {
            let foreignLaws = try? NSRegularExpression(pattern: #"(?i)\b(?:section|s\.|article|art\.)\s*\d+[A-Za-z]*(?:\s*\([^)]+\))?(?:\s+of\s+(?:the\s+)?)?\s*[A-Z][A-Za-z]{2,}(?:\s+(?:[A-Z][A-Za-z]{2,}|of|the|and|for))*\s*(?:Act|Ordinance|Code|Regulations?|Law)?"#, options: [])
            let foreignCases = try? NSRegularExpression(pattern: #"\[\d{4}\]\s*(?:HKCFA|HKCA|HKCFI|HKDC|SGCA|SGHCA|SGHC|MYFC|MYCA|UKSC|UKPC|EWCA|EWHC|FCA|US|NZSC|HCA)\s*\d+"#, options: [])
            let ns = text as NSString
            if let regex = foreignLaws {
                for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                    let citation = ns.substring(with: m.range).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard citation.count >= 4, seenLaws.insert(citation).inserted else { continue }
                    laws.append(LegalSourceItem(
                        kind: "law",
                        citation: citation,
                        sourceType: "案件材料/模型整理",
                        verificationStatus: "待法源库核验",
                        note: "本案适用法域为\(region.name)，引用前须以\(region.name)官方法律文本核对；未核验不得写成确定结论",
                        sourceLevel: "待核验",
                        versionDate: "待核验",
                        validity: "待核验"
                    ))
                }
            }
            if let regex = foreignCases {
                for m in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                    let citation = ns.substring(with: m.range).trimmingCharacters(in: .whitespacesAndNewlines)
                    guard seenCases.insert(citation).inserted else { continue }
                    cases.append(LegalSourceItem(
                        kind: "case",
                        citation: citation,
                        sourceType: "案件材料/检索结果",
                        verificationStatus: "待裁判文书原文核验",
                        note: "引用前须以\(region.name)法院/裁判机构原文核对裁判要点、审级与终局性",
                        sourceLevel: "L4 待裁判文书原文核验",
                        versionDate: "待核验",
                        validity: "待核验"
                    ))
                }
            }
        }
        let declaration = declarationMarkdown(laws: laws, cases: cases, regionName: region.name)
        return LegalSourceSnapshot(generatedAt: Date(), declaration: declaration, items: laws + cases, regionCode: region.code, regionName: region.name)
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
