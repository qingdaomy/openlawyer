import SwiftUI
import OpenLawyerCore

enum MobileKnowledgeMode: String, CaseIterable, Identifiable {
    case skills = "技能"
    case experts = "专家"
    case laws = "法规"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .skills: return "sparkles"
        case .experts: return "person.crop.rectangle.stack.fill"
        case .laws: return "books.vertical.fill"
        }
    }

    var caption: String {
        switch self {
        case .skills: return "开源规范"
        case .experts: return "工作流"
        case .laws: return "离线检索"
        }
    }

    var countLabel: String {
        switch self {
        case .skills: return "\(LegalSkillLibrary.skills.count)"
        case .experts: return "\(LegalSkillLibrary.experts.count)"
        case .laws: return "条文"
        }
    }

    var tint: Color {
        switch self {
        case .skills: return MTheme.accent
        case .experts: return MTheme.purple
        case .laws: return MTheme.teal
        }
    }

    init?(request: String) {
        switch request {
        case "skills", "技能": self = .skills
        case "experts", "专家": self = .experts
        case "laws", "法规": self = .laws
        default: return nil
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
        .onAppear {
            if mode == .laws && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !searched {
                searchLaws()
            }
        }
        .onChange(of: mode) { _, _ in
            query = ""
            category = ""
            lawResults = []
            searched = false
            errorText = ""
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
                .submitLabel(mode == .laws ? .search : .done)
                .onSubmit {
                    if mode == .laws { searchLaws() }
                }
            if !query.isEmpty {
                Button {
                    query = ""
                    if mode == .laws {
                        lawResults = []
                        searched = false
                        errorText = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(size: 12)
                        .foregroundStyle(MTheme.muted)
                }
                .buttonStyle(.plain)
            }
            if mode == .laws {
                Button(loading ? "查询中…" : "检索") { searchLaws() }
                    .scaledFont(size: 11.5, weight: .semibold)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.accent))
                    .foregroundStyle(MTheme.onAccent)
                    .buttonStyle(.plain)
                    .disabled(loading || query.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity((loading || query.trimmingCharacters(in: .whitespaces).isEmpty) ? 0.45 : 1)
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
        case .laws:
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
