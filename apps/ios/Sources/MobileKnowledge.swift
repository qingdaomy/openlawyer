import SwiftUI
import OpenLawyerCore

enum MobileKnowledgeMode: String, CaseIterable, Identifiable {
    case skills = "技能"
    case experts = "专家"
    case cases = "案例"
    case laws = "法规"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .skills: return "sparkles"
        case .experts: return "person.crop.rectangle.stack.fill"
        case .cases: return "building.columns.fill"
        case .laws: return "books.vertical.fill"
        }
    }

    var caption: String {
        switch self {
        case .skills: return "开源规范"
        case .experts: return "工作流"
        case .cases: return "裁判文书网"
        case .laws: return "离线检索"
        }
    }

    var countLabel: String {
        switch self {
        case .skills: return "\(LegalSkillLibrary.skills.count)"
        case .experts: return "\(LegalSkillLibrary.experts.count)"
        case .cases: return "在线"
        case .laws: return "条文"
        }
    }

    var tint: Color {
        switch self {
        case .skills: return MTheme.accent
        case .experts: return MTheme.purple
        case .cases: return MTheme.amber
        case .laws: return MTheme.teal
        }
    }

    init?(request: String) {
        switch request {
        case "skills", "技能": self = .skills
        case "experts", "专家": self = .experts
        case "cases", "案例", "裁判文书": self = .cases
        case "laws", "法规": self = .laws
        default: return nil
        }
    }
}

private struct MobileCaseFilters {
    var keywordScope = "全文"
    var cause = ""
    var caseName = ""
    var caseNo = ""
    var courtName = ""
    var courtLevel = ""
    var caseType = ""
    var procedureType = ""
    var documentType = ""
    var dateFrom = ""
    var dateTo = ""
    var caseLevel = ""
    var publicType = ""
    var judge = ""
    var party = ""
    var lawFirm = ""
    var lawyer = ""
    var legalBasis = ""

    private var values: [String] {
        [cause, caseName, caseNo, courtName, courtLevel, caseType, procedureType, documentType,
         dateFrom, dateTo, caseLevel, publicType, judge, party, lawFirm, lawyer, legalBasis]
    }

    var activeCount: Int {
        values.filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
    }

    func request(query: String, limit: Int = 50) -> CaseSearchRequest {
        CaseSearchRequest(
            query: query,
            limit: limit,
            keywordScope: keywordScope,
            cause: cause.trimmingCharacters(in: .whitespacesAndNewlines),
            caseName: caseName.trimmingCharacters(in: .whitespacesAndNewlines),
            caseNo: caseNo.trimmingCharacters(in: .whitespacesAndNewlines),
            courtName: courtName.trimmingCharacters(in: .whitespacesAndNewlines),
            courtLevel: courtLevel,
            caseType: caseType,
            procedureType: procedureType,
            documentType: documentType,
            dateFrom: dateFrom.trimmingCharacters(in: .whitespacesAndNewlines),
            dateTo: dateTo.trimmingCharacters(in: .whitespacesAndNewlines),
            caseLevel: caseLevel,
            publicType: publicType,
            judge: judge.trimmingCharacters(in: .whitespacesAndNewlines),
            party: party.trimmingCharacters(in: .whitespacesAndNewlines),
            lawFirm: lawFirm.trimmingCharacters(in: .whitespacesAndNewlines),
            lawyer: lawyer.trimmingCharacters(in: .whitespacesAndNewlines),
            legalBasis: legalBasis.trimmingCharacters(in: .whitespacesAndNewlines)
        )
    }
}

private enum MobileCaseFilterOptions {
    static let scopes = ["全文", "首部", "当事人段", "诉讼记录", "事实", "理由", "判决结果", "尾部", "其他"]
    static let courtLevels: [(String, String)] = [("", "全部"), ("1", "最高人民法院"), ("2", "高级法院"), ("3", "中级法院"), ("4", "基层法院")]
    static let caseTypes: [(String, String)] = [
        ("", "全部"), ("01", "管辖案件"), ("02", "刑事案件"), ("03", "民事案件"), ("04", "行政案件"),
        ("05", "国家赔偿与司法救助案件"), ("06", "区际司法协助案件"), ("07", "国际司法协助案件"),
        ("08", "司法制裁案件"), ("09", "非诉保全审查案件"), ("10", "执行案件"),
        ("11", "强制清算与破产案件"), ("99", "其他案件")
    ]
    static let procedures: [(String, String)] = [
        ("", "全部"), ("0201", "刑事一审"), ("0202", "刑事二审"), ("0203", "刑事审判监督"), ("0207", "刑事再审"),
        ("0301", "民事一审"), ("0302", "民事二审"), ("0303", "民事审判监督"), ("0307", "民事再审"),
        ("0401", "行政一审"), ("0402", "行政二审"), ("0403", "行政审判监督"), ("0407", "行政再审")
    ]
    static let documentTypes: [(String, String)] = [
        ("", "全部"), ("01", "判决书"), ("02", "裁定书"), ("03", "调解书"), ("04", "决定书"),
        ("05", "通知书"), ("09", "令"), ("10", "其他")
    ]
    static let caseLevels: [(String, String)] = [("", "全部"), ("01", "指导性案例"), ("02", "优秀文书")]
    static let publicTypes: [(String, String)] = [("", "全部"), ("01", "文书公开"), ("02", "信息公开")]
}

private struct MobileCaseArticleSheetData: Identifiable {
    let id = UUID()
    let title: String
    let text: String
}

private struct MobileCaseArticleSheet: View {
    let title: String
    let text: String
    @Environment(\.dismiss) private var dismiss

    private var blocks: [CaseArticleBlock] { CaseArticleFormatter.blocks(from: text) }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(blocks) { block in
                        articleBlock(block)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 36)
                .textSelection(.enabled)
            }
            .background(MTheme.bg)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .scaledFont(size: 11, weight: .semibold)
                    }
                    .accessibilityLabel("关闭")
                }
            }
        }
    }

    @ViewBuilder
    private func articleBlock(_ block: CaseArticleBlock) -> some View {
        switch block.kind {
        case .court:
            Text(block.text)
                .scaledFont(size: 15, weight: .semibold, design: .serif)
                .foregroundStyle(MTheme.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 6)
        case .title:
            Text(block.text)
                .scaledFont(size: 20, weight: .bold, design: .serif)
                .foregroundStyle(MTheme.text)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 10)
        case .caseNo:
            Text(block.text)
                .scaledFont(size: 13, weight: .medium, design: .serif)
                .foregroundStyle(MTheme.text)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.bottom, 22)
        case .signature:
            Text(block.text)
                .scaledFont(size: 13, design: .serif)
                .foregroundStyle(MTheme.text)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 100)
                .padding(.vertical, 2)
        case .date:
            Text(block.text)
                .scaledFont(size: 13, design: .serif)
                .foregroundStyle(MTheme.text)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.top, 8)
                .padding(.bottom, 4)
        case .paragraph:
            Text("\u{3000}\u{3000}" + block.text)
                .scaledFont(size: 13.5, design: .serif)
                .foregroundStyle(MTheme.text)
                .lineSpacing(8)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.bottom, 10)
        case .table(let rows):
            ScrollView(.horizontal, showsIndicators: true) {
                Grid(horizontalSpacing: 0, verticalSpacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                        GridRow {
                            ForEach(Array(row.enumerated()), id: \.offset) { _, cell in
                                Text(cell.isEmpty ? " " : cell)
                                    .scaledFont(size: 11, weight: rowIndex == 0 ? .semibold : .regular, design: .serif)
                                    .foregroundStyle(MTheme.text)
                                    .multilineTextAlignment(.leading)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .frame(minWidth: 78, maxWidth: 190, alignment: .leading)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 6)
                                    .background(rowIndex == 0 ? MTheme.panelAlt : (rowIndex % 2 == 0 ? MTheme.panel.opacity(0.55) : Color.clear))
                                    .overlay(Rectangle().stroke(MTheme.border, lineWidth: 0.5))
                            }
                        }
                    }
                }
                .background(MTheme.panel)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(MTheme.border, lineWidth: 1))
            }
            .padding(.vertical, 10)
        }
    }
}

enum MobileLegalSelection: Identifiable {
    case skill(LegalSkill)
    case expert(LegalExpert)

    var id: String {
        switch self {
        case .skill(let skill): return "skill:\(skill.id)"
        case .expert(let expert): return "expert:\(expert.id)"
        }
    }

    var source: LegalSkillSource {
        switch self {
        case .skill(let skill): return LegalSkillLibrary.source(for: skill)
        case .expert(let expert): return LegalSkillLibrary.source(for: expert)
        }
    }
}

private enum MobileLegalStyle {
    static func skillTint(_ category: String) -> Color {
        switch category {
        case "core": return MTheme.teal
        case "litigation": return MTheme.accent
        case "nonlitigation": return MTheme.green
        case "utility": return MTheme.amber
        default: return MTheme.purple
        }
    }

    static func skillSymbol(_ category: String) -> String {
        switch category {
        case "core": return "checkmark.shield.fill"
        case "litigation": return "building.columns.fill"
        case "nonlitigation": return "briefcase.fill"
        case "utility": return "wrench.and.screwdriver.fill"
        default: return "sparkles"
        }
    }

    static func expertTint(_ category: String) -> Color {
        switch category {
        case "诉讼争议": return MTheme.accent
        case "企业非诉": return MTheme.green
        case "劳动用工": return MTheme.teal
        default: return MTheme.purple
        }
    }

    static func expertSymbol(_ category: String) -> String {
        switch category {
        case "劳动用工": return "person.2.fill"
        case "企业非诉": return "building.2.fill"
        default: return "person.crop.rectangle.stack.fill"
        }
    }
}

struct MobileKnowledge: View {
    @EnvironmentObject var state: MobileState
    @State private var mode: MobileKnowledgeMode = .skills
    @State private var query = ""
    @State private var category = ""
    @State private var lawResults: [LegalSearchResult] = []
    @State private var loading = false
    @State private var searched = false
    @State private var errorText = ""
    @State private var caseResults: [CaseSearchItem] = []
    @State private var caseSelectedIDs: Set<String> = []
    @State private var caseSearched = false
    @State private var caseSearchedQuery = ""
    @State private var caseFilters = MobileCaseFilters()
    @State private var showCaseAdvanced = false
    @State private var articleSheet: MobileCaseArticleSheetData?
    @State private var articleLoadingID: String?

    private let lawExamples = ["竞业限制", "试用期", "房屋租赁", "民间借贷"]

    init(initialMode: String? = nil, initialQuery: String? = nil) {
        if let initialMode, let parsed = MobileKnowledgeMode(request: initialMode) {
            _mode = State(initialValue: parsed)
        }
        if let initialQuery {
            _query = State(initialValue: initialQuery)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                modeSwitcher
                searchBar

                switch mode {
                case .skills:
                    skillsContent
                case .experts:
                    expertsContent
                case .cases:
                    casesContent
                case .laws:
                    lawsContent
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 6)
            .padding(.bottom, 30)
        }
        .background(MTheme.bg)
        .navigationTitle("知识库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $articleSheet) { data in
            MobileCaseArticleSheet(title: data.title, text: data.text)
        }
        .onAppear {
            if mode == .laws && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !searched {
                searchLaws()
            }
            if mode == .cases && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !caseSearched {
                runCaseSearch()
            }
        }
        .onChange(of: mode) { _, _ in
            query = ""
            category = ""
            lawResults = []
            searched = false
            errorText = ""
            caseResults = []
            caseSelectedIDs = []
            caseSearched = false
            caseSearchedQuery = ""
            caseFilters = MobileCaseFilters()
            showCaseAdvanced = false
        }
    }

    // MARK: - Top controls

    private var modeSwitcher: some View {
        HStack(spacing: 8) {
            ForEach(MobileKnowledgeMode.allCases) { item in
                let selected = mode == item
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        mode = item
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(alignment: .top) {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(item.tint.opacity(selected ? 0.24 : 0.11))
                                Image(systemName: item.symbol)
                                    .scaledFont(size: 12, weight: .semibold)
                                    .foregroundStyle(item.tint)
                            }
                            .frame(width: 27, height: 27)
                            Spacer(minLength: 2)
                            Text(item.countLabel)
                                .scaledMono(9)
                                .foregroundStyle(selected ? item.tint : MTheme.muted)
                        }
                        Spacer(minLength: 8)
                        Text(item.rawValue)
                            .scaledFont(size: 13, weight: selected ? .semibold : .medium)
                            .foregroundStyle(selected ? MTheme.text : MTheme.secondary)
                        Text(item.caption)
                            .scaledFont(size: 9)
                            .foregroundStyle(MTheme.muted)
                            .padding(.top, 1)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
                    .background(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .fill(
                                selected
                                    ? AnyShapeStyle(
                                        LinearGradient(
                                            colors: [item.tint.opacity(0.18), MTheme.panel],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    : AnyShapeStyle(MTheme.panel)
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 13, style: .continuous)
                            .stroke(selected ? item.tint.opacity(0.5) : MTheme.border, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .scaledFont(size: 12, weight: .medium)
                .foregroundStyle(mode.tint)
            TextField(searchPlaceholder, text: $query)
                .textFieldStyle(.plain)
                .scaledFont(size: 12.5)
                .foregroundStyle(MTheme.text)
                .submitLabel(mode == .laws || mode == .cases ? .search : .done)
                .onSubmit {
                    if mode == .laws { searchLaws() }
                    if mode == .cases { runCaseSearch() }
                }
            if !query.isEmpty {
                Button {
                    query = ""
                    if mode == .laws {
                        lawResults = []
                        searched = false
                        errorText = ""
                    }
                    if mode == .cases {
                        caseResults = []
                        caseSelectedIDs = []
                        caseSearched = false
                        caseSearchedQuery = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(size: 12)
                        .foregroundStyle(MTheme.muted)
                }
                .buttonStyle(.plain)
            }
            if mode == .laws || mode == .cases {
                let busy = mode == .laws ? loading : state.caseSearchLoading
                let empty = query.trimmingCharacters(in: .whitespaces).isEmpty
                Button(busy ? "查询中…" : "检索") {
                    if mode == .laws { searchLaws() } else { runCaseSearch() }
                }
                .scaledFont(size: 11.5, weight: .semibold)
                .padding(.horizontal, 11)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.accent))
                .foregroundStyle(MTheme.onAccent)
                .buttonStyle(.plain)
                .disabled(busy || empty)
                .opacity((busy || empty) ? 0.45 : 1)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(MTheme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(MTheme.border, lineWidth: 1)
        )
    }

    private var searchPlaceholder: String {
        switch mode {
        case .skills: return "搜索技能名称、场景或关键词，例如：合同审查"
        case .experts: return "搜索专家名称、业务场景或配套技能"
        case .cases: return "搜索裁判文书网案例，例如：竞业限制 劳动合同"
        case .laws: return "搜索法条或法规名，例如：竞业限制"
        }
    }

    private var categoryChips: some View {
        let items: [(value: String, title: String, count: Int)]
        switch mode {
        case .skills:
            items = [
                ("", "全部", LegalSkillLibrary.skills.count),
                ("core", "底座", LegalSkillLibrary.skills(category: "core").count),
                ("litigation", "诉讼", LegalSkillLibrary.skills(category: "litigation").count),
                ("nonlitigation", "非诉", LegalSkillLibrary.skills(category: "nonlitigation").count),
                ("utility", "工具", LegalSkillLibrary.skills(category: "utility").count)
            ]
        case .experts:
            items = [
                ("", "全部", LegalSkillLibrary.experts.count),
                ("诉讼争议", "诉讼争议", LegalSkillLibrary.experts(category: "诉讼争议").count),
                ("企业非诉", "企业非诉", LegalSkillLibrary.experts(category: "企业非诉").count),
                ("劳动用工", "劳动用工", LegalSkillLibrary.experts(category: "劳动用工").count),
                ("通用与交付", "通用交付", LegalSkillLibrary.experts(category: "通用与交付").count)
            ]
        case .laws, .cases:
            items = []
        }

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items, id: \.value) { item in
                    let selected = category == item.value
                    Button {
                        category = item.value
                    } label: {
                        HStack(spacing: 4) {
                            Text(item.title)
                                .scaledFont(size: 10.5, weight: selected ? .semibold : .medium)
                            Text("\(item.count)")
                                .scaledMono(8.5)
                                .opacity(0.78)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(selected ? mode.tint.opacity(0.18) : MTheme.panel)
                        )
                        .overlay(
                            Capsule()
                                .stroke(selected ? mode.tint.opacity(0.45) : MTheme.border, lineWidth: 1)
                        )
                        .foregroundStyle(selected ? mode.tint : MTheme.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Skills

    private var filteredSkills: [LegalSkill] {
        LegalSkillLibrary.searchSkills(query, category: category.isEmpty ? nil : category)
    }

    private var filteredExperts: [LegalExpert] {
        LegalSkillLibrary.searchExperts(query, category: category.isEmpty ? nil : category)
    }

    private var skillsContent: some View {
        VStack(alignment: .leading, spacing: 11) {
            categoryChips
            sectionSummary(title: "技能规范", visible: filteredSkills.count, total: LegalSkillLibrary.skills.count)

            if filteredSkills.isEmpty {
                emptyState(
                    symbol: "magnifyingglass",
                    title: "没有匹配的技能",
                    detail: "换一个关键词，或切换到其他分类看看"
                )
            } else {
                ForEach(filteredSkills) { skill in
                    NavigationLink {
                        MobileLegalDetailView(selection: .skill(skill))
                            .environmentObject(state)
                    } label: {
                        MobileSkillCard(skill: skill)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Experts

    private var expertsContent: some View {
        VStack(alignment: .leading, spacing: 11) {
            categoryChips
            sectionSummary(title: "专家工作流", visible: filteredExperts.count, total: LegalSkillLibrary.experts.count)

            if filteredExperts.isEmpty {
                emptyState(
                    symbol: "magnifyingglass",
                    title: "没有匹配的专家",
                    detail: "换一个关键词，或切换到其他分类看看"
                )
            } else {
                ForEach(filteredExperts) { expert in
                    NavigationLink {
                        MobileLegalDetailView(selection: .expert(expert))
                            .environmentObject(state)
                    } label: {
                        MobileExpertCard(expert: expert)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func sectionSummary(title: String, visible: Int, total: Int) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .scaledFont(size: 12.5, weight: .semibold)
                .foregroundStyle(MTheme.text)
            Text(visible == total ? "共 \(visible)" : "\(visible) / \(total)")
                .scaledMono(9)
                .foregroundStyle(MTheme.muted)
            Spacer()
            Text("点击查看规范")
                .scaledFont(size: 9.5)
                .foregroundStyle(MTheme.muted)
        }
    }

    // MARK: - Cases

    private func runCaseSearch(_ override: String? = nil) {
        let q = (override ?? query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !state.caseSearchLoading else { return }
        guard !q.isEmpty || caseFilters.activeCount > 0 else { return }
        query = q
        caseResults = []
        caseSelectedIDs = []
        caseSearched = false
        let request = caseFilters.request(query: q, limit: 50)
        let displayQuery = q.isEmpty ? "高级检索" : q
        Task {
            let ok = await state.searchCases(request: request)
            await MainActor.run {
                caseSearched = true
                let responseQuery = state.caseSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                caseSearchedQuery = responseQuery.isEmpty ? displayQuery : responseQuery
                if ok {
                    caseResults = state.caseSearchResults
                }
            }
        }
    }

    private var selectedCaseItems: [CaseSearchItem] {
        caseResults.filter { caseSelectedIDs.contains($0.id) }
    }

    private var casesContent: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                Image(systemName: "building.columns.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.amber)
                    .frame(width: 32, height: 32)
                    .background(RoundedRectangle(cornerRadius: 9).fill(MTheme.amber.opacity(0.14)))
                VStack(alignment: .leading, spacing: 2) {
                    Text("中国裁判文书网案例检索")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("通过 Mac 上你本人已登录的浏览器会话检索，不保存本地案例库")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mCard(padding: 12)

            Button {
                withAnimation(.easeOut(duration: 0.16)) { showCaseAdvanced.toggle() }
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "slider.horizontal.3")
                        .scaledFont(size: 11, weight: .semibold)
                        .foregroundStyle(MTheme.amber)
                    Text(showCaseAdvanced ? "收起高级检索" : "高级检索")
                        .scaledFont(size: 11.5, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    if caseFilters.activeCount > 0 {
                        Text("\(caseFilters.activeCount)")
                            .scaledMono(8.5)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(MTheme.amber.opacity(0.14)))
                            .foregroundStyle(MTheme.amber)
                    }
                    Spacer()
                    Image(systemName: showCaseAdvanced ? "chevron.up" : "chevron.down")
                        .scaledFont(size: 10, weight: .semibold)
                        .foregroundStyle(MTheme.muted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(RoundedRectangle(cornerRadius: 9).fill(MTheme.panel))
                .overlay(RoundedRectangle(cornerRadius: 9).stroke(MTheme.border, lineWidth: 1))
            }
            .buttonStyle(.plain)

            if showCaseAdvanced {
                caseAdvancedFields
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text("试试")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                    ForEach(["竞业限制", "劳动合同解除", "民间借贷", "股权转让"], id: \.self) { item in
                        Button {
                            query = item
                            runCaseSearch(item)
                        } label: {
                            Text(item)
                                .scaledFont(size: 10.5, weight: .medium)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(MTheme.panel))
                                .overlay(Capsule().stroke(MTheme.border, lineWidth: 1))
                                .foregroundStyle(MTheme.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if state.caseSearchLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在通过 Mac 上的中国裁判文书网登录会话检索…")
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mCard(padding: 12)
            }

            if !state.caseSearchMessage.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(state.caseSearchMessage)
                        .scaledFont(size: 11)
                        .foregroundStyle(state.caseSearchNeedLogin ? MTheme.amber : MTheme.red)
                        .lineSpacing(3)
                    if state.caseSearchNeedLogin {
                        Text("请到 我的 → 设置 → 案例检索 中打开登录并完成登录后重试。")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(MTheme.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mCard(padding: 12)
            }

            if !caseResults.isEmpty {
                HStack(spacing: 8) {
                    Text("共 \(state.caseSearchTotal) 篇 · 展示 \(caseResults.count) 篇")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.secondary)
                    Spacer()
                    Button(caseSelectedIDs.count == caseResults.count ? "取消全选" : "全选") {
                        if caseSelectedIDs.count == caseResults.count {
                            caseSelectedIDs.removeAll()
                        } else {
                            caseSelectedIDs = Set(caseResults.map(\.id))
                        }
                    }
                    .scaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(MTheme.accent)
                }

                Button {
                    state.analyzeCasesWithDocument(query: caseSearchedQuery, items: selectedCaseItems)
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "text.bubble.fill")
                            .scaledFont(size: 12)
                        Text("让小文分析所选案例（\(selectedCaseItems.count)）")
                            .scaledFont(size: 12, weight: .semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(MTheme.accent.opacity(selectedCaseItems.isEmpty ? 0.35 : 1))
                    )
                    .foregroundStyle(MTheme.onAccent)
                }
                .buttonStyle(.plain)
                .disabled(selectedCaseItems.isEmpty)

                Text("勾选多份文书后交给小文，按争议焦点分析支持/不利观点；所有结论仅依据检索结果，摘要不足会提示打开原文核对。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(MTheme.muted)
                    .lineSpacing(2)

                ForEach(caseResults) { item in
                    caseCard(item)
                }
            } else if caseSearched && !state.caseSearchLoading && !state.caseSearchNeedLogin && state.caseSearchMessage.isEmpty {
                VStack(spacing: 7) {
                    Image(systemName: "building.columns")
                        .scaledFont(size: 22, weight: .light)
                        .foregroundStyle(MTheme.muted)
                    Text("没有检索到相关文书")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundStyle(MTheme.secondary)
                    Text("换一个关键词、案由或争议焦点再试")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .mCard(padding: 14)
            }
        }
    }

    private var caseAdvancedFields: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("高级检索")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text("字段与分类对照中国裁判文书网")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(MTheme.muted)
                Spacer()
                Button("清空条件") { caseFilters = MobileCaseFilters() }
                    .scaledFont(size: 10, weight: .medium)
                    .foregroundStyle(MTheme.accent)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 146), spacing: 8)], alignment: .leading, spacing: 8) {
                caseSelectField("关键词范围", selection: $caseFilters.keywordScope,
                                options: MobileCaseFilterOptions.scopes.map { ($0, $0) })
                caseTextField("案由", text: $caseFilters.cause, placeholder: "如：民间借贷纠纷")
                caseTextField("案件名称", text: $caseFilters.caseName, placeholder: "案件名称")
                caseTextField("案号", text: $caseFilters.caseNo, placeholder: "案号")
                caseTextField("法院名称", text: $caseFilters.courtName, placeholder: "法院名称")
                caseSelectField("法院层级", selection: $caseFilters.courtLevel, options: MobileCaseFilterOptions.courtLevels)
                caseSelectField("案件类型", selection: $caseFilters.caseType, options: MobileCaseFilterOptions.caseTypes)
                caseSelectField("审判程序", selection: $caseFilters.procedureType, options: MobileCaseFilterOptions.procedures)
                caseSelectField("文书类型", selection: $caseFilters.documentType, options: MobileCaseFilterOptions.documentTypes)
                caseTextField("裁判日期起", text: $caseFilters.dateFrom, placeholder: "YYYY-MM-DD")
                caseTextField("裁判日期止", text: $caseFilters.dateTo, placeholder: "YYYY-MM-DD")
                caseSelectField("案例等级", selection: $caseFilters.caseLevel, options: MobileCaseFilterOptions.caseLevels)
                caseSelectField("公开类型", selection: $caseFilters.publicType, options: MobileCaseFilterOptions.publicTypes)
                caseTextField("审判人员", text: $caseFilters.judge, placeholder: "法官姓名")
                caseTextField("当事人", text: $caseFilters.party, placeholder: "当事人")
                caseTextField("律所", text: $caseFilters.lawFirm, placeholder: "律师事务所")
                caseTextField("律师", text: $caseFilters.lawyer, placeholder: "律师姓名")
                caseTextField("法律依据", text: $caseFilters.legalBasis, placeholder: "法条名称")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 12)
    }

    private func caseTextField(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .scaledFont(size: 9.5)
                .foregroundStyle(MTheme.secondary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .scaledFont(size: 11)
                .foregroundStyle(MTheme.text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 7).fill(MTheme.bg))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(MTheme.border, lineWidth: 1))
        }
    }

    private func caseSelectField(_ label: String, selection: Binding<String>, options: [(String, String)]) -> some View {
        let selectedLabel = options.first { $0.0 == selection.wrappedValue }?.1 ?? "请选择"
        return VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .scaledFont(size: 9.5)
                .foregroundStyle(MTheme.secondary)
            Menu {
                ForEach(options, id: \.0) { option in
                    Button(option.1) { selection.wrappedValue = option.0 }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(selectedLabel)
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.text)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                        .scaledFont(size: 8, weight: .semibold)
                        .foregroundStyle(MTheme.muted)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)
                .background(RoundedRectangle(cornerRadius: 7).fill(MTheme.bg))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(MTheme.border, lineWidth: 1))
            }
        }
    }

    private func openCaseArticle(_ item: CaseSearchItem) {
        guard !item.url.isEmpty else { return }
        articleLoadingID = item.id
        Task {
            let response = await state.fetchCaseArticle(url: item.url)
            await MainActor.run {
                articleLoadingID = nil
                if response.ok {
                    articleSheet = MobileCaseArticleSheetData(title: item.title, text: response.text)
                } else {
                    state.show(ToastText: response.message.isEmpty ? "原文加载失败" : response.message)
                }
            }
        }
    }

    private func caseCard(_ item: CaseSearchItem) -> some View {
        let selected = caseSelectedIDs.contains(item.id)
        return HStack(alignment: .top, spacing: 9) {
            Button {
                if selected {
                    caseSelectedIDs.remove(item.id)
                } else {
                    caseSelectedIDs.insert(item.id)
                }
            } label: {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .scaledFont(size: 18, weight: .medium)
                    .foregroundStyle(selected ? MTheme.accent : MTheme.muted)
                    .padding(.top, 1)
            }
            .buttonStyle(.plain)

            VStack(alignment: .leading, spacing: 5) {
                Text(item.title)
                    .scaledFont(size: 12.5, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                    .lineLimit(2)
                HStack(spacing: 5) {
                    if !item.caseNo.isEmpty { caseChip(item.caseNo, tint: MTheme.accent) }
                    if !item.court.isEmpty { caseChip(item.court, tint: MTheme.green) }
                    if !item.judgmentDate.isEmpty { caseChip(item.judgmentDate, tint: MTheme.secondary) }
                }
                if !item.reason.isEmpty {
                    Text(item.reason)
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(3)
                        .lineLimit(4)
                }
                if !item.url.isEmpty {
                    Button {
                        openCaseArticle(item)
                    } label: {
                        Label(articleLoadingID == item.id ? "加载原文中…" : "在 OpenLawyer 中打开原文",
                              systemImage: "doc.text.magnifyingglass")
                            .scaledFont(size: 10.5, weight: .medium)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 7).fill(MTheme.accent.opacity(0.10)))
                            .foregroundStyle(MTheme.accent)
                    }
                    .buttonStyle(.plain)
                    .disabled(articleLoadingID == item.id)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 12)
    }

    private func caseChip(_ text: String, tint: Color) -> some View {
        Text(text)
            .scaledMono(8)
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(tint.opacity(0.12)))
            .lineLimit(1)
    }

    // MARK: - Laws

    private var lawsContent: some View {
        VStack(alignment: .leading, spacing: 11) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    Text("常用")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                    ForEach(lawExamples, id: \.self) { item in
                        Button {
                            query = item
                            searchLaws()
                        } label: {
                            Text(item)
                                .scaledFont(size: 10.5, weight: .medium)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(MTheme.panel))
                                .overlay(Capsule().stroke(MTheme.border, lineWidth: 1))
                                .foregroundStyle(MTheme.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if !state.hubConnected {
                Text("未连接 Mac。法规库在 Mac 本地，需要 Hub 在线才能查询；技能与专家仍可离线浏览。")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(MTheme.amber)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard(padding: 12)
            }

            if !errorText.isEmpty {
                Text(errorText)
                    .scaledFont(size: 10.5)
                    .foregroundStyle(MTheme.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard(padding: 12)
            }

            if !searched && errorText.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    Text("离线法规检索")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("输入关键词或点击常用词开始检索。查询走 Mac 上的离线法规库，不把问题发到第三方。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mCard()
            }

            if searched && resultsEmpty && !loading && errorText.isEmpty {
                emptyState(
                    symbol: "text.magnifyingglass",
                    title: "没有匹配的法条",
                    detail: "换一个关键词，或在 Mac 知识库确认法规库已安装"
                )
            }

            ForEach(lawResults) { article in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .top, spacing: 8) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(article.lawName)
                                .scaledFont(size: 12.5, weight: .semibold)
                                .foregroundStyle(MTheme.text)
                            Text(article.articleNo)
                                .scaledMono(9)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(MTheme.teal.opacity(0.14)))
                                .foregroundStyle(MTheme.teal)
                        }
                        Spacer(minLength: 0)
                        Button {
                            UIPasteboard.general.string = "\(article.lawName) \(article.articleNo)\n\(article.text)"
                            state.show(ToastText: "已复制法条")
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                                .scaledFont(size: 10, weight: .medium)
                        }
                        .buttonStyle(.bordered)
                        .tint(MTheme.teal)
                        .controlSize(.mini)
                    }
                    Text(article.text)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(4)
                        .textSelection(.enabled)
                    HStack(spacing: 4) {
                        Image(systemName: "checkmark.seal")
                            .scaledFont(size: 9)
                        Text(article.status.isEmpty ? "现行有效" : article.status)
                            .scaledMono(8.5)
                    }
                    .foregroundStyle(MTheme.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mCard(padding: 13)
            }

            if searched && !lawResults.isEmpty {
                Text("来源：国家法律法规数据库 · Mac 离线法规库")
                    .scaledFont(size: 9)
                    .foregroundStyle(MTheme.muted)
            }
        }
    }

    private var resultsEmpty: Bool { lawResults.isEmpty }

    private func searchLaws() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let client = state.hubClient else { return }
        loading = true
        searched = true
        errorText = ""
        Task {
            do {
                let items = try await client.searchLegal(query: trimmed)
                await MainActor.run {
                    lawResults = items
                    loading = false
                }
            } catch {
                await MainActor.run {
                    lawResults = []
                    loading = false
                    errorText = "查询失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private func emptyState(symbol: String, title: String, detail: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .scaledFont(size: 22, weight: .light)
                .foregroundStyle(MTheme.muted)
            Text(title)
                .scaledFont(size: 12, weight: .medium)
                .foregroundStyle(MTheme.secondary)
            Text(detail)
                .scaledFont(size: 10.5)
                .foregroundStyle(MTheme.muted)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .mCard(padding: 14)
    }
}

// MARK: - Catalog cards

private struct MobileSkillCard: View {
    let skill: LegalSkill

    private var tint: Color { MobileLegalStyle.skillTint(skill.category) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.14))
                    Image(systemName: MobileLegalStyle.skillSymbol(skill.category))
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(tint)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(skill.name)
                        .scaledFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text(skill.id)
                        .scaledMono(8.5)
                        .foregroundStyle(MTheme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(skill.categoryName)
                    .scaledMono(8.5)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(tint.opacity(0.14)))
                    .foregroundStyle(tint)
            }

            Text(skill.summary)
                .scaledFont(size: 11.5)
                .foregroundStyle(MTheme.secondary)
                .lineSpacing(3)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 5) {
                if !skill.scripts.isEmpty {
                    MobileMetaPill(text: "脚本 \(skill.scripts.count)", symbol: "terminal")
                }
                if !skill.references.isEmpty {
                    MobileMetaPill(text: "参考 \(skill.references.count)", symbol: "books.vertical")
                }
                if skill.hasEvals {
                    MobileMetaPill(text: "评估", symbol: "checkmark.seal")
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .scaledFont(size: 9, weight: .semibold)
                    .foregroundStyle(MTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .mCard(padding: 13)
    }
}

private struct MobileExpertCard: View {
    let expert: LegalExpert

    private var tint: Color { MobileLegalStyle.expertTint(expert.category) }

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(0.14))
                    Image(systemName: MobileLegalStyle.expertSymbol(expert.category))
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(tint)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text(expert.name)
                        .scaledFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text(expert.id)
                        .scaledMono(8.5)
                        .foregroundStyle(MTheme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(expert.categoryName)
                    .scaledMono(8.5)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(tint.opacity(0.14)))
                    .foregroundStyle(tint)
            }

            Text(expert.summary)
                .scaledFont(size: 11.5)
                .foregroundStyle(MTheme.secondary)
                .lineSpacing(3)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 6) {
                MobileMetaPill(text: "\(expert.skillIds.count) 项技能", symbol: "square.stack.3d.up.fill")
                if let first = expert.skillNames.first {
                    Text(first + (expert.skillNames.count > 1 ? " 等" : ""))
                        .scaledFont(size: 9.5)
                        .foregroundStyle(MTheme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .scaledFont(size: 9, weight: .semibold)
                    .foregroundStyle(MTheme.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .mCard(padding: 13)
    }
}

private struct MobileMetaPill: View {
    let text: String
    let symbol: String

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: symbol)
                .scaledFont(size: 8, weight: .medium)
            Text(text)
                .scaledMono(8.5)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 3)
        .background(RoundedRectangle(cornerRadius: 5).fill(MTheme.panelAlt))
        .foregroundStyle(MTheme.muted)
    }
}

// MARK: - Detail

struct MobileLegalDetailView: View {
    @EnvironmentObject var state: MobileState
    @State private var selection: MobileLegalSelection
    @State private var copied = false

    init(selection: MobileLegalSelection) {
        _selection = State(initialValue: selection)
    }

    private var tint: Color {
        switch selection {
        case .skill(let skill): return MobileLegalStyle.skillTint(skill.category)
        case .expert(let expert): return MobileLegalStyle.expertTint(expert.category)
        }
    }

    private var symbol: String {
        switch selection {
        case .skill(let skill): return MobileLegalStyle.skillSymbol(skill.category)
        case .expert(let expert): return MobileLegalStyle.expertSymbol(expert.category)
        }
    }

    private var title: String {
        switch selection {
        case .skill(let skill): return skill.name
        case .expert(let expert): return expert.name
        }
    }

    private var identifier: String {
        switch selection {
        case .skill(let skill): return "技能 · \(skill.id)"
        case .expert(let expert): return "专家 · \(expert.id) · 引用 \(expert.skillIds.count) 项技能"
        }
    }

    private var summary: String {
        switch selection {
        case .skill(let skill): return skill.summary
        case .expert(let expert): return expert.summary
        }
    }

    private var bodyMarkdown: String {
        switch selection {
        case .skill(let skill): return skill.body
        case .expert(let expert): return expert.body
        }
    }

    private var categoryName: String {
        switch selection {
        case .skill(let skill): return skill.categoryName
        case .expert(let expert): return expert.categoryName
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                summaryBox

                if case .expert(let expert) = selection {
                    linkedSkills(expert)
                }
                if case .skill(let skill) = selection {
                    skillResources(skill)
                }

                MobileLegalMarkdownView(markdown: bodyMarkdown, tint: tint)
                sourceFooter
            }
            .padding(.horizontal, 14)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(MTheme.bg)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom) {
            actionBar
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(tint.opacity(0.15))
                Image(systemName: symbol)
                    .scaledFont(size: 18, weight: .semibold)
                    .foregroundStyle(tint)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .scaledFont(size: 19, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                HStack(spacing: 6) {
                    Text(categoryName)
                        .scaledMono(9)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(tint.opacity(0.15)))
                        .foregroundStyle(tint)
                }
                Text(identifier)
                    .scaledMono(9)
                    .foregroundStyle(MTheme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
    }

    private var summaryBox: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "text.quote")
                .scaledFont(size: 11, weight: .semibold)
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(summary)
                .scaledFont(size: 12, weight: .medium)
                .foregroundStyle(MTheme.text.opacity(0.92))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(tint.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(tint.opacity(0.22), lineWidth: 1)
        )
    }

    private func linkedSkills(_ expert: LegalExpert) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "square.stack.3d.up.fill")
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(tint)
                Text("配套技能")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(MTheme.text)
                Text("\(expert.skillIds.count) 项")
                    .scaledMono(9)
                    .foregroundStyle(MTheme.muted)
            }

            ForEach(Array(expert.skillIds.enumerated()), id: \.offset) { index, skillId in
                let name = index < expert.skillNames.count ? expert.skillNames[index] : skillId
                if let skill = LegalSkillLibrary.skill(id: skillId) {
                    NavigationLink {
                        MobileLegalDetailView(selection: .skill(skill))
                            .environmentObject(state)
                    } label: {
                        HStack(spacing: 7) {
                            Text(name)
                                .scaledFont(size: 11.5, weight: .medium)
                                .foregroundStyle(MTheme.text)
                            Spacer()
                            Text(skill.id)
                                .scaledMono(8)
                                .foregroundStyle(MTheme.muted)
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .scaledFont(size: 8.5, weight: .semibold)
                                .foregroundStyle(MTheme.muted)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(MTheme.panelAlt.opacity(0.82))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(MTheme.border, lineWidth: 1)
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    Text(name)
                        .scaledFont(size: 11)
                        .foregroundStyle(MTheme.muted)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(MTheme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(MTheme.border, lineWidth: 1)
        )
    }

    private func skillResources(_ skill: LegalSkill) -> some View {
        let hasFiles = !skill.scripts.isEmpty || !skill.references.isEmpty
        return Group {
            if hasFiles || skill.hasEvals {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Image(systemName: "paperclip")
                            .scaledFont(size: 10, weight: .semibold)
                            .foregroundStyle(tint)
                        Text("技能资源")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(MTheme.text)
                        Text("来自上游仓库的文件清单")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(MTheme.muted)
                        Spacer()
                    }
                    if !skill.scripts.isEmpty {
                        resourceGroup(title: "脚本", symbol: "terminal", files: skill.scripts)
                    }
                    if !skill.references.isEmpty {
                        resourceGroup(title: "参考资料", symbol: "books.vertical", files: skill.references)
                    }
                    if !skill.scripts.isEmpty {
                        Text("脚本仅列出上游文件清单；涉及外部检索 API 或本地运行环境时，当前对话不会伪造执行结果。")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(MTheme.muted)
                            .lineSpacing(2)
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(MTheme.panel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(MTheme.border, lineWidth: 1)
                )
            }
        }
    }

    private func resourceGroup(title: String, symbol: String, files: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .scaledFont(size: 9, weight: .semibold)
                    .foregroundStyle(tint)
                Text(title)
                    .scaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(MTheme.secondary)
                Text("\(files.count)")
                    .scaledMono(8.5)
                    .foregroundStyle(MTheme.muted)
            }
            ForEach(files, id: \.self) { file in
                Text(file)
                    .scaledMono(9)
                    .foregroundStyle(MTheme.text.opacity(0.78))
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(MTheme.panelAlt.opacity(0.8))
                    )
            }
        }
    }

    private var sourceFooter: some View {
        let source = selection.source
        return HStack(alignment: .center, spacing: 8) {
            Image(systemName: "shippingbox.fill")
                .scaledFont(size: 10, weight: .semibold)
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text("内容来源：\(source.name)")
                    .scaledFont(size: 10, weight: .medium)
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(1)
                Text("\(source.license) · 上游 \(String(source.commit.prefix(7))) · 规范正文已内置")
                    .scaledMono(8.5)
                    .foregroundStyle(MTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            Link(destination: URL(string: source.url) ?? URL(string: "https://github.com")!) {
                HStack(spacing: 3) {
                    Text("源仓库")
                    Image(systemName: "arrow.up.right")
                }
                .scaledFont(size: 9.5, weight: .semibold)
                .foregroundStyle(tint)
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(MTheme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(MTheme.border, lineWidth: 1)
        )
    }

    private var actionBar: some View {
        HStack(spacing: 8) {
            Button {
                UIPasteboard.general.string = bodyMarkdown
                copied = true
                state.show(ToastText: "已复制规范")
                Task {
                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                    await MainActor.run { copied = false }
                }
            } label: {
                Label(copied ? "已复制" : "复制规范", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .scaledFont(size: 12, weight: .medium)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.bordered)
            .tint(MTheme.secondary)

            Button {
                switch selection {
                case .skill(let skill):
                    state.useLegalSkill(kind: "skill", id: skill.id, name: skill.name)
                case .expert(let expert):
                    state.useLegalSkill(kind: "expert", id: expert.id, name: expert.name)
                }
            } label: {
                Label("在对话中使用", systemImage: "bubble.left.and.text.bubble.right")
                    .scaledFont(size: 12, weight: .semibold)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
            }
            .buttonStyle(.borderedProminent)
            .tint(MTheme.accent)
            .foregroundStyle(MTheme.onAccent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            MTheme.bg.opacity(0.97)
                .overlay(alignment: .top) {
                    Rectangle().fill(MTheme.border).frame(height: 1)
                }
        )
    }
}

// MARK: - Shared Markdown renderer (iOS)

private struct MobileLegalMarkdownView: View {
    let markdown: String
    let tint: Color
    private let blocks: [LegalMarkdownBlock]

    init(markdown: String, tint: Color) {
        self.markdown = markdown
        self.tint = tint
        self.blocks = LegalMarkdownParser.parse(markdown)
    }

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func blockView(_ block: LegalMarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            headingView(level: level, text: text)
        case .paragraph(let text):
            inlineText(text)
                .scaledFont(size: 12.5)
                .foregroundStyle(MTheme.text.opacity(0.88))
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        case .list(let items):
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(item.marker)
                            .scaledFont(size: 11.5, weight: .semibold)
                            .foregroundStyle(tint)
                            .frame(minWidth: item.marker == "•" ? 9 : 22, alignment: .trailing)
                        inlineText(item.text)
                            .scaledFont(size: 12.5)
                            .foregroundStyle(MTheme.text.opacity(0.88))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.vertical, 1)
        case .quote(let text):
            HStack(alignment: .top, spacing: 9) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(tint.opacity(0.65))
                    .frame(width: 3)
                inlineText(text)
                    .scaledFont(size: 12)
                    .foregroundStyle(MTheme.secondary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 3)
        case .code(let code):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .scaledMono(10.5)
                    .foregroundStyle(MTheme.text.opacity(0.9))
                    .lineSpacing(3)
                    .padding(10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(MTheme.codeBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(MTheme.border, lineWidth: 1)
            )
        case .table(let rows):
            tableBlock(rows)
        case .divider:
            Rectangle()
                .fill(MTheme.border)
                .frame(height: 1)
                .padding(.vertical, 3)
        }
    }

    @ViewBuilder
    private func headingView(level: Int, text: String) -> some View {
        switch level {
        case 1:
            inlineText(text)
                .scaledFont(size: 19, weight: .bold)
                .foregroundStyle(MTheme.text)
                .padding(.top, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
        case 2:
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2)
                    .fill(tint)
                    .frame(width: 3, height: 15)
                inlineText(text)
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(MTheme.text)
            }
            .padding(.top, 8)
        case 3:
            inlineText(text)
                .scaledFont(size: 13.5, weight: .semibold)
                .foregroundStyle(tint)
                .padding(.top, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
        default:
            inlineText(text)
                .scaledFont(size: 12.5, weight: .semibold)
                .foregroundStyle(MTheme.text)
                .padding(.top, 3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func inlineText(_ text: String) -> Text {
        if let attributed = try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            return Text(attributed)
        }
        return Text(text)
    }

    private func tableBlock(_ rows: [[String]]) -> some View {
        let columns = rows.map(\.count).max() ?? 0
        let widths = tableColumnWidths(rows, columns: columns)
        return ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { rowIndex, row in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(0..<columns, id: \.self) { column in
                            let cell = column < row.count ? row[column] : ""
                            inlineText(cell)
                                .scaledFont(size: 10.5, weight: rowIndex == 0 ? .semibold : .regular)
                                .foregroundStyle(rowIndex == 0 ? MTheme.text : MTheme.secondary)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: widths[column], alignment: .leading)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                            if column < columns - 1 {
                                Rectangle().fill(MTheme.border).frame(width: 1)
                            }
                        }
                    }
                    .background(rowIndex == 0 ? MTheme.panelAlt.opacity(0.75) : (rowIndex % 2 == 1 ? MTheme.panel.opacity(0.32) : Color.clear))
                    if rowIndex < rows.count - 1 {
                        Rectangle().fill(MTheme.border).frame(height: 1)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(MTheme.border, lineWidth: 1)
            )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tableColumnWidths(_ rows: [[String]], columns: Int) -> [CGFloat] {
        (0..<max(columns, 1)).map { column in
            let longest = rows.compactMap { row -> CGFloat? in
                guard column < row.count else { return nil }
                return row[column].unicodeScalars.reduce(CGFloat(0)) { partial, scalar in
                    partial + (scalar.value > 0x2E80 ? 1.75 : 1.0)
                }
            }.max() ?? 4
            return max(68, min(220, longest * 6.6 + 20))
        }
    }
}
