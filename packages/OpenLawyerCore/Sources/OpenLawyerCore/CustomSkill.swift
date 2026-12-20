import Foundation

// MARK: - 律师自定义技能

/// 律师在本地创建的自定义技能，随应用保存在本机数据库，不依赖任何第三方仓库。
public struct CustomSkill: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var summary: String
    public var body: String
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: String = "custom-\(UUID().uuidString)",
        name: String,
        summary: String = "",
        body: String,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.body = body
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// 转成技能库统一展示/调用模型。
    public var domain: LegalSkill {
        LegalSkill(
            id: id,
            name: name,
            category: "custom",
            categoryName: "我的技能",
            summary: summary.isEmpty ? "律师自定义技能" : summary,
            description: summary,
            body: body,
            scripts: [],
            references: [],
            hasEvals: false,
            source: LegalSkillSource(
                name: "我的自定义技能",
                url: "",
                commit: "local",
                commitDate: "",
                license: "本地保存",
                copyright: ""
            )
        )
    }
}
