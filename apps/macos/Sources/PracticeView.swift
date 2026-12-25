import SwiftUI
import OpenLawyerCore

/// 工作型入口请求路由：这些模式归入「办案」，其余查询/资料型留在「知识」。
enum PracticeModeRequest {
    static func isWorkMode(_ raw: String) -> Bool {
        switch raw {
        case "contracts", "contract", "合同", "recipes", "配方", "runs", "出稿", "出稿记录",
             "evidence", "阅卷", "证据阅卷", "证据", "visualization", "可视化", "诉讼可视化",
             "doc-templates", "legal-documents", "document", "文书", "文书模板", "模板", "法律文书":
            return true
        default:
            return false
        }
    }
}

enum PracticeMode: String, CaseIterable, Identifiable {
    case evidence = "阅卷"
    case documents = "文书"
    case visualization = "可视化"
    case contracts = "合同"
    case recipes = "配方"
    case runs = "出稿"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .evidence: return "doc.text.viewfinder"
        case .documents: return "doc.on.doc.fill"
        case .visualization: return "chart.xyaxis.line"
        case .contracts: return "signature"
        case .recipes: return "square.stack.3d.up.fill"
        case .runs: return "clock.arrow.circlepath"
        }
    }

    var caption: String {
        switch self {
        case .evidence: return "证据阅卷"
        case .documents: return "文书模板"
        case .visualization: return "诉讼可视化"
        case .contracts: return "起草审查"
        case .recipes: return "复用交付"
        case .runs: return "历史成稿"
        }
    }

    var tint: Color {
        switch self {
        case .evidence: return Theme.accent
        case .documents: return Theme.purple
        case .visualization: return Theme.teal
        case .contracts: return Theme.amber
        case .recipes: return Theme.red
        case .runs: return Theme.secondary
        }
    }

    var subtitle: String {
        switch self {
        case .evidence:
            return "整理证据材料、梳理案件事实、深度阅卷，并可选择文书模板起草文书"
        case .documents:
            return "导入与查询文书模板、导入国内公开标准文书模板，按模板起草并保存法律文书"
        case .visualization:
            return "把案件材料变成可溯源的时间轴、案件看板、大事记、法律关系图、对抗图、统计图与课件"
        case .contracts:
            return "标准模板 + 律师范本学习 + AI 诊断，用于具体合同的起草与审查"
        case .recipes:
            return "把常用场景固化为可复用的交付流程，运行后自动保存出稿记录"
        case .runs:
            return "每一次出稿都可追溯、可复核"
        }
    }

    init?(request raw: String) {
        switch raw {
        case "evidence", "阅卷", "证据阅卷", "证据": self = .evidence
        case "doc-templates", "legal-documents", "document", "文书", "文书模板", "模板", "法律文书": self = .documents
        case "visualization", "可视化", "诉讼可视化": self = .visualization
        case "contracts", "contract", "合同": self = .contracts
        case "recipes", "配方": self = .recipes
        case "runs", "出稿", "出稿记录": self = .runs
        default: return nil
        }
    }
}

/// 与「知识」并列的「办案」板块：工作性质的工具入口统一放这里。
struct PracticeView: View {
    @EnvironmentObject var app: AppState
    @State private var mode: PracticeMode = .evidence

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: 280), spacing: 12, alignment: .top)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                switcher
                sectionContent
                    .padding(.top, 2)
            }
            .padding(24)
        }
        .onAppear { applyRequest() }
        .onChange(of: app.practiceRequest) { _, _ in applyRequest() }
    }

    private func applyRequest() {
        guard let raw = app.practiceRequest else { return }
        app.practiceRequest = nil
        if let requested = PracticeMode(request: raw) {
            withAnimation(.easeOut(duration: 0.16)) {
                mode = requested
            }
        }
    }

    // MARK: 页头（与知识板块保持完全一致的高度与间距）

    private var header: some View {
        PageHeader(
            title: "办案",
            subtitle: "阅卷 · 文书 · 可视化 · 合同 · 配方 · 出稿"
        )
    }

    // MARK: 入口导航：5 个办案工具统一卡片风格

    private var switcher: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 196), spacing: 12, alignment: .top)],
            alignment: .leading,
            spacing: 12
        ) {
            ForEach(PracticeMode.allCases) { item in
                featuredCard(item)
            }
        }
    }

    private func featuredCard(_ item: PracticeMode) -> some View {
        let selected = mode == item
        let summary: String
        switch item {
        case .evidence: summary = "深度阅卷 · 按模板起草文书"
        case .documents: summary = "模板库 · 导入 · 查询 · 起草"
        case .visualization: summary = "案件看板 · 时间轴 · 关系图 · 对抗图"
        case .contracts: summary = "模板 + 范本学习 + AI 诊断"
        case .recipes: summary = "场景 · 风格 · 变量 · 质检清单"
        case .runs: summary = "历史成稿记录 · 可随时复核"
        }
        return Button {
            withAnimation(.easeOut(duration: 0.16)) { mode = item }
        } label: {
            ZStack(alignment: .trailing) {
                // 半透明大号装饰水印
                Text(item.rawValue)
                    .scaledFont(size: 54, weight: .black)
                    .foregroundStyle(item.tint.opacity(selected ? 0.11 : 0.065))
                    .offset(x: 10, y: 6)
                    .allowsHitTesting(false)
                Image(systemName: item.icon)
                    .scaledFont(size: 62, weight: .regular)
                    .foregroundStyle(item.tint.opacity(selected ? 0.12 : 0.07))
                    .offset(x: -66, y: -8)
                    .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(item.tint.opacity(selected ? 0.18 : 0.11))
                            Image(systemName: item.icon)
                                .scaledFont(size: 15, weight: .semibold)
                                .foregroundStyle(item.tint.opacity(selected ? 1 : 0.88))
                        }
                        .frame(width: 36, height: 36)
                        Spacer()
                        if selected {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .scaledFont(size: 10, weight: .semibold)
                                Text("当前")
                                    .scaledFont(size: 9.5, weight: .medium)
                            }
                            .foregroundStyle(item.tint)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(item.tint.opacity(0.12)))
                        } else {
                            Text(countLabel(for: item))
                                .scaledMono(9)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer(minLength: 4)
                    Text(item.rawValue)
                        .scaledFont(size: 19, weight: .semibold)
                        .foregroundStyle(selected ? Theme.text : Theme.text.opacity(0.88))
                    Text(summary)
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary.opacity(0.86))
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(15)
            .frame(maxWidth: .infinity, minHeight: 138, maxHeight: 138, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [item.tint.opacity(selected ? 0.15 : 0.075), Theme.panel.opacity(0.88)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? item.tint.opacity(0.55) : Theme.border.opacity(0.9), lineWidth: selected ? 1.6 : 1)
            )
            .shadow(color: item.tint.opacity(selected ? 0.12 : 0), radius: 12, y: 5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(modeHelp(item))
    }

    // MARK: 各区块

    private func countLabel(for item: PracticeMode) -> String {
        switch item {
        case .evidence: return "AI"
        case .documents: return "\(app.documentTemplates.count)"
        case .visualization: return "\(LitigationVisualizationCatalog.modules.count)"
        case .contracts: return "\(app.contractTemplates.count)"
        case .recipes: return "\(app.recipes.count)"
        case .runs: return "\(app.runs.count)"
        }
    }

    private func modeHelp(_ item: PracticeMode) -> String {
        switch item {
        case .evidence:
            return "证据阅卷：整理证据材料、梳理案件事实、深度阅卷，并可选择文书模板起草文书"
        case .documents:
            return "文书：导入律师文书模板、查询模板、导入国内公开标准文书模板，并按模板起草文书"
        case .visualization:
            return "诉讼可视化：把判决书、起诉状、合同、流水、聊天记录整理成可溯源的时间轴、案件看板、大事记、法律关系图、庭审对抗图、统计图与课件（模型整理底稿，本机确定性渲染，无需 Python）"
        case .contracts:
            return "合同：模板 + 律师范本学习 + AI 诊断"
        case .recipes:
            return "配方：把常用场景固化为可复用的交付流程"
        case .runs:
            return "出稿：历史成稿记录，可随时复核"
        }
    }

    @ViewBuilder
    private var sectionContent: some View {
        switch mode {
        case .evidence:
            EvidenceReadingView()
        case .documents:
            LegalDocumentsSection()
        case .visualization:
            LitigationVisualizationView()
        case .contracts:
            ContractStudioSection()
        case .recipes:
            recipesSection
        case .runs:
            runsSection
        }
    }

    private var recipesSection: some View {
        Group {
            if app.recipes.isEmpty {
                EmptyHint(
                    symbol: "square.stack.3d.up",
                    title: "还没有交付配方",
                    detail: "配方 = 场景 + 风格 + 变量 + 质检清单"
                )
                .panel(padding: 16)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    sectionBar(
                        title: "交付配方",
                        count: app.recipes.count,
                        hint: "运行配方后，出稿会自动保存在「出稿」"
                    )
                    LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 12) {
                        ForEach(app.recipes) { recipe in
                            RecipeCard(recipe: recipe)
                        }
                    }
                }
            }
        }
    }

    private var runsSection: some View {
        Group {
            if app.runs.isEmpty {
                EmptyHint(
                    symbol: "clock.arrow.circlepath",
                    title: "还没有出稿记录",
                    detail: "运行任一配方后，记录会出现在这里"
                )
                .panel(padding: 16)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    sectionBar(
                        title: "出稿记录",
                        count: app.runs.count,
                        hint: "保留模型、时间与完整输出，可随时复核"
                    )
                    LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 12) {
                        ForEach(app.runs) { run in
                            GenerationRunCard(run: run) {
                                app.lastOutput = run.output
                                app.lastOutputTitle = run.recipeName
                                app.showOutput = true
                            }
                        }
                    }
                }
            }
        }
    }

    private func sectionBar(title: String, count: Int, hint: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .scaledFont(size: 13, weight: .semibold)
                .foregroundStyle(Theme.text)
            Text("\(count)")
                .scaledMono(9)
                .foregroundStyle(Theme.muted)
            Spacer()
            Text(hint)
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
        }
    }
}
