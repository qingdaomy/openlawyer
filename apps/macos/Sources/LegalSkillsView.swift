import SwiftUI
import AppKit
import OpenLawyerCore

// MARK: - Shared styling

enum LegalCatalogKind {
    case skill
    case expert
}

enum LegalDetailSelection: Identifiable {
    case skill(LegalSkill)
    case expert(LegalExpert)

    var id: String {
        switch self {
        case .skill(let skill): return "skill:\(skill.id)"
        case .expert(let expert): return "expert:\(expert.id)"
        }
    }

    var title: String {
        switch self {
        case .skill(let skill): return skill.name
        case .expert(let expert): return expert.name
        }
    }

    var categoryName: String {
        switch self {
        case .skill(let skill): return skill.categoryName
        case .expert(let expert): return expert.categoryName
        }
    }

    var tint: Color {
        switch self {
        case .skill(let skill): return LegalCatalogStyle.skillTint(skill.category)
        case .expert(let expert): return LegalCatalogStyle.expertTint(expert.category)
        }
    }

    var symbol: String {
        switch self {
        case .skill(let skill): return skill.category == "custom" ? "sparkles" : LegalSkillIcons.skillSymbol(skill)
        case .expert(let expert): return LegalSkillIcons.expertSymbol(expert)
        }
    }

    var copyText: String {
        switch self {
        case .skill(let skill): return skill.body
        case .expert(let expert): return expert.body
        }
    }

    var source: LegalSkillSource {
        switch self {
        case .skill(let skill): return LegalSkillLibrary.source(for: skill)
        case .expert(let expert): return LegalSkillLibrary.source(for: expert)
        }
    }
}

private enum LegalCatalogStyle {
    static func skillTint(_ category: String) -> Color {
        switch category {
        case "core": return Theme.teal
        case "litigation": return Theme.accent
        case "nonlitigation": return Theme.green
        case "utility": return Theme.amber
        default: return Theme.purple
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
        case "诉讼争议": return Theme.accent
        case "企业非诉": return Theme.green
        case "劳动用工": return Theme.teal
        default: return Theme.purple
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

// MARK: - Library section (skills / experts)

struct LegalCatalogSection: View {
    let kind: LegalCatalogKind
    @EnvironmentObject var app: AppState
    @State private var query = ""
    @State private var category = ""
    @State private var detail: LegalDetailSelection?
    @State private var showCustomEditor = false
    @State private var editingCustomSkill: CustomSkill?

    private var categories: [(value: String, title: String, count: Int)] {
        switch kind {
        case .skill:
            let customCount = app.customSkills.count
            let favoriteCount = favoriteSkillCount
            return [
                ("", "全部", LegalSkillLibrary.skills.count + customCount),
                ("favorite", "常用", favoriteCount),
                ("custom", "我的技能", customCount),
                ("core", "底座技能", LegalSkillLibrary.skills(category: "core").count),
                ("litigation", "诉讼技能", LegalSkillLibrary.skills(category: "litigation").count),
                ("nonlitigation", "非诉技能", LegalSkillLibrary.skills(category: "nonlitigation").count),
                ("utility", "工具技能", LegalSkillLibrary.skills(category: "utility").count)
            ]
        case .expert:
            let names = ["诉讼争议", "企业非诉", "劳动用工", "通用与交付"]
            return [("", "全部", LegalSkillLibrary.experts.count)] + names.map { name in
                (name, name, LegalSkillLibrary.experts(category: name).count)
            }
        }
    }

    private var favoriteSkillCount: Int {
        let allIDs = Set(LegalSkillLibrary.skills.map(\.id) + app.customSkills.map(\.id))
        return app.favoriteSkillIDs.intersection(allIDs).count
    }

    private var filteredSkills: [LegalSkill] {
        let tokens = query.lowercased()
            .split(whereSeparator: { $0.isWhitespace || $0 == "，" || $0 == "," || $0 == "、" })
            .map(String.init)
            .filter { !$0.isEmpty }
        func matchesQuery(_ skill: LegalSkill) -> Bool {
            tokens.allSatisfy { skill.searchText.contains($0) }
        }
        let allSkills = app.customSkills.map(\.domain) + LegalSkillLibrary.skills
        if category == "favorite" {
            // 常用列表按收藏时间从新到旧展示
            let orderedIDs = (try? app.store.favoriteSkillIDs()) ?? Array(app.favoriteSkillIDs)
            let byID = Dictionary(uniqueKeysWithValues: allSkills.map { ($0.id, $0) })
            return orderedIDs.compactMap { byID[$0] }.filter(matchesQuery)
        }
        if category == "custom" {
            return app.customSkills.map(\.domain).filter(matchesQuery)
        }
        let customPool = category.isEmpty ? app.customSkills.map(\.domain).filter(matchesQuery) : []
        let catalog = LegalSkillLibrary.searchSkills(query, category: category.isEmpty ? nil : category)
        return category.isEmpty ? customPool + catalog : catalog
    }

    private var filteredExperts: [LegalExpert] {
        LegalSkillLibrary.searchExperts(query, category: category.isEmpty ? nil : category)
    }

    private var accent: Color {
        kind == .skill ? Theme.accent : Theme.purple
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            filterBar
            resultHeader

            if kind == .skill {
                if filteredSkills.isEmpty {
                    emptyResult
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)],
                        alignment: .leading,
                        spacing: 12
                    ) {
                        ForEach(filteredSkills) { skill in
                            SkillLibraryCard(skill: skill) {
                                detail = .skill(skill)
                            }
                        }
                    }
                }
            } else {
                if filteredExperts.isEmpty {
                    emptyResult
                } else {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)],
                        alignment: .leading,
                        spacing: 12
                    ) {
                        ForEach(filteredExperts) { expert in
                            ExpertLibraryCard(expert: expert) {
                                detail = .expert(expert)
                            }
                        }
                    }
                }
            }
        }
        .sheet(item: $detail) { selection in
            LegalDetailSheet(
                initial: selection,
                onEditCustom: { skill in
                    detail = nil
                    DispatchQueue.main.async {
                        editingCustomSkill = skill
                        showCustomEditor = true
                    }
                },
                onDeleteCustom: { skill in
                    app.deleteCustomSkill(skill.id)
                    detail = nil
                }
            )
            .environmentObject(app)
        }
        .sheet(isPresented: $showCustomEditor) {
            CustomSkillEditor(existing: editingCustomSkill)
                .environmentObject(app)
        }
    }

    private var filterBar: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(Theme.muted)
                TextField(
                    kind == .skill
                        ? "搜索技能名称、场景或关键词，例如：合同审查、脱敏、执行…"
                        : "搜索专家名称、业务场景或配套技能，例如：劳动、股权、来华…",
                    text: $query
                )
                .textFieldStyle(.plain)
                .scaledFont(size: 12.5)
                .foregroundStyle(Theme.text)
                if !query.isEmpty {
                    Button {
                        query = ""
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

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(categories, id: \.value) { item in
                        let selected = category == item.value
                        Button {
                            category = item.value
                        } label: {
                            HStack(spacing: 5) {
                                Text(item.title)
                                    .scaledFont(size: 11.5, weight: selected ? .semibold : .medium)
                                Text("\(item.count)")
                                    .scaledMono(9)
                                    .opacity(0.78)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(selected ? accent.opacity(0.16) : Theme.panel)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(selected ? accent.opacity(0.42) : Theme.border, lineWidth: 1)
                            )
                            .foregroundStyle(selected ? accent : Theme.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var resultHeader: some View {
        let count = kind == .skill ? filteredSkills.count : filteredExperts.count
        let total = kind == .skill
            ? LegalSkillLibrary.skills.count + app.customSkills.count
            : LegalSkillLibrary.experts.count
        let queryText = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return HStack(spacing: 8) {
            Text(kind == .skill ? "技能规范" : "专家工作流")
                .scaledFont(size: 13, weight: .semibold)
                .foregroundStyle(Theme.text)
            Text(count == total ? "共 \(count)" : "\(count) / \(total)")
                .scaledMono(9)
                .foregroundStyle(Theme.muted)
            if !queryText.isEmpty {
                Text("· “\(queryText)”")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if kind == .skill {
                Button {
                    editingCustomSkill = nil
                    showCustomEditor = true
                } label: {
                    Label("新建技能", systemImage: "plus.circle.fill")
                }
                .buttonStyle(GhostButtonStyle())
                .help("创建律师自己的私有技能：填写名称、摘要和工作规范，保存后即可在对话中调用")
            }
        }
    }

    private var emptyResult: some View {
        Group {
            if kind == .skill && category == "favorite" {
                EmptyHint(
                    symbol: "star",
                    title: query.isEmpty ? "还没有常用技能" : "常用技能中没有匹配项",
                    detail: query.isEmpty
                        ? "打开任意技能详情，点击「收藏为常用」，即可在这里快速找到并使用"
                        : "换一个关键词，或在「全部」里收藏更多常用技能"
                )
                .panel(padding: 16)
            } else {
                EmptyHint(
                    symbol: "magnifyingglass",
                    title: "没有匹配的\(kind == .skill ? "技能" : "专家")",
                    detail: "换一个关键词，或切换到其他分类看看"
                )
                .panel(padding: 16)
            }
        }
    }

}

// MARK: - Cards

private struct SkillLibraryCard: View {
    let skill: LegalSkill
    let onOpen: () -> Void
    @State private var hovering = false

    private var tint: Color { LegalCatalogStyle.skillTint(skill.category) }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(tint.opacity(0.14))
                        Image(systemName: skill.category == "custom" ? "sparkles" : LegalSkillIcons.skillSymbol(skill))
                            .scaledFont(size: 15, weight: .semibold)
                            .foregroundStyle(tint)
                    }
                    .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(skill.name)
                            .scaledFont(size: 14, weight: .semibold)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text(skill.category == "custom" ? "自定义 · 本地保存" : skill.id)
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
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
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)

                HStack(spacing: 6) {
                    if !skill.scripts.isEmpty {
                        metaPill("脚本 \(skill.scripts.count)", symbol: "terminal")
                    }
                    if !skill.references.isEmpty {
                        metaPill("参考 \(skill.references.count)", symbol: "books.vertical")
                    }
                    if skill.hasEvals {
                        metaPill("评估", symbol: "checkmark.seal")
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .scaledFont(size: 10, weight: .semibold)
                        .foregroundStyle(hovering ? tint : Theme.muted)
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
                    .stroke(hovering ? tint.opacity(0.45) : Theme.border, lineWidth: 1)
            )
            .shadow(color: hovering ? tint.opacity(0.12) : Color.clear, radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private struct ExpertLibraryCard: View {
    let expert: LegalExpert
    let onOpen: () -> Void
    @State private var hovering = false

    private var tint: Color { LegalCatalogStyle.expertTint(expert.category) }

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(tint.opacity(0.14))
                        Image(systemName: LegalSkillIcons.expertSymbol(expert))
                            .scaledFont(size: 15, weight: .semibold)
                            .foregroundStyle(tint)
                    }
                    .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(expert.name)
                            .scaledFont(size: 14, weight: .semibold)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        Text(expert.id)
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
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
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .topLeading)

                if !expert.skillNames.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "square.stack.3d.up.fill")
                            .scaledFont(size: 9)
                            .foregroundStyle(tint)
                        Text(linkedPreview)
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                }

                HStack(spacing: 6) {
                    metaPill("\(expert.skillIds.count) 项技能", symbol: "list.bullet.rectangle")
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .scaledFont(size: 10, weight: .semibold)
                        .foregroundStyle(hovering ? tint : Theme.muted)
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
                    .stroke(hovering ? tint.opacity(0.45) : Theme.border, lineWidth: 1)
            )
            .shadow(color: hovering ? tint.opacity(0.12) : Color.clear, radius: 10, y: 4)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }

    private var linkedPreview: String {
        let shown = expert.skillNames.prefix(3).joined(separator: " · ")
        let extra = expert.skillNames.count - 3
        return extra > 0 ? "\(shown)  +\(extra)" : shown
    }
}

private func metaPill(_ text: String, symbol: String) -> some View {
    HStack(spacing: 3) {
        Image(systemName: symbol)
            .scaledFont(size: 8.5, weight: .medium)
        Text(text)
            .scaledMono(8.5)
    }
    .padding(.horizontal, 6)
    .padding(.vertical, 3)
    .background(
        RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(Theme.panelAlt)
    )
    .foregroundStyle(Theme.muted)
}

// MARK: - Detail sheet

struct LegalDetailSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selection: LegalDetailSelection
    @State private var copied = false
    @State private var confirmDeleteCustom = false
    var onEditCustom: ((CustomSkill) -> Void)? = nil
    var onDeleteCustom: ((CustomSkill) -> Void)? = nil

    init(
        initial: LegalDetailSelection,
        onEditCustom: ((CustomSkill) -> Void)? = nil,
        onDeleteCustom: ((CustomSkill) -> Void)? = nil
    ) {
        _selection = State(initialValue: initial)
        self.onEditCustom = onEditCustom
        self.onDeleteCustom = onDeleteCustom
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            summaryBox

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if case .expert(let expert) = selection {
                        linkedSkillsBlock(expert)
                    }
                    if case .skill(let skill) = selection {
                        skillResourcesBlock(skill)
                    }
                    LegalMarkdownView(markdown: selection.copyText, tint: selection.tint)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.bg.opacity(0.62))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )

            footer
        }
        .padding(20)
        .frame(minWidth: 760, idealWidth: 820, minHeight: 620, idealHeight: 760)
        .background(Theme.bg)
        .alert("删除自定义技能？", isPresented: $confirmDeleteCustom) {
            Button("取消", role: .cancel) { }
            Button("删除", role: .destructive) {
                if case .skill(let skill) = selection,
                   let custom = app.customSkills.first(where: { $0.id == skill.id }) {
                    onDeleteCustom?(custom)
                }
            }
        } message: {
            Text("删除后无法恢复，已绑定该技能的历史任务也不会再注入该技能规范。")
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selection.tint.opacity(0.15))
                Image(systemName: selection.symbol)
                    .scaledFont(size: 19, weight: .semibold)
                    .foregroundStyle(selection.tint)
            }
            .frame(width: 46, height: 46)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(selection.title)
                        .scaledFont(size: 20, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(selection.categoryName)
                        .scaledMono(9)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(selection.tint.opacity(0.15)))
                        .foregroundStyle(selection.tint)
                }
                Text(identifier)
                    .scaledMono(9.5)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if case .skill(let skill) = selection {
                let favorite = app.isFavoriteSkill(skill.id)
                Button {
                    app.toggleFavoriteSkill(skill.id)
                } label: {
                    Label(favorite ? "已收藏常用" : "收藏为常用", systemImage: favorite ? "star.fill" : "star")
                }
                .buttonStyle(GhostButtonStyle())
                .foregroundStyle(favorite ? Theme.amber : Theme.secondary)
                .help(favorite ? "点击取消常用收藏" : "收藏后可在技能库「常用」列表中快速打开")
            }
            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
                .keyboardShortcut(.cancelAction)
        }
    }

    private static let localTimeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    private var identifier: String {
        switch selection {
        case .skill(let skill):
            return "技能 · \(skill.id)"
        case .expert(let expert):
            return "专家 · \(expert.id) · 引用 \(expert.skillIds.count) 项技能"
        }
    }

    private var summaryText: String {
        switch selection {
        case .skill(let skill): return skill.summary
        case .expert(let expert): return expert.summary
        }
    }

    private var summaryBox: some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "text.quote")
                .scaledFont(size: 11, weight: .semibold)
                .foregroundStyle(selection.tint)
                .padding(.top, 2)
            Text(summaryText)
                .scaledFont(size: 12.5, weight: .medium)
                .foregroundStyle(Theme.text.opacity(0.92))
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(selection.tint.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(selection.tint.opacity(0.22), lineWidth: 1)
        )
    }

    private func linkedSkillsBlock(_ expert: LegalExpert) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "square.stack.3d.up.fill")
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(selection.tint)
                Text("配套技能")
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("\(expert.skillIds.count) 项 · 点击查看单项规范")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150), spacing: 6, alignment: .leading)],
                alignment: .leading,
                spacing: 6
            ) {
                ForEach(Array(expert.skillIds.enumerated()), id: \.offset) { index, skillId in
                    let name = index < expert.skillNames.count ? expert.skillNames[index] : skillId
                    Button {
                        if let skill = LegalSkillLibrary.skill(id: skillId) {
                            selection = .skill(skill)
                            copied = false
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(name)
                                .scaledFont(size: 10.5, weight: .medium)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Image(systemName: "arrow.up.right")
                                .scaledFont(size: 8, weight: .semibold)
                                .opacity(0.7)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Theme.panelAlt.opacity(0.8))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .stroke(Theme.border, lineWidth: 1)
                        )
                        .foregroundStyle(LegalSkillLibrary.skill(id: skillId) == nil ? Theme.muted : Theme.secondary)
                    }
                    .buttonStyle(.plain)
                    .disabled(LegalSkillLibrary.skill(id: skillId) == nil)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private func skillResourcesBlock(_ skill: LegalSkill) -> some View {
        let hasFiles = !skill.scripts.isEmpty || !skill.references.isEmpty
        return Group {
            if hasFiles || skill.hasEvals {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Image(systemName: "paperclip")
                            .scaledFont(size: 10, weight: .semibold)
                            .foregroundStyle(selection.tint)
                        Text("技能资源")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("来自上游仓库的文件清单")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.muted)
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
                            .foregroundStyle(Theme.muted)
                            .lineSpacing(2)
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.panel)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1)
                )
            }
        }
    }

    private func resourceGroup(title: String, symbol: String, files: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: symbol)
                    .scaledFont(size: 9, weight: .semibold)
                    .foregroundStyle(selection.tint)
                Text(title)
                    .scaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(Theme.secondary)
                Text("\(files.count)")
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.muted)
            }
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 190), spacing: 5, alignment: .leading)],
                alignment: .leading,
                spacing: 5
            ) {
                ForEach(files, id: \.self) { file in
                    Text(file)
                        .scaledMono(9)
                        .foregroundStyle(Theme.text.opacity(0.78))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Theme.panelAlt.opacity(0.8))
                        )
                        .help(file)
                }
            }
        }
    }

    private var footer: some View {
        let source = selection.source
        return HStack(spacing: 8) {
            if case .skill(let skill) = selection, skill.category == "custom",
               let custom = app.customSkills.first(where: { $0.id == skill.id }) {
                HStack(spacing: 7) {
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .scaledFont(size: 11, weight: .semibold)
                        .foregroundStyle(selection.tint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("我的自定义技能")
                            .scaledFont(size: 10, weight: .medium)
                            .foregroundStyle(Theme.secondary)
                        Text("本地保存 · 仅本机可见 · 更新于 \(Self.localTimeFormatter.string(from: custom.updatedAt))")
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                    }
                }
                if let onEditCustom {
                    Button {
                        onEditCustom(custom)
                    } label: {
                        Label("编辑", systemImage: "square.and.pencil")
                    }
                    .buttonStyle(GhostButtonStyle())
                }
                if let onDeleteCustom {
                    Button(role: .destructive) {
                        confirmDeleteCustom = true
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                    .buttonStyle(GhostButtonStyle())
                }
            } else {
                Button {
                    if let url = URL(string: source.url) { NSWorkspace.shared.open(url) }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "shippingbox.fill")
                            .scaledFont(size: 10, weight: .semibold)
                            .foregroundStyle(selection.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("来源：\(source.name)")
                                .scaledFont(size: 10, weight: .medium)
                                .foregroundStyle(Theme.secondary)
                            Text("\(source.license) · 上游 \(String(source.commit.prefix(7))) · 规范正文已内置")
                                .scaledMono(8.5)
                                .foregroundStyle(Theme.muted)
                        }
                        Image(systemName: "arrow.up.right")
                            .scaledFont(size: 8.5, weight: .semibold)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .buttonStyle(.plain)
                .help("来源：github.com/\(source.name)（点击打开源仓库）")
            }
            Spacer()
            Button {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(selection.copyText, forType: .string)
                copied = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_600_000_000)
                    await MainActor.run { copied = false }
                }
            } label: {
                Label(copied ? "已复制" : "复制规范", systemImage: copied ? "checkmark" : "doc.on.doc")
            }
            .buttonStyle(GhostButtonStyle())

            Button {
                switch selection {
                case .skill(let skill):
                    app.useLegalSkill(
                        kind: skill.category == "custom" ? "custom" : "skill",
                        id: skill.id,
                        name: skill.name
                    )
                case .expert(let expert):
                    app.useLegalSkill(kind: "expert", id: expert.id, name: expert.name)
                }
                dismiss()
            } label: {
                Label("在对话中使用", systemImage: "bubble.left.and.text.bubble.right")
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }
}

// MARK: - Lightweight Markdown renderer

struct LegalMarkdownView: View {
    let markdown: String
    let tint: Color
    var selectable: Bool = true
    private let blocks: [LegalMarkdownBlock]

    init(markdown: String, tint: Color, selectable: Bool = true) {
        self.markdown = markdown
        self.tint = tint
        self.selectable = selectable
        self.blocks = LegalMarkdownParser.parse(markdown)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                blockView(block)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .markdownTextSelection(selectable)
    }

    @ViewBuilder
    private func blockView(_ block: LegalMarkdownBlock) -> some View {
        switch block {
        case .heading(let level, let text):
            headingView(level: level, text: text)
        case .paragraph(let text):
            inlineText(text)
                .scaledFont(size: 12.5)
                .foregroundStyle(Theme.text.opacity(0.88))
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
                            .foregroundStyle(Theme.text.opacity(0.88))
                            .lineSpacing(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.vertical, 1)
        case .quote(let text):
            HStack(alignment: .top, spacing: 9) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(tint.opacity(0.65))
                    .frame(width: 3)
                inlineText(text)
                    .scaledFont(size: 12)
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, 3)
            .padding(.trailing, 4)
        case .code(let code):
            ScrollView(.horizontal, showsIndicators: false) {
                Text(code)
                    .scaledMono(11)
                    .foregroundStyle(Theme.text.opacity(0.9))
                    .lineSpacing(3)
                    .padding(11)
                    .markdownTextSelection(selectable)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.codeBackground)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
        case .table(let rows):
            tableBlock(rows)
        case .divider:
            Rectangle()
                .fill(Theme.border)
                .frame(height: 1)
                .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func headingView(level: Int, text: String) -> some View {
        switch level {
        case 1:
            inlineText(text)
                .scaledFont(size: 21, weight: .bold)
                .foregroundStyle(Theme.text)
                .padding(.top, 4)
                .frame(maxWidth: .infinity, alignment: .leading)
        case 2:
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(tint)
                    .frame(width: 3, height: 15)
                inlineText(text)
                    .scaledFont(size: 15, weight: .semibold)
                    .foregroundStyle(Theme.text)
            }
            .padding(.top, 9)
        case 3:
            inlineText(text)
                .scaledFont(size: 13.5, weight: .semibold)
                .foregroundStyle(tint)
                .padding(.top, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
        default:
            inlineText(text)
                .scaledFont(size: 12.5, weight: .semibold)
                .foregroundStyle(Theme.text)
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
                                .scaledFont(size: 11.5, weight: rowIndex == 0 ? .semibold : .regular)
                                .foregroundStyle(rowIndex == 0 ? Theme.text : Theme.secondary)
                                .lineSpacing(3)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: widths[column], alignment: .leading)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                            if column < columns - 1 {
                                Rectangle()
                                    .fill(Theme.border)
                                    .frame(width: 1)
                            }
                        }
                    }
                    .background(rowIndex == 0 ? Theme.panelAlt.opacity(0.75) : (rowIndex % 2 == 1 ? Theme.panel.opacity(0.32) : Color.clear))
                    if rowIndex < rows.count - 1 {
                        Rectangle()
                            .fill(Theme.border)
                            .frame(height: 1)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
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
            return max(76, min(280, longest * 7.1 + 24))
        }
    }
}


private extension View {
    @ViewBuilder
    func markdownTextSelection(_ enabled: Bool) -> some View {
        if enabled {
            textSelection(.enabled)
        } else {
            self
        }
    }
}
