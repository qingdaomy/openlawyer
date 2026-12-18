import SwiftUI
import AppKit
import OpenLawyerCore

private enum KnowledgeMode: String, CaseIterable, Identifiable {
    case skills = "技能"
    case experts = "专家"
    case cases = "案例"
    case laws = "法规"
    case documents = "文档"
    case contracts = "合同"
    case recipes = "配方"
    case runs = "出稿"
    case evidence = "阅卷"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .skills: return "sparkles"
        case .experts: return "person.crop.rectangle.stack.fill"
        case .cases: return "building.columns.fill"
        case .laws: return "books.vertical.fill"
        case .documents: return "doc.text.fill"
        case .contracts: return "signature"
        case .recipes: return "square.stack.3d.up.fill"
        case .runs: return "clock.arrow.circlepath"
        case .evidence: return "doc.text.viewfinder"
        }
    }

    var caption: String {
        switch self {
        case .skills: return "开源规范"
        case .experts: return "工作流"
        case .cases: return "裁判文书网"
        case .laws: return "离线检索"
        case .documents: return "个人文书"
        case .contracts: return "起草审查"
        case .recipes: return "复用交付"
        case .runs: return "历史成稿"
        case .evidence: return "证据阅卷"
        }
    }

    var tint: Color {
        switch self {
        case .skills: return Theme.accent
        case .experts: return Theme.purple
        case .cases: return Theme.amber
        case .laws: return Theme.teal
        case .documents: return Theme.green
        case .contracts: return Theme.amber
        case .recipes: return Theme.red
        case .runs: return Theme.secondary
        case .evidence: return Theme.accent
        }
    }

    var subtitle: String {
        switch self {
        case .skills:
            return "\(LegalSkillLibrary.skills.count) 项开源法律技能，内置离线规范，选中即可交给小文执行"
        case .experts:
            return "\(LegalSkillLibrary.experts.count) 套专家工作流，串联多项技能完成端到端交付"
        case .cases:
            return "通过你本人已登录的浏览器会话检索中国裁判文书网，支持多选后交小文分析"
        case .laws:
            return "离线法规库，检索现行有效条文与司法解释"
        case .documents:
            return "你的范本、合同与文书，沉淀为个人知识资产"
        case .contracts:
            return "标准模板 + 律师范本学习 + AI 诊断"
        case .recipes:
            return "把常用场景固化为可复用的交付流程"
        case .runs:
            return "每一次出稿都可追溯、可复核"
        case .evidence:
            return "整理证据材料、梳理案件事实、辅助案件分析"
        }
    }

    init?(request: String) {
        switch request {
        case "skills", "技能": self = .skills
        case "experts", "专家": self = .experts
        case "cases", "案例", "裁判文书": self = .cases
        case "laws", "法规": self = .laws
        case "documents", "文档": self = .documents
        case "contracts", "合同": self = .contracts
        case "recipes", "配方": self = .recipes
        case "runs", "出稿", "出稿记录": self = .runs
        case "evidence", "阅卷", "证据阅卷", "证据": self = .evidence
        default: return nil
        }
    }
}

struct KnowledgeView: View {
    @EnvironmentObject var app: AppState
    @Environment(\.fontScale) private var fontScale
    @State private var mode: KnowledgeMode = .skills
    @State private var docQuery = ""
    @State private var lawQuery = ""
    @State private var lawResults: [LegalArticle] = []
    @State private var showImportContracts = false
    @State private var sendingDocument: KnowledgeDocument?

    private var gridColumns: [GridItem] {
        [GridItem(.adaptive(minimum: max(280, 280 * fontScale * 0.85)), spacing: 12, alignment: .top)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "知识",
                    subtitle: mode.subtitle
                ) {
                    headerActions
                }

                modeAtlas
                sectionContent
            }
            .padding(24)
        }
        .onAppear {
            LegalKnowledge.ensureInstalled()
            applyKnowledgeRequest()
            applyKnowledgeSeed()
        }
        .onChange(of: app.knowledgeRequest) { _, _ in
            applyKnowledgeRequest()
            applyKnowledgeSeed()
        }
        .onChange(of: app.knowledgeSearchSeed) { _, _ in applyKnowledgeSeed() }
        .sheet(isPresented: $showImportContracts) {
            ImportContractsSheet()
                .environmentObject(app)
        }
        .sheet(item: $sendingDocument) { document in
            SendContractSheet(
                title: document.title,
                contractBody: document.body,
                reference: ""
            )
            .environmentObject(app)
        }
    }

    // MARK: - Header & navigation

    @ViewBuilder
    private var headerActions: some View {
        if mode == .documents {
            HStack(spacing: 6) {
                Button {
                    showImportContracts = true
                } label: {
                    Label("导入合同", systemImage: "square.and.arrow.down.on.square")
                        .scaledFont(size: 11.5, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())

                Button {
                    app.showAddDocument = true
                } label: {
                    Label("粘贴文本", systemImage: "plus")
                        .scaledFont(size: 11.5, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                .help("粘贴文书文本入库")
            }
        }
    }

    private var modeAtlas: some View {
        HStack(spacing: 7) {
            ForEach(KnowledgeMode.allCases) { item in
                KnowledgeModeTile(
                    mode: item,
                    countLabel: item == .cases ? "在线" : (item == .evidence ? "AI" : "\(count(for: item))"),
                    selected: mode == item
                ) {
                    withAnimation(.easeOut(duration: 0.16)) {
                        mode = item
                    }
                }
            }
        }
    }

    private func count(for item: KnowledgeMode) -> Int {
        switch item {
        case .skills: return LegalSkillLibrary.skills.count
        case .experts: return LegalSkillLibrary.experts.count
        case .cases: return 0
        case .laws: return LegalKnowledge.stats().laws
        case .documents: return app.documents.count
        case .contracts: return app.contractTemplates.count
        case .recipes: return app.recipes.count
        case .runs: return app.runs.count
        case .evidence: return 0
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var sectionContent: some View {
        switch mode {
        case .skills:
            LegalCatalogSection(kind: .skill)
        case .experts:
            LegalCatalogSection(kind: .expert)
        case .cases:
            CaseSearchPanel()
        case .laws:
            lawsSection
        case .documents:
            documentsSection
        case .contracts:
            ContractStudioSection()
        case .recipes:
            recipesSection
        case .runs:
            runsSection
        case .evidence:
            EvidenceReadingView()
        }
    }

    private var filteredDocuments: [KnowledgeDocument] {
        let query = docQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return app.documents }
        return app.documents.filter { document in
            document.title.localizedCaseInsensitiveContains(query)
            || document.type.localizedCaseInsensitiveContains(query)
            || document.tags.localizedCaseInsensitiveContains(query)
            || document.body.localizedCaseInsensitiveContains(query)
        }
    }

    private var documentsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !app.documents.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.muted)
                    TextField("搜索标题、类型、标签或正文", text: $docQuery)
                        .textFieldStyle(.plain)
                        .scaledFont(size: 12)
                        .foregroundStyle(Theme.text)
                    if !docQuery.isEmpty {
                        Text("\(filteredDocuments.count) / \(app.documents.count)")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                        Button {
                            docQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .scaledFont(size: 12)
                                .foregroundStyle(Theme.muted)
                        }
                        .buttonStyle(.plain)
                        .help("清空搜索")
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.panel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1)
                )
            }

            if app.documents.isEmpty {
                EmptyHint(
                    symbol: "doc.badge.plus",
                    title: "知识库还是空的",
                    detail: "把你的范本、合同、意见书导进来，助理会从中提炼风格"
                )
                .panel(padding: 16)
            } else if filteredDocuments.isEmpty {
                EmptyHint(
                    symbol: "magnifyingglass",
                    title: "没有匹配的文书",
                    detail: "换一个关键词，或清空搜索查看全部 \(app.documents.count) 份文书"
                )
                .panel(padding: 16)
            } else {
                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 12) {
                    ForEach(filteredDocuments) { document in
                        DocumentCard(
                            document: document,
                            onSend: { sendingDocument = document },
                            onExport: { app.exportPDF(title: document.title, body: document.body) },
                            onDelete: { app.deleteDocument(document) }
                        )
                    }
                }
            }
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

    // MARK: - Laws

    private let lawExamples = ["竞业限制", "试用期", "房屋租赁", "民间借贷"]

    private var lawsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundStyle(Theme.teal)
                    TextField("搜索法条或法规名，例如：竞业限制", text: $lawQuery)
                        .textFieldStyle(.plain)
                        .scaledFont(size: 12.5)
                        .foregroundStyle(Theme.text)
                        .onSubmit { runLawSearch() }
                    if !lawQuery.isEmpty {
                        Button {
                            lawQuery = ""
                            lawResults = []
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .scaledFont(size: 12)
                                .foregroundStyle(Theme.muted)
                        }
                        .buttonStyle(.plain)
                        .help("清空搜索")
                    }
                    Button("检索") { runLawSearch() }
                        .buttonStyle(PrimaryButtonStyle())
                        .disabled(lawQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.leading, 12)
                .padding(.trailing, 8)
                .padding(.vertical, 8)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Theme.bg.opacity(0.72))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1)
                )

                HStack(spacing: 7) {
                    Text("常用")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                    ForEach(lawExamples, id: \.self) { item in
                        Button {
                            lawQuery = item
                            runLawSearch()
                        } label: {
                            Text(item)
                                .scaledFont(size: 10.5, weight: .medium)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(Theme.panelAlt))
                                .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                                .foregroundStyle(Theme.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Spacer(minLength: 4)
                    let stats = LegalKnowledge.stats()
                    if stats.laws > 0 {
                        Text("离线 · \(stats.laws) 部 · \(stats.articles) 条")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )

            if !LegalKnowledge.isAvailable {
                EmptyHint(
                    symbol: "books.vertical",
                    title: "法规库未安装",
                    detail: "把 laws.db 放到 tools/legal-kb/data 下即可离线检索"
                )
                .panel(padding: 16)
            } else if lawResults.isEmpty {
                EmptyHint(
                    symbol: "text.magnifyingglass",
                    title: "输入关键词开始检索",
                    detail: "支持法规名、条文关键词；数据来自国家法律法规数据库离线包"
                )
                .panel(padding: 16)
            } else {
                HStack(spacing: 8) {
                    Text("检索结果")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("\(lawResults.count) 条")
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Text("内容可选中复制，引用前请核对现行有效版本")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }

                LazyVGrid(columns: gridColumns, alignment: .leading, spacing: 12) {
                    ForEach(lawResults) { article in
                        LawArticleCard(article: article) {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString("\(article.lawName) \(article.articleNo)\n\(article.text)", forType: .string)
                            app.showToast("已复制法条")
                        }
                    }
                }
            }

            Text("数据来源：国家法律法规数据库 · 离线包")
                .scaledFont(size: 9)
                .foregroundStyle(Theme.muted)
        }
    }

    private func runLawSearch() {
        let query = lawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            lawResults = []
            return
        }
        lawResults = LegalKnowledge.search(query)
    }

    private func applyKnowledgeRequest() {
        guard let raw = app.knowledgeRequest,
              let requested = KnowledgeMode(request: raw) else { return }
        mode = requested
        app.knowledgeRequest = nil
        if requested == .laws, let seed = app.knowledgeSearchSeed {
            app.knowledgeSearchSeed = nil
            lawQuery = seed
            lawResults = LegalKnowledge.search(seed)
        }
    }

    private func applyKnowledgeSeed() {
        guard mode == .laws, let seed = app.knowledgeSearchSeed else { return }
        app.knowledgeSearchSeed = nil
        lawQuery = seed
        lawResults = LegalKnowledge.search(seed)
    }
}

// MARK: - Mode atlas tile

private struct KnowledgeModeTile: View {
    let mode: KnowledgeMode
    let countLabel: String
    let selected: Bool
    let action: () -> Void
    @Environment(\.fontScale) private var fontScale
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 4) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(mode.tint.opacity(selected ? 0.24 : 0.11))
                        Image(systemName: mode.icon)
                            .scaledFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(selected ? mode.tint : mode.tint.opacity(0.86))
                    }
                    .frame(width: 25, height: 25)
                    Spacer(minLength: 0)
                    Text(countLabel)
                        .scaledMono(9)
                        .foregroundStyle(selected ? mode.tint : Theme.muted)
                        .lineLimit(1)
                }

                Spacer(minLength: 7)

                Text(mode.rawValue)
                    .scaledFont(size: 12, weight: selected ? .semibold : .medium)
                    .foregroundStyle(selected ? Theme.text : Theme.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(mode.caption)
                    .scaledFont(size: 8.5)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .padding(.top, 1)
            }
            .padding(9)
            .frame(maxWidth: .infinity, minHeight: max(78, 78 * fontScale * 0.82), alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        selected
                            ? AnyShapeStyle(
                                LinearGradient(
                                    colors: [mode.tint.opacity(0.18), Theme.panel],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            : AnyShapeStyle(Theme.panel)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        selected
                            ? mode.tint.opacity(0.48)
                            : (hovering ? mode.tint.opacity(0.28) : Theme.border),
                        lineWidth: 1
                    )
            )
            .shadow(color: selected ? mode.tint.opacity(0.12) : Color.clear, radius: 9, y: 4)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("切换到\(mode.rawValue)")
    }
}

// MARK: - Document card

private struct DocumentCard: View {
    let document: KnowledgeDocument
    let onSend: () -> Void
    let onExport: () -> Void
    let onDelete: () -> Void

    private var tint: Color {
        if document.type.contains("合同") || document.type.contains("协议") {
            return Theme.amber
        }
        if document.type.contains("意见") || document.type.contains("法律") {
            return Theme.purple
        }
        if document.type.contains("范本") {
            return Theme.green
        }
        return Theme.accent
    }

    private var preview: String {
        let compact = document.body
            .replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return compact.isEmpty ? "（正文为空）" : compact
    }

    private var tags: [String] {
        document.tags
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.14))
                    Image(systemName: "doc.text.fill")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(tint)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 4) {
                    Text(document.title)
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        Text(document.type)
                            .scaledMono(8.5)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(tint.opacity(0.14)))
                            .foregroundStyle(tint)
                        Text(document.createdAt.formatted(date: .numeric, time: .omitted))
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                    }
                }
                Spacer(minLength: 0)
            }

            Text(preview)
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(4)
                .lineLimit(4)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)

            if !tags.isEmpty {
                HStack(spacing: 5) {
                    ForEach(tags.prefix(4), id: \.self) { tag in
                        TagChip(text: tag, tint: Theme.purple)
                    }
                    Spacer(minLength: 0)
                }
            }

            Rectangle()
                .fill(Theme.border.opacity(0.75))
                .frame(height: 1)

            HStack(spacing: 6) {
                Button("发送", action: onSend)
                    .buttonStyle(CompactActionButtonStyle(tint: Theme.accent, emphasized: true))
                Button("PDF", action: onExport)
                    .buttonStyle(CompactActionButtonStyle(tint: Theme.secondary))
                Spacer()
                Button("删除", action: onDelete)
                    .buttonStyle(CompactActionButtonStyle(tint: Theme.red))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .cardHover()
    }
}

// MARK: - Law result card

private struct LawArticleCard: View {
    let article: LegalArticle
    let onCopy: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(article.lawName)
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                    Text(article.articleNo)
                        .scaledMono(9)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Theme.teal.opacity(0.14)))
                        .foregroundStyle(Theme.teal)
                }
                Spacer(minLength: 0)
                Button("复制", action: onCopy)
                    .buttonStyle(CompactActionButtonStyle(tint: Theme.teal))
            }

            Text(article.text)
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(4)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal")
                    .scaledFont(size: 9)
                Text(article.status.isEmpty ? "现行有效" : article.status)
                    .scaledMono(8.5)
                Spacer()
            }
            .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }
}

// MARK: - Generation run card

private struct GenerationRunCard: View {
    let run: GenerationRun
    let onOpen: () -> Void

    private var preview: String {
        let compact = run.output
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return compact.isEmpty ? "（无输出内容）" : compact
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                    Image(systemName: "doc.text.magnifyingglass")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 3) {
                    Text(run.recipeName)
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(run.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Button("查看", action: onOpen)
                    .buttonStyle(CompactActionButtonStyle(tint: Theme.accent, emphasized: true))
            }

            Text(preview)
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(4)
                .lineLimit(4)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)

            Rectangle()
                .fill(Theme.border.opacity(0.75))
                .frame(height: 1)

            HStack(spacing: 6) {
                Image(systemName: "cpu")
                    .scaledFont(size: 9)
                Text(run.model)
                    .scaledMono(8.5)
                    .lineLimit(1)
                Spacer()
                if !run.status.isEmpty {
                    Text(run.status)
                        .scaledMono(8.5)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Theme.panelAlt))
                        .foregroundStyle(Theme.secondary)
                }
            }
            .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
        .cardHover()
    }
}

// MARK: - Recipe card

struct RecipeCard: View {
    let recipe: Recipe
    @EnvironmentObject var app: AppState
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.red.opacity(0.13))
                    Image(systemName: "square.stack.3d.up.fill")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.red)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 3) {
                    Text(recipe.name)
                        .scaledFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text("\(recipe.scenario) · v\(recipe.version) · \(recipe.variables.count) 个变量")
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            Text(recipe.prompt)
                .scaledFont(size: 11.5)
                .foregroundStyle(Theme.secondary)
                .lineSpacing(4)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .topLeading)

            if !recipe.checklist.isEmpty {
                HStack(spacing: 5) {
                    ForEach(recipe.checklist.prefix(3), id: \.self) { item in
                        TagChip(text: item, tint: Theme.green)
                    }
                    Spacer(minLength: 0)
                }
            }

            Rectangle()
                .fill(Theme.border.opacity(0.75))
                .frame(height: 1)

            HStack(spacing: 8) {
                Text("\(recipe.checklist.count) 项质检")
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button("运行配方") { app.runRecipe = recipe }
                    .buttonStyle(CompactActionButtonStyle(tint: Theme.accent, emphasized: true))
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(hovering ? Theme.accent.opacity(0.36) : Theme.border, lineWidth: 1)
        )
        .onHover { hovering = $0 }
    }
}

// MARK: - Compact buttons

private struct CompactActionButtonStyle: ButtonStyle {
    var tint: Color
    var emphasized: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaledFont(size: 10.5, weight: emphasized ? .semibold : .medium)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(
                        emphasized
                            ? tint.opacity(configuration.isPressed ? 0.92 : 0.82)
                            : tint.opacity(configuration.isPressed ? 0.22 : 0.12)
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .stroke(emphasized ? Color.clear : tint.opacity(0.24), lineWidth: 1)
            )
            .foregroundStyle(emphasized ? Theme.onAccent : tint)
    }
}
