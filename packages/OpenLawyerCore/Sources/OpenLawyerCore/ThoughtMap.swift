import Foundation

// MARK: - 思路脑图模型

public struct ThoughtMapNode: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    public var children: [ThoughtMapNode]

    public init(id: String = UUID().uuidString, title: String, detail: String = "", children: [ThoughtMapNode] = []) {
        self.id = id
        self.title = title
        self.detail = detail
        self.children = children
    }

    public func findNode(id: String) -> ThoughtMapNode? {
        if self.id == id { return self }
        for child in children {
            if let found = child.findNode(id: id) { return found }
        }
        return nil
    }

    public func containsNode(id: String) -> Bool {
        findNode(id: id) != nil
    }

    public var nodeCount: Int {
        1 + children.reduce(0) { $0 + $1.nodeCount }
    }

    public var maxDepth: Int {
        children.isEmpty ? 0 : 1 + (children.map(\.maxDepth).max() ?? 0)
    }

    public func outlineLines(level: Int = 0) -> [String] {
        let prefix = String(repeating: "  ", count: level) + "- "
        let trimmedDetail = detail.trimmingCharacters(in: .whitespacesAndNewlines)
        var lines = [prefix + title + (trimmedDetail.isEmpty ? "" : "：\(trimmedDetail)")]
        for child in children {
            lines.append(contentsOf: child.outlineLines(level: level + 1))
        }
        return lines
    }
}

public struct ThoughtMapDocument: Codable, Hashable, Identifiable, Sendable {
    public var messageId: String
    public var threadId: String
    public var taskId: String?
    public var request: String
    public var assistantId: String?
    public var assistantName: String
    public var root: ThoughtMapNode
    public var updatedAt: Date
    public var revisedByLawyer: Bool
    public var revisionCount: Int

    public var id: String { messageId }

    public init(
        messageId: String,
        threadId: String,
        taskId: String? = nil,
        request: String,
        assistantId: String? = nil,
        assistantName: String = "助理",
        root: ThoughtMapNode,
        updatedAt: Date = Date(),
        revisedByLawyer: Bool = false,
        revisionCount: Int = 0
    ) {
        self.messageId = messageId
        self.threadId = threadId
        self.taskId = taskId
        self.request = request
        self.assistantId = assistantId
        self.assistantName = assistantName
        self.root = root
        self.updatedAt = updatedAt
        self.revisedByLawyer = revisedByLawyer
        self.revisionCount = revisionCount
    }

    public func outlineText() -> String {
        root.outlineLines().joined(separator: "\n")
    }

    public func findNode(id: String) -> ThoughtMapNode? {
        root.findNode(id: id)
    }

    @discardableResult
    public mutating func updateNode(id: String, title: String, detail: String) -> Bool {
        guard let existing = root.findNode(id: id), existing.id == id else { return false }
        return Self.updateInTree(&root, id: id, title: title, detail: detail)
    }

    /// 添加子节点；返回新节点 id。
    public mutating func addChild(parentId: String, title: String, detail: String = "") -> String? {
        guard root.containsNode(id: parentId) else { return nil }
        let node = ThoughtMapNode(title: title, detail: detail)
        guard Self.appendChild(in: &root, parentId: parentId, node: node) else { return nil }
        return node.id
    }

    /// 删除节点及其整棵子树（根节点不可删除）。
    @discardableResult
    public mutating func removeNode(id: String) -> Bool {
        guard id != root.id else { return false }
        return Self.removeFromTree(&root, id: id) != nil
    }

    /// 拖拽调整从属关系：把 id 节点（连同其子树）挂到 targetParentId 节点下。
    /// 不允许移动根节点，也不允许把节点拖到自身或自己的后代下。
    @discardableResult
    public mutating func moveNode(id: String, toParent targetParentId: String) -> Bool {
        guard id != root.id, id != targetParentId,
              let moving = root.findNode(id: id),
              root.containsNode(id: targetParentId),
              !moving.containsNode(id: targetParentId) else {
            return false
        }
        guard let detached = Self.removeFromTree(&root, id: id) else { return false }
        guard Self.appendChild(in: &root, parentId: targetParentId, node: detached) else {
            // 极端失败时恢复原树，避免丢节点
            _ = Self.appendChild(in: &root, parentId: root.id, node: detached)
            return false
        }
        return true
    }

    /// 同一父节点下上移/下移（offset: -1 上移，+1 下移）。
    @discardableResult
    public mutating func moveSibling(id: String, by offset: Int) -> Bool {
        guard id != root.id, offset != 0, root.containsNode(id: id) else { return false }
        return Self.reorderInTree(&root, id: id, offset: offset)
    }

    /// 提升一级：挂到父节点的父节点下，并排在原父节点之后。
    @discardableResult
    public mutating func outdentNode(id: String) -> Bool {
        guard id != root.id,
              let parentId = Self.parentID(of: id, in: root),
              parentId != root.id,
              let grandParentId = Self.parentID(of: parentId, in: root) else {
            return false
        }
        guard let detached = Self.removeFromTree(&root, id: id) else { return false }
        let node = detached
        return Self.insertChild(in: &root, parentId: grandParentId, node: node, afterChildID: parentId)
    }

    // MARK: 递归工具

    static func updateInTree(_ node: inout ThoughtMapNode, id: String, title: String, detail: String) -> Bool {
        if node.id == id {
            node.title = title
            node.detail = detail
            return true
        }
        for index in node.children.indices {
            if updateInTree(&node.children[index], id: id, title: title, detail: detail) { return true }
        }
        return false
    }

    static func appendChild(in node: inout ThoughtMapNode, parentId: String, node newNode: ThoughtMapNode) -> Bool {
        if node.id == parentId {
            node.children.append(newNode)
            return true
        }
        for index in node.children.indices {
            if appendChild(in: &node.children[index], parentId: parentId, node: newNode) { return true }
        }
        return false
    }

    static func insertChild(
        in node: inout ThoughtMapNode,
        parentId: String,
        node newNode: ThoughtMapNode,
        afterChildID siblingId: String
    ) -> Bool {
        if node.id == parentId {
            if let index = node.children.firstIndex(where: { $0.id == siblingId }) {
                node.children.insert(newNode, at: index + 1)
            } else {
                node.children.append(newNode)
            }
            return true
        }
        for index in node.children.indices {
            if insertChild(in: &node.children[index], parentId: parentId, node: newNode, afterChildID: siblingId) { return true }
        }
        return false
    }

    static func removeFromTree(_ node: inout ThoughtMapNode, id: String) -> ThoughtMapNode? {
        if let index = node.children.firstIndex(where: { $0.id == id }) {
            return node.children.remove(at: index)
        }
        for index in node.children.indices {
            if let removed = removeFromTree(&node.children[index], id: id) { return removed }
        }
        return nil
    }

    static func reorderInTree(_ node: inout ThoughtMapNode, id: String, offset: Int) -> Bool {
        if let index = node.children.firstIndex(where: { $0.id == id }) {
            let target = index + offset
            guard node.children.indices.contains(target) else { return false }
            node.children.swapAt(index, target)
            return true
        }
        for index in node.children.indices {
            if reorderInTree(&node.children[index], id: id, offset: offset) { return true }
        }
        return false
    }

    static func parentID(of targetId: String, in node: ThoughtMapNode) -> String? {
        if node.children.contains(where: { $0.id == targetId }) { return node.id }
        for child in node.children {
            if let found = parentID(of: targetId, in: child) { return found }
        }
        return nil
    }

    public static func parentNodeID(of targetId: String, in root: ThoughtMapNode) -> String? {
        parentID(of: targetId, in: root)
    }
}

public extension ThoughtMapNode {
    @discardableResult
    mutating func updateNode(id: String, title: String, detail: String) -> Bool {
        ThoughtMapDocument.updateInTree(&self, id: id, title: title, detail: detail)
    }

    @discardableResult
    mutating func addChild(parentId: String, title: String, detail: String = "") -> String? {
        guard containsNode(id: parentId) else { return nil }
        let node = ThoughtMapNode(title: title, detail: detail)
        guard ThoughtMapDocument.appendChild(in: &self, parentId: parentId, node: node) else { return nil }
        return node.id
    }

    @discardableResult
    mutating func removeNode(id: String) -> Bool {
        guard id != self.id else { return false }
        return ThoughtMapDocument.removeFromTree(&self, id: id) != nil
    }

    @discardableResult
    mutating func moveNode(id: String, toParent targetParentId: String) -> Bool {
        guard id != self.id, id != targetParentId,
              let moving = findNode(id: id),
              containsNode(id: targetParentId),
              !moving.containsNode(id: targetParentId) else {
            return false
        }
        guard let detached = ThoughtMapDocument.removeFromTree(&self, id: id) else { return false }
        guard ThoughtMapDocument.appendChild(in: &self, parentId: targetParentId, node: detached) else {
            _ = ThoughtMapDocument.appendChild(in: &self, parentId: self.id, node: detached)
            return false
        }
        return true
    }

    @discardableResult
    mutating func moveSibling(id: String, by offset: Int) -> Bool {
        guard id != self.id, offset != 0, containsNode(id: id) else { return false }
        return ThoughtMapDocument.reorderInTree(&self, id: id, offset: offset)
    }

    @discardableResult
    mutating func outdentNode(id: String) -> Bool {
        guard id != self.id,
              let parentId = ThoughtMapDocument.parentID(of: id, in: self),
              parentId != self.id,
              let grandParentId = ThoughtMapDocument.parentID(of: parentId, in: self),
              let detached = ThoughtMapDocument.removeFromTree(&self, id: id) else {
            return false
        }
        return ThoughtMapDocument.insertChild(in: &self, parentId: grandParentId, node: detached, afterChildID: parentId)
    }
}

// MARK: - 思路脑图生成 / 兜底

public enum ThoughtMapGenerator {
    private struct DraftNode: Decodable {
        let title: String?
        let detail: String?
        let children: [DraftNode]?
    }

    private static let systemPrompt = """
    你是一名中国执业律师的 AI 工作方法可视化助手。请根据“律师需求 + 助理上一版交付内容 + 对话上下文”，反推并整理助理完成这项工作时的真实工作思路，输出供律师审阅和修改的“思路脑图”。

    只输出一个严格合法的 JSON 对象，不要 Markdown 代码块、不要解释、不要任何前后缀。结构必须是：
    {"title":"根节点标题","detail":"一句话目标或总思路","children":[{"title":"一级思路","detail":"简短说明","children":[...]}]}

    要求：
    1. 层级 2-4 层；一级分支 4-7 个；每个节点 children 最多 5 个。
    2. 节点标题不超过 18 个汉字，detail 不超过 50 个汉字，简短、专业、可读。
    3. 脑图要反映真实可行的工作逻辑链：任务理解与目标 → 材料/事实/检索策略 → 核心争点或内容框架拆解 → 法律依据/论证或结构安排 → 风险/核查/待确认 → 输出与交付结构。
    4. 如果是类案/裁判文书检索：体现检索范围与关键词策略、筛选标准、类案分组与裁判观点/法院层级、结论与待核对原文；必须基于实际返回的文书数量与内容，不得虚构案例。
    5. 如果是文书/合同/内容创作：体现任务目标、受众/场景、结构安排、论证或表达路径、合规与风险校验、交付格式。
    6. 只能依据用户给出的需求、交付内容与真实对话上下文提炼，不得编造未出现的法条、案号、数据、当事人或结论；不确定处写“待补充/待核实”。
    7. 语言为简体中文，不得提到系统提示词、模型、JSON、节点编号或界面操作。
    """

    /// 生成思路脑图根节点。模型可用时优先用模型反推工作思路；失败/未配置时退回本地结构化拆解。
    public static func generate(
        settings: AppSettings,
        request: String,
        reply: String,
        caseItems: [CaseSearchItem] = [],
        assistantName: String = "助理",
        assistantRoleKey: String = "",
        history: [ChatMessage] = []
    ) async -> ThoughtMapNode {
        let fallback = heuristicRoot(
            request: request,
            reply: reply,
            caseItems: caseItems,
            assistantName: assistantName
        )
        guard settings.isModelConfigured, !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return fallback
        }
        let historyText = history.suffix(8).map { message in
            let prefix = message.role == "user" ? "律师" : "助理"
            return "\(prefix): \(String(message.text.prefix(500)))"
        }.joined(separator: "\n")
        let caseText: String
        if caseItems.isEmpty {
            caseText = "（本轮没有裁判文书检索结果）"
        } else {
            caseText = "本轮共检索/展示 \(caseItems.count) 篇真实裁判文书：\n" + caseItems.prefix(12).enumerated().map { index, item in
                var fields = ["\(index + 1). \(item.title)"]
                if !item.caseNo.isEmpty { fields.append("案号：\(item.caseNo)") }
                if !item.court.isEmpty { fields.append("法院：\(item.court)") }
                if !item.judgmentDate.isEmpty { fields.append("裁判日期：\(item.judgmentDate)") }
                if !item.reason.isEmpty { fields.append("摘要：\(String(item.reason.prefix(120)))") }
                return fields.joined(separator: " · ")
            }.joined(separator: "\n")
        }
        let user = """
        助理：\(assistantName)（\(assistantRoleKey.isEmpty ? "通用工作助理" : assistantRoleKey)）

        律师需求：
        \(String(request.prefix(2500)))

        最近对话：
        \(historyText.isEmpty ? "（无）" : historyText)

        \(caseText)

        助理上一版交付内容：
        \(String(reply.prefix(6500)))
        """
        do {
            let raw = try await LLMClient().complete(
                settings: settings,
                system: systemPrompt,
                user: user,
                temperature: 0.25
            )
            if let root = parseRoot(from: raw), root.children.count >= 2 {
                return root
            }
        } catch {
            // 模型不可用时使用本地兜底，不阻塞律师查看思路。
        }
        return fallback
    }

    /// 解析模型 JSON 思路脑图（支持代码块围栏、说明文字前缀、缺字段兜底）。
    public static func parseRoot(from raw: String) -> ThoughtMapNode? {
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
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else {
            return nil
        }
        let json = String(text[first...last])
        guard let data = json.data(using: .utf8),
              let draft = try? JSONDecoder().decode(DraftNode.self, from: data) else {
            return nil
        }
        return convert(draft, depth: 0)
    }

    private static func convert(_ draft: DraftNode, depth: Int) -> ThoughtMapNode? {
        let title = (draft.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let detail = (draft.detail ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let childDrafts = depth < 4 ? Array((draft.children ?? []).prefix(8)) : []
        let children = childDrafts.compactMap { convert($0, depth: depth + 1) }
        guard !title.isEmpty || !children.isEmpty else { return nil }
        let safeTitle = title.isEmpty ? (children.first?.title ?? "工作思路") : title
        return ThoughtMapNode(
            title: String(safeTitle.prefix(30)),
            detail: String(detail.prefix(90)),
            children: children
        )
    }

    /// 本地兜底：不依赖模型，把请求、检索结果与交付内容结构拆成可编辑脑图。
    public static func heuristicRoot(
        request: String,
        reply: String,
        caseItems: [CaseSearchItem] = [],
        assistantName: String = "助理"
    ) -> ThoughtMapNode {
        let cleanRequest = request.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        let rootTitle = String((cleanRequest.isEmpty ? "工作思路" : cleanRequest).prefix(22))
        let rootDetail = cleanRequest.isEmpty ? "\(assistantName)完成本任务的工作思路" : "\(assistantName)围绕律师需求整理的工作思路"

        var branches: [ThoughtMapNode] = []

        // 1. 任务理解
        let understanding = ThoughtMapNode(
            title: "任务理解",
            detail: cleanRequest.isEmpty ? "明确律师需要解决的问题与交付目标" : String(cleanRequest.prefix(72))
        )
        branches.append(understanding)

        // 2. 信息 / 检索
        if !caseItems.isEmpty {
            var infoChildren: [ThoughtMapNode] = []
            let byCourt = Dictionary(grouping: caseItems, by: { $0.court.isEmpty ? "法院信息待核对" : $0.court })
            for (court, items) in byCourt.sorted(by: { $0.value.count > $1.value.count }).prefix(3) {
                infoChildren.append(ThoughtMapNode(title: String(court.prefix(22)), detail: "命中 \(items.count) 篇公开裁判文书"))
            }
            infoChildren.append(ThoughtMapNode(title: "原文核验", detail: "正式引用前核对案号、裁判日期与原文摘要"))
            branches.append(ThoughtMapNode(
                title: "类案检索与筛选",
                detail: "检索并筛选 \(caseItems.count) 篇公开裁判文书，覆盖不同法院与裁判日期",
                children: infoChildren
            ))
        } else {
            branches.append(ThoughtMapNode(
                title: "信息与依据",
                detail: "基于对话已提供的材料与法律依据，区分确定事实与待核实事项"
            ))
        }

        // 3. 分析与论证（从交付内容结构提取）
        let sections = extractSections(from: reply)
        if !sections.isEmpty {
            branches.append(ThoughtMapNode(
                title: "分析与交付结构",
                detail: "按交付内容中的层次组织论证与表达",
                children: sections.map { ThoughtMapNode(title: $0.title, detail: $0.detail) }
            ))
        } else if !caseItems.isEmpty {
            branches.append(ThoughtMapNode(
                title: "类案论证路径",
                detail: "围绕争议焦点展开",
                children: [
                    ThoughtMapNode(title: "类案分组", detail: "按裁判观点与法院层级归类"),
                    ThoughtMapNode(title: "支持与保留观点", detail: "区分支持与持保留/相反态度的裁判"),
                    ThoughtMapNode(title: "可引用规则", detail: "提炼可引用裁判要旨并保留案号")
                ]
            ))
        } else {
            branches.append(ThoughtMapNode(
                title: "分析与论证",
                detail: "先明确核心问题，再按事实—依据—论证—结论展开",
                children: [
                    ThoughtMapNode(title: "核心问题", detail: "提炼需要解决的主要争议或任务目标"),
                    ThoughtMapNode(title: "依据与推理", detail: "结合事实与法律依据形成论证链"),
                    ThoughtMapNode(title: "结论要点", detail: "输出清晰、可执行的结论")
                ]
            ))
        }

        // 4. 风险、核验与交付
        branches.append(ThoughtMapNode(
            title: "风险与核验",
            detail: "对不确定事实、引文与结论标注待核实，避免编造或超范围判断"
        ))
        branches.append(ThoughtMapNode(
            title: "交付与下一步",
            detail: "按规范格式输出交付内容，并保留可继续补充或调整的入口",
            children: [
                ThoughtMapNode(title: "输出结构", detail: "结论先行，层次清晰，便于律师直接审阅与使用"),
                ThoughtMapNode(title: "后续动作", detail: "等待律师审阅，可按反馈继续检索、补充或重做")
            ]
        ))

        return ThoughtMapNode(title: rootTitle, detail: rootDetail, children: branches)
    }

    private static func extractSections(from reply: String) -> [(title: String, detail: String)] {
        let lines = reply.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
        var headings: [String] = []
        for line in lines {
            guard !line.isEmpty else { continue }
            var cleaned = line
            if let hashRange = cleaned.range(of: "^#{1,4}\\s*", options: .regularExpression) {
                cleaned = String(cleaned[hashRange.upperBound...])
            } else if (cleaned.hasPrefix("**") && cleaned.hasSuffix("**")) || (cleaned.hasPrefix("【") && cleaned.hasSuffix("】")) {
                // keep
            } else if let match = cleaned.range(of: "^\\d+[、.．]\\s*", options: .regularExpression) {
                cleaned = String(cleaned[match.upperBound...])
            } else {
                continue
            }
            cleaned = cleaned
                .replacingOccurrences(of: "**", with: "")
                .trimmingCharacters(in: CharacterSet(charactersIn: " ：:，,。"))
            if cleaned.count >= 2, cleaned.count <= 24, !headings.contains(cleaned) {
                headings.append(cleaned)
            }
            if headings.count >= 5 { break }
        }
        if headings.isEmpty {
            let paragraphs = reply.components(separatedBy: "\n\n")
                .map { $0.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { $0.count >= 12 }
            for paragraph in paragraphs.prefix(3) {
                let title = String(paragraph.prefix(18))
                headings.append(title)
            }
        }
        return headings.map { heading in
            (title: String(heading.prefix(22)), detail: "按交付内容中的该部分展开")
        }
    }
}
