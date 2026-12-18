import SwiftUI
import UIKit
import OpenLawyerCore

enum MobileSmartDestination: Identifiable, Hashable {
    case knowledge(mode: String, query: String?)
    case calendar
    case deliverables

    var id: String {
        switch self {
        case .knowledge(let mode, let query): return "knowledge-\(mode)-\(query ?? "")"
        case .calendar: return "calendar"
        case .deliverables: return "deliverables"
        }
    }
}

struct MobileSmartSearchSection: View {
    @EnvironmentObject var state: MobileState
    let onOpenOrder: () -> Void
    let onNavigate: (MobileSmartDestination) -> Void
    @State private var query = ""

    private let suggestions: [(text: String, label: String, symbol: String)] = [
        ("帮我整理证据材料并生成案件时间轴", "证据阅卷", "doc.text.viewfinder"),
        ("查一下山东省近两年招摇撞骗罪的类似判决案例", "裁判文书网", "building.columns.fill"),
        ("帮我审查一份买卖合同的风险", "合同审查", "signature"),
        ("生成今天的短视频选题", "今日选题", "sparkles"),
        ("查一下竞业限制相关法条", "查法条", "books.vertical.fill"),
        ("查看今日日程", "今日日程", "calendar")
    ]

    private var trimmed: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var route: SmartSearchRoute? {
        SmartSearchRouter.route(for: trimmed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            MobileWorkbenchSectionTitle(
                title: "智能搜索",
                symbol: "sparkles",
                tint: MTheme.accent,
                onLongPress: onOpenOrder
            )

            VStack(alignment: .leading, spacing: 11) {
                ZStack(alignment: .topLeading) {
                    if query.isEmpty {
                        Text("我是你的法律 AI 搭档，能搜会答、懂法律。可以在这里做任何事情，今天帮您做些什么？\n输入「@」调应用，「/」调技能～")
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundStyle(MTheme.secondary)
                            .lineSpacing(4)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $query, axis: .vertical)
                        .textFieldStyle(.plain)
                        .scaledFont(size: 13.5)
                        .foregroundStyle(MTheme.text)
                        .lineLimit(2...4)
                        .frame(minHeight: 58, alignment: .topLeading)
                        .onSubmit { submit() }
                }

                HStack(spacing: 8) {
                    if let route {
                        HStack(spacing: 4) {
                            Image(systemName: "arrow.triangle.branch")
                                .scaledFont(size: 9)
                            Text("识别为：\(route.title)")
                                .scaledFont(size: 10, weight: .medium)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .foregroundStyle(MTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(MTheme.accent.opacity(0.12)))
                    } else {
                        HStack(spacing: 4) {
                            Image(systemName: "sparkles")
                                .scaledFont(size: 9)
                            Text("自动识别业务")
                                .scaledFont(size: 10, weight: .medium)
                        }
                        .foregroundStyle(MTheme.muted)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(MTheme.panelAlt))
                    }
                    Spacer(minLength: 4)
                    Button {
                        submit()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up")
                                .scaledFont(size: 11, weight: .bold)
                            Text("开始")
                                .scaledFont(size: 11.5, weight: .semibold)
                        }
                        .foregroundStyle(trimmed.isEmpty ? MTheme.muted : MTheme.onAccent)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(trimmed.isEmpty ? MTheme.panelAlt : MTheme.accent))
                    }
                    .buttonStyle(.plain)
                    .disabled(trimmed.isEmpty)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [MTheme.accent.opacity(0.12), MTheme.panel, MTheme.panel],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(MTheme.accent.opacity(0.3), lineWidth: 1)
            )
            .shadow(color: MTheme.accent.opacity(0.12), radius: 12, y: 5)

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
                            .foregroundStyle(MTheme.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(MTheme.panel))
                            .overlay(Capsule().stroke(MTheme.border, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func submit() {
        let text = trimmed
        guard !text.isEmpty else { return }
        query = ""
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        guard let route = SmartSearchRouter.route(for: text) else { return }
        switch route.destination {
        case .evidenceReading, .caseSearch, .document:
            let thread = state.assistants.first { $0.roleKey == "document" }?.id ?? "document"
            state.selectedAssistantID = thread
            state.openChat(threadId: thread)
            state.send(text, taskId: UUID().uuidString)
        case .contractStudio:
            let actionWords = ["起草", "撰写", "生成", "审查", "修改", "写一份", "写个"]
            if actionWords.contains(where: { text.contains($0) }) {
                let thread = state.assistants.first { $0.roleKey == "document" }?.id ?? "document"
                state.selectedAssistantID = thread
                state.openChat(threadId: thread)
                state.send(text, taskId: UUID().uuidString)
            } else {
                state.openChat(threadId: state.assistants.first { $0.roleKey == "document" }?.id ?? "document")
            }
        case .lawSearch:
            let cleaned = SmartSearchRouter.cleanedLawQuery(from: text)
            onNavigate(.knowledge(mode: "laws", query: cleaned.isEmpty ? text : cleaned))
        case .contentTask, .contentOverview:
            let thread = state.assistants.first { $0.roleKey == "content" }?.id ?? "content"
            state.selectedAssistantID = thread
            state.openChat(threadId: thread)
            state.send(text, taskId: UUID().uuidString)
        case .calendar:
            let actionWords = ["新增", "添加", "新建", "安排", "预约", "提醒", "记一下", "帮我约", "改成", "删除", "取消", "面谈", "开庭", "开会"]
            if actionWords.contains(where: { text.contains($0) }) {
                state.openChat(threadId: "group")
                state.send(text, taskId: UUID().uuidString)
            } else {
                onNavigate(.calendar)
            }
        case .clients:
            let actionWords = ["新增", "添加", "新建", "记录联系", "更新", "改成", "删除", "维护周期", "维护天数", "联系"]
            if actionWords.contains(where: { text.contains($0) }) {
                state.openChat(threadId: "group")
                state.send(text, taskId: UUID().uuidString)
            } else {
                state.tab = .clients
            }
        case .deliverables:
            onNavigate(.deliverables)
        case .knowledge:
            onNavigate(.knowledge(mode: route.target ?? "skills", query: nil))
        case .chat, .general:
            state.openChat(threadId: "group")
            state.send(text, taskId: UUID().uuidString)
        }
    }
}
