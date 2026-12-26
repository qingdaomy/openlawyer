import Foundation

/// 阅卷任务规划：统一识别律师提示词中要求的专项任务，并固定把「生成律师代理意见」纳入任务清单。
public enum EvidenceTaskKind: String, Codable, Hashable, Sendable {
    case checklist
    case timeline
    case strategy
    case relationships
    case complaintSupplement
    case agencyOpinion
}

public struct EvidenceTaskItem: Identifiable, Codable, Hashable, Sendable {
    public var id: String { kind.rawValue }
    public var kind: EvidenceTaskKind
    public var title: String
    public var detail: String
    /// 律师提示词中是否明确点名该任务
    public var isExplicit: Bool
    /// 提示词未要求、由系统在阅卷后自动追加（仅代理意见会出现）
    public var isAppendedAfterReview: Bool

    public init(kind: EvidenceTaskKind, title: String, detail: String, isExplicit: Bool, isAppendedAfterReview: Bool = false) {
        self.kind = kind
        self.title = title
        self.detail = detail
        self.isExplicit = isExplicit
        self.isAppendedAfterReview = isAppendedAfterReview
    }
}

public struct EvidenceTaskPlan: Codable, Hashable, Sendable {
    public var items: [EvidenceTaskItem]
    public var explicitOpinion: Bool

    public var reportItems: [EvidenceTaskItem] { items.filter { $0.kind != .agencyOpinion } }
    public var opinionItem: EvidenceTaskItem? { items.first { $0.kind == .agencyOpinion } }
    public var totalCount: Int { items.count }

    public init(items: [EvidenceTaskItem], explicitOpinion: Bool) {
        self.items = items
        self.explicitOpinion = explicitOpinion
    }

    public static func build(caseTypeRaw: String, includeChecklist: Bool, facts: String) -> EvidenceTaskPlan {
        let text = facts
        var items: [EvidenceTaskItem] = []

        if includeChecklist {
            let title: String
            switch caseTypeRaw {
            case "criminal": title = "刑事证据清单与证据链分析"
            case "admin": title = "行政案件证据清单与合法性审查"
            default: title = "证据清单、质证要点与待核实事项"
            }
            items.append(EvidenceTaskItem(kind: .checklist, title: title, detail: "生成证据清单、质证要点、风险与建议补充证据", isExplicit: includeChecklist))
        }

        let wantsTimeline = text.contains("时间轴") || text.contains("时间线") || text.contains("事件发展") || text.contains("诉讼可视化")
        if wantsTimeline {
            items.append(EvidenceTaskItem(kind: .timeline, title: "案件时间轴与诉讼可视化", detail: "按时间排序案件事实、依据与争议点", isExplicit: true))
        }

        let wantsStrategy = text.contains("办案思路") || text.contains("诉讼策略") || text.contains("二审") || text.contains("上诉") || text.contains("答辩") || text.contains("辩护思路") || text.contains("代理思路")
        if wantsStrategy {
            items.append(EvidenceTaskItem(kind: .strategy, title: "办案思路与诉讼策略", detail: "梳理一审/二审争点、证据补强与程序策略", isExplicit: true))
        }

        let wantsRelationships = text.contains("人物关系") || text.contains("关系图")
        if wantsRelationships {
            items.append(EvidenceTaskItem(kind: .relationships, title: "人物关系表与 Mermaid 关系图", detail: "梳理人物/机构角色与关系并输出关系图", isExplicit: true))
        }

        let wantsComplaint = text.contains("起诉状") && (text.contains("补充") || text.contains("要素") || text.contains("材料清单"))
        if wantsComplaint {
            items.append(EvidenceTaskItem(kind: .complaintSupplement, title: "民事起诉状补充要素及材料清单", detail: "列明已具备要素、待补充要素与取证途径", isExplicit: true))
        }

        let explicitOpinion = text.contains("代理意见") || text.contains("代理词") || text.contains("辩护词") || text.contains("法律意见")
        let opinionTitle: String
        let opinionDetail: String
        if explicitOpinion {
            opinionTitle = "生成《律师代理意见》并自动保存 Word"
            opinionDetail = "提示词已明确要求代理意见：阅卷完成后生成并显示在阅卷窗口右侧"
        } else {
            opinionTitle = "追加任务：生成《律师代理意见》并自动保存 Word"
            opinionDetail = "提示词未点名代理意见：阅卷完成后由系统自动追加生成"
        }
        items.append(EvidenceTaskItem(
            kind: .agencyOpinion,
            title: opinionTitle,
            detail: opinionDetail,
            isExplicit: explicitOpinion,
            isAppendedAfterReview: !explicitOpinion
        ))

        return EvidenceTaskPlan(items: items, explicitOpinion: explicitOpinion)
    }

    /// 报告生成用的专项任务指令；代理意见由独立任务窗口生成，不混入阅卷报告正文。
    public static func reportPrompt(for kind: EvidenceTaskKind, caseTypeRaw: String) -> String {
        switch kind {
        case .checklist:
            switch caseTypeRaw {
            case "criminal":
                return """
                一、刑事证据清单
                输出 Markdown 表格，列包括：序号 | 证据名称 | 法定证据种类（物证/书证/证人证言/被害人陈述/犯罪嫌疑人、被告人供述和辩解/鉴定意见/勘验检查辨认侦查实验等笔录/视听资料、电子数据） | 来源及取证程序 | 证明内容 | 合法性/真实性/关联性审查 | 质证与辩护要点。继续输出“证据链与证明标准分析”：按待证事实列出关键证据、证据缺口、非法证据排除线索、有利与不利情节；不能确认的写【待核实：需核对原件】。
                """
            case "admin":
                return """
                一、行政案件证据清单
                输出 Markdown 表格，列包括：序号 | 证据名称 | 证据类型（职权依据/程序证据/事实证据/法律适用依据） | 来源及形成时间 | 证明内容 | 质证与合法性审查要点。继续输出“行政行为合法性审查”：分主体与职权、事实与证据、法定程序、法律适用、裁量是否明显不当逐项分析，并提示被告举证责任及原告需补强的证据；不能确认的写【待核实：需核对原件】。
                """
            default:
                return """
                一、证据清单
                输出 Markdown 表格，列包括：序号 | 证据名称 | 证据来源/形式 | 证明目的 | 关键内容摘录 | 质证要点/风险。按证据对案件事实的证明方向合理编号；如果材料不足以确定某项，写【待核实：需核对原件】，不得编造。最后单独列出“建议补充证据”（如需要）。
                """
            }
        case .timeline:
            switch caseTypeRaw {
            case "criminal":
                return """
                二、刑事诉讼可视化 · 程序与事实时间轴
                先输出按时间先后排序的 Markdown 表格，列包括：时间 | 事件/诉讼程序节点（如案发、报案、立案、拘留、逮捕、侦查终结、移送审查起诉、提起公诉、开庭、判决等，仅写材料中出现或可确认的节点） | 依据（证据文件） | 备注/争点。时间无法确定的写【时间待核实】。随后输出“事实还原”“控辩争议焦点”“量刑与程序情节”小节，并标明证据之间的矛盾与缺口。
                """
            case "admin":
                return """
                二、行政诉讼可视化 · 行政程序与事实时间轴
                先输出按时间先后排序的 Markdown 表格，列包括：时间 | 行政行为/程序节点（如申请、受理、调查、告知、听证、决定、送达、复议、起诉等，仅写材料中出现或可确认的节点） | 依据（证据文件） | 备注/争议点。时间无法确定的写【时间待核实】。随后输出“行政争议梳理”“原被告主张对比”“争议焦点”小节，并指出程序违法或证据不足之处。
                """
            default:
                return """
                二、诉讼可视化 · 案件时间轴
                先输出按时间先后排序的 Markdown 表格，列包括：时间 | 事件 | 依据（证据文件） | 备注/争议点。时间无法确定的写【时间待核实】，不要猜测。随后输出“事实梳理”和“争议焦点”小节，指出证据之间或证据与案情描述之间的矛盾。
                """
            }
        case .strategy:
            return """
            补充：办案思路与二审诉讼策略
            结合一审判决（如有）、上诉状、答辩状、庭审笔录与证据材料，分析一审败诉原因或争议原因、二审争议焦点、事实认定与法律适用问题、证据补强方向、程序策略（开庭/调解/和解/鉴定/调查取证等）与风险提示，分点给出可执行办案思路。只依据材料，不得编造；不确定标注【待核实：需核对原件】。
            """
        case .relationships:
            return """
            补充：人物关系图
            先输出 Markdown 表格（人物/机构 | 身份/角色 | 与其他人物关系 | 依据材料/页码），再输出一段 Mermaid `graph TD` 关系图代码（节点用人物/机构简称，边标注关系），把涉案人物、公司、担保人、代理人、法院等关系清楚呈现；只依据材料，无法确认标注【待核实：需核对原件】。
            """
        case .complaintSupplement:
            return """
            补充：民事起诉状需要补充的要素及材料清单
            分三部分输出：① 已经明确的起诉状要素（原告/被告身份信息、诉讼请求、事实与理由、管辖法院等）；② 仍需补充或核实的起诉状要素；③ 需补充材料清单及取证途径（按优先级，例如主体身份信息、借款合意、款项交付、催告、担保、诉讼时效中断等）。逐条注明依据材料或【待核实：需核对原件】。
            """
        case .agencyOpinion:
            return ""
        }
    }
}
