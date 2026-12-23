import Foundation

/// 主体检索（律所 / 律师 / 公司）的写法变体与兜底计划。
/// 裁判文书网的律所字段（s20）对全称写法（是否带“市”、全半角括号、是否带分院城市）较敏感，
/// 直接按律师姓名放宽会命中大量同名无关案件，因此 0 条时应先尝试律所写法变体与字号全文交叉检索。
public enum CaseSearchFallbackPlanner {
    private static func normalizeParens(_ text: String) -> String {
        text.replacingOccurrences(of: "（", with: "(")
            .replacingOccurrences(of: "）", with: ")")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "　", with: "")
    }

    /// 律所名称写法变体：只去掉直辖市后的“市”字（北京市盈科 → 北京盈科）。
    private static func stripMunicipalityCitySuffix(_ text: String) -> String {
        for prefix in ["北京市", "上海市", "天津市", "重庆市"] {
            if text.hasPrefix(prefix), text.count > prefix.count {
                return String(prefix.dropLast()) + String(text.dropFirst(prefix.count))
            }
        }
        return text
    }

    /// 提取字号核心词时去掉直辖市地名前缀（北京市盈科 → 盈科）。
    private static func stripMunicipalityPrefix(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["北京市", "北京", "上海市", "上海", "天津市", "天津", "重庆市", "重庆"] {
            if trimmed.hasPrefix(prefix), trimmed.count > prefix.count {
                return String(trimmed.dropFirst(prefix.count))
            }
        }
        return trimmed
    }

    public static func lawFirmVariants(_ raw: String) -> [String] {
        let original = raw.replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "　", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !original.isEmpty else { return [] }
        var results: [String] = []
        func add(_ value: String) {
            let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
            if !v.isEmpty, !results.contains(v) { results.append(v) }
        }
        add(original)
        var index = 0
        while index < results.count {
            let base = results[index]
            index += 1
            let half = normalizeParens(base)
            add(half)
            let stripped = stripMunicipalityCitySuffix(base)
            add(stripped)
            add(stripMunicipalityCitySuffix(half))
            // 分院城市写法：青岛 / 青岛市 互相兼容
            if let r = base.range(of: "(青岛市)") {
                add(base.replacingCharacters(in: r, with: "(青岛)"))
            }
            if let r = half.range(of: "(青岛市)") {
                add(half.replacingCharacters(in: r, with: "(青岛)"))
            }
        }
        return results
    }

    /// 从律所全称提取用于全文交叉检索的字号核心词（如 北京市盈科（青岛）律师事务所 → "盈科 青岛"）。
    public static func lawFirmFullTextKeywords(_ raw: String) -> String? {
        var text = normalizeParens(raw)
        for suffix in ["律师事务所分所", "律师事务所", "律师所", "法律服务所"] {
            if text.hasSuffix(suffix) {
                text = String(text.dropLast(suffix.count))
                break
            }
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var brand = text
        var branch = ""
        if let open = text.firstIndex(of: "("), let close = text.firstIndex(of: ")"), open < close {
            brand = String(text[..<open])
            branch = String(text[text.index(after: open)..<close])
            branch = branch.replacingOccurrences(of: "市", with: "")
        }
        brand = stripMunicipalityPrefix(brand)
        brand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        // 去掉可能残留的省级前缀（如“山东省盈科”→只保留字号较难通用，仅处理直辖市/市前缀）
        let tokens = [brand, branch].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return nil }
        return tokens.prefix(2).joined(separator: " ")
    }

    private static func copy(
        _ r: CaseSearchRequest,
        query: String? = nil,
        lawFirm: String? = nil,
        clearLawFirm: Bool = false,
        keywordScope: String? = nil
    ) -> CaseSearchRequest {
        CaseSearchRequest(
            query: query ?? r.query,
            limit: r.limit,
            keywordScope: keywordScope ?? r.keywordScope,
            cause: r.cause,
            caseName: r.caseName,
            caseNo: r.caseNo,
            courtName: r.courtName,
            province: r.province,
            city: r.city,
            region: r.region,
            courtLevel: r.courtLevel,
            caseType: r.caseType,
            procedureType: r.procedureType,
            documentType: r.documentType,
            dateFrom: r.dateFrom,
            dateTo: r.dateTo,
            caseLevel: r.caseLevel,
            publicType: r.publicType,
            judge: r.judge,
            party: r.party,
            lawFirm: clearLawFirm ? nil : (lawFirm ?? r.lawFirm),
            lawyer: r.lawyer,
            legalBasis: r.legalBasis
        )
    }

    /// 主体检索 0 条时的优先兜底尝试（不丢掉律所/律师限定，避免放宽成仅律师姓名命中大量同名案件）。
    public static func entityAttempts(for request: CaseSearchRequest) -> [(reason: String, request: CaseSearchRequest)] {
        guard let firm = request.lawFirm?.trimmingCharacters(in: .whitespacesAndNewlines), !firm.isEmpty else {
            return []
        }
        var attempts: [(String, CaseSearchRequest)] = []
        for variant in lawFirmVariants(firm).dropFirst() {
            attempts.append(("核对律所名称写法「\(variant)」", copy(request, lawFirm: variant)))
        }
        if let keywords = lawFirmFullTextKeywords(firm), !keywords.isEmpty {
            let query = [request.query.trimmingCharacters(in: .whitespacesAndNewlines), keywords]
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            let reason: String
            if let lawyer = request.lawyer, !lawyer.isEmpty {
                reason = "律所字段 0 条，改用「律师：\(lawyer) + 律所字号全文」交叉检索"
            } else {
                reason = "律所字段 0 条，改用律所字号全文检索"
            }
            attempts.append((reason, copy(request, query: query, clearLawFirm: true, keywordScope: "全文")))
        }
        return attempts
    }
}
