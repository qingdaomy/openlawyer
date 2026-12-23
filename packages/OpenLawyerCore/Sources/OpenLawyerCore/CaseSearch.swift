import Foundation

public struct CaseSearchRequest: Codable, Sendable {
    public let query: String
    public let limit: Int?
    public let keywordScope: String?
    public let cause: String?
    public let caseName: String?
    public let caseNo: String?
    public let courtName: String?
    public let province: String?
    public let city: String?
    public let region: String?
    public let courtLevel: String?
    public let caseType: String?
    public let procedureType: String?
    public let documentType: String?
    public let dateFrom: String?
    public let dateTo: String?
    public let caseLevel: String?
    public let publicType: String?
    public let judge: String?
    public let party: String?
    public let lawFirm: String?
    public let lawyer: String?
    public let legalBasis: String?

    public init(
        query: String = "",
        limit: Int? = nil,
        keywordScope: String? = nil,
        cause: String? = nil,
        caseName: String? = nil,
        caseNo: String? = nil,
        courtName: String? = nil,
        province: String? = nil,
        city: String? = nil,
        region: String? = nil,
        courtLevel: String? = nil,
        caseType: String? = nil,
        procedureType: String? = nil,
        documentType: String? = nil,
        dateFrom: String? = nil,
        dateTo: String? = nil,
        caseLevel: String? = nil,
        publicType: String? = nil,
        judge: String? = nil,
        party: String? = nil,
        lawFirm: String? = nil,
        lawyer: String? = nil,
        legalBasis: String? = nil
    ) {
        self.query = query
        self.limit = limit
        self.keywordScope = keywordScope
        self.cause = cause
        self.caseName = caseName
        self.caseNo = caseNo
        self.courtName = courtName
        self.province = province
        self.city = city
        self.region = region
        self.courtLevel = courtLevel
        self.caseType = caseType
        self.procedureType = procedureType
        self.documentType = documentType
        self.dateFrom = dateFrom
        self.dateTo = dateTo
        self.caseLevel = caseLevel
        self.publicType = publicType
        self.judge = judge
        self.party = party
        self.lawFirm = lawFirm
        self.lawyer = lawyer
        self.legalBasis = legalBasis
    }
}

public struct CaseArticleRequest: Codable, Sendable {
    public let url: String
    public init(url: String) { self.url = url }
}

public struct CaseArticleResponse: Codable, Sendable {
    public let ok: Bool
    public let text: String
    public let message: String
    public let restricted: Bool?
    public init(ok: Bool, text: String = "", message: String = "", restricted: Bool? = nil) {
        self.ok = ok
        self.text = text
        self.message = message
        self.restricted = restricted
    }
}

public struct CaseArticleBlock: Identifiable, Sendable {
    public enum Kind: Sendable, Equatable { case court, title, caseNo, paragraph, signature, date, table([[String]]) }
    public let id: String
    public let kind: Kind
    public let text: String
}

/// 把裁判文书网正文容器返回的纯文本整理为规范法律文书版式所需的段落块。
public enum CaseArticleFormatter {
    public static func blocks(from text: String) -> [CaseArticleBlock] {
        let lines = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        let courtSuffixes = ["人民法院", "法院"]
        let titleSuffixes = ["判决书", "裁定书", "调解书", "决定书", "通知书", "支付令", "令"]
        let signaturePrefixes = ["审判长", "审判员", "代理审判员", "人民陪审员", "书记员", "法官助理", "执行员", "法官"]
        var result: [CaseArticleBlock] = []
        var index = 0
        var blockIndex = 0
        while index < lines.count {
            let rawLine = lines[index]
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if line == "[[TABLE]]" {
                index += 1
                var rows: [[String]] = []
                while index < lines.count {
                    let rowLine = lines[index].trimmingCharacters(in: .whitespacesAndNewlines)
                    if rowLine == "[[/TABLE]]" {
                        index += 1
                        break
                    }
                    if rowLine.hasPrefix("|") {
                        let content = rowLine.trimmingCharacters(in: CharacterSet(charactersIn: "| "))
                        let cells = content.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                        if cells.contains(where: { !$0.isEmpty }) {
                            rows.append(cells)
                        }
                    }
                    index += 1
                }
                if let columns = rows.map(\.count).max(), columns > 0, !rows.isEmpty {
                    let normalized = rows.map { row -> [String] in
                        var copy = row
                        while copy.count < columns { copy.append("") }
                        return copy
                    }
                    result.append(CaseArticleBlock(id: "\(blockIndex)-table", kind: .table(normalized), text: ""))
                    blockIndex += 1
                }
                continue
            }
            index += 1
            guard !line.isEmpty else { continue }
            let compact = line.replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "\u{3000}", with: "")
            let kind: CaseArticleBlock.Kind
            if let first = result.first {
                let firstIsCourtOrTitle: Bool = {
                    if case .court = first.kind { return true }
                    if case .title = first.kind { return true }
                    return false
                }()
                if compact.count <= 18, titleSuffixes.contains(where: { compact.hasSuffix($0) }),
                   !signaturePrefixes.contains(where: { compact.hasPrefix($0) }) {
                    kind = .title
                } else if compact.count <= 24, courtSuffixes.contains(where: { compact.hasSuffix($0) }),
                          firstIsCourtOrTitle {
                    kind = .court
                } else if compact.count <= 24, courtSuffixes.contains(where: { compact.hasSuffix($0) }) {
                    kind = .court
                } else if isCaseNo(compact) {
                    kind = .caseNo
                } else if signaturePrefixes.contains(where: { compact.hasPrefix($0) }) {
                    kind = .signature
                } else if isDate(compact) {
                    kind = .date
                } else {
                    kind = .paragraph
                }
            } else if compact.count <= 24, courtSuffixes.contains(where: { compact.hasSuffix($0) }) {
                kind = .court
            } else if compact.count <= 18, titleSuffixes.contains(where: { compact.hasSuffix($0) }) {
                kind = .title
            } else if isCaseNo(compact) {
                kind = .caseNo
            } else {
                kind = .paragraph
            }
            result.append(CaseArticleBlock(id: "\(blockIndex)-\(kind)", kind: kind, text: line))
            blockIndex += 1
        }
        return result
    }

    private static func isCaseNo(_ compact: String) -> Bool {
        guard compact.hasSuffix("号"),
              compact.hasPrefix("（") || compact.hasPrefix("(") else { return false }
        return compact.contains(where: { $0.isNumber })
    }

    private static func isDate(_ compact: String) -> Bool {
        guard compact.count <= 18, compact.contains("年"), compact.contains("月"), compact.contains("日") else { return false }
        guard let regex = try? NSRegularExpression(pattern: "^[0-9〇零一二三四五六七八九十百]{2,6}年[0-9〇零一二三四五六七八九十]{1,3}月[0-9〇零一二三四五六七八九十]{1,4}日$") else { return false }
        let range = NSRange(compact.startIndex..<compact.endIndex, in: compact)
        return regex.firstMatch(in: compact, range: range) != nil
    }
}

public struct CaseSearchItem: Codable, Sendable, Identifiable, Hashable {
    public let id: String
    public let title: String
    public let court: String
    public let caseNo: String
    public let judgmentDate: String
    public let procedure: String
    public let reason: String
    public let tags: [String]
    public let url: String
    public let source: String

    public init(
        id: String,
        title: String,
        court: String = "",
        caseNo: String = "",
        judgmentDate: String = "",
        procedure: String = "",
        reason: String = "",
        tags: [String] = [],
        url: String = "",
        source: String = "中国裁判文书网"
    ) {
        self.id = id
        self.title = title
        self.court = court
        self.caseNo = caseNo
        self.judgmentDate = judgmentDate
        self.procedure = procedure
        self.reason = reason
        self.tags = tags
        self.url = url
        self.source = source
    }
}

public struct CaseSearchResponse: Codable, Sendable {
    public let ok: Bool
    public let count: Int
    public let items: [CaseSearchItem]
    public let needLogin: Bool
    public let message: String
    public let query: String?

    public init(
        ok: Bool,
        count: Int = 0,
        items: [CaseSearchItem] = [],
        needLogin: Bool = false,
        message: String = "",
        query: String? = nil
    ) {
        self.ok = ok
        self.count = count
        self.items = items
        self.needLogin = needLogin
        self.message = message
        self.query = query
    }

    public func formattedReply(includeItems: Bool = true) -> String {
        if needLogin {
            return "需要通过你本人的中国裁判文书网登录会话检索。\n\(message)\n\n请在打开的浏览器窗口中完成登录/人工验证，然后重新发送检索请求。"
        }
        if !ok {
            return "案例检索未完成：\(message.isEmpty ? "未知错误" : message)"
        }
        if items.isEmpty {
            let q = (query ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return "在中国裁判文书网未检索到\(q.isEmpty ? "" : "「\(q)」相关")文书。可以换关键词、缩小或扩大案由后重试。"
        }
        let header = "已从中国裁判文书网检索到 \(count) 篇文书（展示前 \(items.count) 篇）。点击标题可在 OpenLawyer 中查看原文，勾选后可交给小文分析。"
        let relaxNote = message.contains("自动放宽") ? "\n\(message)" : ""
        guard includeItems else { return header + relaxNote }
        var lines: [String] = [header]
        if !relaxNote.isEmpty { lines.append(message) }
        for (index, item) in items.enumerated() {
            var detail: [String] = []
            if !item.caseNo.isEmpty { detail.append(item.caseNo) }
            if !item.court.isEmpty { detail.append(item.court) }
            if !item.judgmentDate.isEmpty { detail.append(item.judgmentDate) }
            if !item.procedure.isEmpty { detail.append(item.procedure) }
            lines.append("\(index + 1). \(item.title)" + (detail.isEmpty ? "" : "（\(detail.joined(separator: " · "))）"))
        }
        lines.append("以上结果来自你本人登录的中国裁判文书网浏览器会话，正式引用前请打开原文核对。")
        return lines.joined(separator: "\n")
    }

    /// 提供给模型二次作答使用的检索结果摘要，只包含实际返回的文书字段。
    public func promptContext(limit: Int = 10) -> String {
        if !ok {
            return "中国裁判文书网检索未完成：\(message.isEmpty ? "未知错误" : message)" + (needLogin ? "（需要律师先完成登录）" : "")
        }
        if items.isEmpty {
            return "中国裁判文书网未检索到相关文书。\(message.isEmpty ? "" : "（\(message)）")"
        }
        let shown = items.prefix(max(1, limit))
        var lines: [String] = ["中国裁判文书网检索到 \(count) 篇文书，以下为展示的前 \(shown.count) 篇（只能依据这些真实返回结果回答）："]
        for (index, item) in shown.enumerated() {
            var detail: [String] = []
            if !item.caseNo.isEmpty { detail.append("案号：\(item.caseNo)") }
            if !item.court.isEmpty { detail.append("法院：\(item.court)") }
            if !item.judgmentDate.isEmpty { detail.append("裁判日期：\(item.judgmentDate)") }
            if !item.procedure.isEmpty { detail.append("审理程序：\(item.procedure)") }
            if !item.reason.isEmpty { detail.append("裁判理由摘要：\(item.reason.prefix(260))") }
            if !item.url.isEmpty { detail.append("原文链接：\(item.url)") }
            lines.append("\(index + 1). \(item.title)\n" + detail.map { "   \($0)" }.joined(separator: "\n"))
        }
        return lines.joined(separator: "\n\n")
    }
}

public enum CaseSearchIntent {
    /// 识别“检索类案/查判例/找相关案例”等案例检索意图，返回去除指令词与口语后的检索关键词。
    public static func extractQuery(from text: String) -> String? {
        let parsed = CaseSearchNaturalLanguage.parse(text, maxKeywords: 2)
        guard parsed.isCaseSearchIntent, !parsed.query.isEmpty else { return nil }
        return parsed.query
    }
}


public enum CaseSearchPrompt {
    /// 将所选裁判文书交给小文分析；只允许依据已提供的文书信息，不得编造案号或裁判观点。
    public static func analysisPrompt(query: String, items: [CaseSearchItem]) -> String {
        let caseText = items.enumerated().map { index, item in
            var lines = ["【案例 \(index + 1)】\(item.title)"]
            if !item.caseNo.isEmpty { lines.append("案号：\(item.caseNo)") }
            if !item.court.isEmpty { lines.append("法院：\(item.court)") }
            if !item.judgmentDate.isEmpty { lines.append("裁判日期：\(item.judgmentDate)") }
            if !item.procedure.isEmpty { lines.append("审理程序：\(item.procedure)") }
            if !item.reason.isEmpty { lines.append("裁判理由摘要：\(item.reason)") }
            if !item.url.isEmpty { lines.append("原文链接：\(item.url)") }
            return lines.joined(separator: "\n")
        }.joined(separator: "\n\n")
        return """
        请基于下列从中国裁判文书网检索到的文书进行分析总结，围绕我的检索目的：\(query)：
        1. 按争议焦点归组，说明哪些法院/判决支持我的观点，哪些持保留或相反态度；
        2. 指出每份文书可支持的具体裁判观点与关键事实差异，附案号、法院、日期；
        3. 仅依据下方给出的检索结果，不得编造未出现的案号、当事人、法条或裁判结论；
        4. 如果摘要信息不足以支持结论，明确标注"需打开原文核对"，不要猜测；
        5. 必须使用规范、美观的 Markdown 排版：使用 ## 一级标题、### 二级标题、要点列表、**加粗重点**，并在适当位置使用 Markdown 表格（如：案号 | 法院 | 裁判日期 | 裁判观点摘要 | 与检索目的的关联）。不要输出原文 URL 或长串链接。

        \(caseText)
        """
    }
}


// MARK: - 检索关键词清洗（区分对话指令与检索条件）

/// 模型或自然语言指令里常混入“帮我查一下/有没有类似案例/山东省近两年”等对话口语；
/// 这些不是裁判文书网检索关键词，会导致全文检索失效，需要在执行前剥离。
public enum CaseSearchQuerySanitizer {
    /// 清洗口语/对话指令，只保留适合裁判文书网全文检索的关键词。
    public static func sanitize(_ raw: String, cause: String? = nil) -> String {
        CaseSearchNaturalLanguage.sanitizeKeywordQuery(raw, cause: cause, maxKeywords: 4)
    }
}

// MARK: - 模型工具调用：在对话/材料分析中按需检索裁判文书网

public enum CaseSearchTool {
    public static let instruction = """
    【中国裁判文书网案例检索工具 · 调用规则】
    你可以先调用中国裁判文书网检索，再把真实检索结果作为回答依据。需要检索时，只输出下面这一行（不要输出其他正文）：
    CASE_SEARCH: {"query":"最多2个关键事实词（主体检索时留空）","cause":"规范案由或罪名全称，可选","province":"如：山东省，可选","city":"如：青岛市，可选","courtName":"具体法院，可选","party":"当事人/公司/机构全称，可选","lawFirm":"律师事务所全称，可选","lawyer":"律师姓名，可选","judge":"审判人员，可选","dateFrom":"YYYY-MM-DD","dateTo":"YYYY-MM-DD","caseType":"02刑事/03民事/04行政","documentType":"01判决书/02裁定书","keywordScope":"全文/事实/理由/判决结果","limit":10}

    一、什么时候必须调用
    1. 律师明确要求查案例、类案、判例、裁判文书网、类似判决、某地裁判口径、量刑参考或“找几篇案例支持这个观点”时。
    2. 律师在分析案情、证据材料、起诉状/答辩状/辩护词时，提出“有没有类似情况”“法院一般怎么判”“山东近两年怎么判”“可能判几年”，或要求用案例印证某个观点时。
    3. 律师选择“再检索一次”“换一批”“扩大范围”“换地区/时间”“排查不利判例”等追问时，应结合最近对话里的上一轮检索条件重新检索（历史里没有完整文书原文时也要重新检索）。
    4. 纯法律条文解释、文书润色、日常事务若不需要真实案例，不要调用检索，直接正常回答。

    二、如何抽取检索条件
    - cause：规范案由或罪名全称（如“招摇撞骗罪”“民间借贷纠纷”）；不确定罪名时用最接近的规范罪名，不要生造。
    - query：只从案情/材料提炼客观事实关键词，不能把整句口语、提问、指令、语气词、罪名/案由、地域、时间、文书类型写进 query。**query 最多 2 个核心短词**（用空格分隔），严禁把 4-5 个事实词做全文 AND 检索（例如“冒充 国企 高管 骗取 女性”在裁判文书网很可能直接 0 条，因为判决书不会同时出现这些概括词）。如果除罪名、地域、时间外没有明确且必要的事实关键词，query 必须为空字符串。
      正确示例：用户问“告诉我招摇撞骗罪…冒充国企高管骗色…山东省近两年的判决…有没有类似案例”，第一组应输出宽条件 {"query":"","cause":"招摇撞骗罪","province":"山东省","dateFrom":"…","dateTo":"…","caseType":"02"}（query 留空）；只有需要按事实特征缩小时，第二组最多用 2 个短词，如 {"query":"冒充 国企","cause":"招摇撞骗罪","province":"山东省"}。错误示例：{"query":"冒充 国企 高管 骗取 女性"}。
      不要把当事人真实姓名、身份证号、手机号、住址等敏感身份信息写进检索词。
    - 地域：用户说某省填 province（如“山东省”），说某市填 city（如“青岛市”“威海市”），明确法院填 courtName；用户没说地域就不要擅自限定地域（可全国检索或在回答中说明）。
      **容易犯的错误**：公司名、律所名、人名里出现的地名（如“青岛泰基置业有限公司”“山东天颐临律师事务所”）不是地域限制，不能因此填 city/province；只有用户明确表达检索地域/法院范围（如“在青岛法院”“山东近两年”“烟台中院”“全省”）时才填地域。
      **多轮追问**：每一轮都按用户最新一句话重新提炼条件，上一轮的地区/时间/关键词/法院不得自动沿用；只有用户明确说“还是山东/仍限青岛/同一个法院/还是近两年”等才继承。例如上一轮查“青岛泰基置业有限公司”，这一轮问“山东天颐临律师事务所的郑振律师代理青岛泰基置业有限公司案件的情况”，应清空 city/province（不因公司名带“青岛”而限青岛市），改用 party/lawFirm/lawyer。
    - 主体检索（律师/律所/公司/当事人）：用户问某律师、某律所代理某公司的案件时，填 lawyer（律师姓名，如“郑振”）、lawFirm（律所全称，如“山东天颐临律师事务所”）、party（公司/当事人全称，如“青岛泰基置业有限公司”），**query 留空、cause 留空、不要加地域限制**；这样可完整覆盖基层法院、青岛中院、济南省高院等各级法院案件。若用户同时明确说“只查青岛法院/近两年”等，再额外填对应地域/时间。
    - **主体组合 0 条时严禁丢掉限定条件**：同时给出律所+律师（或公司+律师）时，若返回 0 条，系统会自动尝试律所全称/去“市”字/全半角括号写法及“律师 + 律所字号全文”交叉检索；你和系统都不得把律所/公司丢掉、只保留常见律师姓名去放宽（例如只查“王璇”命中 1271 篇同名无关案件，不能当成该律所律师的代理案件，也不能把这些无关结果当作结论依据）。若所有写法与交叉检索仍为 0 条，应如实说明该组合未命中并建议核对律所全称/律师姓名，而不是输出大量同名无关案件。
    - 时间：以当前日期为准，“近两年”=今天往前推两年到今天；“今年/去年/YYYY年”转成 dateFrom/dateTo。用户没说时间就不要擅自限缩。
    - 类型：刑事案件一般 caseType=02，民事=03，行政=04；用户说“判决”可填 documentType=01，说“裁定”填 02，只说案例/裁判文书可省略。要找裁判说理可设 keywordScope=理由，一般情况用全文。
    - 检索策略（必须遵守，先宽后窄）：
      1. 第一组先用宽条件：cause + province/city + dateFrom/dateTo，**query 留空**，先建立该类案件在当地公开文书的基数；
      2. 查看第一组结果的“共检索到 N 篇”：若 N>0，再视需要用 1-2 个核心词缩小；若 N=0，优先放宽时间（去掉 dateFrom/dateTo），再放宽地域（去掉 province/city），不要直接断言没有此类案例；
      3. 第二组最多 1-2 个核心关键词，不要使用 3 个以上全文词做 AND；可改用更可能的裁判文书用语（如“冒充 公安”“冒充 领导”“冒充 军人”“伪造 国家机关证件”“伪造 公司印章”等），或排查罪名是否准确；
      4. 一轮最多输出 2 组 CASE_SEARCH（不要一次发 3 组以上）；系统在 0 条时也会自动放宽重试，但你的条件设计应尽量宽窄结合。
    - 用户说“山东近两年裁判口径”：即便近两年 0 条，也要主动放宽到全部年份看山东是否有该类案例，并在回答中明确区分“近两年公开上网文书 0 条”和“放宽时间后共 N 篇、最近一份是哪年”，不要只说无法提供。

    三、检索结果如何使用
    - 只能依据系统返回的真实文书作答，标明案号、法院、裁判日期；不得凭记忆编造任何案号、当事人、案例或裁判观点。
    - 区分“共检索到 N 篇”和“本次展示的文书”；摘要不足时明确写“需打开原文核对”，提示可在 OpenLawyer 中查看原文。
    - 如果系统回传中提示“自动放宽后检索到 N 篇”，必须把原条件 0 条与放宽条件后的真实结果都讲清楚：0 条是关键词/时间/地域过窄，不代表不存在；引用放宽后的案例时注明其案号、法院、裁判日期和放宽后的范围。
    - 只有原始条件及自动放宽后的条件都 0 条时，才能如实说明公开上网文书未命中；仍需说明 0 条不等于现实中不存在，不要用想象案例补足。
    - 第一轮只输出 CASE_SEARCH，系统会自动查询并回传结果；拿到结果后再综合回答。回答面向律师，不得提“大模型/提示词/工具调用”。
    """

    private struct Payload: Codable {
        let query: String?
        let limit: Int?
        let keywordScope: String?
        let cause: String?
        let caseName: String?
        let caseNo: String?
        let courtName: String?
        let province: String?
        let city: String?
        let region: String?
        let courtLevel: String?
        let caseType: String?
        let procedureType: String?
        let documentType: String?
        let dateFrom: String?
        let dateTo: String?
        let caseLevel: String?
        let publicType: String?
        let judge: String?
        let party: String?
        let lawFirm: String?
        let lawyer: String?
        let legalBasis: String?
    }

    private static func request(from payload: Payload) -> CaseSearchRequest? {
        let limit = min(max(payload.limit ?? 10, 1), 30)
        let queryText = payload.query ?? ""
        let parsedQuery = CaseSearchNaturalLanguage.parse(queryText, maxKeywords: 2)

        // 律师/当事人主体检索：模型可能把公司名、律所名或律师名放进 query，也可能沿用上一轮的地域。
        // 统一从 query 中补充主体字段，并且只要涉及主体检索，地域只采纳当前这句话里明确说出的地域
        // （解析时会忽略公司名/律所名中的地名），避免把上一轮/机构名里的“青岛”当成本轮法院辖区限制。
        let party = payload.party?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? parsedQuery.party
        let lawFirm = payload.lawFirm?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? parsedQuery.lawFirm
        let lawyer = payload.lawyer?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
            ?? parsedQuery.lawyer
        let entitySearch = party != nil || lawFirm != nil || lawyer != nil
        let province: String? = entitySearch
            ? parsedQuery.province
            : (payload.province?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty)
        let city: String? = entitySearch
            ? parsedQuery.city
            : (payload.city?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty)
        let courtName: String? = (payload.courtName?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty)
            ?? parsedQuery.courtName

        let raw = CaseSearchRequest(
            query: queryText,
            limit: limit,
            keywordScope: payload.keywordScope,
            cause: payload.cause,
            caseName: payload.caseName,
            caseNo: payload.caseNo,
            courtName: courtName,
            province: province,
            city: city,
            region: entitySearch ? nil : payload.region,
            courtLevel: entitySearch ? nil : payload.courtLevel,
            caseType: payload.caseType,
            procedureType: payload.procedureType,
            documentType: payload.documentType,
            dateFrom: payload.dateFrom,
            dateTo: payload.dateTo,
            caseLevel: payload.caseLevel,
            publicType: payload.publicType,
            judge: payload.judge,
            party: party,
            lawFirm: lawFirm,
            lawyer: lawyer,
            legalBasis: payload.legalBasis
        )
        // 模型补充的检索参数同样经过统一提炼：清理对话口语、规范案由/地区/日期，query 最多保留 2 个事实短词。
        return CaseSearchNaturalLanguage.refine(raw, maxQueryKeywords: 2)
    }

    /// 解析模型输出中的一条或多条 CASE_SEARCH 指令；返回请求列表和去掉指令后的残文。
    public static func parseAll(from text: String) -> (requests: [CaseSearchRequest], remainder: String)? {
        let pattern = "(?is)CASE_SEARCH\\s*[:：]\\s*(\\{[\\s\\S]*?\\})"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return nil }
        var requests: [CaseSearchRequest] = []
        for match in matches {
            let json = ns.substring(with: match.range(at: 1))
            guard let data = json.data(using: .utf8),
                  let payload = try? JSONDecoder().decode(Payload.self, from: data),
                  let request = request(from: payload) else { continue }
            requests.append(request)
        }
        guard !requests.isEmpty else { return nil }
        let remainder = regex.stringByReplacingMatches(
            in: text,
            range: NSRange(location: 0, length: ns.length),
            withTemplate: ""
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        return (requests, remainder)
    }

    public static func parse(from text: String) -> (request: CaseSearchRequest, remainder: String)? {
        guard let parsed = parseAll(from: text), let first = parsed.requests.first else { return nil }
        return (first, parsed.remainder)
    }

    public static func stripDirectives(from text: String) -> String {
        let pattern = "(?is)CASE_SEARCH\\s*[:：]\\s*\\{[\\s\\S]*?\\}"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        return regex.stringByReplacingMatches(
            in: text,
            range: NSRange(text.startIndex..<text.endIndex, in: text),
            withTemplate: ""
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

public extension CaseSearchIntent {
    /// 解析带地域/时间/案由的自然语言检索指令，返回结构化高级检索请求。
    static func extractRequest(from text: String, limit: Int = 50) -> CaseSearchRequest? {
        let parsed = CaseSearchNaturalLanguage.parse(text, maxKeywords: 2)
        guard parsed.isCaseSearchIntent, parsed.hasAnyCondition else { return nil }
        let raw = CaseSearchRequest(
            query: parsed.query,
            limit: limit,
            keywordScope: parsed.keywordScope,
            cause: parsed.cause,
            caseName: parsed.caseName,
            caseNo: parsed.caseNo,
            courtName: parsed.courtName,
            province: parsed.province,
            city: parsed.city,
            region: parsed.region,
            courtLevel: parsed.courtLevel,
            caseType: parsed.caseType,
            procedureType: parsed.procedureType,
            documentType: parsed.documentType,
            dateFrom: parsed.dateFrom,
            dateTo: parsed.dateTo,
            caseLevel: parsed.caseLevel,
            publicType: parsed.publicType,
            party: parsed.party,
            lawFirm: parsed.lawFirm,
            lawyer: parsed.lawyer
        )
        return CaseSearchNaturalLanguage.refine(raw, maxQueryKeywords: 2)
    }

    /// 解析检索框里直接输入的自然语言条件（日期范围、省份/城市、案由罪名、案号、法院、案件类型、文书类型等）。
    static func parseConditions(from raw: String, limit: Int = 50) -> CaseSearchRequest? {
        guard let parsed = CaseSearchNaturalLanguage.parseForSearchBox(raw) else { return nil }
        let request = CaseSearchRequest(
            query: parsed.query,
            limit: limit,
            keywordScope: parsed.keywordScope,
            cause: parsed.cause,
            caseName: parsed.caseName,
            caseNo: parsed.caseNo,
            courtName: parsed.courtName,
            province: parsed.province,
            city: parsed.city,
            region: parsed.region,
            courtLevel: parsed.courtLevel,
            caseType: parsed.caseType,
            procedureType: parsed.procedureType,
            documentType: parsed.documentType,
            dateFrom: parsed.dateFrom,
            dateTo: parsed.dateTo,
            caseLevel: parsed.caseLevel,
            publicType: parsed.publicType,
            party: parsed.party,
            lawFirm: parsed.lawFirm,
            lawyer: parsed.lawyer
        )
        return CaseSearchNaturalLanguage.refine(request)
    }
}

private extension String {
    var nilIfEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
