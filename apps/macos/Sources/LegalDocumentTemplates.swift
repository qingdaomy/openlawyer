import Foundation
import OpenLawyerCore

// MARK: - 文书模板模型

struct LegalDocumentField: Codable, Hashable, Identifiable {
    var key: String
    var label: String
    var placeholder: String = ""

    var id: String { key }
}

enum DocumentDraftingTrack: String, CaseIterable, Identifiable {
    case smart = "AI智能文书起草"
    case element = "要素式文书起草"

    var id: String { rawValue }
    var title: String { rawValue }

    var icon: String {
        switch self {
        case .smart: return "sparkles"
        case .element: return "book.closed"
        }
    }

    var subtitle: String {
        switch self {
        case .smart: return "通用标准文书，按一审、二审、再审、执行、客户向、保全、仲裁分类，可直接起草"
        case .element: return "最高人民法院 2025 年要素式示范文本，按民商事、知识产权、行政、刑事等纠纷领域分类"
        }
    }
}

struct LegalDocumentTemplate: Codable, Hashable, Identifiable {
    var id: String = UUID().uuidString
    var name: String
    var category: String
    var summary: String
    var body: String
    var fields: [LegalDocumentField] = []
    var tags: [String] = []
    var source: String = "内置模板"
    var builtin: Bool = false
    var createdAt: Date = Date()
    var updatedAt: Date = Date()

    var outline: [String] {
        LegalDocumentTemplateLibrary.outlineLines(from: body)
    }

    var searchText: String {
        ([name, category, summary, body, source] + tags)
            .joined(separator: "\n")
            .lowercased()
    }

    var charCount: Int { body.count }

    var isPublicStandard: Bool {
        source.contains("公开") || source.contains("示范文本") || tags.contains("公开标准")
    }

    /// 最高法 2025 要素式示范文本归入「要素式文书起草」，其余归入「AI智能文书起草」。
    var isElementStyle: Bool {
        source.contains("最高法 2025") || tags.contains("要素式示范文本")
    }

    var smartCategory: String {
        LegalDocumentTemplateLibrary.smartCategory(for: self)
    }
}

enum LegalDocumentTemplateLibrary {
    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/document-templates.json")
    }

    static func loadCustom() -> [LegalDocumentTemplate] {
        guard let data = try? Data(contentsOf: fileURL),
              let templates = try? JSONDecoder().decode([LegalDocumentTemplate].self, from: data) else {
            return []
        }
        return templates.filter { !$0.builtin }
    }

    static func saveCustom(_ templates: [LegalDocumentTemplate]) {
        let custom = templates.filter { !$0.builtin }
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let data = try JSONEncoder().encode(custom)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            // 写入失败时保留内存中的模板可用。
        }
    }

    private struct SPCSeed: Decodable {
        let id: String
        let name: String
        let category: String
        let summary: String
        let body: String
        let fields: [LegalDocumentField]
        let tags: [String]
    }

    /// 最高人民法院 2025 年部分案件起诉状答辩状要素式示范文本（法〔2025〕82号，113 份）。
    /// 数据来源：qwertyzhu/cn-lawyer-ai-toolbox（Apache-2.0）整理的公开示范文本结构化数据。
    static let spc2025Templates: [LegalDocumentTemplate] = {
        guard let url = Bundle.main.url(forResource: "spc-2025-templates", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let seeds = try? JSONDecoder().decode([SPCSeed].self, from: data) else {
            return []
        }
        return seeds.map { seed in
            LegalDocumentTemplate(
                id: seed.id,
                name: seed.name,
                category: seed.category,
                summary: seed.summary,
                body: seed.body,
                fields: seed.fields,
                tags: seed.tags,
                source: "最高法 2025 要素式示范文本（法〔2025〕82号）",
                builtin: true
            )
        }
    }()

    static let publicTemplates: [LegalDocumentTemplate] = publicCatalog.map { item in
        var copy = item
        copy.builtin = true
        return copy
    }

    static let bundledTemplates: [LegalDocumentTemplate] = builtins + publicTemplates + spc2025Templates

    static func all() -> [LegalDocumentTemplate] {
        let builtinIDs = Set(bundledTemplates.map(\.id))
        let custom = loadCustom().filter { !builtinIDs.contains($0.id) }
        return bundledTemplates + custom
    }

    static func search(_ query: String, category: String = "全部", in templates: [LegalDocumentTemplate]) -> [LegalDocumentTemplate] {
        var pool = templates
        if category != "全部", !category.isEmpty {
            pool = pool.filter { $0.category == category || $0.tags.contains(category) }
        }
        let tokens = query
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "，" || $0 == "," || $0 == "、" })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return pool }
        return pool.filter { template in
            let haystack = template.searchText
            return tokens.allSatisfy { haystack.contains($0) }
        }
    }

    static let smartCategoryOrder: [String] = [
        "一审文书", "二审文书", "再审文书", "执行文书", "客户向文书", "保全文书", "仲裁文书"
    ]

    private static let smartCategoryByID: [String: String] = [
        "doc-builtin-civil-complaint": "一审文书",
        "doc-builtin-civil-defense": "一审文书",
        "doc-builtin-agency-opinion": "一审文书",
        "doc-builtin-evidence-list": "一审文书",
        "doc-builtin-cross-examination": "一审文书",
        "doc-public-civil-appeal": "二审文书",
        "doc-public-retrial": "再审文书",
        "doc-public-preservation": "保全文书",
        "doc-public-preliminary-execution": "保全文书",
        "doc-public-enforcement": "执行文书",
        "doc-public-labor-arbitration": "仲裁文书",
        "doc-public-commercial-arbitration": "仲裁文书",
        "doc-public-jurisdiction-objection": "一审文书",
        "doc-public-investigation-evidence": "一审文书",
        "doc-public-postpone-hearing": "一审文书",
        "doc-public-withdraw": "一审文书",
        "doc-public-lawyer-letter": "客户向文书",
        "doc-public-legal-opinion": "客户向文书",
        "doc-public-bail": "一审文书",
        "doc-public-defense-opinion": "一审文书",
        "doc-public-administrative-complaint": "一审文书",
        "doc-public-administrative-review": "一审文书",
        "doc-public-counterclaim": "一审文书",
        "doc-public-payment-order": "一审文书",
        "doc-public-criminal-defense-speech": "一审文书",
        "doc-public-criminal-complaint": "一审文书",
        "doc-public-criminal-incidental-civil": "一审文书",
        "doc-public-protection-order": "保全文书",
        "doc-public-personality-injunction": "保全文书",
        "doc-public-behavior-preservation": "保全文书",
        "doc-public-investigation-order": "一审文书",
        "doc-public-public-summons": "一审文书",
        "doc-public-bankruptcy-claim": "执行文书",
        "doc-public-dd-report": "客户向文书",
        "doc-public-divorce-agreement": "客户向文书"
    ]

    static func smartCategory(for template: LegalDocumentTemplate) -> String {
        if let mapped = smartCategoryByID[template.id] { return mapped }
        let text = template.name + "\n" + template.summary
        if text.contains("上诉") || text.contains("二审") { return "二审文书" }
        if text.contains("再审") || text.contains("申诉") { return "再审文书" }
        if text.contains("仲裁") { return "仲裁文书" }
        if text.contains("保全") || text.contains("先予执行") || text.contains("禁令") || text.contains("保护令") {
            return "保全文书"
        }
        if text.contains("执行") || text.contains("破产债权") || text.contains("支付令") || text.contains("公示催告") {
            return "执行文书"
        }
        if text.contains("律师函") || text.contains("法律意见") || text.contains("尽职调查") || text.contains("尽调")
            || text.contains("协议") || text.contains("告知函") || text.contains("催告") {
            return "客户向文书"
        }
        return "一审文书"
    }

    static func templates(for track: DocumentDraftingTrack, in templates: [LegalDocumentTemplate]) -> [LegalDocumentTemplate] {
        switch track {
        case .smart: return templates.filter { !$0.isElementStyle }
        case .element: return templates.filter { $0.isElementStyle }
        }
    }

    static func categories(for track: DocumentDraftingTrack, in templates: [LegalDocumentTemplate]) -> [String] {
        let pool = self.templates(for: track, in: templates)
        switch track {
        case .smart:
            let present = Set(pool.map(\.smartCategory))
            var result = ["全部"] + smartCategoryOrder.filter { present.contains($0) }
            for item in pool.map(\.smartCategory) where !result.contains(item) {
                result.append(item)
            }
            return result
        case .element:
            return ["全部"] + categories(in: pool)
        }
    }

    static func filter(
        _ query: String,
        category: String,
        track: DocumentDraftingTrack,
        in templates: [LegalDocumentTemplate]
    ) -> [LegalDocumentTemplate] {
        let pool = self.templates(for: track, in: templates)
        let filteredByCategory: [LegalDocumentTemplate]
        if category == "全部", category.isEmpty {
            filteredByCategory = pool
        } else if category == "全部" {
            filteredByCategory = pool
        } else if track == .smart {
            filteredByCategory = pool.filter { $0.smartCategory == category }
        } else {
            filteredByCategory = pool.filter { $0.category == category || $0.tags.contains(category) }
        }
        let tokens = query
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "，" || $0 == "," || $0 == "、" })
            .map(String.init)
            .filter { !$0.isEmpty }
        guard !tokens.isEmpty else { return filteredByCategory }
        return filteredByCategory.filter { template in
            let haystack = template.searchText
            return tokens.allSatisfy { haystack.contains($0) }
        }
    }

    static func categories(in templates: [LegalDocumentTemplate]) -> [String] {
        let present = Set(templates.map(\.category))
        let preferred = [
            "民商事", "知识产权", "行政争议", "刑事辩护", "保全执行",
            "海事海商", "国家赔偿", "环境资源", "仲裁劳动", "诉讼文书",
            "律师函件", "合同协议", "其他"
        ]
        var result = preferred.filter { present.contains($0) }
        for template in templates where !result.contains(template.category) {
            result.append(template.category)
        }
        return result
    }

    static func outlineLines(from body: String) -> [String] {
        let patterns = [
            #"^[一二三四五六七八九十百]+[、.．]\s*.+"#,
            #"^第[一二三四五六七八九十百零0-9]+[条章节部分]\s*.+"#,
            #"^#+\s*.+"#
        ]
        let regexes = patterns.compactMap { try? NSRegularExpression(pattern: $0) }
        var result: [String] = []
        for rawLine in body.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty, line.count <= 60 else { continue }
            let ns = line as NSString
            let range = NSRange(location: 0, length: ns.length)
            let matched = regexes.contains { regex in
                regex.firstMatch(in: line, range: range) != nil
            }
            if matched {
                let cleaned = line.replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression)
                if !result.contains(cleaned) { result.append(cleaned) }
            }
            if result.count >= 10 { break }
        }
        return result
    }

    static func inferCategory(from title: String, body: String) -> String {
        let text = title + "\n" + String(body.prefix(600))
        if text.contains("刑事") || text.contains("取保") || text.contains("辩护") || text.contains("认罪认罚") {
            return "刑事辩护"
        }
        if text.contains("行政") || text.contains("复议") || text.contains("处罚") {
            return "行政争议"
        }
        if text.contains("劳动仲裁") || text.contains("仲裁") || text.contains("劳动争议") || text.contains("经济补偿") {
            return "仲裁劳动"
        }
        if text.contains("执行") || text.contains("保全") || text.contains("先予执行") || text.contains("查封") || text.contains("冻结") {
            return "保全执行"
        }
        if text.contains("律师函") || text.contains("法律意见") || text.contains("催告") || text.contains("通知书") {
            return "律师函件"
        }
        if text.contains("合同") || text.contains("协议") && !text.contains("起诉状") && !text.contains("答辩状") {
            return "合同协议"
        }
        return "诉讼文书"
    }

    static let standardFields: [LegalDocumentField] = [
        LegalDocumentField(key: "parties", label: "当事人信息", placeholder: "姓名/名称、身份证号/统一社会信用代码、住所、联系方式"),
        LegalDocumentField(key: "agency", label: "受理机关", placeholder: "××人民法院 / ××仲裁委员会"),
        LegalDocumentField(key: "claims", label: "请求事项", placeholder: "诉讼请求 / 申请事项 / 文书核心主张"),
        LegalDocumentField(key: "facts", label: "事实与理由", placeholder: "时间、经过、争议焦点、证据对应"),
        LegalDocumentField(key: "evidence", label: "证据材料", placeholder: "证据名称及证明目的"),
        LegalDocumentField(key: "date", label: "落款日期", placeholder: "具状人/申请人签名或盖章、日期")
    ]

    static func importedTemplate(title: String, body: String, source: String = "导入模板文件") -> LegalDocumentTemplate {
        let cleanBody = String(body.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200_000))
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let firstLine = cleanBody.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty } ?? cleanTitle
        let name = cleanTitle.isEmpty ? String(firstLine.prefix(40)) : cleanTitle
        let summary = cleanBody.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .prefix(2)
            .joined(separator: " · ")
        let category = inferCategory(from: name, body: cleanBody)
        return LegalDocumentTemplate(
            id: "import-\(UUID().uuidString)",
            name: name,
            category: category,
            summary: String(summary.prefix(100)),
            body: cleanBody,
            fields: standardFields,
            tags: [category, "导入模板"],
            source: source,
            builtin: false
        )
    }

    // MARK: - 内置常用模板

    static let builtins: [LegalDocumentTemplate] = [
        LegalDocumentTemplate(
            id: "doc-builtin-civil-complaint",
            name: "民事起诉状",
            category: "诉讼文书",
            summary: "民事一审起诉状标准格式，包含当事人信息、诉讼请求、事实与理由、证据及落款。",
            body: """
            民事起诉状

            原告：××（姓名/名称、身份证号/统一社会信用代码、住所、联系电话）
            委托诉讼代理人：××律师，××律师事务所。

            被告：××（姓名/名称、身份证号/统一社会信用代码、住所、联系电话）

            案由：××纠纷

            诉讼请求：
            1. 请求判令被告……（写明具体、可执行的请求及金额）；
            2. 请求判令被告承担本案诉讼费用。

            事实与理由：
            一、双方基础法律关系及合同约定（写明合同签订时间、主体、主要条款）。
            二、合同履行及违约事实（按时间顺序写明交付、付款、催告、违约等事实）。
            三、法律依据及责任承担（写明请求权基础、违约责任或侵权责任构成）。
            四、证据与事实的对应关系（列明证据名称及证明目的）。

            此致
            ××人民法院

            具状人：××
            ××××年××月××日

            附：
            1. 本起诉状副本×份；
            2. 证据清单及证据材料×份；
            3. 原告身份证明/营业执照复印件。
            """,
            fields: standardFields,
            tags: ["起诉状", "民事", "一审", "诉讼文书"],
            source: "内置常用标准模板",
            builtin: true
        ),
        LegalDocumentTemplate(
            id: "doc-builtin-civil-defense",
            name: "民事答辩状",
            category: "诉讼文书",
            summary: "民事被告一审答辩状标准格式，按程序抗辩、事实抗辩、法律抗辩组织意见。",
            body: """
            民事答辩状

            答辩人（被告）：××（姓名/名称、住所、联系方式）
            被答辩人（原告）：××（姓名/名称、住所、联系方式）

            答辩人因被答辩人诉答辩人××纠纷一案（案号：××），现提出答辩意见如下：

            一、程序方面
            对管辖、诉讼主体资格、起诉期限或程序要件发表意见。

            二、事实方面
            逐项回应原告主张的事实，指出与证据不符、遗漏或存在矛盾之处，说明答辩人认可的与有争议的事实。

            三、法律适用方面
            围绕请求权是否成立、构成要件是否具备、责任范围及数额发表意见。

            四、证据质证意见
            对原告证据的真实性、合法性、关联性及证明力逐项发表意见。

            综上，请求人民法院依法驳回原告的全部诉讼请求（或依法支持答辩人的合理主张）。

            此致
            ××人民法院

            答辩人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["答辩状", "民事", "一审", "诉讼文书"],
            source: "内置常用标准模板",
            builtin: true
        ),
        LegalDocumentTemplate(
            id: "doc-builtin-agency-opinion",
            name: "代理词（民事一审）",
            category: "诉讼文书",
            summary: "民事一审代理词标准结构，围绕争议焦点、证据证明力与法律适用展开代理意见。",
            body: """
            代理词

            尊敬的审判长、审判员：
            ××律师事务所接受原告/被告××的委托，指派××律师担任其诉讼代理人。现结合庭审查明的事实与证据，发表如下代理意见：

            一、本案争议焦点
            归纳本案争议焦点，明确代理人围绕焦点发表意见。

            二、关于事实认定
            以证据名称、卷宗页码及庭审陈述为线索，按时间顺序论证我方主张的事实，逐一回应对方不实陈述。

            三、关于证据三性与证明力
            逐份分析关键证据的真实性、合法性、关联性及证明力，指出对方证据的瑕疵与矛盾。

            四、关于法律适用与责任承担
            结合请求权基础、构成要件、法律规定及司法解释，论证我方诉讼请求应予支持或对方主张不能成立。

            五、关于诉讼请求及金额
            逐项说明各项请求的计算依据与数额，回应对金额的异议。

            综上，请求人民法院依法支持我方的诉讼请求/驳回对方的全部诉讼请求。

            代理人：××律师
            ××律师事务所
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["代理词", "民事", "庭审", "诉讼文书"],
            source: "内置常用标准模板",
            builtin: true
        ),
        LegalDocumentTemplate(
            id: "doc-builtin-evidence-list",
            name: "证据清单（民事）",
            category: "诉讼文书",
            summary: "按序号、证据名称、来源与形式、证明目的、备注编制民事证据清单。",
            body: """
            证据清单

            案号：××
            案由：××纠纷
            提交人：原告/被告××

            | 序号 | 证据名称 | 证据来源/形式 | 证明目的 | 页码/备注 |
            | --- | --- | --- | --- | --- |
            | 1 | ××合同 | 原件/复印件，×页 | 证明双方存在××法律关系及约定内容 | ×× |
            | 2 | ××转账凭证 | 银行流水原件/复印件 | 证明原告已向被告支付××款项 | ×× |
            | 3 | ××催告记录 | 微信/短信/EMS 记录 | 证明原告曾向被告主张权利 | ×× |

            说明：
            1. 以上证据均提交复印件×份，原件庭审时出示核对；
            2. 证据来源及形成时间以证据原件记载为准；
            3. 待核实事项：【待核实：需核对原件】。

            提交人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["证据清单", "举证", "民事", "诉讼文书"],
            source: "内置常用标准模板",
            builtin: true
        ),
        LegalDocumentTemplate(
            id: "doc-builtin-cross-examination",
            name: "质证意见",
            category: "诉讼文书",
            summary: "对对方证据逐项从真实性、合法性、关联性、证明力及形式瑕疵发表质证意见。",
            body: """
            质证意见

            案号：××
            案由：××纠纷
            质证人：原告/被告××

            围绕对方提交的证据，逐项发表质证意见如下：

            一、证据一：××
            1. 真实性：是否原件、签章是否真实、形成时间及内容是否完整；
            2. 合法性：取得方式、形式要件是否合法；
            3. 关联性：与本案待证事实是否具有关联；
            4. 证明力：是否足以达到证明目的，是否存在矛盾或瑕疵。

            二、证据二：××
            （按上述四项展开）

            三、综合质证意见
            归纳对方证据链缺口、矛盾之处及不能达到证明标准的原因，明确我方认可与不认可的部分。

            质证人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["质证意见", "质证", "证据", "诉讼文书"],
            source: "内置常用标准模板",
            builtin: true
        )
    ]

    // MARK: - 国内公开标准文书模板库（可导入系统）

    static let publicCatalog: [LegalDocumentTemplate] = [
        LegalDocumentTemplate(
            id: "doc-public-civil-appeal",
            name: "民事上诉状",
            category: "诉讼文书",
            summary: "民事一审判决/裁定不服提起上诉的标准格式，围绕认定事实、适用法律及程序问题陈述上诉理由。",
            body: """
            民事上诉状

            上诉人（原审原告/被告）：××（姓名/名称、住所、联系方式）
            被上诉人（原审被告/原告）：××（姓名/名称、住所、联系方式）

            上诉人因与被上诉人××纠纷一案，不服××人民法院（××××）××民初××号民事判决/裁定，现依法提起上诉。

            上诉请求：
            1. 请求依法撤销××人民法院（××××）××民初××号民事判决第×项；
            2. 请求依法改判……或发回重审；
            3. 本案一审、二审诉讼费用由被上诉人承担。

            上诉理由：
            一、一审认定事实错误或证据不足（逐项指出认定与证据不符之处）。
            二、一审适用法律错误（指出应适用的法律及具体条文）。
            三、一审程序违法可能影响公正审判（如有）。
            四、二审新证据及说明（如有）。

            此致
            ××中级人民法院

            上诉人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["上诉状", "民事", "二审", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-retrial",
            name: "民事再审申请书",
            category: "诉讼文书",
            summary: "对生效民事判决、裁定或调解书申请再审的标准格式，列明法定再审事由及事实依据。",
            body: """
            民事再审申请书

            再审申请人（原审×告/第三人）：××
            被申请人（原审×告）：××

            再审申请人因与被申请人××纠纷一案，不服××人民法院（××××）××民终××号民事判决/裁定，依据《中华人民共和国民事诉讼法》第二百一十一条第×项之规定，向贵院申请再审。

            再审请求：
            1. 撤销××人民法院（××××）××民终××号民事判决；
            2. 依法再审改判……或指令原审法院再审；
            3. 本案诉讼费用由被申请人承担。

            事实与理由：
            一、有新的证据，足以推翻原判决、裁定（如有，具体说明）。
            二、原判决、裁定认定的基本事实缺乏证据证明。
            三、原判决、裁定适用法律确有错误。
            四、原审程序违法（如有）。
            五、其他符合法定再审事由的情形。

            此致
            ××高级人民法院

            再审申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["再审申请书", "民事", "申请再审", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-preservation",
            name: "财产保全申请书",
            category: "保全执行",
            summary: "诉前/诉中财产保全申请书标准格式，包含保全请求、财产线索、担保方式及紧迫性说明。",
            body: """
            财产保全申请书

            申请人：××（姓名/名称、住所、联系方式）
            被申请人：××（姓名/名称、住所、联系方式）

            请求事项：
            1. 请求依法查封、扣押、冻结被申请人名下价值人民币××元的财产（具体财产线索见下）；
            2. 请求依法采取保全措施所产生的费用由被申请人承担。

            财产线索：
            1. 银行存款：开户行××，账号××；
            2. 不动产：坐落于××，不动产权证号××；
            3. 车辆：车牌号××，车架号××；
            4. 股权/其他财产权益：××。

            事实与理由：
            申请人与被申请人因××纠纷，拟向/已向××人民法院提起诉讼。被申请人存在转移、隐匿财产的可能（写明具体事实或紧迫情形），如不立即采取保全措施，将使申请人的合法权益受到难以弥补的损害。申请人愿意以××方式提供担保。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["财产保全", "保全", "查封", "冻结", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-preliminary-execution",
            name: "先予执行申请书",
            category: "保全执行",
            summary: "追索赡养费、扶养费、劳动报酬、医疗费用等案件先予执行申请书标准格式。",
            body: """
            先予执行申请书

            申请人：××
            被申请人：××

            请求事项：
            请求裁定被申请人先行支付申请人××费人民币××元。

            事实与理由：
            申请人与被申请人之间的××纠纷已由贵院受理（案号：××）。申请人生活/医疗/生产经营存在急需（写明具体情况），双方权利义务关系明确，被申请人有履行能力，符合《中华人民共和国民事诉讼法》关于先予执行的规定。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["先予执行", "保全执行", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-enforcement",
            name: "民事强制执行申请书",
            category: "保全执行",
            summary: "依据生效法律文书申请强制执行的标准格式，包含执行依据、执行标的与财产线索。",
            body: """
            强制执行申请书

            申请执行人：××（姓名/名称、住所、联系方式）
            被执行人：××（姓名/名称、住所、联系方式）

            执行依据：
            ××人民法院（××××）××民初××号民事判决书/调解书/裁定书（生效日期：××××年××月××日）。

            执行请求：
            1. 请求强制执行被执行人应向申请执行人支付的××款人民币××元；
            2. 请求强制执行迟延履行期间的债务利息/迟延履行金；
            3. 请求执行本案诉讼费、保全费及执行费用。

            被执行人财产线索：
            1. 银行账户：××；
            2. 不动产：××；
            3. 车辆：××；
            4. 其他财产：××。

            事实与理由：
            上述法律文书已发生法律效力，被执行人未在履行期限内履行义务，申请人依法申请强制执行。

            此致
            ××人民法院

            申请执行人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["强制执行", "执行申请", "执行", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-labor-arbitration",
            name: "劳动仲裁申请书",
            category: "仲裁劳动",
            summary: "劳动争议仲裁申请书标准格式，列明仲裁请求、事实理由、劳动关系及请求计算方式。",
            body: """
            劳动争议仲裁申请书

            申请人：××（姓名、身份证号、住址、联系电话）
            被申请人：××公司（名称、统一社会信用代码、住所、法定代表人）

            仲裁请求：
            1. 请求裁决被申请人支付××工资/经济补偿金/赔偿金人民币××元；
            2. 请求裁决被申请人支付未签订书面劳动合同二倍工资差额人民币××元（如有）；
            3. 请求裁决被申请人出具解除/终止劳动合同证明并办理社保转移手续（如有）。

            事实与理由：
            一、劳动关系建立及岗位、工资情况（入职时间、岗位、约定工资、实际发放）。
            二、争议发生经过（解除/辞退/欠薪/加班等事实及时间）。
            三、仲裁请求计算依据（逐项列明计算公式、期间及金额）。
            四、仲裁时效说明（劳动关系终止时间或权利主张时间）。

            此致
            ××劳动人事争议仲裁委员会

            申请人：××
            ××××年××月××日

            附：劳动争议仲裁申请书副本、身份证明、劳动合同、工资流水、解除通知等证据材料。
            """,
            fields: standardFields,
            tags: ["劳动仲裁", "劳动", "仲裁申请书", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-commercial-arbitration",
            name: "商事仲裁申请书",
            category: "仲裁劳动",
            summary: "依据仲裁协议申请商事仲裁的标准格式，包含仲裁请求、合同依据、事实理由及证据。",
            body: """
            仲裁申请书

            申请人：××
            被申请人：××

            仲裁依据：
            双方于××××年××月××日签订的《××合同》第×条约定的仲裁条款（或《××仲裁协议》）。

            仲裁请求：
            1. 请求裁决被申请人支付××款人民币××元及违约金/利息；
            2. 请求裁决被申请人承担本案仲裁费用、保全费及律师费（如合同约定）。

            事实与理由：
            一、合同签订及主要约定；
            二、合同履行情况；
            三、被申请人违约事实及责任；
            四、仲裁请求的计算依据及法律依据。

            此致
            ××仲裁委员会

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["商事仲裁", "仲裁申请书", "合同", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-jurisdiction-objection",
            name: "管辖权异议申请书",
            category: "诉讼文书",
            summary: "民事案件被告在答辩期间提出管辖权异议的标准格式，围绕地域管辖、级别管辖及协议管辖。",
            body: """
            管辖权异议申请书

            申请人（被告）：××
            被申请人（原告）：××

            请求事项：
            请求依法裁定将本案移送××人民法院管辖（或依法驳回被申请人的起诉）。

            事实与理由：
            一、本案案由及诉讼标的额情况；
            二、根据《中华人民共和国民事诉讼法》关于地域管辖/级别管辖/专属管辖/协议管辖的规定，贵院对本案不具有管辖权；
            三、具体连接点事实及证据（被告住所地、合同履行地、侵权行为地、协议管辖条款等）。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["管辖权异议", "管辖", "民事", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-investigation-evidence",
            name: "调查取证申请书",
            category: "诉讼文书",
            summary: "申请人民法院调查收集证据或通知证人出庭作证的标准格式，说明客观原因及证据线索。",
            body: """
            调查取证申请书

            申请人：××
            案号：××

            请求事项：
            1. 请求贵院依法向××（单位/个人）调查收集××证据（如银行流水、工商登记、不动产登记、社保记录等）；
            2. 请求贵院依法通知证人××出庭作证（如申请证人出庭）。

            事实与理由：
            该证据对查明本案××事实具有重要作用。因该证据由有关单位/个人保存，申请人及其诉讼代理人因客观原因不能自行收集（或证人因故不能自行到庭），依据《中华人民共和国民事诉讼法》及相关司法解释的规定，特申请贵院依法调查收集。

            证据线索：
            1. 被调查单位/个人名称、地址及联系方式；
            2. 拟调查的证据名称、期间及具体事项。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["调查取证", "申请调查", "证据", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-postpone-hearing",
            name: "延期开庭申请书",
            category: "诉讼文书",
            summary: "因不可抗力、重要证据未到庭、代理人冲突等正当事由申请延期开庭的标准格式。",
            body: """
            延期开庭申请书

            申请人：××
            案号：××

            请求事项：
            请求贵院依法延期审理本案原定于××××年××月××日××时的开庭。

            事实与理由：
            申请人因××（写明正当理由，如不可抗力、关键证人/证据尚未到庭、代理人因另案开庭冲突、需补充鉴定等），无法按期参加庭审，依据《中华人民共和国民事诉讼法》的相关规定，申请延期开庭。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["延期开庭", "程序申请", "民事", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-withdraw",
            name: "撤诉申请书",
            category: "诉讼文书",
            summary: "原告在判决宣告前申请撤回起诉的标准格式。",
            body: """
            撤诉申请书

            申请人（原告）：××
            被告：××
            案号：××

            请求事项：
            请求贵院准许申请人撤回对被告××的起诉。

            事实与理由：
            申请人与被告××纠纷一案，现因双方已达成和解/申请人拟另行主张权利（写明原因），申请人自愿撤回起诉，并承担本案诉讼费用。依据《中华人民共和国民事诉讼法》的相关规定，特提出撤诉申请。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["撤诉", "程序申请", "民事", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-lawyer-letter",
            name: "律师函",
            category: "律师函件",
            summary: "受委托律师向相对方发送的正式律师函标准格式，包含委托关系、事实、法律意见与要求。",
            body: """
            律师函

            致：××（收件人/单位名称）

            ××律师事务所接受××（委托人）的委托，指派××律师就贵方与委托人之间××事宜，依据《中华人民共和国民法典》等相关法律规定，郑重致函如下：

            一、基本事实
            按时间顺序陈述委托人与贵方之间的合同关系、履行情况及违约/侵权事实。

            二、法律分析
            结合合同约定及法律规定，说明贵方应承担的法律责任及依据。

            三、律师意见及要求
            1. 请贵方于收到本函之日起×日内……；
            2. 如逾期未履行，委托人将依法采取诉讼/仲裁等法律措施，由此产生的全部损失及费用由贵方承担。

            本函不构成对委托人任何权利的放弃或限制。

            ××律师事务所
            ××律师
            联系电话：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["律师函", "催告", "律师函件", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-legal-opinion",
            name: "法律意见书",
            category: "律师函件",
            summary: "就特定法律问题或交易出具法律意见书的标准格式，列明事实基础、法律分析、结论与免责声明。",
            body: """
            法律意见书

            ××律师事务所关于××事项的法律意见书

            致：××（委托人）

            根据委托人的委托，××律师事务所指派××律师就××事项出具本法律意见书。

            一、出具依据与声明
            本所律师依据律师提供的材料及截至本意见书出具之日现行有效的中国法律出具意见；对无法核实的事实或材料，不发表确定性意见。

            二、基础事实
            概述委托人提供的事实、文件及前提假设。

            三、法律分析
            围绕问题逐项分析法律关系、构成要件、权利义务、风险及法律依据（引用具体法律条文）。

            四、法律意见与建议
            明确结论、可行路径、风险提示及操作建议。

            五、其他说明
            本意见书仅供委托人就××事项使用，不得用于其他目的。

            ××律师事务所
            经办律师：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["法律意见书", "非诉", "律师函件", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-bail",
            name: "取保候审申请书",
            category: "刑事辩护",
            summary: "刑事侦查、审查起诉、审判阶段申请取保候审的标准格式，说明法定条件及无社会危险性理由。",
            body: """
            取保候审申请书

            申请人：××（犯罪嫌疑人/被告人姓名、涉嫌罪名、羁押场所）
            辩护人/申请主体：××律师事务所××律师（或法定代理人、近亲属）

            请求事项：
            请求依法对犯罪嫌疑人/被告人××变更强制措施为取保候审。

            事实与理由：
            一、案件基本情况（涉嫌罪名、办案机关、采取强制措施时间）。
            二、符合取保候审法定条件（可能判处管制、拘役或独立适用附加刑；可能判处有期徒刑以上但不致发生社会危险性；患有严重疾病、生活不能自理，怀孕或正在哺乳自己婴儿的妇女等，依据《中华人民共和国刑事诉讼法》第六十七条）。
            三、不具有社会危险性（无前科、认罪悔罪、固定住所与保证人、愿意遵守取保候审规定等）。
            四、保证方式（保证人担保或交纳保证金，写明保证人信息或保证金金额）。

            此致
            ××公安局/××人民检察院/××人民法院

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["取保候审", "刑事", "强制措施", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-defense-opinion",
            name: "刑事辩护意见书",
            category: "刑事辩护",
            summary: "刑事审查起诉/审判阶段提交的辩护意见书标准格式，围绕事实认定、证据合法性、定性及量刑展开。",
            body: """
            辩护意见书

            尊敬的××人民检察院/××人民法院：
            ××律师事务所接受××的委托，指派××律师担任犯罪嫌疑人/被告人××涉嫌××罪一案的辩护人。现发表如下辩护意见：

            一、对指控事实及证据的意见
            依据在案证据逐项分析事实是否清楚、证据是否确实充分，指出证据矛盾、缺口及非法证据排除线索。

            二、关于定罪（罪与非罪、此罪与彼罪）
            围绕犯罪构成要件、主观故意、客观行为、因果关系发表意见。

            三、关于从轻、减轻、免除处罚情节
            自首、坦白、立功、退赃退赔、取得谅解、认罪认罚、初犯偶犯等情节及依据。

            四、关于量刑建议/强制措施意见
            结合量刑情节及同类案件提出具体量刑意见或变更强制措施申请。

            五、辩护结论
            归纳请求人民检察院依法不起诉/人民法院依法作出公正判决。

            辩护人：××律师
            ××律师事务所
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["辩护意见", "刑事", "量刑", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-administrative-complaint",
            name: "行政起诉状",
            category: "行政争议",
            summary: "行政诉讼起诉状标准格式，列明被告、诉讼请求、被诉行政行为及合法性审查理由。",
            body: """
            行政起诉状

            原告：××（姓名/名称、住所、联系方式）
            被告：××（行政机关名称、住所、法定代表人）

            诉讼请求：
            1. 请求依法撤销/确认违法/判令履行××行政行为（写明文号及内容）；
            2. 请求依法判令被告赔偿/采取补救措施（如有）；
            3. 本案诉讼费用由被告承担。

            事实与理由：
            一、被诉行政行为作出及复议/起诉经过（时间、机关、文号、送达时间）；
            二、原告与被诉行政行为具有利害关系及起诉期限说明；
            三、被诉行政行为主要证据不足、适用法律错误、违反法定程序、超越职权/滥用职权或明显不当；
            四、被告应承担行政行为合法性的举证责任。

            此致
            ××人民法院

            具状人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["行政起诉状", "行政", "行政诉讼", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-administrative-review",
            name: "行政复议申请书",
            category: "行政争议",
            summary: "对行政行为不服申请行政复议的标准格式，包含复议请求、事实理由、证据及期限说明。",
            body: """
            行政复议申请书

            申请人：××（姓名/名称、住所、联系方式）
            被申请人：××（行政机关名称、住所、法定代表人）

            复议请求：
            1. 请求依法撤销/变更/确认违法××行政行为（文号：××）；
            2. 请求依法责令被申请人履行××法定职责/赔偿××元（如有）。

            事实与理由：
            一、行政行为作出及送达经过；
            二、申请人与该行政行为具有利害关系，申请复议未超过法定期限；
            三、该行政行为认定事实不清、证据不足、适用法律错误、违反法定程序或明显不当；
            四、具体请求及依据。

            此致
            ××人民政府/××行政复议机关

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["行政复议", "行政", "复议申请", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-counterclaim",
            name: "民事反诉状",
            category: "诉讼文书",
            summary: "本诉被告在法庭辩论结束前针对本诉原告提出独立反请求的标准格式，强调反诉牵连性与请求可执行性。",
            body: """
            民事反诉状

            反诉人（本诉被告）：××（姓名/名称、住所、联系方式）
            被反诉人（本诉原告）：××（姓名/名称、住所、联系方式）

            案号：××
            案由：××纠纷

            反诉请求：
            1. 请求判令被反诉人向反诉人支付××款人民币××元及利息/违约金；
            2. 请求判令被反诉人承担本案本诉及反诉诉讼费用。

            事实与理由：
            一、本诉与反诉的牵连关系（基于同一合同/同一事实或同一法律关系）。
            二、反诉请求所依据的事实经过（按时间顺序写明履行、违约、损失等）。
            三、反诉请求的计算方式与法律依据（写明请求权基础及具体法条）。
            四、证据与事实的对应关系。

            此致
            受理本诉的××人民法院

            反诉人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["反诉状", "反诉", "民事", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-payment-order",
            name: "支付令申请书",
            category: "保全执行",
            summary: "债权债务关系明确、无对待给付义务且支付令可送达时，向基层法院申请支付令的标准格式。",
            body: """
            支付令申请书

            申请人（债权人）：××（姓名/名称、住所、联系方式）
            被申请人（债务人）：××（姓名/名称、住所、联系方式）

            请求事项：
            请求依法向被申请人发出支付令，督促被申请人自收到支付令之日起十五日内向申请人支付××款人民币××元（或交付有价证券××）。

            事实与理由：
            申请人与被申请人之间的债权债务关系明确、合法、已到期且数额确定（写明合同、借条、结算单等基础事实）。被申请人对申请人不存在对待给付义务，支付令能够送达被申请人。依据《中华人民共和国民事诉讼法》关于督促程序的规定，特提出申请。

            此致
            ××基层人民法院

            申请人：××
            ××××年××月××日

            附：债权凭证、送达地址及其他证据材料。
            """,
            fields: standardFields,
            tags: ["支付令", "督促程序", "债权", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-criminal-defense-speech",
            name: "刑事辩护词",
            category: "刑事辩护",
            summary: "刑事法庭辩论阶段发表的辩护词标准格式，围绕事实证据、定性、共同犯罪地位、从宽情节与量刑建议展开。",
            body: """
            辩护词

            审判长、审判员（人民陪审员）：

            ××律师事务所接受××的委托/人民法院指定，指派××律师担任被告人××涉嫌××罪一案的辩护人。庭前辩护人已查阅案卷、会见被告人并参加庭审，现依据事实与法律发表如下辩护意见：

            一、对指控的总体意见
            明确作无罪辩护或罪轻辩护，概括核心观点。

            二、事实与证据方面的意见
            围绕证据合法性、真实性、关联性及证明标准，指出证据链缺口、矛盾及非法证据排除线索。

            三、罪名与定性方面的意见
            围绕犯罪构成要件、主观故意、客观行为、因果关系及此罪与彼罪发表意见。

            四、共同犯罪中的地位与作用
            如被告人系从犯、胁从犯，结合分工、参与程度、获利情况论证其地位作用。

            五、从轻、减轻、免除处罚情节
            逐项列明自首、坦白、立功、认罪认罚、退赃退赔、取得谅解、初犯偶犯、法益修复等情节及证据依据。

            六、量刑建议
            结合法定及酌定量刑情节，提出明确、具体的量刑意见或适用缓刑建议。

            综上，请求人民法院依法查明事实，作出公正裁判。

            辩护人：××律师
            ××律师事务所
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["辩护词", "刑事", "庭审辩论", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-criminal-complaint",
            name: "刑事控告书",
            category: "刑事辩护",
            summary: "被害人或其法定代理人、近亲属向公安机关、人民检察院控告犯罪事实、请求依法立案追究刑事责任的文书。",
            body: """
            刑事控告书

            控告人：××（姓名、性别、出生日期、身份证号、住址、联系电话；单位控告写明名称、住所、法定代表人）
            被控告人：××（姓名、身份信息、住址、联系方式，已知情况下填写）

            控告请求：
            1. 请求依法对被控告人××涉嫌××罪一案立案侦查/受理审查；
            2. 请求依法追究被控告人的刑事责任；
            3. 请求依法追缴违法所得、责令退赔并赔偿控告人损失。

            事实与理由：
            一、控告人与被控告人的关系及案件背景。
            二、被控告人涉嫌犯罪的事实经过（时间、地点、行为、手段、金额、后果，按时间顺序列明）。
            三、涉嫌罪名及法律依据（对应《中华人民共和国刑法》相关条文及构成要件）。
            四、证据线索及证据材料清单（列明证据名称、来源及证明内容）。

            此致
            ××公安局/××人民检察院

            控告人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["刑事控告", "报案", "刑事", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-criminal-incidental-civil",
            name: "刑事附带民事起诉状",
            category: "刑事辩护",
            summary: "被害人因被告人的犯罪行为遭受物质损失，在刑事诉讼过程中提起附带民事诉讼的标准格式。",
            body: """
            刑事附带民事起诉状

            附带民事诉讼原告人：××（姓名/名称、住所、联系方式）
            附带民事诉讼被告人：××（姓名/名称、住所、联系方式）

            刑事案号/阶段：××

            附带民事诉讼请求：
            1. 请求判令被告人赔偿原告人医疗费、误工费、护理费、交通费、住院伙食补助费、残疾赔偿金/死亡赔偿金、丧葬费等物质损失共计人民币××元；
            2. 请求判令被告人赔偿财产损失/精神损害抚慰金（依法可主张的范围内）人民币××元；
            3. 本案诉讼费用由被告人承担。

            事实与理由：
            一、被告人的犯罪行为及造成的损害后果（时间、地点、行为、伤情/财产损失）。
            二、原告人的损失明细及计算依据（逐项列明医疗票据、鉴定意见、收入证明等）。
            三、被告人的犯罪行为与原告人损失之间具有因果关系。
            四、法律依据及证据清单。

            此致
            ××人民法院

            附民原告人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["附带民事", "刑事", "赔偿", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-protection-order",
            name: "人身安全保护令申请书",
            category: "诉讼文书",
            summary: "遭受家庭暴力或面临家庭暴力现实危险的当事人向法院申请人身安全保护令的标准格式。",
            body: """
            人身安全保护令申请书

            申请人：××（姓名、性别、出生日期、身份证号、住址、联系电话）
            被申请人：××（姓名、性别、出生日期、身份证号、住址、联系电话）

            请求事项：
            1. 禁止被申请人实施家庭暴力；
            2. 禁止被申请人骚扰、跟踪、接触申请人及其相关近亲属；
            3. 责令被申请人迁出申请人住所（如有必要）；
            4. 禁止被申请人靠近申请人住所、工作单位、学校等经常出入场所（依法可申请的措施）。

            事实与理由：
            申请人与被申请人系××关系。被申请人于××年××月××日实施××家庭暴力行为（写明殴打、威胁、跟踪、骚扰等具体事实及报警、就医、伤情情况）。申请人面临家庭暴力现实危险，依据《中华人民共和国反家庭暴力法》相关规定，请求人民法院依法签发人身安全保护令。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日

            附：报警记录、伤情照片、病历、告诫书、证人证言等证据。
            """,
            fields: standardFields,
            tags: ["人身安全保护令", "反家暴", "人格权", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-personality-injunction",
            name: "人格权侵害禁令申请书",
            category: "诉讼文书",
            summary: "民事主体的人格权正在或即将受到侵害时，依法向法院申请责令行为人停止有关行为的禁令申请书。",
            body: """
            人格权侵害禁令申请书

            申请人：××（姓名/名称、住所、联系方式）
            被申请人：××（姓名/名称、住所、联系方式）

            请求事项：
            请求依法责令被申请人立即停止××侵害申请人××权（如名誉权、肖像权、隐私权、个人信息权益等）的行为，包括删除相关信息、停止传播、停止使用等。

            事实与理由：
            一、申请人享有的民事权益及人格权基础。
            二、被申请人正在实施或即将实施侵害行为的具体事实（平台、账号、链接、时间、内容、传播范围等）。
            三、不及时制止将使申请人的合法权益受到难以弥补的损害或造成紧迫危险。
            四、申请人愿意依法提供担保（如法院要求）。
            五、依据《中华人民共和国民法典》第九百九十七条等规定提出申请。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日

            附：侵权内容截图、公证/时间戳、通知删除记录、主体信息等证据。
            """,
            fields: standardFields,
            tags: ["人格权禁令", "禁令", "人格权", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-behavior-preservation",
            name: "行为保全申请书",
            category: "保全执行",
            summary: "在诉讼前或诉讼中申请责令对方作出一定行为或禁止其作出一定行为的保全申请书标准格式。",
            body: """
            行为保全申请书

            申请人：××（姓名/名称、住所、联系方式）
            被申请人：××（姓名/名称、住所、联系方式）

            请求事项：
            1. 请求依法责令被申请人立即停止××行为/不得实施××行为（写明具体行为内容、范围与期限）；
            2. 请求依法责令被申请人立即履行××行为（如交付、协助等，依法可采取行为保全的情形）。

            事实与理由：
            一、申请人与被申请人之间的基础法律关系及争议。
            二、被申请人的行为将导致申请人合法权益受到难以弥补的损害或造成其他紧迫危险（写明具体事实）。
            三、请求事项具体、明确、具有可执行性，且不损害社会公共利益。
            四、申请人愿以××方式提供担保。
            五、依据《中华人民共和国民事诉讼法》关于行为保全的规定提出申请。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["行为保全", "保全", "禁令", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-investigation-order",
            name: "律师调查令申请书",
            category: "诉讼文书",
            summary: "诉讼中代理律师因客观原因无法自行调查收集证据，申请法院签发律师调查令的标准格式。",
            body: """
            律师调查令申请书

            申请人：××律师，××律师事务所
            代理案件：××诉××××纠纷一案（案号：××）
            被调查人/单位：××（名称、地址、联系方式）

            请求事项：
            请求人民法院签发律师调查令，准许申请人持令向被调查人调查收集以下证据：
            1. ××（如不动产登记信息、银行账户流水、工商内档、婚姻登记信息等）；
            2. 调查期间：××××年××月××日至××××年××月××日；
            3. 证据形式及提供方式：××。

            事实与理由：
            上述证据系证明本案××事实的关键证据。申请人及当事人因客观原因无法自行收集（写明具体原因），该证据由被调查单位保存。依据相关规定，特申请贵院签发律师调查令，并附授权委托书、律师执业证复印件、所函及案件受理通知书等材料。

            此致
            ××人民法院

            申请人：××律师
            ××律师事务所
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["律师调查令", "调查取证", "律师", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-public-summons",
            name: "公示催告申请书",
            category: "保全执行",
            summary: "可以背书转让的票据、提单等丧失后，丧失票据权利的人向票据支付地法院申请公示催告的标准格式。",
            body: """
            公示催告申请书

            申请人：××（姓名/名称、住所、联系方式）

            请求事项：
            1. 请求依法对遗失/被盗/灭失的××（票据种类、号码、出票日期、到期日、票面金额、出票人、付款人、收款人、背书人等）进行公示催告；
            2. 请求依法宣告上述票据无效。

            事实与理由：
            申请人系上述票据的最后合法持有人。该票据于××××年××月××日因××原因丧失。依据《中华人民共和国民事诉讼法》关于公示催告程序的规定，申请贵院依法向支付人发出停止支付通知并发布公告，催告利害关系人申报权利。

            此致
            ××人民法院

            申请人：××
            ××××年××月××日

            附：票据复印件、背书连续证明、挂失止付通知书、申请人主体资格材料等。
            """,
            fields: standardFields,
            tags: ["公示催告", "票据", "特别程序", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-bankruptcy-claim",
            name: "破产债权申报书",
            category: "保全执行",
            summary: "债权人向管理人申报破产债权的标准格式，列明债权金额、构成、担保及事实依据。",
            body: """
            债权申报书

            申报人（债权人）：××（姓名/名称、住所、联系方式）
            债务人：××公司（破产管理人：××）

            申报债权情况：
            1. 债权总额：人民币××元（其中本金××元，利息××元，违约金××元，其他××元）；
            2. 债权性质：普通债权/有财产担保债权/税款债权/职工债权等；
            3. 债权到期日及是否已到期；
            4. 是否已经诉讼/仲裁/执行及生效法律文书情况。

            事实与理由：
            一、债权形成原因及基础法律关系（合同签订、履行、借款、货款、担保等）。
            二、债权金额计算明细（逐项列明本金、利息计算期间及利率、违约金依据）。
            三、有无财产担保及担保物情况。
            四、依据《中华人民共和国企业破产法》相关规定申报债权，请求管理人依法审查确认。

            此致
            ××公司管理人

            申报人：××
            ××××年××月××日

            附：合同、对账单、转账凭证、催款记录、生效法律文书、主体资格材料等。
            """,
            fields: standardFields,
            tags: ["破产债权申报", "破产", "债权", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-dd-report",
            name: "法律尽职调查报告",
            category: "律师函件",
            summary: "并购、投融资项目法律尽职调查报告标准结构，列明调查范围、方法、目标公司情况及风险与建议。",
            body: """
            法律尽职调查报告

            致：××（委托方）
            项目：××公司股权收购/投资项目
            报告日期：××××年××月××日

            一、引言与声明
            受委托方委托，××律师事务所对目标公司开展法律尽职调查。本报告基于目标公司提供的文件及公开查询资料出具，报告使用范围、前提假设及责任限制见本部分。

            二、调查范围与工作方法
            列明核查文件清单、访谈、工商内档、诉讼执行、知识产权、不动产、劳动人事等核查方式及截止基准日。

            三、目标公司基本情况
            主体资格、股权结构、历史沿革、实际控制人、组织架构、分支机构。

            四、重大法律问题与风险
            按重大性分级列明：股权清晰性、出资实缴、资产权属、重大合同、劳动用工、税务、环保、知识产权、诉讼仲裁执行、行政处罚等，并写明事实、证据及法律依据。

            五、结论与交易建议
            归纳核心风险、交割前提条件、陈述保证与赔偿安排、整改建议及未决事项清单。

            六、附件清单
            文件清单、核查底稿、重要证照及资质。

            ××律师事务所
            经办律师：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["尽职调查", "尽调报告", "非诉", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        ),
        LegalDocumentTemplate(
            id: "doc-public-divorce-agreement",
            name: "离婚协议书",
            category: "合同协议",
            summary: "协议离婚双方就自愿离婚、子女抚养、财产及债务处理达成一致的协议书标准格式。",
            body: """
            离婚协议书

            男方：××（姓名、身份证号、住址、联系电话）
            女方：××（姓名、身份证号、住址、联系电话）

            双方于××××年××月××日在××民政局登记结婚，现因感情破裂且无和好可能，自愿达成如下协议：

            一、自愿离婚
            双方自愿解除婚姻关系，并共同到婚姻登记机关办理离婚登记。

            二、子女抚养、教育及探望
            婚生子女××由××直接抚养，另一方每月支付抚养费人民币××元，支付方式及期限；教育、医疗等大额费用分担；探望时间与方式安排。

            三、夫妻共同财产处理
            房产、车辆、存款、股票、公积金、股权等逐项列明归属、过户与补偿安排；动产及个人物品处理。

            四、夫妻共同债务处理
            列明共同债务范围及偿还责任，约定一方对外债务由该方自行承担并及时告知债权人。

            五、经济帮助与损害赔偿
            如适用，约定一次性经济帮助、家务劳动补偿或损害赔偿。

            六、违约责任与其他
            逾期履行、隐瞒财产等违约责任；协议生效条件及争议解决。

            本协议一式三份，双方各执一份，婚姻登记机关存档一份。

            男方（签名）：××        女方（签名）：××
            ××××年××月××日
            """,
            fields: standardFields,
            tags: ["离婚协议", "婚姻家事", "协议", "公开标准"],
            source: "国内公开常用标准格式",
            builtin: false
        )
    ]
}

// MARK: - 文书起草（模型调用）

enum LegalDocumentDrafter {
    static func draft(
        template: LegalDocumentTemplate,
        review: EvidenceReviewRecord?,
        facts: String,
        extra: String,
        settings: AppSettings,
        skillContext: String = "",
        timeout: TimeInterval = 180
    ) async -> Result<String, Error> {
        let templateIsCriminal = template.category.contains("刑事") || template.tags.contains("刑事") || template.name.contains("取保") || template.name.contains("辩护")
        let templateIsAdmin = template.category.contains("行政") || template.tags.contains("行政")
        let scopeRule: String
        if templateIsCriminal {
            scopeRule = EvidenceCaseType.criminal.scopeRule
        } else if templateIsAdmin {
            scopeRule = EvidenceCaseType.admin.scopeRule
        } else if let review {
            scopeRule = review.caseType.scopeRule
        } else {
            scopeRule = EvidenceCaseType.civil.scopeRule
        }

        let regionCode = LegalRegions.region(code: review?.legalRegionCode ?? settings.effectiveLegalRegion).code
        let region = LegalRegions.region(code: regionCode)
        let legalRule = LegalRegions.promptRule(code: regionCode)
        let skillBlock = skillContext.trimmingCharacters(in: .whitespacesAndNewlines)
        let system = """
        你是一名严谨的法律文书起草助手（服务中国律师办理跨法域案件），正在根据律师提供的案件材料、阅卷分析报告和文书模板起草法律文书。
        \(legalRule)
        \(scopeRule)
        \(skillBlock.isEmpty ? "" : "律师为本次起草选择的技能/专家规范，请严格遵循：\n" + String(skillBlock.prefix(12_000)) + "\n")
        写作要求：
        1. 严格遵循给定模板的标题、结构、段落顺序和文书体例，结合案件材料将模板占位内容替换为具体、可执行的表述；
        2. 只依据提供的材料与模板格式起草，不得编造证据、人物、时间、金额、法条、案号、机关名称、当事人信息或裁判结论；
        3. 无法确认的事实、主体信息、金额、日期或证据必须保留并统一标注【待核实：需核对原始材料】；
        4. 引用法律条文必须准确、现行有效；不确定条文号时写清法律名称并标注【待核实条文号】，不得虚构；
        5. 语言为简体中文，符合中国律师实务文风，直接、具体、克制，避免“综上所述”“值得注意的是”等空洞套话与 AI 腔；
        6. 只输出完整文书正文（规范 Markdown），不要寒暄，不要解释写作过程，不要附加模板本身。
        """

        var templateBody = template.body
        let maxTemplate = 14_000
        if templateBody.count > maxTemplate {
            templateBody = String(templateBody.prefix(maxTemplate)) + "\n…（模板后文较长，按前述结构与体例继续完成）"
        }
        let fieldLines = template.fields.map { "- \($0.label)：\($0.placeholder)" }.joined(separator: "\n")

        var contextParts: [String] = []
        contextParts.append("【适用法域】\(region.flag) \(region.name)（\(region.legalSystem)；语言：\(region.languages)）\n如模板为中国大陆文书体例，请保留结构但按该法域法律术语、程序与主管机关调整，不得把中国法条或中国程序直接套用；无法确认的当地法条/程序标注【待核实：需核对\(region.name)官方法律文本或当地执业律师意见】。")
        contextParts.append("【文书模板】\n名称：\(template.name)\n类别：\(template.category)\n说明：\(template.summary)\n模板格式与结构：\n\(templateBody)")
        if !fieldLines.isEmpty {
            contextParts.append("【模板关键要素】\n\(fieldLines)")
        }

        if let review {
            let evidence = String(review.evidenceContext.prefix(32_000))
            let report = String(review.result.prefix(22_000))
            let factsText = review.facts.isEmpty ? "（未填写额外案情说明）" : String(review.facts.prefix(6_000))
            contextParts.append("""
            【阅卷案件信息】
            适用法域：\(review.legalRegion.name)（\(review.legalRegion.legalSystem)）
            案件类型：\(review.caseTypeTitle)
            已选材料：\(review.materialTitles.joined(separator: " · "))
            律师案情说明：
            \(factsText)

            阅卷分析报告（节选）：
            \(report)

            证据材料摘录（节选）：
            \(evidence.isEmpty ? "（无）" : evidence)
            """)
        } else {
            let factsText = facts.trimmingCharacters(in: .whitespacesAndNewlines)
            contextParts.append("【律师提供的案情与材料】\n\(factsText.isEmpty ? "（未提供，请仅依据模板生成框架并在缺失处标注待核实）" : String(factsText.prefix(60_000)))")
        }

        let requirement = extra.trimmingCharacters(in: .whitespacesAndNewlines)
        contextParts.append("【律师补充要求】\n\(requirement.isEmpty ? "（无额外要求，按模板与案件材料完成）" : requirement)")

        let user = contextParts.joined(separator: "\n\n") + """


        请现在起草一份完整的《\(template.name)》，直接输出可提交/可继续编辑的文书正文。
        """

        let client = LLMClient()
        let seconds = max(10, timeout)
        let outcome: (reply: String?, error: Error?) = await withTaskGroup(of: (String?, Error?).self) { group in
            group.addTask {
                do {
                    let reply = try await client.completeLong(
                        settings: settings,
                        system: system,
                        user: user,
                        temperature: 0.25,
                        maxTokens: 8192,
                        maxRounds: 6,
                        allowReasoningFallback: false
                    )
                    return (reply, nil)
                } catch {
                    return (nil, error)
                }
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return (nil, nil)
            }
            let first = await group.next() ?? (nil, nil)
            group.cancelAll()
            return (first.0, first.1)
        }
        if let error = outcome.error { return .failure(error) }
        guard let reply = outcome.reply else {
            return .failure(NSError(
                domain: "OpenLawyer",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "文书起草超时，请稍后重试"]
            ))
        }
        let cleaned = DocumentTextCleaner.clean(reply).trimmingCharacters(in: .whitespacesAndNewlines)
        let finalText = cleaned.isEmpty ? reply.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
        guard !finalText.isEmpty else {
            return .failure(NSError(
                domain: "OpenLawyer",
                code: -2,
                userInfo: [NSLocalizedDescriptionKey: "模型返回为空，请重试"]
            ))
        }
        return .success(finalText)
    }
}
