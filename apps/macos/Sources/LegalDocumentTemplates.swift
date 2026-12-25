import Foundation
import OpenLawyerCore

// MARK: - 文书模板模型

struct LegalDocumentField: Codable, Hashable, Identifiable {
    var key: String
    var label: String
    var placeholder: String = ""

    var id: String { key }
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
        source.contains("公开") || tags.contains("公开标准")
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

    static func all() -> [LegalDocumentTemplate] {
        let custom = loadCustom().filter { item in
            !builtins.contains { $0.id == item.id }
        }
        return builtins + custom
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

    static func categories(in templates: [LegalDocumentTemplate]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for template in templates where seen.insert(template.category).inserted {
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

        let skillBlock = skillContext.trimmingCharacters(in: .whitespacesAndNewlines)
        let system = """
        你是一名严谨的中国执业律师，正在根据律师提供的案件材料、阅卷分析报告和文书模板起草法律文书。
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
                    let reply = try await client.complete(
                        settings: settings,
                        system: system,
                        user: user,
                        temperature: 0.25,
                        maxTokens: 8192,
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
