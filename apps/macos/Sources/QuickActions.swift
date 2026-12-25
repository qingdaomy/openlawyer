import SwiftUI
import Foundation
import UniformTypeIdentifiers
import OpenLawyerCore

/// 右侧边栏「快捷动作」条目，持久化在本机 UserDefaults。
struct QuickActionItem: Identifiable, Codable, Hashable {
    let id: String
    var title: String
    var symbol: String
    var category: String
    var kind: String
    var target: String
}

struct QuickActionCandidate: Identifiable, Hashable {
    let item: QuickActionItem
    let subtitle: String
    var id: String { item.id }
}

struct QuickActionCategory: Identifiable, Hashable {
    let id: String
    let title: String
    let candidates: [QuickActionCandidate]
}

enum QuickActionsStore {
    static let maxCount = 10
    private static let key = "openlawyer.quick_actions"

    static let defaults: [QuickActionItem] = [
        QuickActionItem(id: "builtin:chat", title: "去对话", symbol: LegalSkillIcons.quickSymbol("builtin:chat"), category: "系统", kind: "builtin", target: "chat"),
        QuickActionItem(id: "builtin:clients", title: "看客户", symbol: LegalSkillIcons.quickSymbol("builtin:clients"), category: "系统", kind: "builtin", target: "clients"),
        QuickActionItem(id: "practice:recipes", title: "运行配方", symbol: LegalSkillIcons.quickSymbol("practice:recipes"), category: "办案", kind: "practice", target: "recipes"),
        QuickActionItem(id: "content:overview", title: "看资讯", symbol: LegalSkillIcons.quickSymbol("content:overview"), category: "内容", kind: "content", target: "overview")
    ]

    static func load() -> [QuickActionItem] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let decoded = try? JSONDecoder().decode([QuickActionItem].self, from: data) else {
            return defaults
        }
        // 已保存的快捷动作：兼容旧入口并刷新为最新的分类、名称与专属图标
        var seen = Set<String>()
        var migrated: [QuickActionItem] = []
        for raw in decoded {
            let normalizedID = QuickActionLibrary.legacyIDMap[raw.id] ?? raw.id
            let candidate = QuickActionLibrary.allCandidates.first(where: { $0.item.id == normalizedID })
            let updated = candidate?.item ?? {
                var copy = raw
                copy.symbol = LegalSkillIcons.quickSymbol(raw.id)
                return copy
            }()
            guard seen.insert(updated.id).inserted else { continue }
            migrated.append(updated)
        }
        return Array(migrated.prefix(maxCount))
    }

    static func save(_ items: [QuickActionItem]) {
        let trimmed = Array(items.prefix(maxCount))
        if let data = try? JSONEncoder().encode(trimmed) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

enum QuickActionLibrary {
    private static func candidate(
        _ id: String, _ title: String, _ symbol: String, category: String,
        kind: String, target: String, subtitle: String
    ) -> QuickActionCandidate {
        QuickActionCandidate(
            item: QuickActionItem(id: id, title: title, symbol: symbol, category: category, kind: kind, target: target),
            subtitle: subtitle
        )
    }

    static let systemCandidates: [QuickActionCandidate] = [
        candidate("builtin:chat", "去对话", LegalSkillIcons.quickSymbol("builtin:chat"), category: "系统", kind: "builtin", target: "chat", subtitle: "打开工作助理对话"),
        candidate("builtin:dashboard", "工作台", LegalSkillIcons.quickSymbol("builtin:dashboard"), category: "系统", kind: "builtin", target: "dashboard", subtitle: "查看日程、待办与概览"),
        candidate("builtin:clients", "看客户", LegalSkillIcons.quickSymbol("builtin:clients"), category: "系统", kind: "builtin", target: "clients", subtitle: "客户档案与待维护队列"),
        candidate("builtin:team", "看团队", LegalSkillIcons.quickSymbol("builtin:team"), category: "系统", kind: "builtin", target: "team", subtitle: "查看 AI 助理团队"),
        candidate("builtin:deliverables", "交付与工作文档", LegalSkillIcons.quickSymbol("builtin:deliverables"), category: "系统", kind: "builtin", target: "deliverables", subtitle: "交付物、工作目录版本历史与可视化 Word/PDF")
    ]

    static let knowledgeCandidates: [QuickActionCandidate] = [
        candidate("knowledge:skills", "技能库", LegalSkillIcons.quickSymbol("knowledge:skills"), category: "知识", kind: "knowledge", target: "skills", subtitle: "\(LegalSkillLibrary.skills.count) 项开源法律技能"),
        candidate("knowledge:experts", "专家库", LegalSkillIcons.quickSymbol("knowledge:experts"), category: "知识", kind: "knowledge", target: "experts", subtitle: "\(LegalSkillLibrary.experts.count) 套专家工作流"),
        candidate("knowledge:cases", "案例检索", LegalSkillIcons.quickSymbol("knowledge:cases"), category: "知识", kind: "knowledge", target: "cases", subtitle: "中国裁判文书网类案检索"),
        candidate("knowledge:laws", "法规检索", LegalSkillIcons.quickSymbol("knowledge:laws"), category: "知识", kind: "knowledge", target: "laws", subtitle: "离线检索现行有效法条"),
        candidate("knowledge:documents", "我的文档", LegalSkillIcons.quickSymbol("knowledge:documents"), category: "知识", kind: "knowledge", target: "documents", subtitle: "范本、合同与个人文书")
    ]

    static let practiceCandidates: [QuickActionCandidate] = [
        candidate("practice:evidence", "证据阅卷", LegalSkillIcons.quickSymbol("practice:evidence"), category: "办案", kind: "practice", target: "evidence", subtitle: "进入办案 → 证据阅卷：加密 PDF、OCR 与多子 Agent 深度阅卷"),
        candidate("practice:documents", "文书", LegalSkillIcons.quickSymbol("practice:documents"), category: "办案", kind: "practice", target: "doc-templates", subtitle: "进入办案 → 文书：智能文书、要素式示范文本查询与文书起草"),
        candidate("practice:visualization", "诉讼可视化", LegalSkillIcons.quickSymbol("practice:visualization"), category: "办案", kind: "practice", target: "visualization", subtitle: "进入办案 → 可视化：时间轴、案件看板、大事记、关系图、Word/PDF"),
        candidate("practice:contracts", "合同", LegalSkillIcons.quickSymbol("practice:contracts"), category: "办案", kind: "practice", target: "contracts", subtitle: "进入办案 → 合同：模板、范本学习与起草审查"),
        candidate("practice:recipes", "配方", LegalSkillIcons.quickSymbol("practice:recipes"), category: "办案", kind: "practice", target: "recipes", subtitle: "进入办案 → 配方：可复用的常用交付流程"),
        candidate("practice:runs", "出稿", LegalSkillIcons.quickSymbol("practice:runs"), category: "办案", kind: "practice", target: "runs", subtitle: "进入办案 → 出稿：历史成稿与执行记录")
    ]

    /// 旧快捷动作 ID → 新入口 ID（知识/技能里的办案类入口统一迁到办案分类）。
    static let legacyIDMap: [String: String] = [
        "knowledge:evidence": "practice:evidence",
        "knowledge:contracts": "practice:contracts",
        "knowledge:recipes": "practice:recipes",
        "knowledge:runs": "practice:runs",
        "skill:legal-litigation-viz": "practice:visualization"
    ]

    static let contentCandidates: [QuickActionCandidate] = [
        candidate("content:overview", "看资讯", LegalSkillIcons.quickSymbol("content:overview"), category: "内容", kind: "content", target: "overview", subtitle: "内容工作台概览"),
        candidate("content:topics", "今日选题", LegalSkillIcons.quickSymbol("content:topics"), category: "内容", kind: "content", target: "topics", subtitle: "让内容助理生成 3 个今日选题"),
        candidate("content:production", "生成成片", LegalSkillIcons.quickSymbol("content:production"), category: "内容", kind: "content", target: "production", subtitle: "用当前文案生成成片"),
        candidate("content:multiPublish", "多平台发布", LegalSkillIcons.quickSymbol("content:multiPublish"), category: "内容", kind: "content", target: "multiPublish", subtitle: "同一份成片分发到多个平台"),
        candidate("content:video", "查看成片", LegalSkillIcons.quickSymbol("content:video"), category: "内容", kind: "content", target: "video", subtitle: "预览最近生成的成片"),
        candidate("content:image", "查看图文", LegalSkillIcons.quickSymbol("content:image"), category: "内容", kind: "content", target: "image", subtitle: "预览最近生成的图文封面"),
        candidate("content:refreshMetrics", "刷新平台数据", LegalSkillIcons.quickSymbol("content:refreshMetrics"), category: "内容", kind: "content", target: "refreshMetrics", subtitle: "重新采集新媒体平台数据"),
        candidate("content:refreshSessions", "检测发布账号", LegalSkillIcons.quickSymbol("content:refreshSessions"), category: "内容", kind: "content", target: "refreshSessions", subtitle: "检测各平台登录状态"),
        candidate("content:bind:douyin", "绑定抖音", LegalSkillIcons.quickSymbol("content:bind:douyin"), category: "内容", kind: "content", target: "bind:douyin", subtitle: "抖音账号绑定与登录"),
        candidate("content:bind:wechat", "绑定视频号", LegalSkillIcons.quickSymbol("content:bind:wechat"), category: "内容", kind: "content", target: "bind:wechat", subtitle: "视频号账号绑定与登录"),
        candidate("content:bind:xiaohongshu", "绑定小红书", LegalSkillIcons.quickSymbol("content:bind:xiaohongshu"), category: "内容", kind: "content", target: "bind:xiaohongshu", subtitle: "小红书账号绑定与登录"),
        candidate("content:bind:kuaishou", "绑定快手", LegalSkillIcons.quickSymbol("content:bind:kuaishou"), category: "内容", kind: "content", target: "bind:kuaishou", subtitle: "快手账号绑定与登录")
    ]

    static let skillCategories: [QuickActionCategory] = {
        var order: [String] = []
        var grouped: [String: [LegalSkill]] = [:]
        for skill in LegalSkillLibrary.skills {
            let category = skill.categoryName.isEmpty ? skill.category : skill.categoryName
            if grouped[category] == nil { order.append(category) }
            grouped[category, default: []].append(skill)
        }
        return order.map { category in
            let items = (grouped[category] ?? []).map { skill in
                candidate(
                    "skill:\(skill.id)", skill.name, LegalSkillIcons.skillSymbol(skill),
                    category: "技能 · \(category)", kind: "skill", target: skill.id,
                    subtitle: skill.summary
                )
            }
            return QuickActionCategory(id: "skills:\(category)", title: "技能 · \(category)", candidates: items)
        }
    }()

    static let expertCategories: [QuickActionCategory] = {
        var order: [String] = []
        var grouped: [String: [LegalExpert]] = [:]
        for expert in LegalSkillLibrary.experts {
            let category = expert.categoryName.isEmpty ? expert.category : expert.categoryName
            if grouped[category] == nil { order.append(category) }
            grouped[category, default: []].append(expert)
        }
        return order.map { category in
            let items = (grouped[category] ?? []).map { expert in
                candidate(
                    "expert:\(expert.id)", expert.name, LegalSkillIcons.expertSymbol(expert),
                    category: "专家 · \(category)", kind: "expert", target: expert.id,
                    subtitle: expert.summary
                )
            }
            return QuickActionCategory(id: "experts:\(category)", title: "专家 · \(category)", candidates: items)
        }
    }()

    static let categories: [QuickActionCategory] = [
        QuickActionCategory(id: "system", title: "系统", candidates: systemCandidates),
        QuickActionCategory(id: "practice", title: "办案", candidates: practiceCandidates),
        QuickActionCategory(id: "knowledge", title: "知识", candidates: knowledgeCandidates),
        QuickActionCategory(id: "content", title: "内容", candidates: contentCandidates)
    ] + skillCategories + expertCategories

    static let allCandidates: [QuickActionCandidate] = categories.flatMap(\.candidates)
}

struct QuickActionDropDelegate: DropDelegate {
    let item: QuickActionItem
    @Binding var items: [QuickActionItem]
    @Binding var draggingID: String?
    let onMove: () -> Void

    func dropEntered(info: DropInfo) {
        guard let dragging = draggingID, dragging != item.id,
              let from = items.firstIndex(where: { $0.id == dragging }),
              let to = items.firstIndex(where: { $0.id == item.id }) else { return }
        withAnimation(.easeOut(duration: 0.12)) {
            items.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        }
        onMove()
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        onMove()
        return true
    }
}

struct QuickActionPickerSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedCategoryID = "system"
    @State private var query = ""

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var visibleCandidates: [QuickActionCandidate] {
        if !trimmedQuery.isEmpty {
            return QuickActionLibrary.allCandidates.filter { candidate in
                candidate.item.title.localizedCaseInsensitiveContains(trimmedQuery)
                || candidate.subtitle.localizedCaseInsensitiveContains(trimmedQuery)
                || candidate.item.category.localizedCaseInsensitiveContains(trimmedQuery)
            }
        }
        return QuickActionLibrary.categories.first { $0.id == selectedCategoryID }?.candidates ?? []
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("添加快捷动作")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("从系统、知识、内容与技能/专家分类中选择，已添加 \(app.quickActions.count)/\(QuickActionsStore.maxCount)")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }

            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                TextField("搜索快捷功能、技能或专家", text: $query)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 12)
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
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 8).fill(Theme.panel))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.border, lineWidth: 1))

            if trimmedQuery.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(QuickActionLibrary.categories) { category in
                            let selected = selectedCategoryID == category.id
                            Button {
                                selectedCategoryID = category.id
                            } label: {
                                HStack(spacing: 5) {
                                    Text(category.title)
                                        .scaledFont(size: 10.5, weight: .medium)
                                    Text("\(category.candidates.count)")
                                        .scaledMono(8.5)
                                }
                                .foregroundStyle(selected ? Theme.accent : Theme.secondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(
                                    Capsule().fill(selected ? Theme.accent.opacity(0.14) : Theme.panel)
                                )
                                .overlay(
                                    Capsule().stroke(selected ? Theme.accent.opacity(0.35) : Theme.border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 1)
                }
            }

            Divider().overlay(Theme.border)

            if visibleCandidates.isEmpty {
                EmptyHint(symbol: "magnifyingglass", title: "没有匹配的快捷功能", detail: "换一个关键词，或切换其他分类")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 7) {
                        ForEach(visibleCandidates) { candidate in
                            candidateRow(candidate)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }

            HStack {
                Text("添加快捷动作后可在右侧边栏拖动排序；右键可删除（需确认）。最多 \(QuickActionsStore.maxCount) 个。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                Spacer()
                if app.quickActions.count >= QuickActionsStore.maxCount {
                    Text("已达上限")
                        .scaledMono(9)
                        .foregroundStyle(Theme.amber)
                }
            }
        }
        .padding(18)
        .frame(width: 620, height: 640)
        .background(Theme.bg)
    }

    private func candidateRow(_ candidate: QuickActionCandidate) -> some View {
        let item = candidate.item
        let added = app.quickActions.contains { $0.id == item.id }
        let full = app.quickActions.count >= QuickActionsStore.maxCount
        let tint: Color = {
            switch item.kind {
            case "knowledge": return Theme.teal
            case "content": return Theme.green
            case "expert": return Theme.purple
            default: return Theme.accent
            }
        }()
        return HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.12))
                Image(systemName: item.symbol)
                    .scaledFont(size: 13, weight: .medium)
                    .foregroundStyle(tint)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.title)
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    if !trimmedQuery.isEmpty {
                        Text(item.category)
                            .scaledMono(8)
                            .foregroundStyle(Theme.muted)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Theme.panelAlt))
                    }
                }
                Text(candidate.subtitle)
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)

            Button {
                if added { return }
                if !app.addQuickAction(item) {
                    app.showToast("最多添加 \(QuickActionsStore.maxCount) 个快捷动作")
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: added ? "checkmark" : "plus")
                        .scaledFont(size: 9.5, weight: .semibold)
                    Text(added ? "已添加" : "添加")
                        .scaledFont(size: 10.5, weight: .medium)
                }
                .foregroundStyle(added ? Theme.muted : Theme.accent)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(added ? Theme.panelAlt : Theme.accent.opacity(0.12))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .stroke(added ? Theme.border : Theme.accent.opacity(0.28), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
            .disabled(added)
            .opacity(added || (full && !added) ? 0.55 : 1)
            .help(full && !added ? "已达 10 个上限，请先删除不用的快捷动作" : "")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }
}
