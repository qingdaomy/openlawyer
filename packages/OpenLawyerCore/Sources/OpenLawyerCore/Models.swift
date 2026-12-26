import Foundation

// MARK: - Trust

public enum TrustLevel: String, Codable, CaseIterable, Sendable {
    case assist
    case auto

    public var label: String {
        switch self {
        case .assist: return "协助"
        case .auto: return "自动"
        }
    }

    public var detail: String {
        switch self {
        case .assist: return "出草稿，等你确认"
        case .auto: return "仅白名单动作自动执行"
        }
    }
}

// MARK: - Assistant

public struct Assistant: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var roleKey: String
    public var name: String
    public var symbol: String
    public var tagline: String
    public var trustLevel: TrustLevel
    public var enabled: Bool
    public var sortOrder: Int
    public var currentTask: String
    public var nextTask: String
    public var lastActiveAt: Date?
    public var autoDays: String
    public var autoStart: String
    public var autoEnd: String
    public var autoCadence: String

    public init(
        id: String,
        roleKey: String,
        name: String,
        symbol: String,
        tagline: String,
        trustLevel: TrustLevel = .assist,
        enabled: Bool = true,
        sortOrder: Int = 0,
        currentTask: String = "",
        nextTask: String = "",
        lastActiveAt: Date? = nil,
        autoDays: String = "工作日",
        autoStart: String = "09:00",
        autoEnd: String = "18:00",
        autoCadence: String = "每小时"
    ) {
        self.id = id
        self.roleKey = roleKey
        self.name = name
        self.symbol = symbol
        self.tagline = tagline
        self.trustLevel = trustLevel
        self.enabled = enabled
        self.sortOrder = sortOrder
        self.currentTask = currentTask
        self.nextTask = nextTask
        self.lastActiveAt = lastActiveAt
        self.autoDays = autoDays
        self.autoStart = autoStart
        self.autoEnd = autoEnd
        self.autoCadence = autoCadence
    }

    public var autoWindowLabel: String {
        "\(autoDays) \(autoStart)–\(autoEnd) · \(autoCadence)"
    }
}

// MARK: - Contact

public struct Contact: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var company: String
    public var phone: String
    public var wechat: String
    public var email: String
    public var type: String
    public var tags: String
    public var source: String
    public var note: String
    public var createdAt: Date
    /// 客户阶段：潜在客户 / 在谈 / 在办 / 已结案 / 长期维护
    public var stage: String
    /// 维护周期（天）：每 N 天需要主动维护一次
    public var followupCycleDays: Int
    /// 最近一次有效联系时间
    public var lastContactAt: Date?
    /// 下次维护日期，由最近联系时间 + 维护周期计算并持久化
    public var nextFollowupAt: Date?
    public var updatedAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        company: String = "",
        phone: String = "",
        wechat: String = "",
        email: String = "",
        type: String = "个人客户",
        tags: String = "",
        source: String = "手动录入",
        note: String = "",
        createdAt: Date = Date(),
        stage: String = "潜在客户",
        followupCycleDays: Int = 30,
        lastContactAt: Date? = nil,
        nextFollowupAt: Date? = nil,
        updatedAt: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.company = company
        self.phone = phone
        self.wechat = wechat
        self.email = email
        self.type = type
        self.tags = tags
        self.source = source
        self.note = note
        self.createdAt = createdAt
        self.stage = stage
        self.followupCycleDays = max(1, followupCycleDays)
        self.lastContactAt = lastContactAt
        if let nextFollowupAt {
            self.nextFollowupAt = nextFollowupAt
        } else {
            let base = lastContactAt ?? createdAt
            self.nextFollowupAt = Calendar.current.date(byAdding: .day, value: max(1, followupCycleDays), to: base)
        }
        self.updatedAt = updatedAt ?? createdAt
    }

    public var displayCompany: String {
        company.isEmpty ? "—" : company
    }

    public var isFollowupDue: Bool {
        guard let nextFollowupAt else { return false }
        return nextFollowupAt <= Date()
    }

    public var effectiveLastContact: Date {
        lastContactAt ?? createdAt
    }
}

public struct Matter: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var contactId: String
    public var title: String
    public var category: String
    /// 咨询 / 在谈 / 在办 / 待开庭 / 已结案
    public var stage: String
    /// active / closed
    public var status: String
    public var court: String
    public var caseNo: String
    public var summary: String
    public var nextDeadlineAt: Date?
    public var createdAt: Date
    public var updatedAt: Date
    public var closedAt: Date?

    public init(
        id: String = UUID().uuidString,
        contactId: String = "",
        title: String,
        category: String = "其他",
        stage: String = "在办",
        status: String = "active",
        court: String = "",
        caseNo: String = "",
        summary: String = "",
        nextDeadlineAt: Date? = nil,
        createdAt: Date = Date(),
        updatedAt: Date? = nil,
        closedAt: Date? = nil
    ) {
        self.id = id
        self.contactId = contactId
        self.title = title
        self.category = category
        self.stage = stage
        self.status = status
        self.court = court
        self.caseNo = caseNo
        self.summary = summary
        self.nextDeadlineAt = nextDeadlineAt
        self.createdAt = createdAt
        self.updatedAt = updatedAt ?? createdAt
        self.closedAt = closedAt
    }

    public var isActive: Bool { status != "closed" }
}

// MARK: - Knowledge

public struct KnowledgeDocument: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var type: String
    public var body: String
    public var tags: String
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        title: String,
        type: String = "范本",
        body: String = "",
        tags: String = "",
        createdAt: Date = Date()
    ) {
        self.id = id
        self.title = title
        self.type = type
        self.body = body
        self.tags = tags
        self.createdAt = createdAt
    }
}

public struct RecipeVariable: Codable, Hashable, Sendable, Identifiable {
    public var key: String
    public var label: String
    public var placeholder: String
    public var multiline: Bool

    public var id: String { key }

    public init(key: String, label: String, placeholder: String = "", multiline: Bool = false) {
        self.key = key
        self.label = label
        self.placeholder = placeholder
        self.multiline = multiline
    }
}

public struct Recipe: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var name: String
    public var scenario: String
    public var prompt: String
    public var variables: [RecipeVariable]
    public var checklist: [String]
    public var version: Int
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        name: String,
        scenario: String,
        prompt: String,
        variables: [RecipeVariable],
        checklist: [String],
        version: Int = 1,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.scenario = scenario
        self.prompt = prompt
        self.variables = variables
        self.checklist = checklist
        self.version = version
        self.createdAt = createdAt
    }
}

public struct GenerationRun: Identifiable, Codable, Sendable {
    public var id: String
    public var recipeId: String
    public var recipeName: String
    public var inputs: [String: String]
    public var output: String
    public var model: String
    public var status: String
    public var createdAt: Date

    public init(
        id: String = UUID().uuidString,
        recipeId: String,
        recipeName: String,
        inputs: [String: String],
        output: String,
        model: String,
        status: String,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.recipeId = recipeId
        self.recipeName = recipeName
        self.inputs = inputs
        self.output = output
        self.model = model
        self.status = status
        self.createdAt = createdAt
    }
}

// MARK: - Work

public struct WorkEvent: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    public var kind: String
    public var assistantId: String
    public var start: Date
    public var end: Date
    public var contactId: String
    public var matterId: String
    /// scheduled / done / cancelled
    public var status: String
    public var location: String
    /// manual / ai / contract
    public var source: String

    public init(
        id: String = UUID().uuidString,
        title: String,
        detail: String = "",
        kind: String = "schedule",
        assistantId: String = "schedule",
        start: Date,
        end: Date,
        contactId: String = "",
        matterId: String = "",
        status: String = "scheduled",
        location: String = "",
        source: String = "manual"
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.kind = kind
        self.assistantId = assistantId
        self.start = start
        self.end = end
        self.contactId = contactId
        self.matterId = matterId
        self.status = status
        self.location = location
        self.source = source
    }

    public var isDone: Bool { status == "done" }
    public var isCancelled: Bool { status == "cancelled" }
}

public struct Approval: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var detail: String
    public var kind: String
    public var status: String
    public var createdAt: Date
    public var decidedAt: Date?

    public init(
        id: String = UUID().uuidString,
        title: String,
        detail: String,
        kind: String,
        status: String = "pending",
        createdAt: Date = Date(),
        decidedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.detail = detail
        self.kind = kind
        self.status = status
        self.createdAt = createdAt
        self.decidedAt = decidedAt
    }

    public var isPending: Bool { status == "pending" }
}

public struct BriefSection: Codable, Hashable, Sendable, Identifiable {
    public var id: String { title }
    public var title: String
    public var body: String
    public var kind: String

    public init(title: String, body: String, kind: String) {
        self.title = title
        self.body = body
        self.kind = kind
    }
}

public struct Brief: Codable, Sendable {
    public var date: String
    public var sections: [BriefSection]
    public var createdAt: Date

    public init(date: String, sections: [BriefSection], createdAt: Date = Date()) {
        self.date = date
        self.sections = sections
        self.createdAt = createdAt
    }
}

public struct ChatMessage: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var role: String
    public var assistantId: String?
    public var text: String
    /// 仅用于模型上下文的完整内容（例如上传文档的完整文本）；为空时使用 text。
    /// UI 和任务标题只展示 text 的简洁摘要，避免把整份 Excel/文档塞进聊天气泡。
    public var contextText: String?
    public var createdAt: Date
    public var mediaPath: String?
    public var mediaKind: String?
    public var threadId: String
    /// 一条需求/任务的根消息 ID；同一任务的追问与助理回复共享同一个 taskId。
    public var taskId: String?
    /// 助理消息显式指定的下一步快捷回复；为空数组表示不展示快捷回复，nil 表示按文本推断。
    public var quickReplies: [String]?
    /// 裁判文书网检索命中的文书列表；用于在对话气泡内展示可点击标题列表与复选分析。
    public var caseItems: [CaseSearchItem]?

    public init(
        id: String = UUID().uuidString,
        role: String,
        assistantId: String? = nil,
        text: String,
        contextText: String? = nil,
        createdAt: Date = Date(),
        mediaPath: String? = nil,
        mediaKind: String? = nil,
        threadId: String = "group",
        taskId: String? = nil,
        quickReplies: [String]? = nil,
        caseItems: [CaseSearchItem]? = nil
    ) {
        self.id = id
        self.role = role
        self.assistantId = assistantId
        self.text = text
        self.contextText = contextText
        self.createdAt = createdAt
        self.mediaPath = mediaPath
        self.mediaKind = mediaKind
        self.threadId = threadId
        self.taskId = taskId
        self.quickReplies = quickReplies
        self.caseItems = caseItems
    }
}

// MARK: - Settings

public struct AppSettings: Codable, Sendable, Equatable {
    public var lawyerName: String
    public var firmName: String
    public var baseURL: String
    public var model: String
    public var apiKey: String
    public var autoPublish: Bool
    public var dailyIntelLimit: Int
    public var practiceAreas: [String]?
    /// 今日热点抓取设置：按方向筛选（默认社会新闻，可多选/自定义）；本周/当天；默认最多 5 条，范围 1-20。
    public var hotTopicPlatforms: [String]?
    public var hotTopicRange: String?
    public var hotTopicLimit: Int?
    public var hotTopicDirections: [String]?
    public var hotTopicCustomDirections: String?
    /// 当前执业法域（国家/地区代码，如 cn/hk/sg/my/th/vn/id/ph/jp/kr/ae/us/uk/au）；默认中国大陆。
    public var legalRegion: String?

    public init(
        lawyerName: String = "律师",
        firmName: String = "",
        baseURL: String = "",
        model: String = "",
        apiKey: String = "",
        autoPublish: Bool = true,
        dailyIntelLimit: Int = 5,
        practiceAreas: [String]? = nil,
        hotTopicPlatforms: [String]? = nil,
        hotTopicRange: String? = nil,
        hotTopicLimit: Int? = nil,
        hotTopicDirections: [String]? = nil,
        hotTopicCustomDirections: String? = nil,
        legalRegion: String? = nil
    ) {
        self.lawyerName = lawyerName
        self.firmName = firmName
        self.baseURL = baseURL
        self.model = model
        self.apiKey = apiKey
        self.autoPublish = autoPublish
        self.dailyIntelLimit = dailyIntelLimit
        self.practiceAreas = practiceAreas
        self.hotTopicPlatforms = hotTopicPlatforms
        self.hotTopicRange = hotTopicRange
        self.hotTopicLimit = hotTopicLimit
        self.hotTopicDirections = hotTopicDirections
        self.hotTopicCustomDirections = hotTopicCustomDirections
        self.legalRegion = legalRegion
    }

    public var effectiveLegalRegion: String {
        LegalRegions.region(code: legalRegion).code
    }

    public static let defaultHotTopicPlatforms: [String] = ["douyin", "xiaohongshu", "wechat", "kuaishou"]
    public static let defaultHotTopicDirections: [String] = ["社会新闻"]

    public var effectiveHotTopicPlatforms: [String] {
        let values = hotTopicPlatforms ?? Self.defaultHotTopicPlatforms
        return values.filter { !$0.isEmpty }
    }

    public var effectiveHotTopicDirections: [String] {
        var result: [String] = []
        func append(_ raw: String) {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, !result.contains(value) else { return }
            result.append(value)
        }
        let presets = hotTopicDirections ?? Self.defaultHotTopicDirections
        presets.forEach(append)
        let custom = (hotTopicCustomDirections ?? "")
            .components(separatedBy: CharacterSet(charactersIn: "，,、;；\n"))
        custom.forEach(append)
        return result.isEmpty ? Self.defaultHotTopicDirections : result
    }

    public var effectiveHotTopicRange: String {
        hotTopicRange == "today" ? "today" : "week"
    }

    public var effectiveHotTopicLimit: Int {
        min(max(hotTopicLimit ?? 5, 1), 20)
    }

    /// 模型接口地址、模型名称与 API Key 均由律师自行填写；应用不预置自有模型地址。
    public var isModelConfigured: Bool {
        !baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public static let `default` = AppSettings()
}
