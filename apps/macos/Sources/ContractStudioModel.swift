import Foundation
import OpenLawyerCore

struct ContractField: Identifiable, Codable, Hashable {
    var key: String
    var label: String
    var placeholder: String
    var multiline: Bool = false

    var id: String { key }
}

struct ContractSection: Identifiable, Codable, Hashable {
    var heading: String
    var guidance: String

    var id: String { heading }
}

struct ContractTemplate: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var category: String
    var summary: String
    var fields: [ContractField]
    var sections: [ContractSection]
    var checklist: [String]
    var source: String
    var builtin: Bool
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        name: String,
        category: String,
        summary: String,
        fields: [ContractField],
        sections: [ContractSection],
        checklist: [String],
        source: String = "内置标准模板",
        builtin: Bool = false,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.summary = summary
        self.fields = fields
        self.sections = sections
        self.checklist = checklist
        self.source = source
        self.builtin = builtin
        self.createdAt = createdAt
    }
}

enum ContractTemplateLibrary {
    static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/contract-templates.json")
    }

    static func loadCustom() -> [ContractTemplate] {
        guard let data = try? Data(contentsOf: fileURL),
              let templates = try? JSONDecoder().decode([ContractTemplate].self, from: data) else {
            return []
        }
        return templates
    }

    static func saveCustom(_ templates: [ContractTemplate]) {
        let custom = templates.filter { !$0.builtin }
        guard let data = try? JSONEncoder().encode(custom) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: fileURL)
    }

    static func all() -> [ContractTemplate] {
        builtins + loadCustom()
    }

    // MARK: - 内置标准模板

    static let builtins: [ContractTemplate] = [
        ContractTemplate(
            id: "std-labor",
            name: "劳动合同",
            category: "劳动用工",
            summary: "固定期限劳动合同，覆盖试用期、报酬、社保、解除与争议解决。",
            fields: [
                ContractField(key: "employer", label: "用人单位", placeholder: "公司全称、统一社会信用代码、住所"),
                ContractField(key: "employee", label: "劳动者", placeholder: "姓名、身份证号、住所"),
                ContractField(key: "position", label: "岗位与地点", placeholder: "产品经理 · 杭州市西湖区"),
                ContractField(key: "term", label: "合同期限", placeholder: "2026-01-01 至 2029-12-31"),
                ContractField(key: "probation", label: "试用期", placeholder: "六个月，试用期工资 12,000 元"),
                ContractField(key: "salary", label: "劳动报酬", placeholder: "转正后月工资 15,000 元，每月 15 日发放"),
                ContractField(key: "insurance", label: "社保与福利", placeholder: "五险一金、年休假、补充商业保险"),
                ContractField(key: "special", label: "特别约定", placeholder: "竞业限制、保密、培训服务期等", multiline: true)
            ],
            sections: [
                ContractSection(heading: "合同期限", guidance: "明确固定期限/无固定期限/以完成一定工作任务为期限，起止日期与试用期。"),
                ContractSection(heading: "工作内容和工作地点", guidance: "岗位、职责、工作地点，调岗调薪须协商一致并书面化。"),
                ContractSection(heading: "工作时间和休息休假", guidance: "标准工时/综合工时/不定时工时，加班与调休安排。"),
                ContractSection(heading: "劳动报酬", guidance: "工资构成、试用期工资、支付日与支付方式，不得低于当地最低工资。"),
                ContractSection(heading: "社会保险和福利待遇", guidance: "五险一金缴纳义务，法定假期与单位福利。"),
                ContractSection(heading: "劳动保护、劳动条件和职业危害防护", guidance: "劳动安全卫生条件、防护用品、安全培训与职业健康检查。"),
                ContractSection(heading: "保密与竞业限制", guidance: "保密范围、竞业限制人员/期限/地域及经济补偿，遵守劳动合同法第 23、24 条。"),
                ContractSection(heading: "合同的变更、解除和终止", guidance: "协商变更、解除条件、经济补偿、离职手续与证明出具。"),
                ContractSection(heading: "违约责任", guidance: "仅约定法定可约定的违约金情形，避免违法加重劳动者责任。"),
                ContractSection(heading: "争议解决与其他", guidance: "协商、调解、劳动仲裁前置；合同份数、生效条件与附件。")
            ],
            checklist: [
                "试用期长度与合同期限匹配",
                "试用期工资不低于约定工资 80% 且不低于最低工资",
                "社保缴纳条款不得约定由劳动者放弃",
                "竞业限制须有经济补偿且不超过二年",
                "解除与补偿条款符合劳动合同法"
            ],
            source: "内置标准模板",
            builtin: true
        ),
        ContractTemplate(
            id: "std-service-labor",
            name: "劳务合同",
            category: "劳动用工",
            summary: "平等民事主体之间的劳务合作，明确服务内容、报酬与安全责任。",
            fields: [
                ContractField(key: "client", label: "接受劳务方", placeholder: "名称、联系人、住所"),
                ContractField(key: "provider", label: "提供劳务方", placeholder: "姓名/名称、身份证号/统一社会信用代码"),
                ContractField(key: "service", label: "劳务内容", placeholder: "具体工作范围、交付标准、工作地点", multiline: true),
                ContractField(key: "term", label: "劳务期限", placeholder: "2026-01-01 至 2026-12-31"),
                ContractField(key: "fee", label: "劳务报酬", placeholder: "计费方式、单价、总价"),
                ContractField(key: "payment", label: "结算方式", placeholder: "按月/按次结算，发票与付款时间"),
                ContractField(key: "safety", label: "安全与责任", placeholder: "安全培训、意外风险、保险安排"),
                ContractField(key: "special", label: "特别约定", placeholder: "知识产权、保密、解除条件", multiline: true)
            ],
            sections: [
                ContractSection(heading: "劳务内容与工作要求", guidance: "逐项列明工作范围、质量标准、交付时间与验收方式。"),
                ContractSection(heading: "劳务期限与工作地点", guidance: "起止时间、是否可续期、工作地点与出差安排。"),
                ContractSection(heading: "劳务报酬与结算", guidance: "计价方式、结算周期、发票、税费承担与逾期付款责任。"),
                ContractSection(heading: "双方权利义务", guidance: "接受劳务方的配合义务，提供劳务方的勤勉与报告义务。"),
                ContractSection(heading: "安全责任与风险承担", guidance: "安全培训、防护措施、意外伤害处理与保险。"),
                ContractSection(heading: "知识产权与保密", guidance: "成果归属、许可使用、保密范围与期限。"),
                ContractSection(heading: "合同解除与终止", guidance: "协商解除、违约解除、提前通知期与已完成部分结算。"),
                ContractSection(heading: "违约责任", guidance: "逾期付款、质量不合格、擅自转委托等责任对等设置。"),
                ContractSection(heading: "争议解决与其他", guidance: "适用法律、管辖法院、通知送达与合同份数。")
            ],
            checklist: [
                "避免出现考勤、固定工资等劳动关系特征",
                "明确劳务成果的验收标准",
                "约定税费与发票承担",
                "安全责任与保险安排清晰",
                "知识产权归属明确"
            ],
            source: "内置标准模板",
            builtin: true
        ),
        ContractTemplate(
            id: "std-lease",
            name: "房屋租赁合同",
            category: "房产租赁",
            summary: "商业或住宅房屋租赁，覆盖押金、维修、转租与提前解约。",
            fields: [
                ContractField(key: "lessor", label: "出租方", placeholder: "姓名/名称、身份证号/统一社会信用代码"),
                ContractField(key: "lessee", label: "承租方", placeholder: "姓名/名称、身份证号/统一社会信用代码"),
                ContractField(key: "property", label: "房屋信息", placeholder: "地址、面积、产权证号、现状与附属设施", multiline: true),
                ContractField(key: "use", label: "租赁用途", placeholder: "居住 / 办公 / 商业经营"),
                ContractField(key: "term", label: "租赁期限", placeholder: "2026-01-01 至 2028-12-31"),
                ContractField(key: "rent", label: "租金与押金", placeholder: "月租金 8,000 元，押金两个月"),
                ContractField(key: "payment", label: "支付方式", placeholder: "押一付三，每月 5 日前支付"),
                ContractField(key: "special", label: "特别约定", placeholder: "装修、转租、宠物、停车位等", multiline: true)
            ],
            sections: [
                ContractSection(heading: "房屋基本情况", guidance: "坐落、面积、产权证号、装修与附属设施清单。"),
                ContractSection(heading: "租赁用途与期限", guidance: "用途限制、起止日期、免租期与续租。"),
                ContractSection(heading: "租金、押金及支付", guidance: "租金标准、递增方式、押金数额、支付时间与账户。"),
                ContractSection(heading: "房屋交付与返还", guidance: "交付标准、验收清单、返还条件与损坏赔偿。"),
                ContractSection(heading: "维修与养护", guidance: "主体结构维修由出租方负责，日常损耗与人为损坏的区分。"),
                ContractSection(heading: "转租与装修", guidance: "转租须书面同意，装修方案审批与恢复原状。"),
                ContractSection(heading: "合同解除与违约责任", guidance: "提前解约通知期、违约金、欠租解除权与腾退。"),
                ContractSection(heading: "争议解决与其他", guidance: "管辖法院、送达地址、附件清单与合同份数。")
            ],
            checklist: [
                "核验产权与出租权限",
                "押金退还条件与期限明确",
                "维修责任划分清晰",
                "转租与装修须书面同意",
                "提前解约与违约金对等"
            ],
            source: "内置标准模板",
            builtin: true
        ),
        ContractTemplate(
            id: "std-loan",
            name: "借款合同",
            category: "金融借贷",
            summary: "自然人之间或企业与个人之间的借款，明确利率、用途与担保。",
            fields: [
                ContractField(key: "lender", label: "出借人", placeholder: "姓名/名称、身份证号/统一社会信用代码"),
                ContractField(key: "borrower", label: "借款人", placeholder: "姓名/名称、身份证号/统一社会信用代码"),
                ContractField(key: "amount", label: "借款金额", placeholder: "人民币 500,000 元（大写）"),
                ContractField(key: "term", label: "借款期限", placeholder: "2026-01-01 至 2027-12-31"),
                ContractField(key: "rate", label: "利率", placeholder: "年利率 6%，不超过 LPR 四倍"),
                ContractField(key: "purpose", label: "借款用途", placeholder: "经营周转，不得用于违法活动"),
                ContractField(key: "repayment", label: "还款方式", placeholder: "按月付息、到期还本"),
                ContractField(key: "guarantee", label: "担保安排", placeholder: "保证人、抵押物、质押物", multiline: true)
            ],
            sections: [
                ContractSection(heading: "借款金额与用途", guidance: "金额大小写、用途限制与挪用后果。"),
                ContractSection(heading: "借款期限与交付", guidance: "起止日期、放款账户、到账凭证。"),
                ContractSection(heading: "利率与利息", guidance: "计息方式、付息日，利率不得超过司法保护上限。"),
                ContractSection(heading: "还款方式", guidance: "还款顺序、提前还款、逾期处理。"),
                ContractSection(heading: "担保条款", guidance: "保证方式与期间、抵押/质押登记、担保范围。"),
                ContractSection(heading: "违约责任", guidance: "逾期利息、复利限制、加速到期与实现债权费用。"),
                ContractSection(heading: "争议解决与其他", guidance: "管辖法院、送达地址、合同生效与份数。")
            ],
            checklist: [
                "利率不超过一年期 LPR 四倍",
                "金额大小写一致",
                "借款交付凭证可追溯",
                "担保手续完备",
                "用途限制与违约后果明确"
            ],
            source: "内置标准模板",
            builtin: true
        ),
        ContractTemplate(
            id: "std-service",
            name: "服务合同",
            category: "商事服务",
            summary: "咨询、设计、技术服务等，明确范围、交付、验收与知识产权。",
            fields: [
                ContractField(key: "client", label: "委托方", placeholder: "名称、联系人、住所"),
                ContractField(key: "provider", label: "服务方", placeholder: "名称、联系人、住所"),
                ContractField(key: "scope", label: "服务范围", placeholder: "服务内容、边界与不含事项", multiline: true),
                ContractField(key: "deliverables", label: "交付物", placeholder: "报告、方案、代码、验收标准与时间"),
                ContractField(key: "term", label: "服务期限", placeholder: "2026-01-01 至 2026-06-30"),
                ContractField(key: "fee", label: "服务费用", placeholder: "总价、分期节点与发票"),
                ContractField(key: "ip", label: "知识产权", placeholder: "成果归属、许可范围、第三方素材"),
                ContractField(key: "special", label: "特别约定", placeholder: "保密、竞业、分包、终止", multiline: true)
            ],
            sections: [
                ContractSection(heading: "服务内容与范围", guidance: "逐项列明服务事项、服务标准与不包括的事项。"),
                ContractSection(heading: "服务期限与地点", guidance: "起止时间、里程碑、远程或现场。"),
                ContractSection(heading: "交付与验收", guidance: "交付形式、验收标准、验收期限与视为通过。"),
                ContractSection(heading: "服务费用与支付", guidance: "总价、分期、发票、差旅与第三方费用。"),
                ContractSection(heading: "双方权利义务", guidance: "配合义务、指定联系人、变更流程。"),
                ContractSection(heading: "知识产权", guidance: "背景知识产权与成果知识产权归属、许可与使用限制。"),
                ContractSection(heading: "保密条款", guidance: "保密信息范围、例外、期限与违约救济。"),
                ContractSection(heading: "违约责任与解除", guidance: "逾期、质量不合格、擅自分包、任意解除的后果。"),
                ContractSection(heading: "争议解决与其他", guidance: "适用法律、管辖、通知与合同份数。")
            ],
            checklist: [
                "服务范围与不含事项清晰",
                "验收标准可量化",
                "付款节点与交付挂钩",
                "知识产权归属明确",
                "保密与分包限制完备"
            ],
            source: "内置标准模板",
            builtin: true
        ),
        ContractTemplate(
            id: "std-nda",
            name: "保密协议",
            category: "商事服务",
            summary: "合作洽谈或项目合作中的双向保密，覆盖范围、例外与期限。",
            fields: [
                ContractField(key: "discloser", label: "披露方", placeholder: "名称、住所、联系人"),
                ContractField(key: "recipient", label: "接收方", placeholder: "名称、住所、联系人"),
                ContractField(key: "purpose", label: "合作目的", placeholder: "项目尽调、技术合作、投融资洽谈"),
                ContractField(key: "scope", label: "保密信息范围", placeholder: "技术资料、商业计划、客户名单、财务数据", multiline: true),
                ContractField(key: "term", label: "保密期限", placeholder: "合作期间及终止后三年"),
                ContractField(key: "return", label: "资料返还", placeholder: "终止后十日内返还或销毁并书面确认"),
                ContractField(key: "special", label: "特别约定", placeholder: "违约金、竞业限制、披露例外", multiline: true)
            ],
            sections: [
                ContractSection(heading: "保密信息范围", guidance: "列举+兜底，明确口头/书面/电子形式与标注要求。"),
                ContractSection(heading: "保密义务", guidance: "仅用于约定目的，限制接触人员，采取同等保护措施。"),
                ContractSection(heading: "例外情形", guidance: "已公开、合法取得、独立开发、法律强制披露。"),
                ContractSection(heading: "保密期限", guidance: "合作期间及终止后若干年，商业秘密可约定持续有效。"),
                ContractSection(heading: "资料返还与销毁", guidance: "返还期限、销毁方式与书面确认。"),
                ContractSection(heading: "违约责任", guidance: "违约金、损失赔偿、禁令救济与合理费用。"),
                ContractSection(heading: "争议解决与其他", guidance: "管辖法院、通知送达、协议份数与生效。")
            ],
            checklist: [
                "保密信息范围可识别",
                "例外情形完整",
                "保密期限合理",
                "违约责任可执行",
                "资料返还有书面确认"
            ],
            source: "内置标准模板",
            builtin: true
        )
    ]
}

enum ContractRecipeCodec {
    static let startMarker = "【合同配方】"
    static let endMarker = "【配方结束】"

    static func encode(_ template: ContractTemplate) -> String {
        var lines: [String] = []
        lines.append(startMarker)
        lines.append("名称：\(oneLine(template.name))")
        lines.append("分类：\(oneLine(template.category))")
        lines.append("说明：\(oneLine(template.summary))")
        lines.append("字段：")
        for field in template.fields {
            lines.append("- \(oneLine(field.key))|\(oneLine(field.label))|\(oneLine(field.placeholder))|\(field.multiline ? 1 : 0)")
        }
        lines.append("条款：")
        for section in template.sections {
            lines.append("- \(oneLine(section.heading))|\(oneLine(section.guidance))")
        }
        lines.append("清单：")
        for item in template.checklist {
            lines.append("- \(oneLine(item))")
        }
        lines.append(endMarker)
        return lines.joined(separator: "\n")
    }

    struct Payload {
        let template: ContractTemplate
        let instruction: String
    }

    static func decode(from text: String) -> Payload? {
        guard let start = text.range(of: startMarker) else { return nil }
        let end = text.range(of: endMarker, range: start.upperBound..<text.endIndex)
        let recipeBody: String
        var instruction = ""
        if let end {
            recipeBody = String(text[start.upperBound..<end.lowerBound])
            instruction = String(text[end.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            recipeBody = String(text[start.upperBound...])
        }
        let before = String(text[..<start.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        if !before.isEmpty {
            instruction = [before, instruction].filter { !$0.isEmpty }.joined(separator: "\n")
        }

        var name = ""
        var category = "我的范本"
        var summary = "从对话中粘贴的合同配方"
        var fields: [ContractField] = []
        var sections: [ContractSection] = []
        var checklist: [String] = []
        var mode = ""

        for raw in recipeBody.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("名称：") || line.hasPrefix("名称:") {
                name = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("分类：") || line.hasPrefix("分类:") {
                category = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("说明：") || line.hasPrefix("说明:") {
                summary = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("字段") {
                mode = "fields"
            } else if line.hasPrefix("条款") {
                mode = "sections"
            } else if line.hasPrefix("清单") {
                mode = "checklist"
            } else if line.hasPrefix("-") {
                let content = String(line.dropFirst())
                    .trimmingCharacters(in: .whitespaces)
                let parts = content.split(separator: "|", omittingEmptySubsequences: false)
                    .map { String($0).trimmingCharacters(in: .whitespaces) }
                switch mode {
                case "fields":
                    if parts.count >= 2 {
                        fields.append(ContractField(
                            key: parts[0],
                            label: parts[1],
                            placeholder: parts.count > 2 ? parts[2] : "请填写\(parts[1])",
                            multiline: parts.count > 3 && parts[3] == "1"
                        ))
                    }
                case "sections":
                    if parts.count >= 2 {
                        sections.append(ContractSection(heading: parts[0], guidance: parts[1]))
                    } else if let only = parts.first, !only.isEmpty {
                        sections.append(ContractSection(heading: only, guidance: "按配方保留该条款并补齐要素。"))
                    }
                case "checklist":
                    if !content.isEmpty { checklist.append(content) }
                default:
                    break
                }
            }
        }

        guard !name.isEmpty, !sections.isEmpty else { return nil }
        if fields.isEmpty {
            fields = [
                ContractField(key: "partyA", label: "甲方", placeholder: "名称、证件号、住所"),
                ContractField(key: "partyB", label: "乙方", placeholder: "名称、证件号、住所"),
                ContractField(key: "subject", label: "交易内容", placeholder: "标的与范围", multiline: true),
                ContractField(key: "amount", label: "金额与支付", placeholder: "金额、节点、发票"),
                ContractField(key: "special", label: "特别约定", placeholder: "保密、违约、解除", multiline: true)
            ]
        }
        if checklist.isEmpty {
            checklist = ["主体信息完整", "金额与期限一致", "权利义务对等", "争议解决明确"]
        }

        let template = ContractTemplate(
            name: name,
            category: category,
            summary: summary,
            fields: fields,
            sections: sections,
            checklist: checklist,
            source: "从对话粘贴的配方",
            builtin: false
        )
        return Payload(template: template, instruction: instruction)
    }

    private static func oneLine(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "|", with: "／")
            .trimmingCharacters(in: .whitespaces)
    }
}
