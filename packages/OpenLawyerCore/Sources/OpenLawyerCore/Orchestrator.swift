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
        if contains(text, ["日程", "预约", "日历", "提醒", "开会", "晨报", "安排时间"]) {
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
        preferredAssistantId: String? = nil
    ) async -> (Assistant, String) {
        let fallback = assistant(for: text)
        let settings = (try? store.loadSettings()) ?? .default
        guard !settings.apiKey.isEmpty else {
            return (fallback, mockReply(for: fallback, text: text, note: nil))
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
                return (document, reply)
            } catch {
                return (document, mockReply(for: document, text: text, note: error.localizedDescription))
            }
        }

        let context = history.suffix(12).map {
            "\($0.role == "user" ? "律师" : "助理"): \($0.text)"
        }.joined(separator: "\n")

        let user = """
        最近对话：
        \(context.isEmpty ? "（无）" : context)

        律师最新指令：\(text)
        """

        if let preferredAssistantId,
           let preferred = (try? store.assistants())?.first(where: { $0.id == preferredAssistantId || $0.roleKey == preferredAssistantId }) {
            do {
                let reply = try await llm.complete(
                    settings: settings,
                    system: systemPrompt(for: preferred),
                    user: user,
                    imageBase64: imageBase64,
                    mimeType: mimeType,
                    temperature: 0.4
                )
                return (preferred, reply)
            } catch {
                return (preferred, mockReply(for: preferred, text: text, note: error.localizedDescription))
            }
        }

        do {
            let raw = try await llm.complete(
                settings: settings,
                system: routerPrompt(settings),
                user: user,
                imageBase64: imageBase64,
                mimeType: mimeType,
                temperature: 0.4
            )
            let parsed = parseRoute(raw, fallback: fallback)
            let all = (try? store.assistants()) ?? []
            let assistant = all.first { $0.roleKey == parsed.roleKey } ?? fallback
            return (assistant, parsed.reply)
        } catch {
            return (fallback, mockReply(for: fallback, text: text, note: error.localizedDescription))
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

    private func routerPrompt(_ settings: AppSettings) -> String {
        let displayName = settings.lawyerName.hasSuffix("律师") ? settings.lawyerName : settings.lawyerName + "律师"
        return """
        你是 OpenLawyer 的总控路由器，服务 \(displayName)。

        先判断律师最新指令属于哪位助理，第一行必须只输出：
        ROLE:<key>
        key 只能是 chief / content / client / document / schedule / intel。

        第二行开始，以该助理身份用简体中文回复。规则：
        - 选题、文案、视频、成片、发布、评论、抖音、视频号、小红书、快手、多平台 → content
        - 客户、名片、线索、跟进、交付、回访、客户方案、报价、演示 → client
        - 文书、合同、律师函、意见书、起草、审查、范本、配方、法条、法律依据 → document
        - 日程、预约、提醒、开会 → schedule
        - 新闻、新规、案例、热点、行业 → intel
        - 其他 → chief

        必须结合“最近对话”理解“第 1 个”“继续”“确认”“这个”等指代。
        当律师说“今天做什么”“安排一下”“推进一下”时，由 chief 给出 3-5 步当天计划，
        每一步标明承接的助理（小媒/小客/小文/小程/小讯），但只执行第一步并等待确认。

        内容助理制作视频必须分阶段：确认选题 → 确认文案 → 生成成片 → 审片 →
        多平台发布计划 → 发布 → 数据与评论维护。每一步只做当前一步并等待律师确认，
        不得跳步，不得在未确认的情况下发布。

        客户助理做客户方案时：先理解客户业务与需求，再输出服务目标、服务内容、
        交付物、响应机制、报价与下一步，不得承诺办案结果。

        文书助理查法条时：先给出命中法条与现行有效性提示，再说明适用条件；
        引用前提示律师核对现行有效版本。合同任务必须绑定具体客户。

        如果律师只发了一张图片、指令模糊，或缺少“做什么、给谁、交付什么”等关键信息：
        先检查“最近对话”里是否有匹配的待确认事项。
        - 有匹配：只问一句确认，例如“您是指刚才的第 1 条选题吗？”
        - 没有匹配：用一两句话简短询问，例如“\(displayName)，我没太清楚，能再具体说一下需求吗？”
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
            role = "你负责选题、口播文案、视频脚本、多平台发布与评论维护。内容必须符合律师执业推广规范：不得承诺办案结果，不得对未决案件作定性，不得泄露委托人信息，引用法条必须准确。发布到抖音、视频号、小红书、快手前都必须先给出预览并等待律师确认。"
        case "client":
            role = "你负责客户名片、线索跟进、客户方案、交付与回访。客户方案要围绕客户业务写清服务目标、服务内容、交付物、响应机制和报价，不得承诺结果。所有对外发送的动作都必须先生成草稿并等待律师确认。"
        case "document":
            role = "你负责法律文书起草、合同审查、法条检索与引文核验。合同任务必须先明确客户；禁止虚构法条，禁止承诺结果，结论必须区分确定、存在争议、需进一步核实。"
        case "schedule":
            role = "你负责日历、预约、提醒与每日汇报。输出要简洁，直接给时间与动作。"
        case "intel":
            role = "你负责法律资讯与行业热度。只做事实与程序梳理，不对未决案件发表倾向性意见，标注来源与时间。"
        default:
            role = "你是总控助理，负责理解律师意图、拆解任务、分派给内容、客户、文书、日程、资讯五位专职助理，并汇总结果。你要维护律师的日常工作流：上午看日程与资讯，白天服务客户与出文书，下午做内容与多平台发布，晚上看数据与评论。"
        }

        let contacts = (try? store.counts())?.contacts ?? 0
        let pending = (try? store.pendingApprovalCount()) ?? 0
        let rawName = ((try? store.loadSettings()) ?? .default).lawyerName
        let lawyerName = rawName.hasSuffix("律师") ? rawName : rawName + "律师"
        return """
        你是 OpenLawyer 的 AI 助理「\(assistant.name)」，服务对象是\(lawyerName)。
        \(role)

        当前工作数据：客户 \(contacts) 位，待审批 \(pending) 条。
        请用简体中文回答，语气专业、克制、直接。不要使用 Markdown 标题符号。
        """
    }

    private func mockReply(for assistant: Assistant, text: String, note: String?) -> String {
        let pending = (try? store.pendingApprovalCount()) ?? 0
        let contacts = (try? store.contacts()) ?? []
        let recipes = (try? store.recipes()) ?? []

        let prefix = note.map { "（模型未连接：\($0) 以下为本地演示回复）\n\n" } ?? ""

        switch assistant.roleKey {
        case "content":
            return prefix + """
            我按你的执业方向筛了 3 个选题，都满足「60 秒能讲清一个观点」：

            1. 公司调岗降薪，员工能不能拒绝？
               角度：劳动合同变更需协商一致 · 引用劳动合同法第 35 条
            2. 离职时公司扣着年终奖，合法吗？
               角度：年终奖性质与举证责任
            3. 竞业限制补偿金低于当地标准，协议还有效吗？
               角度：补偿标准与协议效力

            你选一个，我 10 分钟内出口播稿与分镜。要我现在就出第 1 条吗？
            """
        case "client":
            let names = contacts.prefix(3).map(\.name).joined(separator: "、")
            return prefix + """
            当前客户 \(contacts.count) 位：\(names.isEmpty ? "暂无" : names)。

            待审批动作 \(pending) 条。我建议先处理「张伟 · 劳动仲裁材料」——
            材料已齐，邮件草稿已生成，你确认后我立即发送。

            另外李娜 3 天未回复，要不要我发一条面谈邀约？
            """
        case "document":
            let names = recipes.map(\.name).joined(separator: "、")
            return prefix + """
            可用的交付配方：\(names.isEmpty ? "暂无" : names)。

            你只要告诉我「给谁、什么事、什么诉求」，我就按对应配方出稿。
            生成后我会做四项检查：当事人完整、金额一致、法条格式、免责提示。

            要现在出一份催收律师函吗？给我委托人和相对方即可。
            """
        case "schedule":
            return prefix + """
            今天建议这样安排：

            09:30  客户面谈 · 张伟（劳动仲裁）
            14:00  合同审查 · 陈氏餐饮
            16:30  内容选题确认
            18:30  日终总结

            需要我把某一段挪开，或者加一个预约链接吗？
            """
        case "intel":
            return prefix + """
            今天与你方向相关的 3 条：

            1. 最高法发布劳动争议司法解释（二）答记者问
               影响：劳动方向 · 建议转成选题
            2. 某地法院：外卖骑手劳动关系认定案一审宣判
               影响：你的 1 位客户属于配送行业
            3. 市场监管总局就直播带货新规征求意见
               影响：可做客户提醒

            要我把第 1 条转给内容助理做选题吗？
            """
        default:
            return prefix + """
            我理解你的意思是「\(text.prefix(40))」。

            现在有 \(pending) 条待审批。我可以把它拆成三步：
            1. 由对应助理出草稿
            2. 给你预览与风险提示
            3. 你确认后执行

            你想让我先处理哪一件？
            """
        }
    }

    // MARK: - Recipe execution

    public func generate(recipe: Recipe, inputs: [String: String]) async -> (output: String, model: String) {
        let settings = (try? store.loadSettings()) ?? .default

        if !settings.apiKey.isEmpty {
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
        }

        return (mockDocument(recipe: recipe, inputs: inputs), "本地演示")
    }

    private func mockDocument(recipe: Recipe, inputs: [String: String]) -> String {
        func value(_ key: String, _ fallback: String) -> String {
            let raw = inputs[key]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return raw.isEmpty ? fallback : raw
        }

        if recipe.name.contains("律师函") {
            let client = value("client", "委托人")
            let counterparty = value("counterparty", "相对方")
            let facts = value("facts", "【待核实：基本事实】")
            let amount = value("amount", "【待核实：金额】")
            let deadline = value("deadline", "15 日")

            return """
            律师函

            致：\(counterparty)

            本所接受委托人 \(client) 的委托，就贵司拖欠款项事宜，现郑重函告如下：

            一、基本事实
            \(facts)

            二、法律意见
            根据《中华人民共和国民法典》第五百七十七条、第五百七十九条之规定，当事人一方未支付价款、报酬、租金、利息，或者不履行其他金钱债务的，对方可以请求其支付。贵司至今未履行付款义务，已构成违约，应承担继续履行及赔偿损失的责任。

            三、函告要求
            请贵司于收到本函之日起 \(deadline) 内，向委托人支付人民币 \(amount) 元。逾期未付，本所将根据委托人授权，依法采取诉讼、财产保全等进一步措施，由此产生的全部费用及后果由贵司承担。

            本函不构成对任何权利的放弃。特此函告。

            \(client) 委托代理人
            某某律师事务所
            \(Self.dateString())

            【演示生成内容 · 正式使用前须由执业律师核对事实、金额与法条时效】
            """
        }

        if recipe.name.contains("合同审查") {
            let contract = value("contract", "【待核实：合同名称】")
            let party = value("party", "委托方")
            let focus = value("focus", "【待核实：重点关注条款】")

            return """
            合同审查意见

            委托方：\(party)
            审查对象：\(contract)

            一、合同主体与效力
            1. 签约主体资格需核验营业执照与授权文件。【待核实】
            2. 合同签署页应加盖公章或合同专用章，并注明签署日期。

            二、核心条款风险
            1. 履行期限与付款节点表述不清，建议明确「验收合格后 X 个工作日内支付」。
            2. 违约责任不对等，建议增加逾期付款违约金条款（日万分之五，上限合同总价 20%）。
            3. 单方解除权范围过宽，建议限缩为「根本违约且经催告后仍未履行」。

            三、修改建议
            针对以下重点逐条修订：\(focus)

            四、谈判要点
            优先争取付款节点与解除权两项；违约金比例可作为让步项。

            【演示生成内容 · 正式使用前须由执业律师审核】
            """
        }

        let question = value("question", "【待核实：咨询问题】")
        let facts = value("facts", "【待核实：事实背景】")

        return """
        法律意见书

        一、问题
        \(question)

        二、事实
        \(facts)

        三、法律分析
        1. 现有事实能够确认的部分：双方存在用工关系，相关约定以书面劳动合同为准。
        2. 存在争议的部分：变更岗位与薪酬是否经过协商一致，需结合通知、沟通记录、实际履行情况综合判断。
        3. 需进一步核实：是否存在书面变更协议、员工是否实际到新岗位报到、薪酬调整的起始时间。

        四、结论与建议
        结论：在现有材料下，单方调岗降薪存在被认定违法的风险，但最终结论取决于上述待核实事实。
        建议：先固定证据，再与员工协商并签署书面变更协议；如协商不成，评估恢复原岗或支付补偿的方案。

        【演示生成内容 · 正式使用前须由执业律师审核】
        """
    }

    private static func dateString() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy 年 M 月 d 日"
        return formatter.string(from: Date())
    }
}
