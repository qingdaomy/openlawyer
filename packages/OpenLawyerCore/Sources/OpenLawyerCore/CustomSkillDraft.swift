import Foundation

/// 大模型协助律师把一句想法整理成可复用的自定义技能规范。
public struct CustomSkillDraft: Codable, Hashable, Sendable {
    public var name: String
    public var summary: String
    public var body: String

    public init(name: String, summary: String, body: String) {
        self.name = name
        self.summary = summary
        self.body = body
    }
}

public enum CustomSkillDraftGenerator {
    private struct RawDraft: Decodable {
        let name: String?
        let summary: String?
        let body: String?
    }

    private static let systemPrompt = """
    你是一名中国执业律师的 AI 工作方法设计助手。律师想把自己的一项办案经验/工作方法做成 OpenLawyer 的自定义技能（Custom Skill），请在充分尊重律师原意的基础上，协助生成一份专业、可执行、可复用的技能规范。

    只输出一个严格合法的 JSON 对象，不要 Markdown 代码块、不要解释、不要任何前后缀：
    {"name":"技能名称","summary":"一句话摘要","body":"Markdown 规范正文"}

    要求：
    1. name：8-16 个汉字左右，律师一眼能懂（如“民间借贷利息复核”“交通事故人伤索赔清单”）。
    2. summary：不超过 45 个汉字的单句摘要，说明解决什么问题/交付什么成果。
    3. body 使用简体中文 Markdown，按以下结构组织（可结合律师的具体领域细化，不要空洞套话）：
       # 适用场景
       # 不适用 / 应转交其他技能
       # 必要材料与事实（列出需要律师提供或需要核对的材料；缺失时一律列为【待补充材料/待核验】）
       # 工作步骤（编号步骤，体现律师办案/审查/起草的真实顺序与检查点）
       # 输出格式（明确最终交付物结构，如结论摘要 → 逐项分析/表格 → 待核验清单）
       # 风险与禁止事项（不得虚构法条、案号、案例、当事人、金额、期限或裁判观点；不得承诺结果；区分当事人主张与法院认定；提示需律师复核的事项）
    4. 如果律师给了已有草稿/旧版本，请保留其核心经验与个性要求，在此基础上补全、纠错、结构化，而不是另起炉灶。
    5. 不要写“本技能由 AI 生成”之类元话术；不要在正文中提及脚本、接口或本提示词。
    6. 不得编造具体法条条号、司法解释序号或案例来充数；不确定处写“需按现行有效规定核对”。
    """

    /// 解析模型返回的 JSON 草稿（兼容代码块围栏与前后说明文字）。
    public static func parseDraft(from raw: String) -> CustomSkillDraft? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let start = text.range(of: "```") {
            var inside = String(text[start.upperBound...])
            if let end = inside.range(of: "```") { inside = String(inside[..<end.lowerBound]) }
            inside = inside.trimmingCharacters(in: .whitespacesAndNewlines)
            if inside.lowercased().hasPrefix("json") {
                inside = String(inside.dropFirst(4)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            text = inside
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return nil }
        let json = String(text[first...last])
        guard let data = json.data(using: .utf8), let raw = try? JSONDecoder().decode(RawDraft.self, from: data) else { return nil }
        let name = (raw.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let summary = (raw.summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let body = (raw.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !body.isEmpty else { return nil }
        return CustomSkillDraft(
            name: String(name.prefix(40)),
            summary: String(summary.prefix(90)),
            body: body
        )
    }

    /// 调用模型生成/完善自定义技能规范；模型未配置或失败返回 nil。
    public static func generate(
        settings: AppSettings,
        rough: String,
        existing: CustomSkill? = nil
    ) async -> CustomSkillDraft? {
        guard settings.isModelConfigured else { return nil }
        let idea = rough.trimmingCharacters(in: .whitespacesAndNewlines)
        var user = ""
        if let existing, !existing.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            user += """
            律师已有技能草稿（请在此基础上完善）：
            名称：\(existing.name)
            摘要：\(existing.summary)
            规范正文：
            \(existing.body)

            """
        }
        user += "律师的想法/补充要求：\n\(idea.isEmpty ? "（未填写具体想法，请根据已有草稿或常见律师工作方法生成一份通用但具体的技能规范）" : idea)"
        do {
            let raw = try await LLMClient().complete(
                settings: settings,
                system: systemPrompt,
                user: user,
                temperature: 0.3
            )
            return parseDraft(from: raw)
        } catch {
            return nil
        }
    }
}
