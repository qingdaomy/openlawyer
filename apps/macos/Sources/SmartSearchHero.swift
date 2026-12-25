import SwiftUI
import AppKit
import OpenLawyerCore

// MARK: - 工作台目的（自动识别 / 手动指定，按办案与知识分类）

enum WorkbenchPurpose: String, CaseIterable, Identifiable {
    case auto = "自动识别业务"
    case evidence = "证据阅卷"
    case legalDocuments = "文书起草"
    case visualization = "诉讼可视化"
    case contracts = "合同起草"
    case recipes = "交付配方"
    case runs = "出稿记录"
    case skills = "技能库"
    case experts = "专家工作流"
    case cases = "案例检索"
    case laws = "法规检索"
    case knowledgeDocs = "我的文档"
    case legalChat = "小律法律对话"

    var id: String { rawValue }
    var title: String { rawValue }

    static let practicePurposes: [WorkbenchPurpose] = [
        .evidence, .legalDocuments, .visualization, .contracts, .recipes, .runs
    ]

    static let knowledgePurposes: [WorkbenchPurpose] = [
        .skills, .experts, .cases, .laws, .knowledgeDocs
    ]

    static let chatPurposes: [WorkbenchPurpose] = [.legalChat]

    var icon: String {
        switch self {
        case .auto: return "sparkles"
        case .evidence: return "doc.text.viewfinder"
        case .legalDocuments: return "doc.on.doc.fill"
        case .visualization: return "chart.xyaxis.line"
        case .contracts: return "signature"
        case .recipes: return "square.stack.3d.up.fill"
        case .runs: return "clock.arrow.circlepath"
        case .skills: return "sparkles"
        case .experts: return "person.crop.rectangle.stack.fill"
        case .cases: return "building.columns.fill"
        case .laws: return "books.vertical.fill"
        case .knowledgeDocs: return "doc.text.fill"
        case .legalChat: return "text.bubble.fill"
        }
    }

    var summary: String {
        switch self {
        case .auto: return "根据输入内容自动识别并直接进入对应工作模块；不明确时弹窗确认"
        case .evidence: return "进入办案 → 阅卷，把输入内容带入案情"
        case .legalDocuments: return "进入办案 → 文书，打开模板选择并带入输入内容"
        case .visualization: return "进入办案 → 可视化，把输入内容带入生成底稿"
        case .contracts: return "进入办案 → 合同：模板、范本与 AI 诊断"
        case .recipes: return "进入办案 → 配方：复用常用交付流程"
        case .runs: return "进入办案 → 出稿：历史成稿与执行记录"
        case .skills: return "进入知识 → 技能：开源法律技能库"
        case .experts: return "进入知识 → 专家：专家工作流"
        case .cases: return "进入知识 → 案例：输入内容带入案例检索"
        case .laws: return "进入知识 → 法规：输入内容带入法条检索"
        case .knowledgeDocs: return "进入知识 → 文档：个人范本与文书"
        case .legalChat: return "交给小律助手进行综合法律分析与任务拆解"
        }
    }

    /// 选择该目的后直接路由到的路线。
    var route: SmartSearchRoute {
        switch self {
        case .auto:
            return SmartSearchRoute(destination: .chat, title: "自动识别业务", subtitle: summary)
        case .evidence:
            return SmartSearchRoute(destination: .evidenceReading, title: "证据阅卷", subtitle: "进入办案 → 阅卷，将输入内容带入案情")
        case .legalDocuments:
            return SmartSearchRoute(destination: .legalDocuments, title: "文书起草", subtitle: "进入办案 → 文书，打开模板选择并带入输入内容", target: "doc-templates")
        case .visualization:
            return SmartSearchRoute(destination: .visualization, title: "诉讼可视化", subtitle: "进入办案 → 可视化，把输入内容带入生成底稿", target: "visualization")
        case .contracts:
            return SmartSearchRoute(destination: .contractStudio, title: "合同起草", subtitle: "进入办案 → 合同：模板、范本与 AI 诊断", target: "contracts")
        case .recipes:
            return SmartSearchRoute(destination: .recipes, title: "交付配方", subtitle: "进入办案 → 配方：复用常用交付流程", target: "recipes")
        case .runs:
            return SmartSearchRoute(destination: .runs, title: "出稿记录", subtitle: "进入办案 → 出稿：历史成稿与执行记录", target: "runs")
        case .skills:
            return SmartSearchRoute(destination: .knowledge, title: "技能库", subtitle: "进入知识 → 技能：开源法律技能库", target: "skills")
        case .experts:
            return SmartSearchRoute(destination: .knowledge, title: "专家工作流", subtitle: "进入知识 → 专家：专家工作流", target: "experts")
        case .cases:
            return SmartSearchRoute(destination: .caseSearch, title: "案例检索 · 裁判文书网", subtitle: "进入知识 → 案例：输入内容带入检索条件", target: "cases")
        case .laws:
            return SmartSearchRoute(destination: .lawSearch, title: "法规检索 · 离线法规库", subtitle: "进入知识 → 法规：输入内容带入法条检索", target: "laws")
        case .knowledgeDocs:
            return SmartSearchRoute(destination: .knowledge, title: "我的文档", subtitle: "进入知识 → 文档：个人范本与文书", target: "documents")
        case .legalChat:
            return SmartSearchRoute(destination: .chat, title: "小律 · 综合法律事务", subtitle: "法律分析、任务拆解与助理协同")
        }
    }

    init?(route: SmartSearchRoute) {
        switch route.destination {
        case .evidenceReading:
            self = .evidence
        case .legalDocuments, .document:
            self = .legalDocuments
        case .visualization:
            self = .visualization
        case .contractStudio:
            self = .contracts
        case .recipes:
            self = .recipes
        case .runs:
            self = .runs
        case .caseSearch:
            self = .cases
        case .lawSearch:
            self = .laws
        case .knowledge:
            switch route.target {
            case "experts": self = .experts
            case "documents": self = .knowledgeDocs
            default: self = .skills
            }
        case .chat:
            self = .legalChat
        default:
            return nil
        }
    }
}

// MARK: - 技能&应用：三类动作（跳转 / 生成 / 查询）

private enum WorkbenchActionKind: String, CaseIterable {
    case navigate = "跳转"
    case generate = "生成"
    case query = "查询"

    var icon: String {
        switch self {
        case .navigate: return "arrow.up.right.square"
        case .generate: return "wand.and.stars"
        case .query: return "magnifyingglass"
        }
    }

    var summary: String {
        switch self {
        case .navigate: return "进入办案/知识模块并带入输入内容"
        case .generate: return "直接生成文书/合同，或创建配方/技能"
        case .query: return "进入案例/法规检索并带入关键词"
        }
    }

    var tint: Color {
        switch self {
        case .navigate: return Theme.accent
        case .generate: return Theme.purple
        case .query: return Theme.teal
        }
    }
}

private struct WorkbenchActionItem: Identifiable, Equatable {
    let id: String
    let title: String
    let icon: String
    let kind: WorkbenchActionKind
    let route: SmartSearchRoute?
    let generationKind: WorkbenchGenerationKind?
    let targetText: String
    let inputTitle: String
    let inputExample: String

    static let navigateItems: [WorkbenchActionItem] = [
        WorkbenchActionItem(
            id: "nav-evidence",
            title: "证据阅卷",
            icon: "doc.text.viewfinder",
            kind: .navigate,
            route: SmartSearchRoute(destination: .evidenceReading, title: "证据阅卷", subtitle: "进入办案 → 证据阅卷，将输入内容带入案情"),
            generationKind: nil,
            targetText: "办案 → 证据阅卷",
            inputTitle: "请描述完整案情信息（包括：当事人、时间经过、主要事实）；如有加密 PDF，可直接写“密码是XXXX”，系统会自动解锁并阅卷",
            inputExample: "例如：原告王某与被告李某于2024年1月1日签订借款合同，原告依约转账10万元，到期后被告未还；如有加密 PDF 可写：密码是123456"
        ),
        WorkbenchActionItem(
            id: "nav-visualization",
            title: "诉讼可视化",
            icon: "chart.xyaxis.line",
            kind: .navigate,
            route: SmartSearchRoute(destination: .visualization, title: "诉讼可视化", subtitle: "进入办案 → 可视化，将输入内容带入生成底稿", target: "visualization"),
            generationKind: nil,
            targetText: "办案 → 诉讼可视化",
            inputTitle: "请描述案件事实、时间线或要生成的图表类型，提交后进入办案 → 可视化并带入底稿",
            inputExample: "例如：按时间顺序梳理借款、催款、起诉节点，生成案件时间轴和案件看板"
        ),
        WorkbenchActionItem(
            id: "nav-skills",
            title: "技能库",
            icon: "sparkles",
            kind: .navigate,
            route: SmartSearchRoute(destination: .knowledge, title: "技能库", subtitle: "进入知识 → 技能：开源法律技能库", target: "skills"),
            generationKind: nil,
            targetText: "知识 → 技能库",
            inputTitle: "可直接提交进入知识 → 技能库，浏览全部技能或进入后创建自己的私有技能",
            inputExample: "例如：输入后进入技能库查看证据审查、合同审查、劳动争议等技能"
        ),
        WorkbenchActionItem(
            id: "nav-experts",
            title: "专家工作流",
            icon: "person.crop.rectangle.stack.fill",
            kind: .navigate,
            route: SmartSearchRoute(destination: .knowledge, title: "专家工作流", subtitle: "进入知识 → 专家：专家工作流", target: "experts"),
            generationKind: nil,
            targetText: "知识 → 专家库",
            inputTitle: "可直接提交进入知识 → 专家库，选择专家工作流处理完整案件任务",
            inputExample: "例如：诉讼策略专家、合同纠纷办案专家、劳动争议专家等工作流"
        ),
        WorkbenchActionItem(
            id: "nav-documents",
            title: "我的文档",
            icon: "doc.text.fill",
            kind: .navigate,
            route: SmartSearchRoute(destination: .knowledge, title: "我的文档", subtitle: "进入知识 → 文档：个人范本与文书", target: "documents"),
            generationKind: nil,
            targetText: "知识 → 我的文档",
            inputTitle: "可直接提交进入知识 → 我的文档，查看个人范本、合同与文书",
            inputExample: "例如：查找已上传的合同范本、起诉状范本或办案笔记"
        )
    ]

    static let generateItems: [WorkbenchActionItem] = [
        WorkbenchActionItem(
            id: "gen-document",
            title: "生成文书",
            icon: "doc.badge.plus",
            kind: .generate,
            route: nil,
            generationKind: .document,
            targetText: "直接打开文书生成",
            inputTitle: "请说明要生成的文书类型、案件事实、诉讼请求和重点要求，提交后直接打开文书生成窗口",
            inputExample: "例如：帮我起草一份民事起诉状：原告王某，被告李某，借款10万元到期未还，请求判令偿还本金及利息"
        ),
        WorkbenchActionItem(
            id: "gen-contract",
            title: "生成合同",
            icon: "signature",
            kind: .generate,
            route: nil,
            generationKind: .contract,
            targetText: "直接选择合同模板并生成",
            inputTitle: "请说明合同类型、双方立场、交易要点和重点条款，提交后直接打开合同生成窗口",
            inputExample: "例如：帮我生成一份房屋租赁合同，我方是出租方，租期一年、月租5000元，押一付三"
        ),
        WorkbenchActionItem(
            id: "gen-recipe",
            title: "创建配方",
            icon: "square.stack.3d.up.fill",
            kind: .generate,
            route: nil,
            generationKind: .recipe,
            targetText: "直接打开配方创建",
            inputTitle: "请描述要固化的交付场景、输入材料与期望输出，提交后直接打开配方创建并带入内容",
            inputExample: "例如：把交通事故人伤索赔整理成可复用配方，输入事故认定书、病历和票据，输出赔偿清单与谈判方案"
        ),
        WorkbenchActionItem(
            id: "gen-skill",
            title: "创建技能",
            icon: "wand.and.stars",
            kind: .generate,
            route: nil,
            generationKind: .skill,
            targetText: "直接打开技能创建并由 AI 生成规范",
            inputTitle: "请用大白话描述你的办案方法或检查清单，提交后直接打开技能创建并由 AI 生成技能规范",
            inputExample: "例如：我常做民间借贷案件，想自动检查借条、利率上限、砍头息和复利，并输出风险清单"
        )
    ]

    static let queryItems: [WorkbenchActionItem] = [
        WorkbenchActionItem(
            id: "query-cases",
            title: "案例检索",
            icon: "building.columns.fill",
            kind: .query,
            route: SmartSearchRoute(destination: .caseSearch, title: "案例检索 · 裁判文书网", subtitle: "进入知识 → 案例：输入内容带入裁判文书检索", target: "cases"),
            generationKind: nil,
            targetText: "知识 → 案例检索",
            inputTitle: "请输入关键词，或直接输入时间范围、地域、罪名/案由，提交后直接进入知识 → 案例检索",
            inputExample: "例如：2019年1月1日至2026年12月18日 山东省 招摇撞骗罪"
        ),
        WorkbenchActionItem(
            id: "query-laws",
            title: "法规检索",
            icon: "books.vertical.fill",
            kind: .query,
            route: SmartSearchRoute(destination: .lawSearch, title: "法规检索 · 离线法规库", subtitle: "进入知识 → 法规：输入内容带入法条检索", target: "laws"),
            generationKind: nil,
            targetText: "知识 → 法规检索",
            inputTitle: "请输入法律问题、法规名称或条文号（可补充地域与行为时间），提交后直接进入知识 → 法规检索",
            inputExample: "例如：竞业限制；或：深圳 用人单位单方解除劳动合同 2024年"
        )
    ]
}

// MARK: - 意图确认弹窗

private struct WorkbenchConfirmationOption: Identifiable {
    let id: String
    let route: SmartSearchRoute

    init(route: SmartSearchRoute) {
        self.route = route
        self.id = "\(route.destination.rawValue)|\(route.target ?? "")|\(route.title)"
    }

    var symbol: String {
        switch route.destination {
        case .evidenceReading: return "doc.text.viewfinder"
        case .legalDocuments, .document: return "doc.on.doc.fill"
        case .visualization: return "chart.xyaxis.line"
        case .contractStudio: return "signature"
        case .recipes: return "square.stack.3d.up.fill"
        case .runs: return "clock.arrow.circlepath"
        case .lawSearch: return "books.vertical.fill"
        case .caseSearch: return "building.columns.fill"
        case .knowledge:
            switch route.target {
            case "experts": return "person.crop.rectangle.stack.fill"
            case "documents": return "doc.text.fill"
            default: return "sparkles"
            }
        case .chat: return "text.bubble.fill"
        case .general: return "bubble.left.and.bubble.right"
        case .calendar: return "calendar"
        case .clients: return "person.2.fill"
        case .deliverables: return "shippingbox.fill"
        case .contentTask, .contentOverview: return "megaphone.fill"
        }
    }
}

private struct WorkbenchIntentConfirmation: Identifiable {
    let id = UUID()
    let text: String
    let message: String
    let options: [WorkbenchConfirmationOption]
}

private struct WorkbenchIntentConfirmSheet: View {
    let confirmation: WorkbenchIntentConfirmation
    let onSelect: (SmartSearchRoute) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                    Image(systemName: "arrow.triangle.branch")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 38, height: 38)
                VStack(alignment: .leading, spacing: 3) {
                    Text("请确认要进入的工作模块")
                        .scaledFont(size: 15.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(confirmation.message)
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "text.quote")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 2)
                Text(confirmation.text)
                    .scaledFont(size: 11.5)
                    .foregroundStyle(Theme.text)
                    .lineSpacing(2)
                    .lineLimit(4)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(10)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt.opacity(0.75)))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))

            ScrollView {
                VStack(spacing: 7) {
                    ForEach(confirmation.options) { option in
                        Button {
                            onSelect(option.route)
                        } label: {
                            HStack(spacing: 10) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Theme.accent.opacity(0.11))
                                    Image(systemName: option.symbol)
                                        .scaledFont(size: 12, weight: .semibold)
                                        .foregroundStyle(Theme.accent)
                                }
                                .frame(width: 30, height: 30)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(option.route.title)
                                        .scaledFont(size: 12.5, weight: .semibold)
                                        .foregroundStyle(Theme.text)
                                    Text(option.route.subtitle)
                                        .scaledFont(size: 10)
                                        .foregroundStyle(Theme.secondary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                Spacer(minLength: 4)
                                Image(systemName: "arrow.right.circle.fill")
                                    .scaledFont(size: 14)
                                    .foregroundStyle(Theme.accent.opacity(0.75))
                            }
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: confirmation.options.count > 4 ? 310 : 260)

            HStack(spacing: 8) {
                Text("确认后将直接进入对应办案/知识模块，并把您的输入带入该工作环节。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
                Spacer(minLength: 8)
                Button("取消并返回修改") {
                    onCancel()
                }
                .buttonStyle(GhostButtonStyle())
                .keyboardShortcut(.cancelAction)
            }
        }
        .padding(18)
        .frame(width: 580)
        .background(Theme.bg)
    }
}

// MARK: - 工作台智能输入

struct WorkbenchSmartSearchHero: View {
    @EnvironmentObject var app: AppState
    @Environment(\.fontScale) private var fontScale
    @State private var query = ""
    @State private var preferredAssistantID = "auto"
    @State private var selectedPurpose: WorkbenchPurpose = .auto
    @State private var selectedAction: WorkbenchActionItem?
    @State private var pendingConfirmation: WorkbenchIntentConfirmation?
    @State private var isDropTargeted = false
    @FocusState private var focused: Bool

    private let suggestions: [(text: String, label: String, symbol: String)] = [
        ("帮我整理证据材料并生成案件时间轴", "证据阅卷", "doc.text.viewfinder"),
        ("帮我起草一份民事起诉状，整理诉讼请求和事实理由", "生成文书", "doc.badge.plus"),
        ("查一下山东省近两年招摇撞骗罪的类似判决案例", "案例检索", "building.columns.fill"),
        ("帮我审查一份买卖合同的风险并给出修改建议", "合同起草", "signature"),
        ("查一下竞业限制相关法条", "法规检索", "books.vertical.fill"),
        ("生成今天的短视频选题", "今日选题", "sparkles"),
        ("查看今日日程", "今日日程", "calendar")
    ]

    private var trimmed: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmit: Bool {
        !trimmed.isEmpty || selectedAction != nil || selectedPurpose != .auto
    }

    private var selectedAssistantName: String {
        guard preferredAssistantID != "auto",
              let assistant = app.assistants.first(where: { $0.id == preferredAssistantID || $0.roleKey == preferredAssistantID }) else {
            return "法律AI员工"
        }
        return assistant.name
    }

    private var intentAnalysis: SmartSearchIntentAnalysis? {
        guard selectedAction == nil, preferredAssistantID == "auto", selectedPurpose == .auto, !trimmed.isEmpty else { return nil }
        return SmartSearchRouter.analyze(trimmed)
    }

    private var routePreview: SmartSearchRoute? {
        intentAnalysis?.route
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .topLeading) {
                    if query.isEmpty {
                        Group {
                            if let action = selectedAction {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        Text(action.kind.rawValue)
                                            .scaledMono(8.5)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(action.kind.tint)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(action.kind.tint.opacity(0.14)))
                                        Image(systemName: action.icon)
                                            .scaledFont(size: 13, weight: .semibold)
                                            .foregroundStyle(action.kind.tint)
                                        Text("已选「\(action.title)」")
                                            .scaledFont(size: 14.5, weight: .semibold)
                                            .foregroundStyle(Theme.text)
                                        Text("· \(action.targetText)")
                                            .scaledFont(size: 10.5, weight: .medium)
                                            .foregroundStyle(Theme.secondary)
                                            .lineLimit(1)
                                    }
                                    Text(action.inputTitle)
                                        .scaledFont(size: 12.5, weight: .medium)
                                        .foregroundStyle(Theme.secondary)
                                        .lineLimit(2)
                                        .lineSpacing(2)
                                    Text("输入示例：\(action.inputExample)")
                                        .scaledFont(size: 10.5)
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(2)
                                        .lineSpacing(1.5)
                                }
                                .padding(.top, 1)
                            } else {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("我是你的法律 AI 搭档，能搜会答、懂法律。可以在这里做任何事情，今天帮您做些什么？")
                                        .scaledFont(size: 15, weight: .medium)
                                        .foregroundStyle(Theme.secondary)
                                        .lineLimit(2)
                                        .lineSpacing(3)
                                    Text("输入「@」调应用，「/」调技能；选择目的或自动识别业务，直接进入对应办案/知识工作模块～")
                                        .scaledFont(size: 11.5)
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(2)
                                }
                                .padding(.top, 1)
                            }
                        }
                        .allowsHitTesting(false)
                    }

                    TextField("", text: $query, axis: .vertical)
                        .textFieldStyle(.plain)
                        .scaledFont(size: 15)
                        .foregroundStyle(Theme.text)
                        .lineSpacing(4)
                        .lineLimit(2...3)
                        .frame(maxWidth: .infinity, minHeight: 88, maxHeight: 88, alignment: .topLeading)
                        .focused($focused)
                        .onSubmit { submit() }
                }
                .frame(height: 92, alignment: .topLeading)

                actionContextBar
                    .padding(.top, 8)

                HStack(spacing: 9) {
                    toolbarLeading
                    Spacer(minLength: 8)
                    toolbarStatusMenu
                    toolbarAssistantMenu
                    toolbarSend
                }
                .frame(height: 32)
                .padding(.top, 8)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 12)
            .frame(height: 196, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Theme.accent.opacity(0.11),
                                Theme.panel,
                                Theme.panel
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(
                        isDropTargeted ? Theme.accent : Theme.accent.opacity(focused ? 0.5 : 0.28),
                        lineWidth: isDropTargeted || focused ? 1.5 : 1
                    )
            )
            .shadow(color: Theme.accent.opacity(0.12), radius: 18, y: 8)
            .onTapGesture { focused = true }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(suggestions, id: \.text) { item in
                        Button {
                            query = item.text
                            submit()
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: item.symbol)
                                    .scaledFont(size: 9.5)
                                Text(item.label)
                                    .scaledFont(size: 10.5, weight: .medium)
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .foregroundStyle(Theme.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(Theme.panel))
                            .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
        }
        .sheet(item: $pendingConfirmation) { item in
            WorkbenchIntentConfirmSheet(
                confirmation: item,
                onSelect: { route in
                    pendingConfirmation = nil
                    app.executeSmartSearchRoute(route, rawText: item.text)
                },
                onCancel: {
                    pendingConfirmation = nil
                    query = item.text
                    DispatchQueue.main.async { focused = true }
                }
            )
        }
    }

    /// 固定高度的动作上下文条，避免选择/取消技能时搜索框上下浮动。
    private var actionContextBar: some View {
        HStack(spacing: 6) {
            if let action = selectedAction {
                Image(systemName: action.icon)
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(action.kind.tint)
                Text("已选：\(action.title)")
                    .scaledFont(size: 10.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("· \(action.kind.rawValue)类：\(action.kind.summary)")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    selectedAction = nil
                } label: {
                    Image(systemName: "xmark")
                        .scaledFont(size: 8.5, weight: .bold)
                        .foregroundStyle(Theme.secondary)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(Theme.panel))
                }
                .buttonStyle(.plain)
                .help("取消当前选择，回到自动识别业务")
            } else {
                Image(systemName: "arrow.triangle.branch")
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(Theme.muted)
                Text("选择「技能&应用」按 跳转 / 生成 / 查询 分类处理；不选择时自动识别业务，不明确会弹窗确认")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 30)
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(selectedAction == nil ? Theme.panelAlt.opacity(0.55) : (selectedAction?.kind.tint ?? Theme.accent).opacity(0.09))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(selectedAction == nil ? Theme.border.opacity(0.6) : (selectedAction?.kind.tint ?? Theme.accent).opacity(0.22), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var toolbarLeading: some View {
        Menu {
            Button {
                app.startNewChatTask(threadId: "group")
            } label: {
                Label("新任务对话", systemImage: "plus.bubble")
            }
            Divider()
            Button { app.openKnowledge("evidence") } label: {
                Label("打开办案 → 证据阅卷", systemImage: "doc.text.viewfinder")
            }
            Button { app.openKnowledge("visualization") } label: {
                Label("打开办案 → 诉讼可视化", systemImage: "chart.xyaxis.line")
            }
            Button { app.openKnowledge("contracts") } label: {
                Label("打开办案 → 合同", systemImage: "signature")
            }
            Button { app.openKnowledge("doc-templates") } label: {
                Label("打开办案 → 文书", systemImage: "doc.on.doc.fill")
            }
        } label: {
            Image(systemName: "plus")
                .scaledFont(size: 14, weight: .semibold)
                .foregroundStyle(Theme.text)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Theme.panelAlt))
                .overlay(Circle().stroke(Theme.border, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("更多入口")

        Menu {
            Section("跳转") {
                ForEach(WorkbenchActionItem.navigateItems) { item in
                    Button {
                        selectAction(item)
                    } label: {
                        Label(item.title, systemImage: item.icon)
                    }
                }
            }
            Section("生成") {
                ForEach(WorkbenchActionItem.generateItems) { item in
                    Button {
                        selectAction(item)
                    } label: {
                        Label(item.title, systemImage: item.icon)
                    }
                }
            }
            Section("查询") {
                ForEach(WorkbenchActionItem.queryItems) { item in
                    Button {
                        selectAction(item)
                    } label: {
                        Label(item.title, systemImage: item.icon)
                    }
                }
            }
            if selectedAction != nil {
                Divider()
                Button {
                    selectedAction = nil
                } label: {
                    Label("取消已选技能", systemImage: "xmark.circle")
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "wrench.and.screwdriver.fill")
                    .scaledFont(size: 11, weight: .medium)
                Text(selectedAction == nil ? "技能&应用" : (selectedAction?.title ?? "技能&应用"))
                    .scaledFont(size: 11.5, weight: .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(selectedAction == nil ? Theme.text : (selectedAction?.kind.tint ?? Theme.accent))
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selectedAction == nil ? Theme.panelAlt.opacity(0.9) : (selectedAction?.kind.tint ?? Theme.accent).opacity(0.12))
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("选择技能/应用：跳转类进入办案或知识模块；生成类直接生成文书/合同或创建配方/技能；查询类进入案例/法规检索")
    }

    private func selectAction(_ item: WorkbenchActionItem) {
        selectedAction = item
        selectedPurpose = .auto
        preferredAssistantID = "auto"
        focused = true
    }

    private var statusText: String {
        if let action = selectedAction {
            return "\(action.kind.rawValue)：\(action.title)"
        }
        if preferredAssistantID != "auto" {
            return "指定：\(selectedAssistantName)"
        }
        if selectedPurpose != .auto {
            return "目的：\(selectedPurpose.title)"
        }
        if let analysis = intentAnalysis {
            return analysis.isAmbiguous ? "待确认业务" : "识别为：\(analysis.route.title)"
        }
        return "自动识别业务"
    }

    private var statusSymbol: String {
        if let action = selectedAction { return action.icon }
        if preferredAssistantID != "auto" { return "person.fill" }
        if selectedPurpose != .auto { return selectedPurpose.icon }
        if let analysis = intentAnalysis {
            if analysis.isAmbiguous { return "questionmark.circle" }
            switch analysis.route.destination {
            case .evidenceReading: return "doc.text.viewfinder"
            case .legalDocuments, .document: return "doc.on.doc.fill"
            case .visualization: return "chart.xyaxis.line"
            case .contractStudio: return "signature"
            case .recipes: return "square.stack.3d.up.fill"
            case .runs: return "clock.arrow.circlepath"
            case .lawSearch: return "books.vertical.fill"
            case .caseSearch: return "building.columns.fill"
            case .knowledge: return "sparkles"
            case .chat, .general: return "text.bubble.fill"
            case .calendar: return "calendar"
            case .clients: return "person.2.fill"
            case .deliverables: return "shippingbox.fill"
            case .contentTask, .contentOverview: return "megaphone.fill"
            }
        }
        return "sparkles"
    }

    private var statusTint: Color {
        if let action = selectedAction { return action.kind.tint }
        if preferredAssistantID != "auto" || selectedPurpose != .auto { return Theme.accent }
        if let analysis = intentAnalysis {
            if analysis.isAmbiguous { return Theme.amber }
            return analysis.route.destination == .general ? Theme.muted : Theme.accent
        }
        return Theme.muted
    }

    private var toolbarStatusMenu: some View {
        Menu {
            Button {
                selectedPurpose = .auto
                selectedAction = nil
            } label: {
                Label("自动识别业务", systemImage: "sparkles")
            }
            Divider()
            Section("办案") {
                ForEach(WorkbenchPurpose.practicePurposes) { purpose in
                    Button {
                        selectedPurpose = purpose
                        selectedAction = nil
                    } label: {
                        Label(purpose.title, systemImage: purpose.icon)
                    }
                }
            }
            Section("知识") {
                ForEach(WorkbenchPurpose.knowledgePurposes) { purpose in
                    Button {
                        selectedPurpose = purpose
                        selectedAction = nil
                    } label: {
                        Label(purpose.title, systemImage: purpose.icon)
                    }
                }
            }
            Section("对话") {
                ForEach(WorkbenchPurpose.chatPurposes) { purpose in
                    Button {
                        selectedPurpose = purpose
                        selectedAction = nil
                    } label: {
                        Label(purpose.title, systemImage: purpose.icon)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: statusSymbol)
                    .scaledFont(size: 9, weight: .medium)
                Text(statusText)
                    .scaledFont(size: 10, weight: .medium)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "chevron.down")
                    .scaledFont(size: 7.5, weight: .semibold)
            }
            .foregroundStyle(statusTint)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(Capsule().fill(statusTint.opacity(0.12)))
            .fixedSize(horizontal: true, vertical: false)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("选择目的：可手动指定要进入的办案/知识模块；保持“自动识别业务”时由系统识别，不明确会弹窗让您二次确认")
    }

    private var toolbarAssistantMenu: some View {
        Menu {
            Button("自动路由") {
                preferredAssistantID = "auto"
                selectedAction = nil
            }
            Divider()
            ForEach(app.assistants.filter(\.enabled)) { assistant in
                Button(assistant.name) {
                    preferredAssistantID = assistant.id
                    selectedAction = nil
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .scaledFont(size: 10)
                Text(selectedAssistantName)
                    .scaledFont(size: 11.5, weight: .medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .scaledFont(size: 8, weight: .semibold)
            }
            .foregroundStyle(Theme.secondary)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var toolbarSend: some View {
        Button {
            submit()
        } label: {
            Image(systemName: "arrow.up")
                .scaledFont(size: 13, weight: .bold)
                .foregroundStyle(!canSubmit ? Theme.muted : Theme.onAccent)
                .frame(width: 34, height: 34)
                .background(Circle().fill(!canSubmit ? Theme.panelAlt : Theme.accent))
        }
        .buttonStyle(.plain)
        .disabled(!canSubmit)
        .keyboardShortcut(.return, modifiers: .command)
        .help("开始处理（⌘↩）")
    }

    private func dedupedOptions(_ options: [WorkbenchConfirmationOption]) -> [WorkbenchConfirmationOption] {
        var seen = Set<String>()
        var result: [WorkbenchConfirmationOption] = []
        for option in options where seen.insert(option.id).inserted {
            result.append(option)
        }
        return result
    }

    private func submit() {
        let text = trimmed
        guard !text.isEmpty || selectedAction != nil || selectedPurpose != .auto else { return }
        query = ""
        focused = false

        // 已从「技能&应用」选择明确动作：严格按 跳转 / 生成 / 查询 三类处理。
        if let action = selectedAction {
            selectedAction = nil
            switch action.kind {
            case .navigate, .query:
                if let route = action.route {
                    app.executeSmartSearchRoute(route, rawText: text)
                }
            case .generate:
                if let kind = action.generationKind {
                    app.openWorkbenchGeneration(kind, seed: text)
                }
            }
            return
        }

        if preferredAssistantID != "auto" {
            app.executeSmartSearch(text, preferredAssistantID: preferredAssistantID)
            return
        }

        let analysis = SmartSearchRouter.analyze(text)

        if selectedPurpose != .auto {
            let chosenRoute = selectedPurpose.route
            if let analysis,
               !analysis.isAmbiguous,
               let detected = WorkbenchPurpose(route: analysis.route),
               detected != selectedPurpose {
                let options = dedupedOptions([
                    WorkbenchConfirmationOption(route: chosenRoute),
                    WorkbenchConfirmationOption(route: analysis.route)
                ])
                pendingConfirmation = WorkbenchIntentConfirmation(
                    text: text,
                    message: "您选择的目的「\(selectedPurpose.title)」与输入内容识别结果「\(detected.title)」不一致，请确认要进入哪个工作模块：",
                    options: options
                )
                return
            }
            app.executeSmartSearchRoute(chosenRoute, rawText: text)
            return
        }

        guard let analysis else {
            app.executeSmartSearch(text, preferredAssistantID: nil)
            return
        }
        if analysis.isAmbiguous {
            let options = dedupedOptions(analysis.candidates.map { WorkbenchConfirmationOption(route: $0) })
            pendingConfirmation = WorkbenchIntentConfirmation(
                text: text,
                message: analysis.note.isEmpty
                    ? "我还不完全确定您要进入哪个工作模块，请确认后直接进入："
                    : "\(analysis.note)，请确认后直接进入：",
                options: options
            )
        } else {
            app.executeSmartSearchRoute(analysis.route, rawText: text)
        }
    }
}
