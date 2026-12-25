import Foundation

public enum SmartSearchDestination: String, Sendable, Equatable {
    case evidenceReading
    case legalDocuments
    case caseSearch
    case document
    case contractStudio
    case visualization
    case recipes
    case runs
    case lawSearch
    case contentTask
    case contentOverview
    case clients
    case calendar
    case deliverables
    case knowledge
    case chat
    case general
}

public struct SmartSearchRoute: Sendable, Equatable {
    public let destination: SmartSearchDestination
    public let title: String
    public let subtitle: String
    public let target: String?
    public let isWorkRelated: Bool

    public init(
        destination: SmartSearchDestination,
        title: String,
        subtitle: String,
        target: String? = nil,
        isWorkRelated: Bool = true
    ) {
        self.destination = destination
        self.title = title
        self.subtitle = subtitle
        self.target = target
        self.isWorkRelated = isWorkRelated
    }
}

/// 工作台意图识别结果：当识别不唯一/置信度不足时，UI 可弹出确认框让律师二次选择。
public struct SmartSearchIntentAnalysis: Sendable, Equatable {
    public let route: SmartSearchRoute
    public let isAmbiguous: Bool
    public let candidates: [SmartSearchRoute]
    public let note: String

    public init(
        route: SmartSearchRoute,
        isAmbiguous: Bool,
        candidates: [SmartSearchRoute],
        note: String = ""
    ) {
        self.route = route
        self.isAmbiguous = isAmbiguous
        self.candidates = candidates
        self.note = note
    }
}

/// 工作台第一智能搜索：把律师的自然语言输入自动识别为对应办案/知识模块或助理任务。
public enum SmartSearchRouter {
    private struct Bucket {
        var route: SmartSearchRoute
        var weight: Int
        var priority: Int
    }

    private static func containsAny(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains($0) }
    }

    private static let destinationPriority: [SmartSearchDestination: Int] = [
        .legalDocuments: 1,
        .evidenceReading: 2,
        .contractStudio: 3,
        .visualization: 4,
        .lawSearch: 5,
        .caseSearch: 6,
        .knowledge: 7,
        .recipes: 8,
        .runs: 9,
        .deliverables: 10,
        .calendar: 11,
        .clients: 12,
        .contentTask: 13,
        .contentOverview: 14,
        .chat: 15,
        .general: 16
    ]

    private static func route(
        destination: SmartSearchDestination,
        target: String? = nil,
        text: String = "",
        titleOverride: String? = nil,
        subtitleOverride: String? = nil,
        isWorkRelated: Bool = true
    ) -> SmartSearchRoute {
        if let titleOverride, let subtitleOverride {
            return SmartSearchRoute(
                destination: destination,
                title: titleOverride,
                subtitle: subtitleOverride,
                target: target,
                isWorkRelated: isWorkRelated
            )
        }
        switch destination {
        case .evidenceReading:
            return SmartSearchRoute(
                destination: .evidenceReading,
                title: "证据阅卷",
                subtitle: "进入办案 → 阅卷：整理证据材料 · 证据清单 · 时间轴",
                target: target
            )
        case .legalDocuments:
            return SmartSearchRoute(
                destination: .legalDocuments,
                title: "文书起草",
                subtitle: "进入办案 → 文书：AI智能文书 / 要素式示范文本，选择模板起草",
                target: target ?? "doc-templates"
            )
        case .caseSearch:
            return SmartSearchRoute(
                destination: .caseSearch,
                title: "案例检索 · 裁判文书网",
                subtitle: "进入知识 → 案例：用本人浏览器会话检索裁判文书",
                target: target ?? "cases"
            )
        case .document:
            return SmartSearchRoute(
                destination: .document,
                title: "小文 · 文书起草与审查",
                subtitle: "文书起草、合同审查、法条与案例分析",
                target: target
            )
        case .contractStudio:
            return SmartSearchRoute(
                destination: .contractStudio,
                title: "合同起草",
                subtitle: "进入办案 → 合同：标准模板、律师范本与 AI 诊断",
                target: target ?? "contracts"
            )
        case .visualization:
            return SmartSearchRoute(
                destination: .visualization,
                title: "诉讼可视化",
                subtitle: "进入办案 → 可视化：时间轴、案件看板、关系图与对抗图",
                target: target ?? "visualization"
            )
        case .recipes:
            return SmartSearchRoute(
                destination: .recipes,
                title: "交付配方",
                subtitle: "进入办案 → 配方：复用常用交付流程",
                target: target ?? "recipes"
            )
        case .runs:
            return SmartSearchRoute(
                destination: .runs,
                title: "出稿记录",
                subtitle: "进入办案 → 出稿：历史成稿与执行记录",
                target: target ?? "runs"
            )
        case .lawSearch:
            return SmartSearchRoute(
                destination: .lawSearch,
                title: "法规检索 · 离线法规库",
                subtitle: "进入知识 → 法规：检索现行有效条文与司法解释",
                target: target ?? "laws"
            )
        case .contentTask:
            return SmartSearchRoute(
                destination: .contentTask,
                title: "小媒 · 内容制作",
                subtitle: "选题、文案、成片、海报与多平台发布",
                target: target
            )
        case .contentOverview:
            return SmartSearchRoute(
                destination: .contentOverview,
                title: "内容发布",
                subtitle: "今日选题、平台数据与发布管理",
                target: target
            )
        case .clients:
            return SmartSearchRoute(
                destination: .clients,
                title: "客户与事项",
                subtitle: "客户档案、维护队列与在办事项",
                target: target
            )
        case .calendar:
            return SmartSearchRoute(
                destination: .calendar,
                title: "日历与日程",
                subtitle: "查看日程、安排预约、管理期限",
                target: target
            )
        case .deliverables:
            return SmartSearchRoute(
                destination: .deliverables,
                title: "交付与工作文档",
                subtitle: "海报、PPT、H5、Word/PDF 与历史交付",
                target: target
            )
        case .knowledge:
            switch target {
            case "experts":
                return SmartSearchRoute(
                    destination: .knowledge,
                    title: "专家工作流",
                    subtitle: "进入知识 → 专家：专家工作流",
                    target: "experts"
                )
            case "documents":
                return SmartSearchRoute(
                    destination: .knowledge,
                    title: "我的文档",
                    subtitle: "进入知识 → 文档：个人范本与文书",
                    target: "documents"
                )
            default:
                return SmartSearchRoute(
                    destination: .knowledge,
                    title: "技能库",
                    subtitle: "进入知识 → 技能：开源法律技能库",
                    target: "skills"
                )
            }
        case .chat:
            return SmartSearchRoute(
                destination: .chat,
                title: "小律 · 综合法律事务",
                subtitle: "法律分析、任务拆解与助理协同",
                target: target
            )
        case .general:
            return SmartSearchRoute(
                destination: .general,
                title: "通用对话",
                subtitle: "未识别为特定法律业务，将由小律助手继续处理",
                target: target,
                isWorkRelated: false
            )
        }
    }

    private static func generalRoute() -> SmartSearchRoute {
        route(destination: .general)
    }

    private static func chatRoute() -> SmartSearchRoute {
        route(destination: .chat)
    }

    /// 返回完整意图分析（含候选模块与是否需要二次确认）。
    public static func analyze(_ raw: String) -> SmartSearchIntentAnalysis? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }

        if text.hasPrefix("@") {
            let r = SmartSearchRoute(
                destination: .chat,
                title: "指定助理对话",
                subtitle: "直接点名助理处理当前任务"
            )
            return SmartSearchIntentAnalysis(route: r, isAmbiguous: false, candidates: [r])
        }
        if text.hasPrefix("/") {
            let r = SmartSearchRoute(
                destination: .knowledge,
                title: "技能与专家",
                subtitle: "从知识中心调用技能或专家工作流",
                target: "skills"
            )
            return SmartSearchIntentAnalysis(route: r, isAmbiguous: false, candidates: [r])
        }

        var buckets: [String: Bucket] = [:]

        func add(
            _ destination: SmartSearchDestination,
            target: String? = nil,
            weight: Int,
            keywords: [String],
            title: String? = nil,
            subtitle: String? = nil,
            isWorkRelated: Bool = true
        ) {
            let hits = keywords.filter { text.contains($0) }.count
            guard hits > 0 else { return }
            let key = "\(destination.rawValue)|\(target ?? "")"
            let increment = weight + min(4, hits - 1)
            if var existing = buckets[key] {
                existing.weight += increment
                buckets[key] = existing
            } else {
                let r = route(
                    destination: destination,
                    target: target,
                    text: text,
                    titleOverride: title,
                    subtitleOverride: subtitle,
                    isWorkRelated: isWorkRelated
                )
                buckets[key] = Bucket(
                    route: r,
                    weight: increment,
                    priority: destinationPriority[destination] ?? 99
                )
            }
        }

        // 1. 文书起草（AI 智能文书 / 要素式文书）
        add(.legalDocuments, target: "doc-templates", weight: 12, keywords: [
            "起诉状", "答辩状", "上诉状", "再审申请书", "反诉状", "代理词", "辩护词", "质证意见",
            "证据清单", "律师函", "法律意见书", "意见书", "仲裁申请书", "保全申请书", "执行申请书",
            "支付令", "取保候审", "控告书", "公示催告", "离婚协议", "尽调报告", "尽职调查",
            "文书起草", "起草文书", "法律文书", "文书模板", "智能文书", "要素式文书", "要素式示范"
        ])
        add(.legalDocuments, target: "doc-templates", weight: 8, keywords: ["文书"])
        add(.legalDocuments, target: "doc-templates", weight: 6, keywords: [
            "起草", "撰写", "写一份", "写个", "帮我写", "生成文书"
        ])

        // 2. 合同起草 / 审查
        add(.contractStudio, target: "contracts", weight: 12, keywords: [
            "审查合同", "合同审查", "修改合同", "合同风险", "条款审查", "合同起草", "合同模板",
            "合同范本", "审合同", "改合同", "合同纠纷", "合同争议", "合同条款"
        ])
        if text.contains("合同") && containsAny(text, ["审查", "起草", "修改", "风险", "条款", "撰写", "写一份", "写个", "审阅", "看合同", "修改建议"]) {
            add(.contractStudio, target: "contracts", weight: 12, keywords: ["合同"])
        }
        let isShortContract = text.contains("合同") && text.count <= 12
        add(.contractStudio, target: "contracts", weight: isShortContract ? 8 : 4, keywords: ["合同"])
        add(.contractStudio, target: "contracts", weight: 3, keywords: ["协议"])

        // 3. 证据阅卷
        add(.evidenceReading, weight: 12, keywords: [
            "证据阅卷", "阅卷", "卷宗", "案卷", "整理证据", "证据材料", "证据目录",
            "证据分析", "证据审查", "阅卷分析", "质证"
        ])
        add(.evidenceReading, weight: 6, keywords: ["证据", "案件时间轴"])

        // 4. 诉讼可视化
        add(.visualization, target: "visualization", weight: 12, keywords: [
            "诉讼可视化", "可视化", "案件看板", "大事记", "法律关系图", "庭审对抗图", "统计图", "关系图"
        ])
        add(.visualization, target: "visualization", weight: 8, keywords: ["时间轴"])

        // 5. 法规检索
        add(.lawSearch, target: "laws", weight: 12, keywords: [
            "法条", "法规", "条文", "司法解释", "什么规定", "怎么规定", "如何规定",
            "法律规定", "现行有效", "查法条", "查法规", "检索法条", "法律依据"
        ])

        // 6. 案例检索
        add(.caseSearch, weight: 12, keywords: [
            "裁判文书", "案例检索", "类案", "判例", "类似案例", "类似判决",
            "查案例", "找案例", "查找案例", "相关案例", "裁判口径", "案号"
        ])
        add(.caseSearch, weight: 8, keywords: ["案例", "量刑"])

        // 7. 知识中心：技能 / 专家 / 文档
        add(.knowledge, target: "skills", weight: 10, keywords: ["技能库", "常用技能", "技能中心", "知识中心", "知识库"])
        add(.knowledge, target: "skills", weight: 9, keywords: ["技能"])
        add(.knowledge, target: "experts", weight: 10, keywords: ["专家工作流", "专家库"])
        add(.knowledge, target: "experts", weight: 9, keywords: ["专家"])
        add(.knowledge, target: "documents", weight: 10, keywords: ["我的文档", "文档库", "范本库", "知识文档", "个人文书"])
        add(.knowledge, target: "documents", weight: 9, keywords: ["文档"])
        add(.knowledge, target: "documents", weight: 7, keywords: ["范本", "文书库"])

        // 8. 配方 / 出稿
        add(.recipes, target: "recipes", weight: 10, keywords: ["交付配方", "配方", "复用交付", "流程配方"])
        add(.runs, target: "runs", weight: 10, keywords: ["出稿记录", "出稿", "历史成稿", "成稿记录"])

        // 9. 交付物
        add(.deliverables, weight: 8, keywords: ["交付物", "查看交付", "下载交付"])

        // 10. 内容与新媒体
        let contentWords = [
            "选题", "文案", "口播", "短视频", "成片", "抖音", "视频号", "小红书", "快手",
            "多平台发布", "新媒体", "评论", "配图", "封面", "海报", "ppt", "PPT", "h5", "H5"
        ]
        if containsAny(text, contentWords) {
            let actionWords = ["生成", "写", "做", "拍", "出", "制作", "发布", "选题", "文案", "口播", "成片", "配图", "封面", "海报"]
            let isAction = containsAny(text, actionWords)
            if isAction {
                add(.contentTask, weight: 8, keywords: contentWords)
            } else {
                add(.contentOverview, weight: 8, keywords: contentWords)
            }
        }
        if text.contains("视频") {
            add(.contentTask, weight: 8, keywords: ["视频"])
        }

        // 11. 日程 / 客户
        add(.calendar, weight: 9, keywords: [
            "日程", "日历", "开庭", "预约", "面谈", "开会", "期限", "排期", "提醒",
            "安排时间", "今天有什么安排", "明天有什么安排"
        ])
        add(.clients, weight: 8, keywords: [
            "客户", "联系人", "线索", "跟进", "维护", "回访", "待维护", "客户资料", "客户方案"
        ])

        let legalWords = [
            "法律", "律师", "案件", "案子", "当事人", "法院", "仲裁", "刑事", "民事", "行政",
            "赔偿", "纠纷", "责任", "起诉", "应诉", "执行", "破产", "合规", "股权",
            "劳动", "婚姻", "继承", "离婚", "交通事故", "知识产权", "诉讼", "辩护",
            "量刑", "法条", "合同", "证据", "期限", "保全", "调解", "再审", "上诉",
            "工伤", "欠款", "借贷", "担保", "违约", "侵权", "物业", "租赁", "遗嘱"
        ]
        let matchesLegalWords = containsAny(text, legalWords)
        if matchesLegalWords {
            add(.chat, weight: 5, keywords: legalWords)
        }

        let cleanLower = text.lowercased()
        let isGreeting = ["你好", "您好", "在吗", "早上好", "下午好", "晚上好", "hi", "hello", "嗨"]
            .contains { cleanLower.hasPrefix($0) } && text.count <= 12

        if buckets.isEmpty {
            if isGreeting {
                let r = generalRoute()
                return SmartSearchIntentAnalysis(route: r, isAmbiguous: false, candidates: [r])
            }
            let suggestions = defaultSuggestions()
            let fallback = suggestions.first ?? chatRoute()
            return SmartSearchIntentAnalysis(
                route: fallback,
                isAmbiguous: true,
                candidates: suggestions,
                note: "未明确识别到具体的办案或知识模块"
            )
        }

        let sorted = buckets.values.sorted { lhs, rhs in
            if lhs.weight != rhs.weight { return lhs.weight > rhs.weight }
            if lhs.priority != rhs.priority { return lhs.priority < rhs.priority }
            return lhs.route.title < rhs.route.title
        }
        let top = sorted[0]
        let gap = sorted.count > 1 ? top.weight - sorted[1].weight : 99
        let isClear = top.weight >= 8 && gap >= 4

        if isClear {
            return SmartSearchIntentAnalysis(
                route: top.route,
                isAmbiguous: false,
                candidates: [top.route],
                note: ""
            )
        }

        var candidates: [SmartSearchRoute] = []
        var seen = Set<String>()
        for bucket in sorted {
            let key = "\(bucket.route.destination.rawValue)|\(bucket.route.target ?? "")"
            guard seen.insert(key).inserted else { continue }
            candidates.append(bucket.route)
            if candidates.count >= 5 { break }
        }
        for fallback in defaultSuggestions() {
            let key = "\(fallback.destination.rawValue)|\(fallback.target ?? "")"
            guard candidates.count < 6, seen.insert(key).inserted else { continue }
            candidates.append(fallback)
        }
        return SmartSearchIntentAnalysis(
            route: top.route,
            isAmbiguous: true,
            candidates: candidates,
            note: "输入内容可能涉及多个工作模块，或其意图不够明确"
        )
    }

    private static func defaultSuggestions() -> [SmartSearchRoute] {
        [
            route(destination: .legalDocuments, target: "doc-templates"),
            route(destination: .evidenceReading),
            route(destination: .contractStudio, target: "contracts"),
            route(destination: .lawSearch, target: "laws"),
            route(destination: .caseSearch, target: "cases"),
            route(destination: .chat)
        ]
    }

    public static func route(for raw: String) -> SmartSearchRoute? {
        analyze(raw)?.route
    }

    public static func cleanedLawQuery(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = [
            "/", "查法条", "查法规", "检索法条", "检索法规", "查询法条", "法条查询", "法规查询",
            "司法解释", "法条", "法规", "查一下", "查一查", "查", "找一下", "找", "请问", "请", "帮我"
        ]
        var changed = true
        while changed {
            changed = false
            text = text.trimmingCharacters(in: CharacterSet(charactersIn: " ：:，,。；;、\n\t"))
            for prefix in prefixes where text.hasPrefix(prefix) {
                text = String(text.dropFirst(prefix.count))
                changed = true
                break
            }
        }
        for suffix in ["相关法条", "相关法规", "法条", "法规", "条文", "司法解释", "的规定", "怎么规定", "如何规定"] {
            if text.hasSuffix(suffix) && text.count > suffix.count {
                text = String(text.dropLast(suffix.count))
            }
        }
        return text.trimmingCharacters(in: CharacterSet(charactersIn: " ：:，,。；;、\n\t"))
    }
}
