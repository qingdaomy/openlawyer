import Foundation

// MARK: - 案由要件 Checklist 覆盖率审计

public struct ChecklistElementCoverage: Codable, Hashable, Identifiable, Sendable {
    public var id: String { element }
    public var element: String
    public var covered: Bool
    public var matchedKeywords: [String]
    public var coordinates: [String]

    public init(element: String, covered: Bool, matchedKeywords: [String], coordinates: [String]) {
        self.element = element
        self.covered = covered
        self.matchedKeywords = matchedKeywords
        self.coordinates = coordinates
    }
}

public struct ChecklistCoverageReport: Codable, Hashable, Sendable {
    public var caseTypeRaw: String
    public var causeName: String
    public var elements: [ChecklistElementCoverage]
    public var coverageRate: Double
    public var uncoveredElements: [String]
    public var summary: String

    public init(caseTypeRaw: String, causeName: String, elements: [ChecklistElementCoverage], coverageRate: Double, uncoveredElements: [String], summary: String) {
        self.caseTypeRaw = caseTypeRaw
        self.causeName = causeName
        self.elements = elements
        self.coverageRate = coverageRate
        self.uncoveredElements = uncoveredElements
        self.summary = summary
    }

    public var coveragePercent: Int { Int((min(1, max(0, coverageRate)) * 100).rounded()) }
}

public enum EvidenceChecklistAuditor {
    public struct Template: Sendable {
        public let name: String
        public let triggers: [String]
        public let elements: [(String, [String])]
    }

    public static let templates: [Template] = [
        Template(name: "民间借贷纠纷", triggers: ["借款", "借贷", "欠款", "借条", "利息", "本金", "还款"], elements: [
            ("借贷合意（借条/合同/聊天确认）", ["借条", "借款合同", "借贷合意", "借款", "协议"]),
            ("款项交付（转账/现金/流水）", ["转账", "交付", "流水", "汇款", "现金", "收款"]),
            ("借款金额、利率、期限", ["金额", "利率", "利息", "期限", "年利率", "月利率"]),
            ("还款/欠款余额核对", ["还款", "偿还", "余额", "欠款", "已还"]),
            ("催告/逾期事实", ["催告", "催款", "逾期", "微信", "短信", "催收"]),
            ("担保/夫妻共同债务（如主张）", ["担保", "保证", "抵押", "质押", "夫妻", "共同债务"]),
            ("诉讼时效/时效中断", ["时效", "中断", "催告", "还款承诺"]),
            ("资金来源与用途/支付能力", ["资金来源", "用途", "账户", "收入", "经营"])
        ]),
        Template(name: "买卖合同纠纷", triggers: ["买卖", "货款", "交货", "供货", "采购", "订单", "验收"], elements: [
            ("合同成立与生效", ["合同", "订单", "协议", "成立", "生效", "要约"]),
            ("标的物、数量、价格约定", ["标的", "数量", "单价", "价格", "总价", "规格"]),
            ("交付/验收事实", ["交付", "交货", "送货", "签收", "验收", "物流"]),
            ("付款与欠款金额", ["付款", "货款", "欠款", "尾款", "对账", "发票"]),
            ("质量异议/瑕疵", ["质量", "瑕疵", "不合格", "异议", "检测", "退货"]),
            ("违约责任与损失", ["违约", "违约金", "损失", "逾期付款", "解除"]),
            ("争议解决与管辖", ["管辖", "仲裁", "法院", "争议解决"]),
            ("诉讼时效", ["时效", "催款", "对账单", "还款计划"])
        ]),
        Template(name: "劳动争议", triggers: ["劳动", "辞职", "辞退", "工资", "加班", "社保", "仲裁", "工伤", "经济补偿"], elements: [
            ("劳动关系成立（合同/考勤/工资）", ["劳动合同", "劳动关系", "考勤", "工牌", "工资", "社保"]),
            ("工资标准与欠付工资", ["工资", "工资条", "银行流水", "欠薪", "标准"]),
            ("加班事实与加班费", ["加班", "考勤", "加班费", "排班", "打卡"]),
            ("解除/终止劳动关系", ["解除", "辞退", "辞职", "终止", "通知", "离职"]),
            ("经济补偿/赔偿金", ["经济补偿", "赔偿金", "2N", "N+1", "补偿"]),
            ("社保/公积金/工伤", ["社保", "公积金", "工伤", "医疗期", "生育"]),
            ("仲裁时效与程序", ["仲裁", "时效", "申请", "受理"]),
            ("规章制度的合法性与告知", ["规章制度", "员工手册", "公示", "告知", "签收"])
        ]),
        Template(name: "婚姻家庭继承纠纷", triggers: ["离婚", "抚养", "财产分割", "婚姻", "继承", "遗嘱", "彩礼"], elements: [
            ("婚姻关系/亲属关系", ["结婚证", "婚姻", "户口", "出生证明", "结婚"]),
            ("夫妻共同财产范围", ["房产", "存款", "车辆", "共同财产", "账户", "股权"]),
            ("共同债务/个人债务", ["债务", "借款", "共同债务", "个人债务"]),
            ("子女抚养与抚养费", ["抚养", "抚养费", "子女", "教育", "医疗"]),
            ("感情破裂/过错事实", ["感情破裂", "分居", "出轨", "家暴", "过错"]),
            ("继承/遗嘱效力", ["遗嘱", "继承", "遗产", "公证", "法定继承"]),
            ("财产分割/补偿", ["分割", "补偿", "折价", "房屋"]),
            ("彩礼/赠与性质", ["彩礼", "赠与", "返还", "婚约"])
        ]),
        Template(name: "侵权责任纠纷", triggers: ["侵权", "受伤", "损害", "赔偿", "事故", "医疗费", "伤残"], elements: [
            ("侵权行为/加害行为", ["侵权", "行为", "事故", "过错", "侵害"]),
            ("损害后果（医疗/伤残/财产）", ["医疗费", "伤残", "误工", "损失", "鉴定", "护理"]),
            ("因果关系", ["因果", "导致", "造成", "关联"]),
            ("过错/责任主体", ["过错", "责任", "主体", "管理", "安全义务"]),
            ("赔偿项目与金额依据", ["医疗费", "误工费", "护理费", "残疾赔偿金", "精神损害"]),
            ("免责/减责事由", ["免责", "减责", "受害人过错", "自甘风险", "不可抗力"]),
            ("鉴定/事故认定", ["鉴定", "事故认定书", "责任认定", "检测"]),
            ("保险/垫付情况", ["保险", "交强险", "垫付", "理赔"])
        ]),
        Template(name: "建设工程施工合同纠纷", triggers: ["建设工程", "施工", "工程款", "工期", "竣工", "承包", "分包"], elements: [
            ("施工合同效力与主体", ["施工合同", "承包人", "发包人", "资质", "分包"]),
            ("工程价款与结算", ["工程款", "结算", "审计", "造价", "进度款", "签证"]),
            ("工期与延误", ["工期", "开工", "竣工", "延误", "顺延"]),
            ("工程质量与验收", ["质量", "验收", "竣工验收", "合格", "保修"]),
            ("签证/变更/索赔", ["签证", "变更", "索赔", "设计变更", "联系单"]),
            ("工程款优先受偿权", ["优先受偿", "优先权", "折价", "拍卖"]),
            ("实际施工人/转包分包", ["实际施工人", "转包", "违法分包", "挂靠"]),
            ("质保金/欠付范围", ["质保金", "保证金", "欠付", "付款节点"])
        ]),
        Template(name: "公司股权纠纷", triggers: ["股东", "股权", "公司", "出资", "决议", "回购", "对赌", "知情权"], elements: [
            ("股东资格/出资", ["股东", "出资", "实缴", "认缴", "股权"]),
            ("公司章程/股东协议", ["章程", "股东协议", "约定", "优先权"]),
            ("股权转让/决议", ["股权转让", "股东会", "决议", "工商变更"]),
            ("对赌/回购/业绩补偿", ["对赌", "回购", "业绩补偿", "估值"]),
            ("损害公司/股东利益", ["挪用", "关联交易", "损害", "赔偿"]),
            ("知情权/分红", ["知情权", "查阅", "分红", "利润分配"]),
            ("公司解散/清算", ["解散", "清算", "僵局", "注销"]),
            ("变更登记/公示", ["登记", "备案", "公示", "股东名册"])
        ]),
        Template(name: "行政诉讼", triggers: ["行政", "处罚", "许可", "复议", "征收", "强制", "决定书"], elements: [
            ("行政行为存在及内容", ["决定书", "处罚", "许可", "行政行为", "通知"]),
            ("原告主体资格/利害关系", ["原告", "利害关系", "相对人", "利害"]),
            ("起诉期限/复议前置", ["起诉期限", "复议", "期限", "送达"]),
            ("被告主体与职权依据", ["被告", "职权", "法定职责", "权限"]),
            ("事实认定与证据", ["事实", "证据", "调查", "认定"]),
            ("法定程序", ["程序", "告知", "听证", "送达", "陈述申辩"]),
            ("法律适用", ["法律适用", "依据", "条文", "规定"]),
            ("裁量/赔偿/撤销请求", ["裁量", "明显不当", "赔偿", "撤销", "确认违法"])
        ]),
        Template(name: "刑事案件要件", triggers: ["刑事", "公诉", "辩护", "被告人", "犯罪嫌疑人", "罪名"], elements: [
            ("犯罪构成/罪名", ["罪名", "犯罪构成", "定罪", "构成要件"]),
            ("主体身份/责任能力", ["主体", "身份", "责任能力", "年龄"]),
            ("主观故意/过失", ["故意", "过失", "明知", "目的"]),
            ("客观行为/结果", ["行为", "结果", "实施", "手段"]),
            ("证据合法性与证明标准", ["证据", "合法性", "非法证据", "证明标准", "确实充分"]),
            ("量刑情节/从轻减轻", ["自首", "坦白", "立功", "退赔", "谅解", "从轻"]),
            ("程序节点合法性", ["立案", "拘留", "逮捕", "侦查", "起诉", "程序"]),
            ("涉案财物/电子数据", ["扣押", "查封", "冻结", "电子数据", "追缴"])
        ])
    ]

    public static func detectTemplate(caseTypeRaw: String, facts: String, report: String) -> Template {
        if caseTypeRaw.lowercased() == "criminal" || caseTypeRaw.contains("刑事") {
            return templates.last!
        }
        if caseTypeRaw.lowercased() == "admin" || caseTypeRaw.contains("行政") {
            return templates.first(where: { $0.name == "行政诉讼" }) ?? templates.last!
        }
        let hay = facts + "\n" + report
        let scored = templates.filter { $0.name != "刑事案件要件" && $0.name != "行政诉讼" }.map { template -> (Template, Int) in
            let score = template.triggers.reduce(0) { $0 + (hay.contains($1) ? 1 : 0) }
            return (template, score)
        }
        if let best = scored.max(by: { $0.1 < $1.1 }), best.1 > 0 { return best.0 }
        return templates[0]
    }

    public static func audit(
        caseTypeRaw: String,
        facts: String,
        report: String,
        chunks: [EvidenceLedgerChunk],
        l1Summaries: [L1DisputeSummary] = [],
        units: [L2DistilledUnit] = []
    ) -> ChecklistCoverageReport {
        let template = detectTemplate(caseTypeRaw: caseTypeRaw, facts: facts, report: report)
        let searchable = ([report, facts, l1Summaries.map(\.summary).joined(separator: "\n"), units.map(\.distilledText).joined(separator: "\n")].joined(separator: "\n")).lowercased()
        var elements: [ChecklistElementCoverage] = []
        for (name, keywords) in template.elements {
            let matched = keywords.filter { searchable.contains($0.lowercased()) }
            let covered = !matched.isEmpty
            var coordinates: [String] = []
            if covered {
                for chunk in chunks where matched.contains(where: { chunk.text.lowercased().contains($0.lowercased()) }) {
                    coordinates.append(chunk.locationLabel)
                    if coordinates.count >= 3 { break }
                }
            }
            elements.append(ChecklistElementCoverage(element: name, covered: covered, matchedKeywords: matched, coordinates: coordinates))
        }
        let coveredCount = elements.filter(\.covered).count
        let rate = elements.isEmpty ? 1 : Double(coveredCount) / Double(elements.count)
        let uncovered = elements.filter { !$0.covered }.map(\.element)
        let summary = "案由要件 Checklist：\(template.name) \(coveredCount)/\(elements.count) 项覆盖（\(Int((rate * 100).rounded()))%）" + (uncovered.isEmpty ? "，无未覆盖要件" : "；未覆盖：\(uncovered.joined(separator: "、"))")
        return ChecklistCoverageReport(caseTypeRaw: caseTypeRaw, causeName: template.name, elements: elements, coverageRate: rate, uncoveredElements: uncovered, summary: summary)
    }
}
