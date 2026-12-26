import Foundation
import OpenLawyerCore

struct ContractIssue: Identifiable, Hashable {
    let id = UUID()
    let level: String
    let text: String

    var tintKey: String {
        if level.contains("高") { return "high" }
        if level.contains("中") { return "mid" }
        if level.contains("低") { return "low" }
        return "note"
    }
}

enum ContractDrafter {
    private static let draftingSystem = """
    你是一名中国执业律师，擅长起草规范、可执行的商事与劳动法律文书。
    要求：
    1. 严格按给定模板的条款结构起草，条款编号连续，层级清晰。
    2. 使用规范法律语言，权利义务对等，避免绝对化承诺。
    3. 不得虚构法律条文、司法解释或案例；引用法律时只写法律名称与条号。
    4. 当事人信息、金额、期限等未知内容用【待补充：具体事项】标注，不得编造。
    5. 只输出合同正文纯文本，不要 Markdown 代码块，不要解释。
    """

    static func draft(
        template: ContractTemplate,
        values: [String: String],
        reference: String,
        settings: AppSettings,
        instructions: String = "",
        clientName: String = "",
        clientCompany: String = ""
    ) async throws -> String {
        let fieldText = template.fields.map { field in
            let value = values[field.key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return "- \(field.label)：\(value.isEmpty ? "【待补充】" : value)"
        }.joined(separator: "\n")

        let structure = template.sections.enumerated().map { index, section in
            "第\(chineseNumber(index + 1))条 \(section.heading)\n起草要点：\(section.guidance)"
        }.joined(separator: "\n\n")

        let user = """
        请起草一份《\(template.name)》。

        本次服务客户：\(clientName.isEmpty ? "未指定" : clientName)\(clientCompany.isEmpty ? "" : "（\(clientCompany)）")

        当事人与交易信息：
        \(fieldText)

        合同编号：\(reference.isEmpty ? "【待补充】" : reference)

        必须包含的条款结构：
        \(structure)

        输出格式：
        第一行写合同标题（《\(template.name)》去掉书名号）。
        正文从“合同编号”或“甲方”开始。
        每一条以“第X条 标题”单独成行，条下用 1.1、1.2 编号。
        结尾包含双方签署栏、签署日期、合同份数与生效条款。
        """

        let extra = instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalUser = extra.isEmpty
            ? user
            : user + "\n\n律师补充要求（优先执行，冲突时以本段为准）：\n\(extra)"

        let legalRule = LegalRegions.promptRule(code: settings.effectiveLegalRegion)
        let text = try await LLMClient().complete(
            settings: settings,
            system: draftingSystem + "\n" + legalRule,
            user: "适用法域：\(LegalRegions.region(code: settings.effectiveLegalRegion).name)\n" + finalUser,
            temperature: 0.25
        )
        return DocumentTextCleaner.clean(text)
    }

    static func diagnose(
        draft: String,
        template: ContractTemplate,
        settings: AppSettings
    ) async throws -> [ContractIssue] {
        let checklist = template.checklist.map { "- \($0)" }.joined(separator: "\n")
        let user = """
        请审查下面这份《\(template.name)》，站在保护委托人的角度找出缺失条款、法律风险和表述不清之处。

        审查清单：
        \(checklist)

        输出要求：
        每行一个问题，格式严格为：
        【高】问题描述 → 修改建议
        【中】问题描述 → 修改建议
        【低】问题描述 → 修改建议
        最多 12 行，按风险从高到低排序。最后单独一行输出：
        总体结论：一句话结论

        合同全文：
        \(draft)
        """

        let region = LegalRegions.region(code: settings.effectiveLegalRegion)
        let reply = try await LLMClient().complete(
            settings: settings,
            system: "你是严谨的合同审查律师，只指出有依据的问题，不虚构法律条文。\n" + LegalRegions.promptRule(code: settings.effectiveLegalRegion),
            user: "适用法域：\(region.name)\n" + user,
            temperature: 0.15
        )

        return reply.components(separatedBy: .newlines).compactMap { raw in
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty,
                  !line.hasPrefix("总体结论"),
                  !line.hasPrefix("审查"),
                  !line.hasPrefix("---") else { return nil }
            let cleaned = line
                .replacingOccurrences(of: "【", with: "[")
                .replacingOccurrences(of: "】", with: "]")
            if let range = cleaned.range(of: "]") {
                let level = String(cleaned[cleaned.startIndex..<range.lowerBound])
                    .replacingOccurrences(of: "[", with: "")
                    .trimmingCharacters(in: .whitespaces)
                let text = String(cleaned[range.upperBound...])
                    .trimmingCharacters(in: CharacterSet(charactersIn: " ：:→-"))
                if !text.isEmpty {
                    return ContractIssue(
                        level: level.isEmpty ? "提示" : level,
                        text: DocumentTextCleaner.cleanInline(text)
                    )
                }
            }
            return ContractIssue(level: "提示", text: DocumentTextCleaner.cleanInline(line))
        }
    }

    static func revise(
        draft: String,
        issues: [ContractIssue],
        template: ContractTemplate,
        settings: AppSettings
    ) async throws -> String {
        let issueText = issues.map { "【\($0.level)】\($0.text)" }.joined(separator: "\n")
        let user = """
        请根据审查意见修订下面的《\(template.name)》。

        审查意见：
        \(issueText)

        要求：
        1. 保留原合同整体结构与已有正确内容。
        2. 逐条落实审查意见，补充缺失条款、修改风险表述。
        3. 无法确定的事实继续用【待补充：具体事项】标注。
        4. 只输出修订后的合同正文纯文本，不要解释修订过程。

        原合同：
        \(draft)
        """

        let region = LegalRegions.region(code: settings.effectiveLegalRegion)
        let text = try await LLMClient().complete(
            settings: settings,
            system: draftingSystem + "\n" + LegalRegions.promptRule(code: settings.effectiveLegalRegion),
            user: "适用法域：\(region.name)\n" + user,
            temperature: 0.2
        )
        return DocumentTextCleaner.clean(text)
    }

    private static func chineseNumber(_ value: Int) -> String {
        let digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        if value <= 10 {
            return value == 10 ? "十" : digits[value]
        }
        if value < 20 {
            return "十" + digits[value - 10]
        }
        let tens = value / 10
        let ones = value % 10
        return digits[tens] + "十" + (ones == 0 ? "" : digits[ones])
    }
}

enum ContractTemplateExtractor {
    static func extract(
        from document: KnowledgeDocument,
        settings: AppSettings
    ) async -> ContractTemplate {
        if settings.isModelConfigured,
           let template = try? await extractWithLLM(from: document, settings: settings),
           template.sections.count >= 3 {
            return template
        }
        return heuristic(from: document)
    }

    private static func extractWithLLM(
        from document: KnowledgeDocument,
        settings: AppSettings
    ) async throws -> ContractTemplate {
        let user = """
        请从下面这份律师范本中提炼一个可复用的合同模板。

        输出必须严格使用以下格式，不要输出其他内容：
        模板名称：xxx
        适用场景：xxx
        字段：
        - key|字段标签|填写提示
        - key|字段标签|填写提示
        条款：
        - 条款标题|起草要点
        - 条款标题|起草要点
        检查清单：
        - 检查项
        - 检查项

        字段 key 用英文小写，不要重复；条款保留范本的实质结构，不要照抄具体当事人信息。
        文档标题：\(document.title)
        文档全文：
        \(String(document.body.prefix(6000)))
        """

        let reply = try await LLMClient().complete(
            settings: settings,
            system: "你是法律知识工程师，擅长把律师范本抽象为结构化合同模板。",
            user: user,
            temperature: 0.2
        )

        var name = document.title
        var summary = "从律师上传的范本提炼"
        var fields: [ContractField] = []
        var sections: [ContractSection] = []
        var checklist: [String] = []
        var mode = ""

        for raw in reply.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("模板名称：") || line.hasPrefix("模板名称:") {
                name = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("适用场景：") || line.hasPrefix("适用场景:") {
                summary = String(line.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("字段") {
                mode = "fields"
            } else if line.hasPrefix("条款") {
                mode = "sections"
            } else if line.hasPrefix("检查清单") {
                mode = "checklist"
            } else if line.hasPrefix("-") || line.hasPrefix("•") {
                let content = String(line.drop { $0 == "-" || $0 == "•" || $0 == " " })
                    .trimmingCharacters(in: .whitespaces)
                let parts = content.split(separator: "|").map {
                    String($0).trimmingCharacters(in: .whitespaces)
                }
                switch mode {
                case "fields":
                    if parts.count >= 2 {
                        fields.append(ContractField(
                            key: slug(parts[0]),
                            label: parts[1],
                            placeholder: parts.count > 2 ? parts[2] : "请填写\(parts[1])",
                            multiline: parts.count > 2 && parts[2].count > 20
                        ))
                    }
                case "sections":
                    if parts.count >= 2 {
                        sections.append(ContractSection(heading: parts[0], guidance: parts[1]))
                    } else if let only = parts.first {
                        sections.append(ContractSection(heading: only, guidance: "参照范本保留该条款并补齐要素。"))
                    }
                case "checklist":
                    if !content.isEmpty { checklist.append(content) }
                default:
                    break
                }
            }
        }

        guard !sections.isEmpty else { throw LLMError.empty }
        if fields.isEmpty {
            fields = defaultFields
        }
        if checklist.isEmpty {
            checklist = ["主体信息完整", "金额与期限一致", "权利义务对等", "争议解决条款明确"]
        }
        return ContractTemplate(
            name: name.replacingOccurrences(of: "（范本）", with: ""),
            category: "我的范本",
            summary: summary,
            fields: fields,
            sections: sections,
            checklist: checklist,
            source: "从《\(document.title)》提炼",
            builtin: false
        )
    }

    static func heuristic(from document: KnowledgeDocument) -> ContractTemplate {
        let lines = document.body.components(separatedBy: .newlines)
        var sections: [ContractSection] = []
        for raw in lines {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let isHeading = line.range(
                of: "^(第[一二三四五六七八九十百零〇0-9]+[条章节]|[一二三四五六七八九十]+、)",
                options: .regularExpression
            ) != nil
            if isHeading {
                let heading = line
                    .replacingOccurrences(of: "^第[一二三四五六七八九十百零〇0-9]+条\\s*", with: "", options: .regularExpression)
                    .replacingOccurrences(of: "^[一二三四五六七八九十]+、\\s*", with: "", options: .regularExpression)
                sections.append(ContractSection(
                    heading: heading.isEmpty ? line : heading,
                    guidance: "参照范本中对应条款的结构与表述，结合本案事实补齐要素。"
                ))
            }
        }
        if sections.isEmpty {
            sections = [
                ContractSection(heading: "合同主体", guidance: "写明双方主体信息与签署权限。"),
                ContractSection(heading: "交易内容", guidance: "参照范本明确标的、范围与交付标准。"),
                ContractSection(heading: "价款与支付", guidance: "参照范本约定金额、节点与发票。"),
                ContractSection(heading: "权利义务", guidance: "参照范本分配双方主要权利义务。"),
                ContractSection(heading: "违约责任", guidance: "参照范本设置对等的违约责任。"),
                ContractSection(heading: "争议解决", guidance: "约定适用法律与管辖法院。")
            ]
        }
        var fields = defaultFields.filter { $0.key != "partyA" && $0.key != "partyB" }
        let partyFields = partyFields(in: document.body)
        if !partyFields.isEmpty {
            fields = partyFields + fields
        }
        let placeholders = matches(
            in: document.body,
            pattern: "【[^】]{1,20}】|_{2,}|（[^）]{0,10}(?:待填|填写|具体)[^）]*）"
        )
        for (index, item) in placeholders.prefix(4).enumerated() {
            fields.append(ContractField(
                key: "custom\(index + 1)",
                label: "范本占位 \(index + 1)",
                placeholder: item
            ))
        }
        return ContractTemplate(
            name: document.title.replacingOccurrences(of: "（范本）", with: ""),
            category: "我的范本",
            summary: "按范本条款标题自动提炼，建议再用 AI 补充字段与检查清单。",
            fields: fields,
            sections: sections,
            checklist: ["主体信息完整", "金额与期限一致", "条款编号连续", "签署栏完整"],
            source: "从《\(document.title)》提炼",
            builtin: false
        )
    }

    private static var defaultFields: [ContractField] {
        [
            ContractField(key: "partyA", label: "甲方", placeholder: "名称、证件号、住所、联系人"),
            ContractField(key: "partyB", label: "乙方", placeholder: "名称、证件号、住所、联系人"),
            ContractField(key: "subject", label: "交易内容", placeholder: "标的、范围、交付标准", multiline: true),
            ContractField(key: "amount", label: "金额与支付", placeholder: "总价、付款节点、发票"),
            ContractField(key: "term", label: "期限", placeholder: "起止日期、履行节点"),
            ContractField(key: "special", label: "特别约定", placeholder: "保密、违约、解除等", multiline: true)
        ]
    }

    private static func partyFields(in text: String) -> [ContractField] {
        let pattern = "^(甲方|乙方|丙方|丁方|出租方|承租方|用人单位|劳动者|委托方|服务方|接受劳务方|提供劳务方|出借人|借款人|披露方|接收方)[^：:\\n]{0,12}[：:]"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.anchorsMatchLines]) else {
            return []
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var seen = Set<String>()
        var fields: [ContractField] = []
        for match in regex.matches(in: text, range: range) {
            guard let full = Range(match.range, in: text) else { continue }
            let label = String(text[full])
                .trimmingCharacters(in: CharacterSet(charactersIn: "：:"))
                .trimmingCharacters(in: .whitespaces)
            guard !label.isEmpty, !seen.contains(label) else { continue }
            seen.insert(label)
            fields.append(ContractField(
                key: "party\(fields.count + 1)",
                label: label,
                placeholder: "\(label)的名称、证件号、住所、联系人"
            ))
            if fields.count >= 4 { break }
        }
        return fields
    }

    private static func slug(_ value: String) -> String {
        let ascii = value.lowercased().filter { $0.isLetter || $0.isNumber }
        if !ascii.isEmpty, ascii.allSatisfy({ $0.isASCII }) {
            return ascii
        }
        return "field\(abs(value.hashValue) % 100000)"
    }

    private static func matches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let matchRange = Range(match.range, in: text) else { return nil }
            return String(text[matchRange])
        }
    }
}
