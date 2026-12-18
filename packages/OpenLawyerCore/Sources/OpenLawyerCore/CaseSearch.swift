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
        guard includeItems else { return header }
        var lines: [String] = [header]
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
    private static let intents = [
        "案例检索", "类案检索", "裁判文书检索", "检索案例", "搜索案例",
        "查案例", "找案例", "查判例", "找判例", "相关案例", "类似案例",
        "相似案例", "类案", "裁判文书", "判例"
    ]
    private static let verbs = ["检索", "搜索", "查", "找", "看看"]

    /// 识别“检索类案/查判例/找相关案例”等案例检索意图，返回去除指令词后的检索关键词。
    public static func extractQuery(from text: String) -> String? {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let hasIntent = intents.contains { raw.contains($0) }
        let hasVerb = verbs.contains { raw.contains($0) }
        guard hasIntent, hasVerb || raw.contains("类案检索") || raw.contains("案例检索") || raw.contains("裁判文书检索") else {
            return nil
        }
        var q = raw
        let prefixes = [
            "@小律", "@小文", "@小讯",
            "帮我", "请", "麻烦", "给我",
            "检索一下", "检索", "搜索一下", "搜索", "查一下", "查一查", "查",
            "找一下", "找", "看看", "看一下", "看",
            "一下", "关于", "有关", "相关的", "相关",
            "类似的", "类似", "相似的", "相似",
            "类案检索", "案例检索", "裁判文书检索",
            "类案", "案例", "判例", "裁判文书", "的"
        ]
        var changed = true
        while changed {
            changed = false
            q = q.trimmingCharacters(in: CharacterSet(charactersIn: " ：:，,。；;、\n\t"))
            for word in prefixes where q.hasPrefix(word) {
                q = String(q.dropFirst(word.count))
                changed = true
                break
            }
        }
        return q.trimmingCharacters(in: CharacterSet(charactersIn: " ：:，,。；;、\n\t"))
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
    private static let phrases: [String] = [
        "帮我查一下", "帮我查询", "帮我检索", "帮我搜索", "帮我找一下", "帮我找",
        "请你帮我", "请帮我", "帮我", "麻烦你", "麻烦", "请你", "请",
        "我想知道", "我想查", "想查一下", "想了解", "告诉我", "请问", "问一下", "想问一下",
        "查一下", "查一查", "查查", "找一下", "找一找", "找找", "搜一下", "搜一搜",
        "检索一下", "检索", "搜索", "查找", "查询", "查", "找", "看看", "看一下",
        "有没有类似", "有没有", "是否有", "是否为", "像这样的", "类似这种情况", "类似这种", "类似情况",
        "类似于", "类似的", "类似", "这样的", "这种情况", "这种情形", "这种情况的", "这种",
        "相关案例", "相关判决", "相关判例", "相关", "有关", "关于",
        "判决案例", "裁判案例", "法院案例", "案例", "判例", "裁判文书网", "裁判文书", "法院判决", "判决书", "判决", "裁定书", "裁定",
        "裁判口径", "口径", "怎么判", "如何判", "判几年", "量刑几年", "量刑", "可能构成", "构成什么罪", "是否构成", "构成",
        "给我找", "找几篇", "找几个", "找一些", "几篇", "几个", "一些", "一下",
        "请把", "请给出", "我想", "我要", "我想要", "可以吗", "行吗", "好吗"
    ]
    private static let stopTokens: Set<String> = [
        "帮我", "请问", "一下", "有没有", "类似", "案例", "判例", "判决", "裁定", "情况", "这种", "相关", "有关",
        "的", "了", "吗", "呢", "吧", "啊", "在", "里", "中", "里面", "和", "与", "及", "或", "或者",
        "请", "找", "查", "看", "搜索", "检索", "查询", "告诉我"
    ]

    public static func sanitize(_ raw: String, cause: String? = nil) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return "" }
        if let cause, !cause.isEmpty {
            text = text.replacingOccurrences(of: cause, with: " ")
        }
        let punctuation = CharacterSet(charactersIn: "，,。；;、：:？?！!（）()【】[]{}<>《》\"'“”‘’\n\t")
        text = text.components(separatedBy: punctuation).joined(separator: " ")
        for phrase in phrases where text.contains(phrase) {
            text = text.replacingOccurrences(of: phrase, with: " ")
        }
        var seen = Set<String>()
        var tokens: [String] = []
        for piece in text.split(whereSeparator: { $0.isWhitespace }) {
            var token = String(piece).trimmingCharacters(in: .punctuationCharacters)
            guard !token.isEmpty else { continue }
            for tail in ["的", "了", "吗", "呢", "吧", "啊"] where token.count > tail.count && token.hasSuffix(tail) {
                token.removeLast(tail.count)
            }
            guard !token.isEmpty, !stopTokens.contains(token) else { continue }
            if seen.insert(token).inserted { tokens.append(token) }
        }
        return tokens.joined(separator: " ")
    }
}

// MARK: - 模型工具调用：在对话/材料分析中按需检索裁判文书网

public enum CaseSearchTool {
    public static let instruction = """
    【中国裁判文书网案例检索工具 · 调用规则】
    你可以先调用中国裁判文书网检索，再把真实检索结果作为回答依据。需要检索时，只输出下面这一行（不要输出其他正文）：
    CASE_SEARCH: {"query":"提炼2到4个关键事实词，空格分隔","cause":"规范案由或罪名全称","province":"如：山东省","city":"如：青岛市","courtName":"具体法院，可选","dateFrom":"YYYY-MM-DD","dateTo":"YYYY-MM-DD","caseType":"02刑事/03民事/04行政","documentType":"01判决书/02裁定书","keywordScope":"全文/事实/理由/判决结果","limit":10}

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
        let rawCommand = (payload.query ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCommand = CaseSearchQuerySanitizer.sanitize(rawCommand, cause: payload.cause)
        let request = CaseSearchRequest(
            query: cleanCommand,
            limit: limit,
            keywordScope: payload.keywordScope,
            cause: payload.cause,
            caseName: payload.caseName,
            caseNo: payload.caseNo,
            courtName: payload.courtName,
            province: payload.province,
            city: payload.city,
            region: payload.region,
            courtLevel: payload.courtLevel,
            caseType: payload.caseType,
            procedureType: payload.procedureType,
            documentType: payload.documentType,
            dateFrom: payload.dateFrom,
            dateTo: payload.dateTo,
            caseLevel: payload.caseLevel,
            publicType: payload.publicType,
            judge: payload.judge,
            party: payload.party,
            lawFirm: payload.lawFirm,
            lawyer: payload.lawyer,
            legalBasis: payload.legalBasis
        )
        let hasCondition = !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || [request.cause, request.caseName, request.caseNo, request.courtName,
                request.province, request.city, request.region, request.party,
                request.lawyer, request.lawFirm, request.legalBasis, request.judge]
                .compactMap({ $0 }).contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        return hasCondition ? request : nil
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
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        let intents = [
            "案例检索", "类案检索", "裁判文书检索", "检索案例", "搜索案例",
            "查案例", "找案例", "查判例", "找判例", "相关案例", "类似案例",
            "相似案例", "案例", "类案", "裁判文书", "判例", "判决书"
        ]
        let verbs = ["检索", "搜索", "查", "找", "看看"]
        let actions = ["整理", "列出", "列举", "分析", "总结", "提供", "给我", "发我", "找几篇"]
        let hasIntent = intents.contains { raw.contains($0) }
        let hasVerb = verbs.contains { raw.contains($0) } || actions.contains { raw.contains($0) }
        let provinceNames = [
            "北京市", "天津市", "上海市", "重庆市", "河北省", "山西省", "内蒙古自治区",
            "辽宁省", "吉林省", "黑龙江省", "江苏省", "浙江省", "安徽省", "福建省",
            "江西省", "山东省", "河南省", "湖北省", "湖南省", "广东省", "广西壮族自治区",
            "海南省", "四川省", "贵州省", "云南省", "西藏自治区", "陕西省", "甘肃省",
            "青海省", "宁夏回族自治区", "新疆维吾尔自治区", "香港特别行政区", "澳门特别行政区",
            "台湾省"
        ]
        let hasStructuredHint = provinceNames.contains { raw.contains($0) }
            || raw.range(of: "20[0-9]{2}\\s*年", options: .regularExpression) != nil
            || raw.contains("近两年") || raw.contains("近三年")
        guard hasIntent, hasVerb || raw.contains("类案检索") || raw.contains("案例检索") || raw.contains("裁判文书检索") || hasStructuredHint else {
            return nil
        }
        var q = raw
        let province = provinceNames.first { raw.contains($0) }
        var city: String?
        if let regex = try? NSRegularExpression(pattern: "([\\u4e00-\\u9fa5]{2,4}市)") {
            let excluded = ["城市", "全市", "本市", "该市", "各市", "都市", "超市", "市场", "市区", "市人", "市中级", "市高级"]
            let ns = raw as NSString
            for m in regex.matches(in: raw, range: NSRange(location: 0, length: ns.length)) {
                let value = ns.substring(with: m.range(at: 1))
                if !excluded.contains(where: { value.contains($0) || $0.contains(value) }) {
                    city = value
                    break
                }
            }
        }
        let cause = extractCause(from: raw)
        let exactDateRange = extractDateRangeWithMatch(from: raw)
        let dateRange: (from: String, to: String)? = exactDateRange.map { ($0.from, $0.to) } ?? extractDateRange(from: raw)
        if let exactDateRange {
            q = q.replacingOccurrences(of: exactDateRange.matched, with: " ")
        }
        var removeTokens: [String] = [
            "@小律", "@小文", "@小讯", "帮我", "请", "麻烦", "给我", "发我",
            "检索一下", "检索", "搜索一下", "搜索", "查一下", "查一查", "查",
            "找一下", "找", "看看", "看一下", "看", "一下", "关于", "有关",
            "相关的", "相关", "类似的", "类似", "相似的", "相似",
            "类案检索", "案例检索", "裁判文书检索", "裁判文书网", "裁判文书",
            "类案", "案例", "司法判例", "司法案例", "判例", "判决书", "判决案例",
            "的", "几篇", "几个", "一些", "有没有",
            "判决", "裁判", "口径", "情况", "在", "里", "中", "里面",
            "整理出", "整理", "列出", "列举", "提供", "分析总结", "分析", "总结", "要点",
            "各地法院", "各地", "各法院", "法院", "都是", "怎么判的", "怎么判", "如何判",
            "司法", "从", "至", "到", "内的的", "内的", "省内", "内",
            "类犯罪", "类案件", "类案", "诈骗类", "诈骗犯罪",
            "他们", "我们", "大家"
        ]
        if let province { removeTokens.append(province) }
        if let city { removeTokens.append(city) }
        if let cause { removeTokens.append(cause) }
        for token in ["近两年", "近二年", "最近两年", "近2年", "近三年", "近3年", "近一年", "最近一年", "今年", "去年"] {
            removeTokens.append(token)
        }
        q = q.replacingOccurrences(of: "？", with: " ")
            .replacingOccurrences(of: "?", with: " ")
            .replacingOccurrences(of: "，", with: " ")
            .replacingOccurrences(of: "。", with: " ")
            .replacingOccurrences(of: "、", with: " ")
            .replacingOccurrences(of: "：", with: " ")
            .replacingOccurrences(of: ":", with: " ")
        q = q.replacingOccurrences(of: "\\d+\\s*篇", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "\\d+\\s*(?:个|件)", with: " ", options: .regularExpression)
        for token in removeTokens.sorted(by: { $0.count > $1.count }) where !token.isEmpty {
            q = q.replacingOccurrences(of: token, with: " ")
        }
        q = q.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        q = CaseSearchQuerySanitizer.sanitize(q, cause: cause)
        if q.isEmpty && cause == nil && province == nil && city == nil {
            return nil
        }
        var caseType: String?
        if cause?.hasSuffix("罪") == true || raw.contains("刑事") || raw.contains("犯罪") || raw.contains("类案") { caseType = "02" }
        var documentType: String?
        if raw.contains("判决书") || raw.contains("判决") || raw.contains("判例") { documentType = "01" }
        else if raw.contains("裁定书") || raw.contains("裁定") { documentType = "02" }
        return CaseSearchRequest(
            query: q,
            limit: limit,
            cause: cause,
            province: province,
            city: city,
            caseType: caseType,
            documentType: documentType,
            dateFrom: dateRange?.from,
            dateTo: dateRange?.to
        )
    }

    /// 解析检索框里直接输入的自然语言条件（日期范围、省份/城市、案由罪名、案号、法院、案件类型、文书类型等）。
    public static func parseConditions(from raw: String, limit: Int = 50) -> CaseSearchRequest? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var remaining = text
        var dateFrom: String?
        var dateTo: String?

        func makeDate(_ y: String, _ m: String, _ d: String) -> String? {
            guard let year = Int(y), let month = Int(m), let day = Int(d),
                  (1900...2200).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
            return String(format: "%04d-%02d-%02d", year, month, day)
        }

        let datePatterns: [(pattern: String, range: Bool)] = [
            ("([0-9]{4})\\s*年\\s*([0-9]{1,2})\\s*月\\s*([0-9]{1,2})\\s*日?\\s*(?:至|到|—|–|~|～|-)\\s*([0-9]{4})\\s*年\\s*([0-9]{1,2})\\s*月\\s*([0-9]{1,2})\\s*日?", true),
            ("([0-9]{4})[-/.]([0-9]{1,2})[-/.]([0-9]{1,2})\\s*(?:至|到|—|–|~|～|-)\\s*([0-9]{4})[-/.]([0-9]{1,2})[-/.]([0-9]{1,2})", true),
            ("([0-9]{4})\\s*年\\s*([0-9]{1,2})\\s*月\\s*([0-9]{1,2})\\s*日?", false),
            ("([0-9]{4})[-/.]([0-9]{1,2})[-/.]([0-9]{1,2})", false)
        ]
        for item in datePatterns {
            guard dateFrom == nil, let regex = try? NSRegularExpression(pattern: item.pattern) else { continue }
            let ns = text as NSString
            guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { continue }
            if item.range {
                guard match.numberOfRanges >= 7 else { continue }
                let from = makeDate(ns.substring(with: match.range(at: 1)),
                                    ns.substring(with: match.range(at: 2)),
                                    ns.substring(with: match.range(at: 3)))
                let to = makeDate(ns.substring(with: match.range(at: 4)),
                                  ns.substring(with: match.range(at: 5)),
                                  ns.substring(with: match.range(at: 6)))
                guard let from, let to else { continue }
                dateFrom = from
                dateTo = to
            } else {
                guard match.numberOfRanges >= 4 else { continue }
                guard let date = makeDate(ns.substring(with: match.range(at: 1)),
                                          ns.substring(with: match.range(at: 2)),
                                          ns.substring(with: match.range(at: 3))) else { continue }
                dateFrom = date
                dateTo = date
            }
            let matched = ns.substring(with: match.range)
            remaining = remaining.replacingOccurrences(of: matched, with: " ")
            break
        }
        if dateFrom == nil, let range = extractDateRange(from: text) {
            dateFrom = range.from
            dateTo = range.to
        }
        let relativeTokens = ["近两年", "近二年", "最近两年", "近2年", "近三年", "近3年", "近一年", "最近一年", "近半年", "最近半年", "今年", "去年", "前年"]
        for token in relativeTokens where remaining.contains(token) {
            remaining = remaining.replacingOccurrences(of: token, with: " ")
        }

        let provinceNames = [
            "北京市", "天津市", "上海市", "重庆市", "河北省", "山西省", "内蒙古自治区",
            "辽宁省", "吉林省", "黑龙江省", "江苏省", "浙江省", "安徽省", "福建省",
            "江西省", "山东省", "河南省", "湖北省", "湖南省", "广东省", "广西壮族自治区",
            "海南省", "四川省", "贵州省", "云南省", "西藏自治区", "陕西省", "甘肃省",
            "青海省", "宁夏回族自治区", "新疆维吾尔自治区", "香港特别行政区", "澳门特别行政区",
            "台湾省"
        ]
        let province = provinceNames.first { text.contains($0) }
        var city: String?
        if let regex = try? NSRegularExpression(pattern: "([\\u4e00-\\u9fa5]{2,4}市)") {
            let excluded = ["城市", "全市", "本市", "该市", "各市", "都市", "超市", "市场", "市区", "市人", "市中级", "市高级"]
            let ns = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let value = ns.substring(with: match.range(at: 1))
                if !excluded.contains(where: { value.contains($0) || $0.contains(value) }) {
                    city = value
                    break
                }
            }
        }
        var courtName: String?
        if let regex = try? NSRegularExpression(pattern: "([\\u4e00-\\u9fa5]{2,20}(?:人民法院|中级法院|高级法院|基层法院|海事法院|知识产权法院|金融法院|互联网法院))") {
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                courtName = ns.substring(with: match.range(at: 1))
            }
        }
        var caseNo: String?
        if let regex = try? NSRegularExpression(pattern: "[（(]\\s*[0-9]{4}\\s*[）)][^\\s，,。；;]{1,24}") {
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                caseNo = ns.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        let cause = extractCause(from: text)
        var caseType: String?
        if let cause, cause.hasSuffix("罪") {
            caseType = "02"
        } else if cause == nil, text.contains("犯罪") || text.contains("刑事") {
            caseType = "02"
        } else if let cause, cause.contains("纠纷") || cause == "劳动争议" || cause.contains("争议") {
            caseType = "03"
        }
        if text.contains("刑事案件") || (text.contains("刑事") && cause?.hasSuffix("罪") == true) {
            caseType = "02"
        } else if text.contains("民事案件") || text.contains("民事") {
            if caseType == nil { caseType = "03" }
        } else if text.contains("行政案件") || text.contains("行政") {
            caseType = "04"
        }
        var documentType: String?
        if text.contains("判决书") || text.contains("判决") { documentType = "01" }
        else if text.contains("裁定书") || text.contains("裁定") { documentType = "02" }
        else if text.contains("调解书") || text.contains("调解") { documentType = "03" }
        else if text.contains("决定书") || text.contains("决定") { documentType = "04" }
        var courtLevel: String?
        if courtName?.contains("最高人民法院") == true || text.contains("最高人民法院") {
            courtLevel = "1"
        } else if courtName?.contains("高级人民法院") == true || text.contains("高级法院") || text.contains("高院") {
            courtLevel = "2"
        } else if courtName?.contains("中级人民法院") == true || text.contains("中级法院") || text.contains("中院") {
            courtLevel = "3"
        } else if courtName?.contains("基层人民法院") == true || text.contains("基层法院") || text.contains("基层") {
            courtLevel = "4"
        }
        var procedure: String?
        let procedureMap: [(String, String)] = [
            ("刑事一审", "0201"), ("刑事二审", "0202"), ("刑事审判监督", "0203"), ("刑事再审", "0207"),
            ("民事一审", "0301"), ("民事二审", "0302"), ("民事审判监督", "0303"), ("民事再审", "0307"),
            ("行政一审", "0401"), ("行政二审", "0402"), ("行政审判监督", "0403"), ("行政再审", "0407")
        ]
        for (name, code) in procedureMap where text.contains(name) {
            procedure = code
            break
        }
        if procedure == nil {
            if text.contains("一审") {
                procedure = caseType == "02" ? "0201" : (caseType == "04" ? "0401" : "0301")
            } else if text.contains("二审") || text.contains("上诉") {
                procedure = caseType == "02" ? "0202" : (caseType == "04" ? "0402" : "0302")
            } else if text.contains("再审") {
                procedure = caseType == "02" ? "0207" : (caseType == "04" ? "0407" : "0307")
            }
        }
        var keywordScope: String?
        if text.contains("裁判理由") || text.contains("理由部分") { keywordScope = "理由" }
        else if text.contains("案件事实") || text.contains("事实部分") { keywordScope = "事实" }
        else if text.contains("判决结果") { keywordScope = "判决结果" }

        var removeTokens: [String] = [
            "帮我查", "帮我", "请", "检索", "搜索", "查询", "查一下", "找一下", "查", "找",
            "有没有", "类似", "相关", "关于", "有关", "案件", "案例", "判例", "判决书", "裁定书", "调解书",
            "刑事", "民事", "行政", "一审", "二审", "再审", "上诉", "高级法院", "中级法院", "基层法院", "高院", "中院",
            "裁判理由", "理由部分", "案件事实", "事实部分", "判决结果",
            "类犯罪", "类案件", "类案", "诈骗类", "诈骗犯罪",
            "法院", "各地", "整理出", "整理", "分析", "总结", "要点", "给我"
        ]
        if let province { removeTokens.append(province) }
        if let city { removeTokens.append(city) }
        if let courtName { removeTokens.append(courtName) }
        if let caseNo { removeTokens.append(caseNo) }
        if let cause { removeTokens.append(cause) }
        for token in removeTokens.sorted(by: { $0.count > $1.count }) where !token.isEmpty {
            remaining = remaining.replacingOccurrences(of: token, with: " ")
        }
        let cleanedQuery = CaseSearchQuerySanitizer.sanitize(remaining, cause: cause)

        let hasStructured = cause != nil || province != nil || city != nil || courtName != nil
            || dateFrom != nil || caseNo != nil || documentType != nil || courtLevel != nil
            || procedure != nil || keywordScope != nil
            || (caseType != nil && (text.contains("刑事") || text.contains("民事") || text.contains("行政")))
        guard hasStructured || cleanedQuery != text else { return nil }
        guard hasStructured || !cleanedQuery.isEmpty else { return nil }
        return CaseSearchRequest(
            query: cleanedQuery,
            limit: limit,
            keywordScope: keywordScope,
            cause: cause,
            caseNo: caseNo,
            courtName: courtName,
            province: province,
            city: city,
            courtLevel: courtLevel,
            caseType: caseType,
            procedureType: procedure,
            documentType: documentType,
            dateFrom: dateFrom,
            dateTo: dateTo
        )
    }

    private static func extractDateRangeWithMatch(from text: String) -> (from: String, to: String, matched: String)? {
        func makeDate(_ y: String, _ m: String, _ d: String) -> String? {
            guard let year = Int(y), let month = Int(m), let day = Int(d),
                  (1900...2200).contains(year), (1...12).contains(month), (1...31).contains(day) else { return nil }
            return String(format: "%04d-%02d-%02d", year, month, day)
        }
        let patterns: [String] = [
            "([0-9]{4})\\s*年\\s*([0-9]{1,2})\\s*月\\s*([0-9]{1,2})\\s*日?\\s*(?:至|到|—|–|~|～|-)\\s*([0-9]{4})\\s*年\\s*([0-9]{1,2})\\s*月\\s*([0-9]{1,2})\\s*日?",
            "([0-9]{4})[-/.]([0-9]{1,2})[-/.]([0-9]{1,2})\\s*(?:至|到|—|–|~|～|-)\\s*([0-9]{4})[-/.]([0-9]{1,2})[-/.]([0-9]{1,2})"
        ]
        let ns = text as NSString
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            guard let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
                  match.numberOfRanges >= 7 else { continue }
            guard let from = makeDate(ns.substring(with: match.range(at: 1)),
                                      ns.substring(with: match.range(at: 2)),
                                      ns.substring(with: match.range(at: 3))),
                  let to = makeDate(ns.substring(with: match.range(at: 4)),
                                    ns.substring(with: match.range(at: 5)),
                                    ns.substring(with: match.range(at: 6))) else { continue }
            return (from, to, ns.substring(with: match.range))
        }
        return nil
    }

    private static func extractCause(from text: String) -> String? {
        let known = [
            "招摇撞骗罪", "诈骗罪", "合同诈骗罪", "集资诈骗罪", "贷款诈骗罪", "票据诈骗罪",
            "信用卡诈骗罪", "保险诈骗罪", "盗窃罪", "抢劫罪", "抢夺罪", "故意伤害罪",
            "故意杀人罪", "过失致人死亡罪", "强奸罪", "强制猥亵罪", "猥亵儿童罪",
            "非法拘禁罪", "绑架罪", "敲诈勒索罪", "寻衅滋事罪", "聚众斗殴罪",
            "危险驾驶罪", "交通肇事罪", "帮助信息网络犯罪活动罪", "掩饰、隐瞒犯罪所得罪",
            "非法吸收公众存款罪", "职务侵占罪", "挪用资金罪", "挪用公款罪", "受贿罪",
            "行贿罪", "贪污罪", "滥用职权罪", "玩忽职守罪", "徇私枉法罪", "虚假诉讼罪",
            "侵犯公民个人信息罪", "拒不执行判决、裁定罪", "重婚罪", "遗弃罪", "虐待罪",
            "侮辱罪", "诽谤罪", "侵占罪", "假冒注册商标罪", "侵犯著作权罪",
            "侵犯商业秘密罪", "组织卖淫罪", "引诱、容留、介绍卖淫罪", "开设赌场罪",
            "赌博罪", "走私普通货物、物品罪", "洗钱罪", "非法经营罪", "强迫交易罪",
            "破坏计算机信息系统罪", "非法获取计算机信息系统数据罪", "传播淫秽物品罪",
            "拒不支付劳动报酬罪", "妨害公务罪", "袭警罪", "使用虚假身份证件、盗用身份证件罪",
            "伪造、变造、买卖国家机关公文、证件、印章罪", "非法持有毒品罪", "贩卖毒品罪",
            "容留他人吸毒罪", "非法种植毒品原植物罪", "生产、销售伪劣产品罪",
            "生产、销售有毒、有害食品罪", "污染环境罪", "非法采矿罪", "破坏林地罪",
            "民间借贷纠纷", "买卖合同纠纷", "房屋买卖合同纠纷", "建设工程施工合同纠纷",
            "租赁合同纠纷", "融资租赁合同纠纷", "承揽合同纠纷", "保证合同纠纷",
            "股权转让纠纷", "劳动争议", "劳动合同纠纷", "追索劳动报酬纠纷",
            "机动车交通事故责任纠纷", "离婚纠纷", "继承纠纷", "不当得利纠纷",
            "物业服务合同纠纷", "侵权责任纠纷", "名誉权纠纷", "著作权权属、侵权纠纷",
            "专利权权属、侵权纠纷", "商标权权属、侵权纠纷", "与公司有关的纠纷",
            "股东资格确认纠纷", "破产债权确认纠纷"
        ]
        for item in known where text.contains(item) { return item }
        // “诈骗类犯罪 / 诈骗类案件”等概括说法不强行归为单一案由，交给关键词「诈骗」按实际文书匹配。
        if text.contains("诈骗类") || text.contains("诈骗犯罪") || text.contains("诈骗类犯罪") || text.contains("诈骗类案件") {
            return nil
        }
        if let regex = try? NSRegularExpression(pattern: "([\\u4e00-\\u9fa5]{2,10}罪)") {
            let ns = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).reversed() {
                var value = ns.substring(with: match.range(at: 1))
                let stops = ["现在要以", "现在以", "涉嫌", "构成", "犯了", "以", "按", "定性为", "认定为", "可能构成", "属于"]
                for stop in stops {
                    if let range = value.range(of: stop, options: .backwards) {
                        value = String(value[range.upperBound...])
                    }
                }
                for suffix in ["类犯罪", "类案件", "类案", "犯罪", "案件", "类"] where value.hasSuffix(suffix) {
                    value = String(value.dropLast(suffix.count))
                    break
                }
                if !value.hasSuffix("罪") {
                    if value == "诈骗" || value.hasSuffix("诈骗") {
                        return "诈骗罪"
                    }
                    if known.contains(value + "罪") { value += "罪" }
                }
                if value.count >= 3 && value.count <= 10 && value.hasSuffix("罪") {
                    return value
                }
            }
        }
        return nil
    }

    private static func extractDateRange(from text: String) -> (from: String, to: String)? {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        let calendar = Calendar.current
        let now = Date()
        let today = formatter.string(from: now)
        let numbers = ["一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "1": 1, "2": 2, "3": 3, "4": 4, "5": 5]
        if let regex = try? NSRegularExpression(pattern: "近(?:最)?([一二两三四五1-5])\\s*年") {
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                let key = ns.substring(with: match.range(at: 1))
                let years = numbers[key] ?? 2
                if let fromDate = calendar.date(byAdding: .year, value: -years, to: now) {
                    return (formatter.string(from: fromDate), today)
                }
            }
        }
        if text.contains("近半年") || text.contains("最近半年") {
            if let fromDate = calendar.date(byAdding: .month, value: -6, to: now) {
                return (formatter.string(from: fromDate), today)
            }
        }
        if text.contains("今年") {
            let year = calendar.component(.year, from: now)
            return ("\(year)-01-01", today)
        }
        if text.contains("去年") {
            let year = calendar.component(.year, from: now) - 1
            return ("\(year)-01-01", "\(year)-12-31")
        }
        if let regex = try? NSRegularExpression(pattern: "(20\\d{2})\\s*年") {
            let ns = text as NSString
            let years = regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { Int(ns.substring(with: $0.range(at: 1))) }
            if let minYear = years.min(), let maxYear = years.max() {
                return ("\(minYear)-01-01", "\(maxYear)-12-31")
            }
        }
        return nil
    }
}
