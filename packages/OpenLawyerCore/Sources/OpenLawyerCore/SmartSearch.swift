import Foundation

public enum SmartSearchDestination: String, Sendable, Equatable {
    case evidenceReading
    case caseSearch
    case document
    case contractStudio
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

/// 工作台第一智能搜索：把律师的自然语言输入自动识别并归入对应业务。
public enum SmartSearchRouter {
    private static func containsAny(_ text: String, _ words: [String]) -> Bool {
        words.contains { text.contains($0) }
    }

    public static func route(for raw: String) -> SmartSearchRoute? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        let lower = text.lowercased()

        if text.hasPrefix("@") {
            return SmartSearchRoute(
                destination: .chat,
                title: "指定助理对话",
                subtitle: "直接点名助理处理当前任务"
            )
        }
        if text.hasPrefix("/") {
            return SmartSearchRoute(
                destination: .knowledge,
                title: "技能与专家",
                subtitle: "从知识中心调用技能或专家工作流",
                target: "skills"
            )
        }

        // 1. 证据阅卷：材料整理、证据清单、时间轴
        if containsAny(text, ["证据阅卷", "阅卷", "卷宗", "证据清单", "质证", "诉讼可视化", "证据材料", "整理证据", "时间轴", "案卷", "证据目录", "证据分析"]) {
            return SmartSearchRoute(
                destination: .evidenceReading,
                title: "证据阅卷",
                subtitle: "整理证据材料 · 证据清单 · 案件时间轴"
            )
        }

        // 2. 裁判文书网案例检索
        if containsAny(text, ["裁判文书", "案例检索", "类案", "判例", "类似案例", "类似判决", "查案例", "找案例", "查找案例", "相关案例", "裁判口径", "量刑", "案号"]) {
            return SmartSearchRoute(
                destination: .caseSearch,
                title: "案例检索 · 裁判文书网",
                subtitle: "检索真实裁判文书并交给小文分析"
            )
        }
        if text.contains("案例") && containsAny(text, ["查", "找", "搜", "检索", "有没有", "判决", "法院", "近两年", "近一年", "山东", "北京", "上海"]) {
            return SmartSearchRoute(
                destination: .caseSearch,
                title: "案例检索 · 裁判文书网",
                subtitle: "检索真实裁判文书并交给小文分析"
            )
        }

        // 3. 文书起草、合同审查
        if containsAny(text, ["起诉状", "答辩状", "辩护词", "代理词", "律师函", "法律意见书", "意见书", "审查合同", "合同审查", "修改合同", "合同风险", "起草", "撰写", "写一份", "写个", "法律文书", "文书起草", "法律依据", "条款审查"]) {
            return SmartSearchRoute(
                destination: .document,
                title: "小文 · 文书起草与审查",
                subtitle: "文书起草、合同审查、法条与案例分析"
            )
        }

        // 4. 合同起草工作室
        if containsAny(text, ["合同模板", "合同起草", "模板库"]) || (text.contains("合同") && text.count <= 12) {
            return SmartSearchRoute(
                destination: .contractStudio,
                title: "合同起草",
                subtitle: "标准模板、律师范本与 AI 诊断",
                target: "contracts"
            )
        }

        // 5. 法条/法规检索
        if containsAny(text, ["法条", "法规", "条文", "司法解释", "什么规定", "怎么规定", "如何规定", "法律规定", "现行有效"]) {
            return SmartSearchRoute(
                destination: .lawSearch,
                title: "法规检索 · 离线法规库",
                subtitle: "检索现行有效条文与司法解释",
                target: "laws"
            )
        }

        // 6. 内容与新媒体
        if containsAny(text, ["选题", "文案", "口播", "短视频", "成片", "抖音", "视频号", "小红书", "快手", "多平台发布", "新媒体", "评论", "配图", "封面", "海报", "ppt", "PPT", "h5", "H5"]) {
            let isAction = containsAny(text, ["生成", "写", "做", "拍", "出", "制作", "发布", "选题", "文案", "口播", "成片", "配图", "封面", "海报"])
            if isAction {
                return SmartSearchRoute(
                    destination: .contentTask,
                    title: "小媒 · 内容制作",
                    subtitle: "选题、文案、成片、海报与多平台发布"
                )
            }
            return SmartSearchRoute(
                destination: .contentOverview,
                title: "内容发布",
                subtitle: "今日选题、平台数据与发布管理"
            )
        }
        if text.contains("视频") {
            return SmartSearchRoute(
                destination: .contentTask,
                title: "小媒 · 内容制作",
                subtitle: "选题、文案、成片与发布"
            )
        }

        // 7. 日程、日历、期限
        if containsAny(text, ["日程", "日历", "开庭", "预约", "面谈", "开会", "期限", "排期", "提醒", "安排时间", "今天有什么安排", "明天有什么安排"]) {
            return SmartSearchRoute(
                destination: .calendar,
                title: "日历与日程",
                subtitle: "查看日程、安排预约、管理期限"
            )
        }

        // 8. 客户与事项
        if containsAny(text, ["客户", "联系人", "线索", "跟进", "维护", "回访", "待维护", "客户资料", "客户方案"]) {
            return SmartSearchRoute(
                destination: .clients,
                title: "客户与事项",
                subtitle: "客户档案、维护队列与在办事项"
            )
        }

        // 9. 交付物
        if containsAny(text, ["交付物", "下载", "查看交付"]) {
            return SmartSearchRoute(
                destination: .deliverables,
                title: "交付物",
                subtitle: "海报、PPT、H5 与历史交付"
            )
        }

        // 10. 知识中心
        if containsAny(text, ["技能库", "专家库", "知识中心", "知识库", "常用技能", "专家工作流"]) {
            let target: String
            if text.contains("专家") { target = "experts" }
            else if text.contains("文档") || text.contains("范本") { target = "documents" }
            else { target = "skills" }
            return SmartSearchRoute(
                destination: .knowledge,
                title: "知识中心",
                subtitle: "技能、专家、文档与法律知识",
                target: target
            )
        }

        let legalWords = [
            "法律", "律师", "案件", "当事人", "法院", "仲裁", "刑事", "民事", "行政",
            "赔偿", "纠纷", "责任", "起诉", "应诉", "执行", "破产", "合规", "股权",
            "劳动", "婚姻", "继承", "离婚", "交通事故", "知识产权", "诉讼", "辩护",
            "量刑", "法条", "合同", "证据", "期限", "保全", "调解", "再审", "上诉",
            "工伤", "欠款", "借贷", "担保", "违约", "侵权", "物业", "租赁", "遗嘱"
        ]
        if containsAny(text, legalWords) {
            return SmartSearchRoute(
                destination: .chat,
                title: "小律 · 综合法律事务",
                subtitle: "法律分析、任务拆解与助理协同"
            )
        }
        return SmartSearchRoute(
            destination: .general,
            title: "通用对话",
            subtitle: "未识别为特定法律业务，将由小律助手继续处理",
            isWorkRelated: false
        )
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
