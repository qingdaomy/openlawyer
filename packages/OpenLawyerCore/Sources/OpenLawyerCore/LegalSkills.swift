import Foundation

// MARK: - Models

public struct LegalSkill: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let categoryName: String
    public let summary: String
    public let description: String
    public let body: String
    public let scripts: [String]
    public let references: [String]
    public let hasEvals: Bool
    /// Per-skill attribution for supplemental open-source skills. Nil means the
    /// primary bundled catalog source (Decikingship/legal-agent-skills).
    public let source: LegalSkillSource?

    public var searchText: String {
        [id, name, categoryName, summary, description, body].joined(separator: "\n").lowercased()
    }
}

public struct LegalExpert: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let category: String
    public let categoryName: String
    public let summary: String
    public let description: String
    public let body: String
    public let skillIds: [String]
    public let skillNames: [String]

    public var searchText: String {
        ([id, name, categoryName, summary, description, body] + skillIds + skillNames)
            .joined(separator: "\n").lowercased()
    }
}

public struct LegalSkillSource: Codable, Hashable, Sendable {
    public let name: String
    public let url: String
    public let commit: String
    public let commitDate: String
    public let license: String
    public let copyright: String
}

public struct LegalSkillCatalog: Codable, Sendable {
    public let version: Int
    public let source: LegalSkillSource
    public let skills: [LegalSkill]
    public let experts: [LegalExpert]
}

// MARK: - Library

/// 内置的 Decikingship/legal-agent-skills 技能与专家目录（MIT）。
/// 由 tools/legal-skills/build_catalog.py 生成并作为 SPM 资源随 Core 打包，
/// Mac 与 iOS 都从本地读取，不依赖网络或外部 API。
public enum LegalSkillLibrary {
    public static let catalog: LegalSkillCatalog = loadCatalog()

    public static var skills: [LegalSkill] { catalog.skills }
    public static var experts: [LegalExpert] { catalog.experts }
    public static var source: LegalSkillSource { catalog.source }

    /// 技能/专家详情页来源归属：补充技能使用自身仓库来源，其余回退主目录来源。
    public static func source(for skill: LegalSkill) -> LegalSkillSource {
        skill.source ?? catalog.source
    }

    public static func source(for expert: LegalExpert) -> LegalSkillSource {
        catalog.source
    }

    public static var supplementalSkillCount: Int {
        catalog.skills.filter { $0.source != nil }.count
    }

    public static func skill(id: String) -> LegalSkill? {
        catalog.skills.first { $0.id == id }
    }

    public static func expert(id: String) -> LegalExpert? {
        catalog.experts.first { $0.id == id }
    }

    public static func skills(category: String?) -> [LegalSkill] {
        guard let category, !category.isEmpty else { return catalog.skills }
        return catalog.skills.filter { $0.category == category }
    }

    public static func experts(category: String?) -> [LegalExpert] {
        guard let category, !category.isEmpty else { return catalog.experts }
        return catalog.experts.filter { $0.category == category }
    }

    public static func searchSkills(_ query: String, category: String? = nil) -> [LegalSkill] {
        let pool = skills(category: category)
        let tokens = searchTokens(query)
        guard !tokens.isEmpty else { return pool }
        return pool.filter { skill in
            let haystack = skill.searchText
            return tokens.allSatisfy { haystack.contains($0) }
        }
    }

    public static func searchExperts(_ query: String, category: String? = nil) -> [LegalExpert] {
        let pool = experts(category: category)
        let tokens = searchTokens(query)
        guard !tokens.isEmpty else { return pool }
        return pool.filter { expert in
            let haystack = expert.searchText
            return tokens.allSatisfy { haystack.contains($0) }
        }
    }

    public static func linkedSkills(for expert: LegalExpert) -> [LegalSkill] {
        expert.skillIds.compactMap { skill(id: $0) }
    }

    /// 内置技能运行时护栏：所有技能/专家/自定义技能共用。
    static let skillGuardrail = """
    运行环境说明（仅你内部遵守，严禁在回复中出现“当前环境无法调用脚本/接口”“没有检索接口”这类技术性说明）：
    - 规范中提到的本地脚本、参考文件和第三方检索接口未随 OpenLawyer 对话提供，不要声称已运行脚本或调用接口，不得虚构执行结果、法条或案例。
    - OpenLawyer 内置的裁判文书网检索等系统能力（如系统另行给出 CASE_SEARCH 等调用指令）可以正常使用，按系统指令调用即可；上述限制仅针对原技能自带的本地脚本、参考文件与第三方接口。
    - 直接依据律师提供的文本，按规范中的规则逐条完成当前可完成的分析；规范中的命令行步骤改为按相同规则人工逐项检查。
    - 需要法条原文、裁判文书原文或其他材料而当前对话未提供时，直接列为“待补充材料/待核验”，请律师提供或使用 OpenLawyer 已有检索功能；不要在回复里解释脚本或接口环境限制。
    - 输出必须是可直接交给律师使用的成果：一律不写占位链接（如 [《民法典》](链接)），法条直接写《法律名》第X条，案例写案号并注明是否已核验；不要暴露原技能的内部工具标识、脚本名、批注作者代号（如 OpenLawKit-High）、findings 字段名或本地目录/模板文件路径，改写成中文结构化批注、清单或表格。
    """

    /// 律师自定义技能注入模型的规范（与内置技能共用同一套护栏与调用协议）。
    public static func promptContext(customSkill: CustomSkill) -> String {
        """
        当前启用律师自定义技能「\(customSkill.name)」（\(customSkill.id)）。请严格按下面的自定义技能规范执行。
        \(skillGuardrail)
        - 本技能由律师本人创建，若规范中要求的事实、材料或格式未提供，直接列为“待补充材料/待核验”，不得编造。

        --- 技能规范开始 ---
        \(customSkill.body)
        --- 技能规范结束 ---
        """
    }

    /// 注入模型的技能/专家规范。技能全文用于对话执行；专家附带其所引用技能的名称与摘要。
    public static func promptContext(kind: String, id: String) -> String? {
        let guardrail = skillGuardrail
        if kind == "skill", let skill = skill(id: id) {
            let dependencyNote: String = {
                guard !skill.scripts.isEmpty || !skill.references.isEmpty else { return "" }
                var items: [String] = []
                if !skill.scripts.isEmpty {
                    items.append("脚本 \(skill.scripts.joined(separator: "、"))")
                }
                if !skill.references.isEmpty {
                    items.append("参考文件 \(skill.references.joined(separator: "、"))")
                }
                return "\n        - 本技能原配的\(items.joined(separator: "、")) 未随应用打包：按规范中相同规则人工逐项完成；涉及精确计算时写明公式、代入值与结果并提示复核；涉及生成/批注文件时改为给出可直接复制的内容与逐条修改说明，不得谎称已运行脚本或已生成文件。"
            }()
            let appendix = skillAppendix(for: skill.id)
            return """
            当前启用法律工作技能「\(skill.name)」（\(skill.id)）。请严格按下面的技能规范执行。
            \(guardrail)\(dependencyNote)

            --- 技能规范开始 ---
            \(skill.body)
            --- 技能规范结束 ---
            \(appendix.isEmpty ? "" : "\n\n" + appendix)
            """
        }

        if kind == "expert", let expert = expert(id: id) {
            let linked = linkedSkills(for: expert)
            let skillLines = linked.map { "- \($0.name)（\($0.id)）：\($0.summary)" }.joined(separator: "\n")
            return """
            当前启用专家工作流「\(expert.name)」（\(expert.id)）。请按下面的专家规范组织工作步骤、交付物与质量门禁。
            \(guardrail)

            --- 专家规范开始 ---
            \(expert.body)
            --- 专家规范结束 ---

            专家引用的技能（如需展开某项技能的具体规则，可向律师说明）：
            \(skillLines.isEmpty ? "（无）" : skillLines)
            """
        }
        return nil
    }

    // MARK: - 内置兼容补充（补齐原技能依赖脚本/参考文件的能力）

    private static let deadlineRulesResource: String = loadResourceText(named: "legal-deadline-rules") ?? ""
    private static let deadlineHolidays2025: String = loadResourceText(named: "legal-deadline-holidays-cn-2025") ?? ""
    private static let deadlineHolidays2026: String = loadResourceText(named: "legal-deadline-holidays-cn-2026") ?? ""

    private static func loadResourceText(named name: String) -> String? {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return text
    }

    /// 针对个别依赖脚本/参考文件的技能，补齐应用内可直接使用的规则与交付方式。
    static func skillAppendix(for id: String) -> String {
        switch id {
        case "legal-deadline-extractor":
            return """
            \(NativeLegalTools.marker)
            【OpenLawyer 内置期限规则包与日历（原 references 参考文件已随应用内置）】
            计算要求：先抽取送达/签收事实与原文摘录，必须使用原生计算引擎（LEGAL_TOOL 指令，tool="deadline"）计算期间与顺延，再输出起算日、原届满日、是否顺延及依据。
            若期间末日落在未提供节假日安排的年份（当前仅完整覆盖 2025、2026 年）或地方规则/送达效力存疑，必须标注“暂定/待核验”，不得编造节假日或地方规则。
            规则包（rules.json）：
            \(deadlineRulesResource)
            2025 年节假日日历：
            \(deadlineHolidays2025)
            2026 年节假日日历：
            \(deadlineHolidays2026)
            """
        case "util-legal-calculator":
            return """
            \(NativeLegalTools.marker)
            【OpenLawyer 内置兼容说明】
            原 legal_calc.py 已由 OpenLawyer 原生计算引擎替代：凡涉及经济补偿金/违法解除赔偿金（tool="severance"）、期限（tool="deadline"）、单利/逾期利息（tool="interest"）、人身损害试算（tool="injury_damages"）、财产案件受理费（tool="litigation_fee"），必须先输出 LEGAL_TOOL 指令调用引擎，再严格依据返回结果逐步展示“规则依据 → 公式 → 代入值 → 结果”；当地上年度职工月平均工资、利率标准等未提供时列为【待填】并说明取值来源，不得编造地方数值。
            """
        case "legal-damages-calc":
            return """
            \(NativeLegalTools.marker)
            【OpenLawyer 内置兼容说明】
            原 calc.py 已由 OpenLawyer 原生计算引擎替代：请优先输出 LEGAL_TOOL（tool="injury_damages"）获取确定性试算结果，再按“项目 → 公式 → 代入值 → 金额 → 依据/待核项”呈现；赔偿年限、伤残系数、当地标准等未确认时列为【待填】并提示以定残日/官方口径核定，不得编造地方标准。
            """
        case "contract-comment-review":
            return """
            【OpenLawyer 内置兼容说明】
            本次交付形式为“逐条批注清单”，每条包含：序号、锚点原文、问题类型、风险原因、修订建议、风险等级（高/中/低）；最后单列“需律师确认事项”。原 .docx 批注文件生成脚本未随应用打包，不得声称已生成文件，也不得输出批注作者代号或内部 findings 字段名。
            """
        case "zhihe-case-search":
            return """
            【OpenLawyer 内置兼容说明】
            原智合案例检索脚本未随应用打包：请优先按系统提供的裁判文书网检索指令（CASE_SEARCH）调用 OpenLawyer 内置检索获取真实文书，再基于返回结果成稿；如仍未取得可引用文书，明确说明公开检索结果情况并给出检索方案，严禁凭记忆输出案号、当事人或裁判观点。
            """
        default:
            return ""
        }
    }

    private static func searchTokens(_ query: String) -> [String] {
        query.lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "，" || $0 == "," || $0 == "、" })
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    private static func loadCatalog() -> LegalSkillCatalog {
        let empty = LegalSkillCatalog(
            version: 1,
            source: LegalSkillSource(
                name: "Decikingship/legal-agent-skills",
                url: "https://github.com/Decikingship/legal-agent-skills",
                commit: "",
                commitDate: "",
                license: "MIT",
                copyright: "Copyright (c) 2026 John He (Decikingship)"
            ),
            skills: [],
            experts: []
        )
        guard let url = Bundle.module.url(forResource: "legal-skills-catalog", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(LegalSkillCatalog.self, from: data) else {
            return empty
        }
        return decoded
    }
}

// MARK: - Chat invocation codec

/// 用户消息协议：在对话输入框里携带技能/专家调用指令。
/// 首行格式：`【使用技能】skill:<id>:<name>` 或 `【使用技能】expert:<id>:<name>`，
/// 其余内容为律师的具体需求。
public struct LegalSkillInvocation: Equatable, Sendable {
    public let kind: String
    public let id: String
    public let name: String
    public let task: String

    public init(kind: String, id: String, name: String, task: String) {
        self.kind = kind
        self.id = id
        self.name = name
        self.task = task
    }

    public var kindLabel: String { kind == "expert" ? "专家" : "技能" }

    public var displayText: String {
        let trimmedTask = task.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTask.isEmpty {
            return "用\(kindLabel)「\(name)」处理"
        }
        return "用\(kindLabel)「\(name)」：\(trimmedTask)"
    }

    public var promptText: String {
        let trimmedTask = task.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedTask.isEmpty {
            return "请按「\(name)」的规范处理，并先向我确认开始前需要提供的材料和事实。"
        }
        return trimmedTask
    }
}

public enum LegalSkillCodec {
    public static let marker = "【使用技能】"

    public static func encode(kind: String, id: String, name: String, task: String = "") -> String {
        "\(marker)\(kind):\(id):\(name)\n\(task)"
    }

    public static func decode(_ text: String) -> LegalSkillInvocation? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(marker) else { return nil }
        let rest = trimmed.dropFirst(marker.count)
        let parts = rest.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
        let header = String(parts.first ?? "")
        let fields = header.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        guard fields.count == 3, ["skill", "expert", "custom"].contains(fields[0]) else { return nil }
        let task = parts.count > 1
            ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            : ""
        return LegalSkillInvocation(kind: fields[0], id: fields[1], name: fields[2], task: task)
    }
}
