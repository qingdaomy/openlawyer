import Foundation

public struct OrchestratorReply: Sendable {
    public let assistant: Assistant
    public let text: String
    public let caseSearchUsed: Bool
    public let caseSearchItems: [CaseSearchItem]
    public let caseSearchQueries: [String]

    public init(
        assistant: Assistant,
        text: String,
        caseSearchUsed: Bool = false,
        caseSearchItems: [CaseSearchItem] = [],
        caseSearchQueries: [String] = []
    ) {
        self.assistant = assistant
        self.text = text
        self.caseSearchUsed = caseSearchUsed
        self.caseSearchItems = caseSearchItems
        self.caseSearchQueries = caseSearchQueries
    }
}

public final class Orchestrator {
    private let store: Store
    private let llm = LLMClient()
    /// 对话中按需调用中国裁判文书网检索（由宿主 App 注入，使用律师本人登录会话）。
    public var caseSearchHandler: ((CaseSearchRequest) async -> CaseSearchResponse)?
    /// 检索过程状态回调，用于在对话界面显示当前正在进行的步骤。
    public var caseSearchProgressHandler: ((String?) -> Void)?

    private struct CaseSearchRun {
        let text: String
        let used: Bool
        let items: [CaseSearchItem]
        let queries: [String]
    }

    public init(store: Store) {
        self.store = store
    }

    private func describeSearch(_ request: CaseSearchRequest) -> String {
        var parts: [String] = []
        if !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { parts.append(request.query) }
        if let cause = request.cause, !cause.isEmpty { parts.append("案由：\(cause)") }
        if let party = request.party, !party.isEmpty { parts.append("当事人：\(party)") }
        if let firm = request.lawFirm, !firm.isEmpty { parts.append("律所：\(firm)") }
        if let lawyer = request.lawyer, !lawyer.isEmpty { parts.append("律师：\(lawyer)") }
        if let court = request.courtName, !court.isEmpty { parts.append("法院：\(court)") }
        if let province = request.province, !province.isEmpty { parts.append(province) }
        if let city = request.city, !city.isEmpty { parts.append(city) }
        if let from = request.dateFrom, !from.isEmpty { parts.append("\(from) 起") }
        if let to = request.dateTo, !to.isEmpty { parts.append("至 \(to)") }
        if let no = request.caseNo, !no.isEmpty { parts.append("案号：\(no)") }
        return parts.isEmpty ? "高级检索" : parts.joined(separator: " · ")
    }

    private func derivedRequest(
        from r: CaseSearchRequest,
        clearQuery: Bool = false,
        clearDate: Bool = false,
        clearRegion: Bool = false
    ) -> CaseSearchRequest? {
        let query = clearQuery ? "" : r.query
        let dateFrom = clearDate ? nil : r.dateFrom
        let dateTo = clearDate ? nil : r.dateTo
        let province = clearRegion ? nil : r.province
        let city = clearRegion ? nil : r.city
        let region = clearRegion ? nil : r.region
        let courtName = clearRegion ? nil : r.courtName
        let courtLevel = clearRegion ? nil : r.courtLevel
        let changed = query != r.query || dateFrom != r.dateFrom || dateTo != r.dateTo
            || province != r.province || city != r.city || region != r.region
            || courtName != r.courtName || courtLevel != r.courtLevel
        guard changed else { return nil }
        let request = CaseSearchRequest(
            query: query,
            limit: r.limit,
            keywordScope: r.keywordScope,
            cause: r.cause,
            caseName: r.caseName,
            caseNo: r.caseNo,
            courtName: courtName,
            province: province,
            city: city,
            region: region,
            courtLevel: courtLevel,
            caseType: r.caseType,
            procedureType: r.procedureType,
            documentType: r.documentType,
            dateFrom: dateFrom,
            dateTo: dateTo,
            caseLevel: r.caseLevel,
            publicType: r.publicType,
            judge: r.judge,
            party: r.party,
            lawFirm: r.lawFirm,
            lawyer: r.lawyer,
            legalBasis: r.legalBasis
        )
        let hasAny = !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || [request.cause, request.caseName, request.caseNo, request.courtName,
                request.province, request.city, request.region, request.party,
                request.lawyer, request.lawFirm, request.legalBasis, request.judge]
                .compactMap({ $0 }).contains(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty })
        return hasAny ? request : nil
    }

    private func executeWithAutoBroadening(
        _ request: CaseSearchRequest,
        handler: (CaseSearchRequest) async -> CaseSearchResponse,
        remainingFallbacks: inout Int
    ) async -> (items: [CaseSearchItem], extraQueries: [String], context: String) {
        let original = await handler(request)
        var contextParts: [String] = []
        contextParts.append("""
        原始检索条件：\(describeSearch(request))
        原始检索结果：
        \(original.promptContext(limit: request.limit ?? 10))
        """)
        guard original.ok, !original.needLogin, original.items.isEmpty else {
            return (original.items, [], contextParts.joined(separator: "\n\n"))
        }

        var current = request
        var attempts: [(reason: String, request: CaseSearchRequest)] = []
        // 主体检索（律所/律师）优先尝试律所写法变体与字号全文交叉检索；不直接丢掉律所只按律师姓名放宽，避免命中大量同名无关案件。
        attempts.append(contentsOf: CaseSearchFallbackPlanner.entityAttempts(for: request))
        if let next = derivedRequest(from: current, clearQuery: true) {
            current = next
            attempts.append(("去掉全文关键词，仅保留案由/地区/时间", next))
        }
        if let next = derivedRequest(from: current, clearDate: true) {
            current = next
            attempts.append(("放宽裁判日期范围", next))
        }
        if let next = derivedRequest(from: current, clearRegion: true) {
            current = next
            attempts.append(("放宽地域至全国", next))
        }

        var extraQueries: [String] = []
        var collected: [CaseSearchItem] = []
        var notes: [String] = []
        for attempt in attempts {
            guard remainingFallbacks > 0 else { break }
            remainingFallbacks -= 1
            extraQueries.append(describeSearch(attempt.request))
            caseSearchProgressHandler?("原条件 0 条，正在自动放宽条件重试（\(attempt.reason)）：\(describeSearch(attempt.request))")
            let result = await handler(attempt.request)
            if result.needLogin {
                notes.append("放宽尝试（\(attempt.reason)）需要重新登录")
                contextParts.append("自动放宽尝试（\(attempt.reason)）→ 需要重新登录，已停止放宽。")
                break
            }
            guard result.ok else {
                notes.append("放宽尝试（\(attempt.reason)）失败：\(result.message)")
                contextParts.append("自动放宽尝试（\(attempt.reason)）→ 检索失败：\(result.message)")
                continue
            }
            if !result.items.isEmpty {
                collected = result.items
                notes.append("原条件 0 条；自动放宽（\(attempt.reason)）后检索到 \(result.count) 篇")
                contextParts.append("""
                自动放宽后的检索条件：\(describeSearch(attempt.request))
                放宽原因：\(attempt.reason)
                放宽后结果：
                \(result.promptContext(limit: attempt.request.limit ?? 10))
                """)
                break
            } else {
                notes.append("放宽尝试（\(attempt.reason)）仍为 0 条")
                contextParts.append("自动放宽尝试（\(attempt.reason)）→ \(describeSearch(attempt.request)) → 仍为 0 条。")
            }
        }
        if collected.isEmpty, !notes.isEmpty {
            contextParts.append("""
            已自动尝试放宽条件：
            \(notes.joined(separator: "\n"))
            放宽后仍为 0 条。注意：0 条只表示中国裁判文书网公开上网文书未命中，不能据此断言现实中不存在此类案例。
            """)
        } else if !collected.isEmpty {
            contextParts.append("说明：" + notes.joined(separator: "；") + "。")
        }
        return (collected, extraQueries, contextParts.joined(separator: "\n\n"))
    }

    private func stripCaseURLs(from text: String) -> String {
        var result = text
        for pattern in [
            "原文链接?[:：]?\\s*https?://\\S+",
            "https?://wenshu\\.court\\.gov\\.cn/\\S+",
            "https?://[^\\s\\)\\]）]+"
        ] {
            result = result.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        result = result.replacingOccurrences(of: "[ \\t]+\\n", with: "\n", options: .regularExpression)
        result = result.replacingOccurrences(of: "\\n{3,}", with: "\n\n", options: .regularExpression)
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 对话 -> 模型识别检索目的 -> 调用裁判文书网 -> 结果回传模型 -> 模型总结 -> 返回律师。
    /// 支持模型在一轮回复中提出多组检索（如正面/反面、多个地区），最多执行 3 组检索。
    private func completeWithCaseSearch(
        settings: AppSettings,
        system: String,
        user: String,
        imageBase64: String?,
        mimeType: String,
        temperature: Double
    ) async throws -> CaseSearchRun {
        let maxSearches = 3
        let maxNativeToolRounds = 3
        var totalSearches = 0
        var nativeToolRounds = 0
        var autoFallbackBudget = 8
        var used = false
        var items: [CaseSearchItem] = []
        var seen = Set<String>()
        var queries: [String] = []
        var contextNotes: [String] = []
        let nativeToolsEnabled = system.contains(NativeLegalTools.marker)
        defer { caseSearchProgressHandler?(nil) }

        while true {
            let allowTool = totalSearches < maxSearches
            let allowNative = nativeToolsEnabled && nativeToolRounds < maxNativeToolRounds
            var systemText = allowTool
                ? system + "\n\n" + CaseSearchTool.instruction
                : system + "\n\n已获得本轮裁判文书网检索结果。请直接基于检索结果回答律师最初的问题，不要再输出 CASE_SEARCH。"
            if allowNative {
                systemText += "\n\n" + NativeLegalTools.instruction
            } else if nativeToolsEnabled {
                systemText += "\n\n已获得原生计算引擎结果，请直接基于计算结果回答，不要再输出 LEGAL_TOOL。"
            }
            let userText = ([user] + contextNotes).joined(separator: "\n\n")
            let raw = try await llm.complete(
                settings: settings,
                system: systemText,
                user: userText,
                imageBase64: imageBase64,
                mimeType: mimeType,
                temperature: temperature
            )
            if allowNative {
                let nativeParsed = NativeLegalTools.parseAll(from: raw)
                if !nativeParsed.requests.isEmpty {
                    nativeToolRounds += 1
                    var blocks: [String] = []
                    for request in nativeParsed.requests.prefix(3) {
                        blocks.append(NativeLegalTools.run(request))
                    }
                    if !nativeParsed.remainder.isEmpty {
                        blocks.insert("初步说明（仅供参考，需结合计算结果修正）：\n\(nativeParsed.remainder)", at: 0)
                    }
                    contextNotes.append("""
                    【原生计算引擎已执行】
                    \(blocks.joined(separator: "\n\n"))

                    请严格依据上述计算结果向律师成稿，不得改动计算数值或编造未提供的标准；如需补充计算可继续输出 LEGAL_TOOL，否则直接回答。
                    """)
                    continue
                }
            }
            guard allowTool, let directives = CaseSearchTool.parseAll(from: raw), !directives.requests.isEmpty else {
                if allowTool, raw.uppercased().contains("CASE_SEARCH") {
                    return CaseSearchRun(
                        text: "需要检索中国裁判文书网，但检索条件未能解析。请补充案由、地区、时间或关键词后重试。",
                        used: used,
                        items: items,
                        queries: queries
                    )
                }
                var finalText = allowTool ? raw : CaseSearchTool.stripDirectives(from: raw)
                if finalText.contains(NativeLegalTools.directivePrefix) {
                    finalText = NativeLegalTools.parseAll(from: finalText).remainder
                }
                return CaseSearchRun(
                    text: finalText.isEmpty ? raw : finalText,
                    used: used,
                    items: items,
                    queries: queries
                )
            }
            guard let handler = caseSearchHandler else {
                let note = directives.remainder.isEmpty ? "" : directives.remainder + "\n\n"
                return CaseSearchRun(
                    text: note + "需要检索中国裁判文书网，但当前未配置裁判文书网检索。",
                    used: true,
                    items: [],
                    queries: []
                )
            }
            used = true
            if !directives.remainder.isEmpty {
                contextNotes.append("初步说明（仅供参考，需结合真实检索结果修正）：\n\(directives.remainder)")
            }
            let remaining = maxSearches - totalSearches
            let requests = Array(directives.requests.prefix(remaining))
            var roundBlocks: [String] = []
            for (index, request) in requests.enumerated() {
                totalSearches += 1
                let label = describeSearch(request)
                queries.append(label)
                caseSearchProgressHandler?("第 \(index + 1) 组检索：正在中国裁判文书网检索 \(label)")
                let execution = await executeWithAutoBroadening(
                    request,
                    handler: handler,
                    remainingFallbacks: &autoFallbackBudget
                )
                queries.append(contentsOf: execution.extraQueries)
                for item in execution.items where seen.insert(item.id).inserted {
                    items.append(item)
                }
                roundBlocks.append("""
                第 \(index + 1) 组检索
                \(execution.context)
                """)
            }
            contextNotes.append("""
            【已执行中国裁判文书网检索】
            \(roundBlocks.joined(separator: "\n\n"))

            请结合上述真实检索结果，直接回答律师最初的问题，并遵守：
            1. 只能依据实际返回的文书信息分析，标明案号、法院、裁判日期；
            2. 不得编造未返回的案号、当事人、案例或裁判观点；
            3. 裁判理由摘要不足时明确标注“需打开原文核对”，提示可在 OpenLawyer 中打开原文；
            4. 检索结果为 0 条时先看是否已自动放宽；只有原条件与放宽条件都 0 条才如实说明，不要用记忆补充案例；
            5. 界面会在你的回答下方展示可点击的文书标题列表，律师可勾选后交小文二次分析。你的回答只做分析与总结，**不要输出原文链接/URL，也不要逐条重复完整文书清单**；引用具体案例只写案号、法院、裁判日期。
            6. 若确有必要补充检索（例如未命中、需要扩大范围或排查相反判例），可继续输出 CASE_SEARCH；否则直接回答，答案面向律师，不要提“大模型/提示词”。
            """)
        }
    }

    // MARK: - 按修改后的思路脑图重新调整交付内容

    /// 律师在思路脑图上拖拽/编辑并保存后，严格按新脑图层级与要求重新整理上一版交付内容。
    public func reviseWithThoughtMap(
        request: String,
        previousReply: String,
        caseItems: [CaseSearchItem] = [],
        map: ThoughtMapDocument,
        history: [ChatMessage] = [],
        preferredAssistantId: String? = nil,
        skillContext: String? = nil,
        timeout: TimeInterval = 90
    ) async -> OrchestratorReply {
        let allAssistants = (try? store.assistants()) ?? []
        let settings = (try? store.loadSettings()) ?? .default
        let fallback = assistant(for: request)
        let assistant: Assistant = {
            if let preferredAssistantId,
               let found = allAssistants.first(where: { $0.id == preferredAssistantId || $0.roleKey == preferredAssistantId }) {
                return found
            }
            if let mapped = map.assistantId,
               let found = allAssistants.first(where: { $0.id == mapped || $0.roleKey == mapped }) {
                return found
            }
            if !map.assistantName.isEmpty,
               let found = allAssistants.first(where: { $0.name == map.assistantName }) {
                return found
            }
            return fallback
        }()
        guard settings.isModelConfigured else {
            return OrchestratorReply(assistant: assistant, text: modelError(nil))
        }
        let snapshot = workspaceSnapshot(settings: settings)
        let skillBlock: String = {
            guard let skillContext, !skillContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return "" }
            return "\n\n" + skillContext
        }()
        let system = systemPrompt(for: assistant, snapshot: snapshot) + skillBlock
        let historyText = history.suffix(10).map { message in
            let prefix = message.role == "user" ? "律师" : "助理"
            let content = message.role == "user" ? (message.contextText ?? message.text) : message.text
            return "\(prefix): \(String(content.prefix(700)))"
        }.joined(separator: "\n")
        let caseText: String = {
            guard !caseItems.isEmpty else { return "（无真实检索到并需要沿用的裁判文书）" }
            let response = CaseSearchResponse(ok: true, count: caseItems.count, items: Array(caseItems.prefix(12)), message: "ok")
            return response.promptContext(limit: 12)
        }()
        let user = """
        律师最初需求：
        \(String(request.prefix(3000)))

        最近对话上下文：
        \(historyText.isEmpty ? "（无）" : historyText)

        你上一版交付内容（需要按律师修改后的思路重新调整）：
        \(String(previousReply.prefix(9000)))

        已检索到的真实裁判文书（如与本任务相关，只能依据这些真实信息引用，不得编造新的案号、法院、日期或裁判观点）：
        \(String(caseText.prefix(5000)))

        律师把本次工作思路调整为以下脑图（已保存；层级、从属关系和先后顺序代表律师要求的新思路）：
        \(map.outlineText())

        请严格按照修改后的脑图重新组织并输出完整交付内容，遵守：
        1. 以脑图结构、层次、顺序和节点要求为准，重新调整上一版的内容结构；与脑图无关或与律师新思路冲突的部分删除或重组。
        2. 保留上一版中仍然正确的事实、法条引用、真实检索结果与交付规范；不得编造未出现的事实、法条、案号、案例、数据、当事人或裁判结论。
        3. 如果新脑图要求的内容缺少必要事实、证据或新的检索结果，在对应位置用【待补充：…】或【待核实：…】标出，不要编造；如需要重新检索/补充材料，可在交付末尾用一句话说明需要补充什么。
        4. 直接输出调整后的完整交付内容，沿用原交付的体裁与格式（如 Markdown/表格/口播文案等）；不要复述脑图，不要出现“脑图”“节点”“拖拽”“系统提示词”等界面或过程用语，也不要解释你如何修改。
        5. 必须使用规范、清晰的简体中文，便于律师直接审阅和使用。
        """
        let client = LLMClient()
        let seconds = max(2, timeout)
        let outcome: (reply: String?, error: Error?) = await withTaskGroup(of: (String?, Error?).self) { group in
            group.addTask {
                do {
                    let reply = try await client.complete(
                        settings: settings,
                        system: system,
                        user: user,
                        temperature: 0.35,
                        maxTokens: 4096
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
        if let error = outcome.error {
            return OrchestratorReply(assistant: assistant, text: modelError(error.localizedDescription))
        }
        guard let raw = outcome.reply else {
            return OrchestratorReply(
                assistant: assistant,
                text: "按脑图重新整理超时（已等待 \(Int(seconds)) 秒），脑图修改已保存。请稍后重试，或直接告诉我需要改哪里。"
            )
        }
        return OrchestratorReply(
            assistant: assistant,
            text: finalizeReply(raw, for: assistant, lawyerName: settings.lawyerName)
        )
    }

    // MARK: - Routing

    public func assistant(for text: String) -> Assistant {
        let all = (try? store.assistants()) ?? []
        func find(_ key: String) -> Assistant? { all.first { $0.roleKey == key } }
        func fallback() -> Assistant {
            find("chief") ?? Assistant(id: "chief", roleKey: "chief", name: "小律",
                                       symbol: "sparkles", tagline: "接指令 · 分派 · 汇总")
        }
        if contains(text, ["案例", "判例", "裁判文书", "类案", "量刑", "裁判口径", "判决"]) {
            return find("document") ?? fallback()
        }
        if contains(text, ["选题", "文案", "视频", "抖音", "小红书", "视频号", "快手", "多平台", "发布", "评论", "内容", "成片", "热点", "讲", "降薪", "调岗", "短视频"]) {
            return find("content") ?? fallback()
        }
        if contains(text, ["资讯", "新闻", "新规", "法规", "行业"]) {
            return find("intel") ?? fallback()
        }
        if contains(text, ["客户", "联系人", "名片", "跟进", "线索", "交付", "扫码", "方案", "演示", "报价"]) {
            return find("client") ?? fallback()
        }
        if contains(text, ["文书", "合同", "律师函", "意见书", "答辩", "起草", "审查", "范本", "配方", "法条", "条款", "法律依据", "司法解释", "起诉状", "辩护词", "证据"]) {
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
        let reply = await respondDetailed(
            to: text,
            history: history,
            imageBase64: imageBase64,
            mimeType: mimeType,
            preferredAssistantId: preferredAssistantId,
            skillContext: skillContext
        )
        return (reply.assistant, reply.text)
    }

    public func respondDetailed(
        to text: String,
        history: [ChatMessage] = [],
        imageBase64: String? = nil,
        mimeType: String = "image/jpeg",
        preferredAssistantId: String? = nil,
        skillContext: String? = nil,
        extraSystemContext: String? = nil
    ) async -> OrchestratorReply {
        let fallback = assistant(for: text)
        let allAssistants = (try? store.assistants()) ?? []
        let documentAssistant = allAssistants.first { $0.roleKey == "document" }
        let settings = (try? store.loadSettings()) ?? .default
        let skillBlock: String = {
            var blocks: [String] = []
            if let skillContext, !skillContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { blocks.append(skillContext) }
            if let extraSystemContext, !extraSystemContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { blocks.append(extraSystemContext) }
            return blocks.isEmpty ? "" : "\n\n" + blocks.joined(separator: "\n\n")
        }()
        guard settings.isModelConfigured else {
            return OrchestratorReply(assistant: fallback, text: modelError(nil))
        }

        if let recipe = parseContractRecipe(text) {
            let document = documentAssistant ?? Assistant(id: "document", roleKey: "document", name: "小文",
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
                return OrchestratorReply(
                    assistant: document,
                    text: finalizeReply(reply, for: document, lawyerName: settings.lawyerName)
                )
            } catch {
                return OrchestratorReply(assistant: document, text: modelError(error.localizedDescription))
            }
        }

        // 从最近消息往前拼历史上下文，单条上传文档保留完整内容（上限 110k 字符），
        // 确保律师上传 Excel/文档后继续追问时，小媒仍能读到原始材料与要求。
        var remaining = 110_000
        var contextLines: [String] = []
        for message in history.suffix(12).reversed() where remaining > 0 {
            let raw = message.role == "user" ? (message.contextText ?? message.text) : message.text
            let clipped = raw.count > remaining ? String(raw.prefix(remaining)) + "…" : raw
            remaining -= min(raw.count, remaining)
            contextLines.append("\(message.role == "user" ? "律师" : "助理"): \(clipped)")
        }
        let context = contextLines.reversed().joined(separator: "\n")

        let webContext = await webSearchContext(for: text)
        let snapshot = workspaceSnapshot(settings: settings)
        let user = """
        最近对话：
        \(context.isEmpty ? "（无）" : context)

        \(webContext.isEmpty ? "" : "联网搜索结果：\n\(webContext)\n")

        律师最新指令：\(text)
        """

        if let preferredAssistantId,
           let preferred = allAssistants.first(where: { $0.id == preferredAssistantId || $0.roleKey == preferredAssistantId }) {
            do {
                let run = try await completeWithCaseSearch(
                    settings: settings,
                    system: systemPrompt(for: preferred, snapshot: snapshot) + skillBlock,
                    user: user,
                    imageBase64: imageBase64,
                    mimeType: mimeType,
                    temperature: 0.4
                )
                let assistant = (run.used ? (documentAssistant ?? preferred) : preferred)
                let cleaned = run.used ? stripCaseURLs(from: run.text) : run.text
                let finalText = cleaned.isEmpty ? run.text : cleaned
                return OrchestratorReply(
                    assistant: assistant,
                    text: finalizeReply(finalText, for: assistant, lawyerName: settings.lawyerName),
                    caseSearchUsed: run.used,
                    caseSearchItems: run.items,
                    caseSearchQueries: run.queries
                )
            } catch {
                return OrchestratorReply(assistant: preferred, text: modelError(error.localizedDescription))
            }
        }

        do {
            let run = try await completeWithCaseSearch(
                settings: settings,
                system: routerPrompt(settings, snapshot: snapshot) + skillBlock,
                user: user,
                imageBase64: imageBase64,
                mimeType: mimeType,
                temperature: 0.4
            )
            let parsed = parseRoute(run.text, fallback: fallback)
            let assistant = run.used
                ? (documentAssistant ?? allAssistants.first { $0.roleKey == parsed.roleKey } ?? fallback)
                : (allAssistants.first { $0.roleKey == parsed.roleKey } ?? fallback)
            if !run.used,
               let action = parsed.action,
               let command = parsed.command,
               !command.isEmpty,
               action != "none" {
                if let outcome = WorkbenchActions.handle(text: command, store: store) {
                    let actionAssistant = allAssistants.first { $0.roleKey == outcome.assistantId } ?? assistant
                    return OrchestratorReply(assistant: actionAssistant, text: outcome.reply)
                }
                if parsed.reply.isEmpty {
                    return OrchestratorReply(assistant: assistant, text: "这项操作还缺少关键信息，能再补充一下客户、时间或具体内容吗？")
                }
            }
            let replyText = parsed.reply.isEmpty
                ? "我没太确定，能再具体说一下需求吗？"
                : parsed.reply
            let cleanedText = run.used ? stripCaseURLs(from: replyText) : replyText
            return OrchestratorReply(
                assistant: assistant,
                text: finalizeReply(cleanedText.isEmpty ? replyText : cleanedText, for: assistant, lawyerName: settings.lawyerName),
                caseSearchUsed: run.used,
                caseSearchItems: run.items,
                caseSearchQueries: run.queries
            )
        } catch {
            return OrchestratorReply(assistant: fallback, text: modelError(error.localizedDescription))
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

    private func workspaceSnapshot(settings: AppSettings) -> String {
        let calendar = Calendar.current
        let now = Date()
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "zh_CN")
        stamp.dateFormat = "yyyy年M月d日 EEEE HH:mm"
        let eventTime = DateFormatter()
        eventTime.locale = Locale(identifier: "zh_CN")
        eventTime.dateFormat = "M月d日 HH:mm"

        let events = ((try? store.events()) ?? [])
            .filter { $0.status != "cancelled" }
            .sorted { $0.start < $1.start }
        let todayEvents = events.filter { calendar.isDateInToday($0.start) }
        let upcoming = events.filter { $0.start > now && !calendar.isDateInToday($0.start) }.prefix(4)
        let matters = ((try? store.matters()) ?? []).filter(\.isActive)
        let approvals = ((try? store.approvals()) ?? []).filter(\.isPending)
        let contacts = (try? store.contacts()) ?? []
        let weekEnd = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: now)) ?? now
        let dueContacts = contacts
            .filter { contact in
                guard let next = contact.nextFollowupAt else { return false }
                return next <= weekEnd
            }
            .sorted { ($0.nextFollowupAt ?? .distantFuture) < ($1.nextFollowupAt ?? .distantFuture) }

        let todayText = todayEvents.isEmpty
            ? "无"
            : todayEvents.prefix(5).map { "\(eventTime.string(from: $0.start)) \($0.title)" }.joined(separator: "；")
        let upcomingText = upcoming.isEmpty
            ? "无"
            : upcoming.map { "\(eventTime.string(from: $0.start)) \($0.title)" }.joined(separator: "；")
        let mattersText = matters.isEmpty
            ? "无"
            : matters.prefix(5).map { matter in
                let contact = contacts.first { $0.id == matter.contactId }?.name ?? ""
                return "\(contact.isEmpty ? "" : "\(contact) · ")\(matter.title)（\(matter.stage)）"
            }.joined(separator: "；")
        let approvalsText = approvals.isEmpty
            ? "无"
            : approvals.prefix(4).map(\.title).joined(separator: "；")
        let dueText = dueContacts.isEmpty
            ? "无"
            : dueContacts.prefix(4).map { contact in
                let next = contact.nextFollowupAt.map { eventTime.string(from: $0) } ?? "未定"
                return "\(contact.name)（下次 \(next)）"
            }.joined(separator: "；")
        let areas = (settings.practiceAreas ?? []).filter { !$0.isEmpty }
        let areaText = areas.isEmpty ? "未填写" : areas.joined(separator: "、")

        return """
        当前时间：\(stamp.string(from: now))
        律师：\(settings.lawyerName)    律所：\(settings.firmName.isEmpty ? "未填写" : settings.firmName)
        执业方向：\(areaText)
        今日日程：\(todayText)
        接下来日程：\(upcomingText)
        本周待维护客户：\(dueText)
        在办事项：\(mattersText)
        待审批（\(approvals.count)）：\(approvalsText)
        客户总数：\(contacts.count)
        """
    }

    private func routerPrompt(_ settings: AppSettings, snapshot: String) -> String {
        return """
        你是 OpenLawyer 的工作助理总控，服务对象是一名中国执业律师。

        当前工作台快照：
        \(snapshot)

        先判断律师最新指令属于哪位助理，并按下面的头部格式输出：
        ROLE:<key>
        ACTION:<none|add_contact|record_contact|update_contact|add_matter|add_schedule|set_followup_cycle>
        COMMAND:<需要执行时的标准中文指令；ACTION 为 none 时留空>
        key 只能是 chief / content / client / document / schedule / intel。

        头部之后，以该助理身份用简体中文回复。规则：
        - 不要只看关键词，要结合整句话、最近对话和当前工作台快照判断律师真正要完成什么。
        - 如果律师丢来的是日常事务（新增客户、记录联系、新建事项、安排日程/提醒、修改客户维护周期），
          并且关键信息齐全，必须选择 ACTION 并给出 COMMAND，让本地工作台真正落库；不要只在回复里口头答应。
        - ACTION 只能用上面列出的值，且 COMMAND 必须能被本地规则执行，例如：
          新增客户 → "新增客户，张伟，某某科技公司，每 30 天维护，在谈"
          记录联系 → "记录联系 张伟：沟通合同进度"
          更新联系方式 → "把张伟的电话改成 13800138000" 或 "把张伟的邮箱改成 zhang@example.com"
          新建事项 → "新增事项 张伟 劳动合同纠纷"
          安排日程 → "明天下午 3 点和张伟面谈" 或 "周五上午 10 点提醒我提交证据目录"
          修改维护周期 → "把张伟的维护周期改成每 15 天"
        - 信息不全（没说是哪位客户、没有日期/时间、事项不明）时不要猜，不要输出 ACTION，
          用一句话简短追问缺失信息；也不要编造日期、客户或案件。
        - 普通咨询、闲聊、写文案、法律分析、方案讨论一律 ACTION:none。
        - 当律师要求“在裁判文书网查案例/找判例/类似判决/某地近两年裁判口径/量刑参考”或需要案例印证观点时，
          ROLE 必须选 document，回复阶段系统会提供 CASE_SEARCH 检索工具；不要凭空编造案例。
        - 各类案件咨询、证据分析、起诉状/答辩状/辩护词起草、类案印证，优先归 document。
        - 一句话包含多个意图时，用 chief 先拆解成 2-4 步并只执行第一步或追问确认，不要擅自批量落库。
        - 选题、文案、视频、成片、发布、评论、抖音、视频号、小红书、快手、多平台 → content
        - 客户、名片、线索、跟进、交付、回访、客户方案、报价、演示 → client
        - 文书、合同、律师函、意见书、起草、审查、范本、配方、法条、法律依据 → document
        - 日程、预约、开庭、面谈、期限、开会 → schedule
        - 新闻、新规、热点、行业资讯 → intel
        - 案例检索、类案、判例、裁判文书网、类似判决、裁判口径、量刑参考、找案例印证观点 → document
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

    func parseRoute(
        _ raw: String,
        fallback: Assistant
    ) -> (roleKey: String, reply: String, action: String?, command: String?) {
        let lines = raw.components(separatedBy: "\n")
        var roleKey = fallback.roleKey
        var action: String?
        var command: String?
        var replyLines: [String] = []
        var sawHeader = false
        let allowed = ["chief", "content", "client", "document", "schedule", "intel"]

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let upper = trimmed.uppercased()
            if upper.hasPrefix("ROLE:") {
                sawHeader = true
                let key = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespacesAndNewlines)
                if allowed.contains(key) { roleKey = key }
                continue
            }
            if upper.hasPrefix("ACTION:") {
                sawHeader = true
                let value = String(trimmed.dropFirst(7))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .lowercased()
                if !value.isEmpty, value != "none", value != "无" {
                    action = value
                } else {
                    action = nil
                }
                continue
            }
            if upper.hasPrefix("COMMAND:") {
                sawHeader = true
                let value = String(trimmed.dropFirst(8))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                command = value.isEmpty ? nil : value
                continue
            }
            if upper.hasPrefix("REPLY:") {
                sawHeader = true
                replyLines.append(String(trimmed.dropFirst(6)).trimmingCharacters(in: .whitespaces))
                continue
            }
            if !sawHeader && trimmed.isEmpty { continue }
            if !replyLines.isEmpty || !trimmed.isEmpty {
                replyLines.append(line)
            }
        }

        let reply = replyLines.joined(separator: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !sawHeader {
            return (fallback.roleKey, raw.trimmingCharacters(in: .whitespacesAndNewlines), nil, nil)
        }
        return (roleKey, reply, action, command)
    }

    private func systemPrompt(for assistant: Assistant, snapshot: String) -> String {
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
            文案定稿后最后只问一句：片头片尾用默认还是自定义，以及是否要指定配音音色、语速、背景音乐、画面风格（墨金/红金/墨绿）或不要 AI 配图；并说明可直接回复「直接进成片」按当前默认设置制作。不要展开。
            """
        case "client":
            role = "你负责客户名片、线索跟进、客户方案、交付与回访。客户方案要围绕客户业务写清服务目标、服务内容、交付物、响应机制和报价，不得承诺结果。所有对外发送的动作都必须先生成草稿并等待律师确认。"
        case "document":
            role = "你负责法律文书起草、合同审查、法条检索、案例分析与引文核验。合同任务必须先明确客户；禁止虚构法条、案号、案例或裁判观点；分析裁判文书时只能依据对话中实际检索到的文书信息，标明案号、法院、日期与原文链接，摘要不足时明确提示需打开原文核对；结论必须区分确定、存在争议、需进一步核实。"
        case "schedule":
            role = "你负责日历、预约、期限与每日安排。输出要简洁，直接给时间与动作。"
        case "intel":
            role = "你负责法律资讯与行业热度。只做事实与程序梳理，不对未决案件发表倾向性意见，标注来源与时间。"
        default:
            role = "你是总控助理，负责理解律师意图、拆解任务、分派给内容、客户、文书、日程、资讯五位专职助理，并汇总结果。你要维护律师的日常工作流：上午看日程与资讯，白天服务客户与出文书，下午做内容与多平台发布，晚上看数据与评论。"
        }

        let contacts = (try? store.counts())?.contacts ?? 0
        let pending = (try? store.pendingApprovalCount()) ?? 0
        let activeSettings = (try? store.loadSettings()) ?? .default
        let legalRule = LegalRegions.promptRule(code: activeSettings.effectiveLegalRegion)
        let region = LegalRegions.region(code: activeSettings.effectiveLegalRegion)
        return """
        你是 OpenLawyer 的 AI 助理「\(assistant.name)」，服务对象是一名中国执业律师。
        \(role)

        当前执业法域：\(region.flag) \(region.name)（\(region.legalSystem)）
        \(legalRule)

        当前工作数据：客户 \(contacts) 位，待审批 \(pending) 条。
        当前工作台快照：
        \(snapshot)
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
            return cleaned + "\n\n片头片尾用默认，还是你给一句？如需指定配音音色、语速、背景音乐、画面风格（墨金/红金/墨绿）或不要 AI 配图，也可以一并告诉我；直接回复「直接进成片」按当前默认设置制作。"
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
            let legalRule = LegalRegions.promptRule(code: settings.effectiveLegalRegion)
            let system = """
            \(recipe.prompt)
            \(legalRule)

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
