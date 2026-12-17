import Foundation

public final class Orchestrator {
    private let store: Store
    private let llm = LLMClient()

    public init(store: Store) {
        self.store = store
    }

    // MARK: - Routing

    public func assistant(for text: String) -> Assistant {
        let all = (try? store.assistants()) ?? []
        func find(_ key: String) -> Assistant? { all.first { $0.roleKey == key } }
        func fallback() -> Assistant {
            find("chief") ?? Assistant(id: "chief", roleKey: "chief", name: "小律",
                                       symbol: "sparkles", tagline: "接指令 · 分派 · 汇总")
        }

        if contains(text, ["选题", "文案", "视频", "抖音", "小红书", "视频号", "快手", "多平台", "发布", "评论", "内容", "成片", "热点", "讲", "降薪", "调岗", "短视频"]) {
            return find("content") ?? fallback()
        }
        if contains(text, ["资讯", "新闻", "案例", "新规", "法规", "行业", "判决"]) {
            return find("intel") ?? fallback()
        }
        if contains(text, ["客户", "联系人", "名片", "跟进", "线索", "交付", "扫码", "方案", "演示", "报价"]) {
            return find("client") ?? fallback()
        }
        if contains(text, ["文书", "合同", "律师函", "意见书", "答辩", "起草", "审查", "范本", "配方", "法条", "条款", "法律依据", "司法解释"]) {
            return find("document") ?? fallback()
        }
        if contains(text, ["日程", "预约", "日历", "期限", "开庭", "面谈", "开会", "安排时间"]) {
            return find("schedule") ?? fallback()
        }
        return fallback()
    }

    private func contains(_ text: String, _ keywords: [String]) -> Bool {
        keywords.contains { text.contains($0) }
    }

    // MARK: - Chat

    public func respond(
        to text: String,
        history: [ChatMessage] = [],
        imageBase64: String? = nil,
        mimeType: String = "image/jpeg",
        preferredAssistantId: String? = nil,
        skillContext: String? = nil
    ) async -> (Assistant, String) {
        let fallback = assistant(for: text)
        let settings = (try? store.loadSettings()) ?? .default
        let skillBlock: String = {
            guard let skillContext, !skillContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
            return "\n\n" + skillContext
        }()
        guard settings.isModelConfigured else {
            return (fallback, modelError(nil))
        }

        if let recipe = parseContractRecipe(text) {
            let document = (try? store.assistants())?.first { $0.roleKey == "document" }
                ?? Assistant(id: "document", roleKey: "document", name: "小文",
                             symbol: "doc.text.fill", tagline: "风格 · 配方 · 出稿 · 校验")
            do {
                let reply = try await llm.complete(
                    settings: settings,
                    system: """
                    你是一名中国执业律师，擅长按律师自己的合同配方起草规范、可执行的合同。
                    必须严格保留配方中的条款结构；未知信息用【待补充：具体事项】标注，不得编造；
                    不得虚构法律条文；只输出合同正文纯文本，不要 Markdown 标记。
                    """,
                    user: """
                    合同配方：
                    \(recipe.structure)

                    审查清单：
                    \(recipe.checklist.isEmpty ? "（无）" : recipe.checklist)

                    律师补充要求（优先执行）：
                    \(recipe.instruction.isEmpty ? "（无，按配方原样起草）" : recipe.instruction)
                    """,
                    temperature: 0.25
                )
                return (document, finalizeReply(reply, for: document, lawyerName: settings.lawyerName))
            } catch {
                return (document, modelError(error.localizedDescription))
            }
        }

        let context = history.suffix(12).map {
            "\($0.role == "user" ? "律师" : "助理"): \($0.text)"
        }.joined(separator: "\n")

        let webContext = await webSearchContext(for: text)
        let user = """
        最近对话：
        \(context.isEmpty ? "（无）" : context)

        \(webContext.isEmpty ? "" : "联网搜索结果：\n\(webContext)\n")

        律师最新指令：\(text)
        """

        if let preferredAssistantId,
           let preferred = (try? store.assistants())?.first(where: { $0.id == preferredAssistantId || $0.roleKey == preferredAssistantId }) {
            do {
                let reply = try await llm.complete(
                    settings: settings,
                    system: systemPrompt(for: preferred) + skillBlock,
                    user: user,
                    imageBase64: imageBase64,
                    mimeType: mimeType,
                    temperature: 0.4
                )
                return (preferred, finalizeReply(reply, for: preferred, lawyerName: settings.lawyerName))
            } catch {
                return (preferred, modelError(error.localizedDescription))
            }
        }

        do {
            let raw = try await llm.complete(
                settings: settings,
                system: routerPrompt(settings) + skillBlock,
                user: user,
                imageBase64: imageBase64,
                mimeType: mimeType,
                temperature: 0.4
            )
            let parsed = parseRoute(raw, fallback: fallback)
            let all = (try? store.assistants()) ?? []
            let assistant = all.first { $0.roleKey == parsed.roleKey } ?? fallback
            return (assistant, finalizeReply(parsed.reply, for: assistant, lawyerName: settings.lawyerName))
        } catch {
            return (fallback, modelError(error.localizedDescription))
        }
    }

    private struct ContractRecipe {
        let structure: String
        let checklist: String
        let instruction: String
    }

    private func parseContractRecipe(_ text: String) -> ContractRecipe? {
        let startMarker = "【合同配方】"
        let endMarker = "【配方结束】"
        guard let start = text.range(of: startMarker) else { return nil }
        let end = text.range(of: endMarker, range: start.upperBound..<text.endIndex)
        let body: String
        var instruction = ""
        if let end {
            body = String(text[start.upperBound..<end.lowerBound])
            instruction = String(text[end.upperBound...])
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            body = String(text[start.upperBound...])
        }
        let before = String(text[..<start.lowerBound])
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !before.isEmpty {
            instruction = [before, instruction].filter { !$0.isEmpty }.joined(separator: "\n")
        }

        var name = ""
        var structureLines: [String] = []
        var checklistLines: [String] = []
        var mode = ""
        for raw in body.components(separatedBy: .newlines) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            if line.hasPrefix("名称：") || line.hasPrefix("名称:") {
                name = String(line.dropFirst(3)).trimmingCharacters(in: .whitespaces)
            } else if line.hasPrefix("条款") {
                mode = "sections"
            } else if line.hasPrefix("清单") {
                mode = "checklist"
            } else if line.hasPrefix("字段") {
                mode = "fields"
            } else if line.hasPrefix("-") {
                let content = String(line.dropFirst())
                    .trimmingCharacters(in: .whitespaces)
                if mode == "sections" {
                    structureLines.append(content.replacingOccurrences(of: "|", with: "："))
                } else if mode == "checklist" {
                    checklistLines.append(content)
                }
            }
        }
        guard !name.isEmpty, !structureLines.isEmpty else { return nil }
        let structure = "《\(name)》\n" + structureLines
            .enumerated()
            .map { "第\($0.offset + 1)条 \($0.element)" }
            .joined(separator: "\n")
        return ContractRecipe(
            structure: structure,
            checklist: checklistLines.joined(separator: "\n"),
            instruction: instruction
        )
    }

    private func webSearchContext(for text: String) async -> String {
        let keywords = ["最新", "最近", "今天", "新闻", "案件", "案子", "判决", "刚发生", "新规", "美国", "华人厨师"]
        guard keywords.contains(where: { text.contains($0) }) else { return "" }
        let results = await WebSearch.search(webSearchQuery(for: text), limit: 5)
        guard !results.isEmpty else { return "" }
        return results.enumerated().map { index, item in
            "\(index + 1). \(item.title)\n   \(item.snippet)\n   来源：\(item.url)"
        }.joined(separator: "\n")
    }

    private func webSearchQuery(for text: String) -> String {
        let patterns = [
            "(?:厨师|男子|女子|华人|华裔|留学生|司机|医生|教师|工程师|老板|员工|老人|少年|女孩|男孩)([一-龥]{2,4}?)(?:的)?案(?:件|子)?",
            ".*([一-龥]{2,3})的案(?:件|子)?",
            "([一-龥]{2,4})(?:遇害|被杀|身亡)"
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               let match = regex.firstMatch(
                in: text,
                range: NSRange(text.startIndex..<text.endIndex, in: text)
               ),
               let range = Range(match.range(at: 1), in: text) {
                let name = String(text[range])
                if !["这个", "那个", "该", "美国", "华人", "厨师"].contains(name) {
                    return "\"\(name)\""
                }
            }
        }
        let stopWords = [
            "以小媒身份", "小媒", "从律师专业角度", "律师专业角度", "写一条", "写一个",
            "短视频", "口播文案", "口播", "文案", "不要过程说明", "不要多个版本",
            "直接给成稿", "最近", "最新", "基于", "介绍", "帮我", "请"
        ]
        var query = text
        for word in stopWords {
            query = query.replacingOccurrences(of: word, with: " ")
        }
        query = query.replacingOccurrences(
            of: "\\s+",
            with: " ",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
        return String(query.prefix(80))
    }

    private func routerPrompt(_ settings: AppSettings) -> String {
        return """
        你是 OpenLawyer 的总控路由器，服务对象是一名中国执业律师。

        先判断律师最新指令属于哪位助理，第一行必须只输出：
        ROLE:<key>
        key 只能是 chief / content / client / document / schedule / intel。

        第二行开始，以该助理身份用简体中文回复。规则：
        - 选题、文案、视频、成片、发布、评论、抖音、视频号、小红书、快手、多平台 → content
        - 客户、名片、线索、跟进、交付、回访、客户方案、报价、演示 → client
        - 文书、合同、律师函、意见书、起草、审查、范本、配方、法条、法律依据 → document
        - 日程、预约、开庭、面谈、期限、开会 → schedule
        - 新闻、新规、案例、热点、行业 → intel
        - 其他 → chief

        输出风格：
        - 不要以律师姓名或“王律师”等称呼开头，直接说事。
        - 不要写“标题已锁定”“这个标题已锁定”“文案已锁定”等流程状态词。
        - 标题就是标题本身，只写标题文字，不加称呼、状态、说明或引号外的废话。
        - 当律师说“用推荐标题”“用第 1 个标题”时，只确认/使用该标题，不要生成新标题或新流程话术。

        必须结合“最近对话”理解“第 1 个”“继续”“确认”“这个”等指代。
        当律师说“今天做什么”“安排一下”“推进一下”时，由 chief 给出 3-5 步当天计划，
        每一步标明承接的助理（小媒/小客/小文/小程/小讯），但只执行第一步并等待确认。

        内容助理制作视频必须分阶段：确认选题 → 确认文案 → 生成成片 → 审片 →
        多平台发布计划 → 发布 → 数据与评论维护。每一步只做当前一步并等待律师确认，
        不得跳步，不得在未确认的情况下发布。
        律师要文案时直接给可拍成稿，不要解释流程、不要列多个版本、不要堆免责声明。
        如果有联网搜索结果，先给三条已核实事实，再写口播；事实不确定用【待核实】。
        禁止写“先说明一句”“搜索结果与您的执业方向无关”“不具备参考价值”“供您参考”
        “需要您确认”这类元话语。搜索不相关就静默忽略，不要向律师解释搜索质量。
        律师自己会判断能力边界和执业风险，不要提醒律师把关、核对或注意合规。
        文案要放开写：前 3 秒必须有钩子，可以有冲突、反常识、故事和情绪，但事实必须能核实，
        不编造案件细节，不承诺办案结果。最后给 3 个发布标题：一个推荐标题 + 两个备选，
        每个不超过 20 字，标题要具体、有张力，不做虚假标题党。

        客户助理做客户方案时：先理解客户业务与需求，再输出服务目标、服务内容、
        交付物、响应机制、报价与下一步，不得承诺办案结果。

        文书助理查法条时：先给出命中法条与现行有效性提示，再说明适用条件；
        引用前提示律师核对现行有效版本。合同任务必须绑定具体客户。

        如果律师只发了一张图片、指令模糊，或缺少“做什么、给谁、交付什么”等关键信息：
        先检查“最近对话”里是否有匹配的待确认事项。
        - 有匹配：只问一句确认，例如“您是指刚才的第 1 条选题吗？”
        - 没有匹配：用一两句话简短询问，例如“我没太清楚，能再具体说一下需求吗？”
        不要长篇列举，不要一次问三个问题，不要猜测，不要直接执行，不要编造客户或案件。
        除非法条分析或律师明确要求详细，否则回复保持简短。
        """
    }

    private func parseRoute(_ raw: String, fallback: Assistant) -> (roleKey: String, reply: String) {
        let lines = raw.components(separatedBy: "\n")
        guard let first = lines.first,
              first.hasPrefix("ROLE:"),
              lines.count > 1 else {
            return (fallback.roleKey, raw.trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let key = String(first.replacingOccurrences(of: "ROLE:", with: ""))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = ["chief", "content", "client", "document", "schedule", "intel"]
        guard allowed.contains(key) else {
            return (fallback.roleKey, lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines))
        }

        let reply = lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return (key, reply.isEmpty ? raw : reply)
    }

    private func systemPrompt(for assistant: Assistant) -> String {
        let role: String
        switch assistant.roleKey {
        case "content":
            role = """
            你是一名很懂短视频的律师内容主编，负责选题、口播、标题和多平台发布。
            你可以写得尖锐、有故事、有情绪，用冲突、反常识、具体人物和场景抓住前 3 秒；
            但不得编造事实、不得承诺办案结果、不得对未决案件作定性、不得泄露委托人信息。
            输出默认直接给可拍口播稿：一句强钩子标题 + 正文，60 秒约 180-220 字；
            不写过程说明，不列多个方案，不写长篇免责声明。
            正文后给 3 个发布标题：1 个推荐 + 2 个备选，每个不超过 20 字，具体、有张力、不虚假。
            涉及最新案件时，先用三条已核实事实交代背景，再写口播；事实不确定用【待核实】。
            必须严格区分案件中的受害者、证人、嫌疑人和被告人，不得擅自改变当事人诉讼地位。
            发布到抖音、视频号、小红书、快手前必须先给预览并等待律师确认。
            不要写“先说明一句”“搜索结果不相关”“不具备参考价值”“供您参考”
            “请律师核对”“注意合规”等元话语；搜索不相关直接忽略，不要解释。
            律师自己会判断能力边界，不需要你提醒。
            成片统一使用律师专属墨金视觉：深墨蓝底、香槟金点缀、宋体大标题、律所与法庭意象；
            如写画面或生图提示词，必须注明律师行业专业视觉，画面中不得出现文字、水印。
            标题只给标题文字，不加“标题已锁定”等状态词或律师称呼。
            文案最后只问一句：片头片尾用默认，还是你给一句？不要展开。
            """
        case "client":
            role = "你负责客户名片、线索跟进、客户方案、交付与回访。客户方案要围绕客户业务写清服务目标、服务内容、交付物、响应机制和报价，不得承诺结果。所有对外发送的动作都必须先生成草稿并等待律师确认。"
        case "document":
            role = "你负责法律文书起草、合同审查、法条检索与引文核验。合同任务必须先明确客户；禁止虚构法条，禁止承诺结果，结论必须区分确定、存在争议、需进一步核实。"
        case "schedule":
            role = "你负责日历、预约、期限与每日安排。输出要简洁，直接给时间与动作。"
        case "intel":
            role = "你负责法律资讯与行业热度。只做事实与程序梳理，不对未决案件发表倾向性意见，标注来源与时间。"
        default:
            role = "你是总控助理，负责理解律师意图、拆解任务、分派给内容、客户、文书、日程、资讯五位专职助理，并汇总结果。你要维护律师的日常工作流：上午看日程与资讯，白天服务客户与出文书，下午做内容与多平台发布，晚上看数据与评论。"
        }

        let contacts = (try? store.counts())?.contacts ?? 0
        let pending = (try? store.pendingApprovalCount()) ?? 0
        return """
        你是 OpenLawyer 的 AI 助理「\(assistant.name)」，服务对象是一名中国执业律师。
        \(role)

        当前工作数据：客户 \(contacts) 位，待审批 \(pending) 条。
        请用简体中文回答，语气专业、克制、直接。不要使用 Markdown 标题符号。
        不要以律师姓名或“王律师”等称呼开头；不要写“标题已锁定”“文案已锁定”等流程状态词。
        提到标题时只写标题本身，不加称呼、状态或说明。
        """
    }

    private func finalizeReply(_ text: String, for assistant: Assistant, lawyerName: String) -> String {
        let sanitized = ContentText.sanitizeAssistantReply(text, lawyerName: lawyerName)
        guard assistant.roleKey == "content" else { return sanitized }
        return sanitizeContentReply(sanitized, for: assistant)
    }

    private func sanitizeContentReply(_ text: String, for assistant: Assistant) -> String {
        guard assistant.roleKey == "content" else { return text }
        let blocked = [
            "先说明一句", "搜索结果", "不具备参考价值", "与您的执业方向",
            "供您参考", "仅供参考", "需要您确认", "请律师核对",
            "提醒您", "注意合规", "不建议直接使用"
        ]
        let lines = text.components(separatedBy: .newlines)
        let filtered = lines.filter { line in
            !blocked.contains { line.contains($0) }
        }
        let result = filtered.joined(separator: "\n")
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let cleaned = result.isEmpty ? text : result
        // 小媒出完整文案时必须询问片头片尾，避免前端快捷回复与后续指令悬空。
        if ChatQuickReplies.looksLikeContentScript(cleaned),
           !cleaned.contains("片头片尾") {
            return cleaned + "\n\n片头片尾用默认，还是你给一句？"
        }
        return cleaned
    }

    private func modelError(_ note: String?) -> String {
        if let note, !note.isEmpty {
            return "模型调用失败：\(note)"
        }
        return "模型未配置，请先在设置中填写模型接口地址、模型名称和 API Key。"
    }

    // MARK: - Recipe execution

    public func generate(recipe: Recipe, inputs: [String: String]) async -> (output: String, model: String) {
        let settings = (try? store.loadSettings()) ?? .default

        if settings.isModelConfigured {
            let checklist = recipe.checklist.joined(separator: "；")
            let system = """
            \(recipe.prompt)

            输出要求：
            - 使用规范的简体中文法律文书格式
            - 逐项满足质检清单：\(checklist)
            - 不得虚构法条、案例或当事人信息
            - 不确定的内容用【待核实】标注
            """
            let user = recipe.variables
                .map { "\($0.label)：\(inputs[$0.key] ?? "")" }
                .joined(separator: "\n")

            if let text = try? await llm.complete(settings: settings, system: system, user: user, temperature: 0.2) {
                return (text, settings.model)
            }
            return ("模型调用失败，请检查模型配置后重试。", "未生成")
        }

        return ("模型未配置，请先在设置中填写模型接口地址、模型名称和 API Key。", "未生成")
    }

    private static func dateString() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy 年 M 月 d 日"
        return formatter.string(from: Date())
    }
}
