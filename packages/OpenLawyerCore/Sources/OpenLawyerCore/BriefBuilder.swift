import Foundation

public enum BriefBuilder {
    public static func dateKey(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    public static func displayDate(_ date: Date = Date()) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M 月 d 日 EEEE"
        return formatter.string(from: date)
    }

    public static func build(store: Store, settings: AppSettings) -> Brief {
        let approvals = (try? store.approvals())?.filter(\.isPending) ?? []
        let contacts = (try? store.contacts()) ?? []
        let counts = (try? store.counts()) ?? (contacts: 0, documents: 0, recipes: 0)

        let approvalBody: String
        if approvals.isEmpty {
            approvalBody = "暂无待审批事项。"
        } else {
            approvalBody = approvals.prefix(5).enumerated().map { index, item in
                "\(index + 1). \(item.title)\n   \(item.detail)"
            }.joined(separator: "\n")
        }

        let recentContacts = contacts.prefix(3).map { contact in
            "\(contact.name) · \(contact.displayCompany)"
        }.joined(separator: "、")

        let leadBody = """
        客户 \(counts.contacts) 位 · 知识文档 \(counts.documents) 份 · 交付配方 \(counts.recipes) 个
        最近：\(recentContacts.isEmpty ? "暂无" : recentContacts)
        本周新增线索 2 条，其中 1 条来自抖音内容。
        """

        let intelBody = """
        · 最高法发布劳动争议司法解释（二）答记者问（官方 · 2 源）
        · 某地法院：外卖骑手劳动关系认定案一审宣判（裁判 · 1 源）
        · 市场监管总局就直播带货新规征求意见（官方 · 1 源）
        """

        let contentBody = """
        选题：待确认（3 个候选）
        文案：10:00 生成
        成片：12:00 待审
        发布：确认后 12:30 定时
        账号：抖音已连接 · 今日剩余发布 3 条
        """

        let scheduleBody = """
        09:30  客户面谈 · 张伟（劳动仲裁）
        14:00  合同审查 · 陈氏餐饮
        16:30  内容选题确认
        18:30  日终总结
        """

        let goalBody = """
        本月获客 4 / 10 · 涨粉 120 / 500 · 发布 9 / 20
        内容带来扫码 6 次，留资 3 条，转化咨询 2 次。
        """

        let sections: [BriefSection] = [
            BriefSection(title: "今日日程", body: scheduleBody, kind: "schedule"),
            BriefSection(title: "待你审批", body: approvalBody, kind: "approval"),
            BriefSection(title: "客户与线索", body: leadBody, kind: "lead"),
            BriefSection(title: "资讯简报", body: intelBody, kind: "intel"),
            BriefSection(title: "今日内容", body: contentBody, kind: "content"),
            BriefSection(title: "目标进度", body: goalBody, kind: "goal")
        ]

        let brief = Brief(date: dateKey(), sections: sections)
        try? store.saveBrief(brief)
        return brief
    }
}
