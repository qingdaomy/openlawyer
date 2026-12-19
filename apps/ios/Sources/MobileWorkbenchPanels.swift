import SwiftUI
import UIKit
import OpenLawyerCore

// MARK: - Shared small components

struct MobileWorkbenchSectionTitle: View {
    let title: String
    let symbol: String
    let tint: Color
    var onLongPress: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol)
                .scaledFont(size: 12, weight: .semibold)
                .foregroundStyle(tint)
            Text(title)
                .scaledFont(size: 13, weight: .semibold)
                .foregroundStyle(MTheme.text)
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.45) {
            onLongPress?()
        }
    }
}

struct MobileQuickEntryLabel: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol)
                .scaledFont(size: 15, weight: .medium)
                .foregroundStyle(tint)
                .frame(width: 34, height: 34)
                .background(Circle().fill(tint.opacity(0.12)))
            Text(title)
                .scaledFont(size: 10.5, weight: .medium)
                .foregroundStyle(MTheme.text)
                .lineLimit(1)
        }
        .frame(width: 70, alignment: .center)
        .padding(.vertical, 8)
    }
}

struct MobileQuickEntry: View {
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            MobileQuickEntryLabel(title: title, symbol: symbol, tint: tint)
        }
        .buttonStyle(.plain)
    }
}

struct MobileAgentQuickEntry: View {
    let assistant: Assistant
    let unread: Bool
    let action: () -> Void

    private var roleTitle: String {
        switch assistant.roleKey {
        case "chief": return "总控"
        case "content": return "内容"
        case "client": return "客户"
        case "document": return "文书"
        case "schedule": return "日程"
        case "intel": return "资讯"
        default: return assistant.tagline
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    MAvatar(assistant: assistant, size: 34)
                    if unread {
                        Circle()
                            .fill(MTheme.red)
                            .frame(width: 7, height: 7)
                            .overlay(Circle().stroke(MTheme.bg, lineWidth: 1))
                    }
                }
                Text(assistant.name)
                    .scaledFont(size: 10.5, weight: .medium)
                    .foregroundStyle(MTheme.text)
                    .lineLimit(1)
                Text(roleTitle)
                    .scaledMono(8)
                    .foregroundStyle(MTheme.muted)
                    .lineLimit(1)
            }
            .frame(width: 70, alignment: .center)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }
}

struct MobileDashboardStat: View {
    let symbol: String
    let tint: Color
    let value: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: symbol)
                .scaledFont(size: 14, weight: .medium)
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(Circle().fill(tint.opacity(0.13)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(1)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value)
                        .scaledFont(size: 20, weight: .semibold, design: .rounded)
                        .foregroundStyle(MTheme.text)
                    Text(detail)
                        .scaledFont(size: 9.5)
                        .foregroundStyle(MTheme.muted)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
        .mCard(padding: 12)
    }
}

private struct MobileMetricPlatform: Identifiable {
    let id: String
    let name: String
    let tint: Color
}

private func shortCount(_ value: Int) -> String {
    if value >= 10_000 {
        return String(format: "%.1f万", Double(value) / 10_000)
    }
    return "\(value)"
}

// MARK: - Media data card

struct MobileWorkbenchMediaDataCard: View {
    @EnvironmentObject var state: MobileState
    @State private var selected = "douyin"

    private let platforms: [MobileMetricPlatform] = [
        MobileMetricPlatform(id: "douyin", name: "抖音", tint: MTheme.green),
        MobileMetricPlatform(id: "wechat", name: "视频号", tint: MTheme.green),
        MobileMetricPlatform(id: "xiaohongshu", name: "小红书", tint: MTheme.red),
        MobileMetricPlatform(id: "kuaishou", name: "快手", tint: MTheme.amber)
    ]

    private var current: MobileMetricPlatform {
        platforms.first { $0.id == selected } ?? platforms[0]
    }

    private var snapshot: HubMetricSnapshot? {
        state.socialMetrics?.byPlatform?[selected]
            ?? (selected == "douyin" ? state.socialMetrics?.latest : nil)
    }

    private var bound: Bool {
        state.socialMetrics?.platforms.contains { $0.platform == selected } ?? false
    }

    private var session: HubPlatformSession? {
        state.socialMetrics?.sessions?.first { $0.platform == selected }
    }

    private var statusText: String {
        if let session {
            if session.loggedIn { return "已登录" }
            if session.reason == "browser_unavailable" { return "浏览器未启动" }
            if session.reason == "creator_ui_not_ready" { return "页面未就绪" }
            return "登录失效"
        }
        return bound ? "已绑定" : "待绑定"
    }

    private var statusTint: Color {
        if let session {
            return session.loggedIn ? MTheme.green : MTheme.amber
        }
        return bound ? current.tint : MTheme.muted
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "megaphone.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.amber)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(MTheme.amber.opacity(0.14))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("新媒体运营 · 拓展客户")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("平台数据与账号状态")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 4)
                Button {
                    Task { await state.loadMetrics() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundStyle(MTheme.secondary)
                        .frame(width: 30, height: 30)
                        .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.panelAlt))
                }
                .buttonStyle(.plain)
            }

            platformPicker
            metricRow

            HStack(spacing: 8) {
                Circle().fill(statusTint).frame(width: 5, height: 5)
                Text("\(current.name) · \(statusText)")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(statusTint)
                if let snapshot {
                    Text("更新于 \(Date(timeIntervalSince1970: snapshot.ts / 1000).formatted(date: .omitted, time: .shortened))")
                        .scaledMono(9)
                        .foregroundStyle(MTheme.muted)
                } else {
                    Text(state.hubConnected ? "暂无采集数据" : "未连接 Mac")
                        .scaledMono(9)
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 0)
                NavigationLink {
                    MobileSocialMetrics()
                        .environmentObject(state)
                } label: {
                    HStack(spacing: 3) {
                        Text("全部数据")
                        Image(systemName: "chevron.right")
                            .scaledFont(size: 8, weight: .semibold)
                    }
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundStyle(MTheme.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 16)
    }

    private var platformPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(platforms) { platform in
                    let isSelected = selected == platform.id
                    Button {
                        selected = platform.id
                    } label: {
                        HStack(spacing: 5) {
                            MobilePlatformLogo(platform: platform.id, size: 17)
                                .opacity(isSelected ? 1 : 0.72)
                            Text(platform.name)
                                .scaledFont(size: 11, weight: isSelected ? .semibold : .medium)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(
                            Capsule().fill(isSelected ? platform.tint.opacity(0.16) : MTheme.panelAlt)
                        )
                        .overlay(
                            Capsule().stroke(isSelected ? platform.tint.opacity(0.45) : MTheme.border, lineWidth: 1)
                        )
                        .foregroundStyle(isSelected ? MTheme.text : MTheme.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var metricRow: some View {
        let plays = snapshot?.items.reduce(0) { $0 + $1.stats.play_count }
        let comments = snapshot?.items.reduce(0) { $0 + $1.stats.comment_count }
        let likes = snapshot?.items.reduce(0) { $0 + $1.stats.digg_count }
        let collects = snapshot?.items.reduce(0) { $0 + $1.stats.collect_count }
        let shares = snapshot?.items.reduce(0) { $0 + $1.stats.share_count }
        let items: [(String, String, Color)] = [
            ("播放", plays.map(shortCount) ?? "--", MTheme.accent),
            ("评论", comments.map(shortCount) ?? "--", MTheme.teal),
            ("点赞", likes.map(shortCount) ?? "--", MTheme.red),
            ("收藏", collects.map(shortCount) ?? "--", MTheme.purple),
            ("分享", shares.map(shortCount) ?? "--", MTheme.green)
        ]
        return HStack(spacing: 7) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.0)
                        .scaledMono(8.5)
                        .foregroundStyle(MTheme.muted)
                    Text(item.1)
                        .scaledFont(size: 16, weight: .semibold, design: .rounded)
                        .foregroundStyle(item.1 == "--" ? MTheme.muted : MTheme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 8)
                .padding(.vertical, 9)
                .background(MTheme.panelAlt)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(item.2.opacity(item.1 == "--" ? 0.08 : 0.22), lineWidth: 1)
                )
            }
        }
    }
}

// MARK: - Today topics card

struct MobileWorkbenchTopicsCard: View {
    @EnvironmentObject var state: MobileState
    @State private var showTopicsPreview = false
    @State private var pendingTopicPreview = false

    private var contentId: String {
        state.assistants.first { $0.roleKey == "content" }?.id ?? "content"
    }

    private var contentName: String {
        state.assistants.first { $0.roleKey == "content" }?.name ?? "内容助理"
    }

    private var topicPrompt: String {
        let draft = state.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        return "基于我刚生成的今日选题继续帮我：\n\n\(draft)\n\n请先帮我比较这 3 个选题，再挑一个最适合拍的，直接写成 60 秒可拍口播文案。"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.accent)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(MTheme.accent.opacity(0.13))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("今日选题")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("按设置方向抓取热点，直接给 3 个选题")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 4)
                if !state.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("预览") { showTopicsPreview = true }
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundStyle(MTheme.accent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 7).fill(MTheme.panelAlt))
                }
                Button {
                    state.generateTopics()
                } label: {
                    HStack(spacing: 5) {
                        if state.topicsGenerating {
                            ProgressView().controlSize(.mini)
                        }
                        Text(state.topicsGenerating ? "生成中…" : (state.contentDraft.isEmpty ? "生成选题" : "换一批"))
                            .scaledFont(size: 11.5, weight: .semibold)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(MTheme.accent.opacity(state.topicsGenerating ? 0.45 : 1))
                    )
                    .foregroundStyle(MTheme.onAccent)
                }
                .buttonStyle(.plain)
                .disabled(state.topicsGenerating)
            }

            if !state.hotTopics.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("当前热点 · 左右滑动查看")
                            .scaledFont(size: 10.5, weight: .medium)
                            .foregroundStyle(MTheme.secondary)
                        Spacer()
                        Text("共 \(state.hotTopics.count) 条")
                            .scaledMono(8.5)
                            .foregroundStyle(MTheme.muted)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(Array(state.hotTopics.enumerated()), id: \.element.id) { index, item in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 4) {
                                        Text("#\(index + 1)")
                                            .scaledMono(8.5)
                                            .foregroundStyle(MTheme.amber)
                                        Text(item.platformName)
                                            .scaledFont(size: 9, weight: .semibold)
                                            .foregroundStyle(MTheme.accent)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(MTheme.accent.opacity(0.12)))
                                        Spacer(minLength: 0)
                                    }
                                    Text(item.title)
                                        .scaledFont(size: 11, weight: .medium)
                                        .foregroundStyle(MTheme.text)
                                        .lineLimit(3)
                                        .multilineTextAlignment(.leading)
                                    if !item.snippet.isEmpty {
                                        Text(item.snippet)
                                            .scaledFont(size: 9)
                                            .foregroundStyle(MTheme.muted)
                                            .lineLimit(2)
                                    }
                                }
                                .padding(9)
                                .frame(width: 180, alignment: .topLeading)
                                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(MTheme.panelAlt.opacity(0.8)))
                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(MTheme.border.opacity(0.8), lineWidth: 1))
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }
            }

            if state.contentDraft.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text("还没有今日选题")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundStyle(MTheme.secondary)
                    Text("点右上角「生成选题」，\(contentName)会按 Mac 设置里的热点方向抓取当前热点，直接给 3 个选题。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.muted)
                        .lineSpacing(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(13)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(MTheme.panelAlt.opacity(0.72))
                )
            } else {
                Text(state.contentDraft)
                    .scaledFont(size: 12)
                    .foregroundStyle(MTheme.text)
                    .lineSpacing(5)
                    .lineLimit(16)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(13)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(MTheme.panelAlt.opacity(0.72))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(MTheme.border.opacity(0.75), lineWidth: 1)
                    )
                    .overlay(alignment: .topTrailing) {
                        Text("点击预览")
                            .scaledMono(8)
                            .foregroundStyle(MTheme.accent)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(MTheme.panel))
                            .overlay(Capsule().stroke(MTheme.accent.opacity(0.3), lineWidth: 1))
                            .padding(8)
                            .allowsHitTesting(false)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showTopicsPreview = true }
            }

            HStack(spacing: 8) {
                Button {
                    let draft = state.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if draft.isEmpty {
                        state.openChat(threadId: contentId)
                    } else {
                        state.openChatWithDraft(threadId: contentId, text: topicPrompt)
                    }
                } label: {
                    Label("问\(contentName)", systemImage: "bubble.left.and.text.bubble.right")
                        .scaledFont(size: 11, weight: .medium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.panelAlt))
                        .foregroundStyle(MTheme.text)
                }
                .buttonStyle(.plain)

                NavigationLink {
                    MobileDeliverables()
                        .environmentObject(state)
                } label: {
                    Label("交付物", systemImage: "square.stack.3d.up")
                        .scaledFont(size: 11, weight: .medium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.panelAlt))
                        .foregroundStyle(MTheme.text)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 16)
        .onChange(of: state.topicsGenerating) { _, generating in
            if generating {
                pendingTopicPreview = true
            } else if pendingTopicPreview {
                pendingTopicPreview = false
                if !state.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    showTopicsPreview = true
                }
            }
        }
        .sheet(isPresented: $showTopicsPreview) {
            MobileTopicsReadingSheet(content: state.contentDraft, assistantName: contentName) {
                showTopicsPreview = false
                let draft = state.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !draft.isEmpty else { return }
                state.openChatWithDraft(threadId: contentId, text: topicPrompt)
            }
            .presentationDetents([.large])
        }
    }
}

private struct MobileTopicsReadingSheet: View {
    @Environment(\.dismiss) private var dismiss
    let content: String
    let assistantName: String
    let onSendToAssistant: () -> Void

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    Text(content)
                        .scaledFont(size: 13)
                        .foregroundStyle(MTheme.text)
                        .lineSpacing(6)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                }
                .background(MTheme.bg)
                Divider().overlay(MTheme.border)
                HStack(spacing: 10) {
                    Button {
                        UIPasteboard.general.string = content
                    } label: {
                        Label("复制全部", systemImage: "doc.on.doc")
                            .scaledFont(size: 12, weight: .medium)
                            .padding(.horizontal, 12).padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 9).fill(MTheme.panelAlt))
                            .foregroundStyle(MTheme.text)
                    }
                    .buttonStyle(.plain)
                    Spacer()
                    Button {
                        onSendToAssistant()
                        dismiss()
                    } label: {
                        Label("转\(assistantName)", systemImage: "paperplane.fill")
                            .scaledFont(size: 12, weight: .semibold)
                            .padding(.horizontal, 14).padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 9).fill(MTheme.accent))
                            .foregroundStyle(.white)
                    }
                    .buttonStyle(.plain)
                    .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(14)
            }
            .background(MTheme.bg)
            .navigationTitle("今日选题阅读")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Leads card

struct MobileWorkbenchLeadsCard: View {
    @EnvironmentObject var state: MobileState
    @Binding var showAddContact: Bool

    private var pipelineContacts: [Contact] {
        state.contacts
            .filter { $0.stage == "潜在客户" || $0.stage == "在谈" }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.badge.plus")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.green)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(MTheme.green.opacity(0.13))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("拓展客户")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("把内容带来的咨询沉淀为客户")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 4)
                Text("潜在 / 在谈 \(pipelineContacts.count)")
                    .scaledMono(9)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(MTheme.green.opacity(0.13)))
                    .foregroundStyle(MTheme.green)
            }

            if pipelineContacts.isEmpty {
                Text("有咨询进来时，把潜在客户和在谈客户接下来。")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(MTheme.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(13)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(MTheme.panelAlt.opacity(0.65))
                    )
            } else {
                VStack(spacing: 8) {
                    ForEach(pipelineContacts.prefix(3)) { contact in
                        NavigationLink {
                            MobileClientDetail(contact: contact)
                                .environmentObject(state)
                        } label: {
                            HStack(spacing: 10) {
                                Text(String(contact.name.prefix(1)))
                                    .scaledFont(size: 11, weight: .semibold)
                                    .foregroundStyle(MTheme.accent)
                                    .frame(width: 28, height: 28)
                                    .background(Circle().fill(MTheme.accentSoft))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(contact.name)
                                        .scaledFont(size: 12, weight: .medium)
                                        .foregroundStyle(MTheme.text)
                                        .lineLimit(1)
                                    Text(contact.displayCompany == "—" ? contact.source : contact.displayCompany)
                                        .scaledFont(size: 10)
                                        .foregroundStyle(MTheme.muted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Text(contact.stage)
                                    .scaledMono(9)
                                    .foregroundStyle(contact.stage == "在谈" ? MTheme.amber : MTheme.green)
                                Image(systemName: "chevron.right")
                                    .scaledFont(size: 9, weight: .semibold)
                                    .foregroundStyle(MTheme.muted)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(MTheme.panelAlt.opacity(0.65))
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    showAddContact = true
                } label: {
                    Label("新增客户", systemImage: "plus")
                        .scaledFont(size: 11, weight: .medium)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.accent.opacity(0.11)))
                        .foregroundStyle(MTheme.accent)
                }
                .buttonStyle(.plain)

                Button {
                    state.tab = .clients
                } label: {
                    Text("全部客户")
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundStyle(MTheme.accent)
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 16)
    }
}

// MARK: - Knowledge search card

struct MobileWorkbenchKnowledgeSearchCard: View {
    @EnvironmentObject var state: MobileState
    @State private var query = ""

    private let quickQueries = ["竞业限制", "合同审查", "劳动争议", "民间借贷", "律师函"]

    private var trimmed: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var skillMatches: [LegalSkill] {
        Array(LegalSkillLibrary.searchSkills(trimmed).prefix(4))
    }

    private var expertMatches: [LegalExpert] {
        Array(LegalSkillLibrary.searchExperts(trimmed).prefix(3))
    }

    private var contractMatches: [HubContractTemplate] {
        Array(state.contractTemplates.filter { template in
            template.name.localizedCaseInsensitiveContains(trimmed)
                || template.category.localizedCaseInsensitiveContains(trimmed)
                || template.summary.localizedCaseInsensitiveContains(trimmed)
        }.prefix(3))
    }

    private var hasLocalMatches: Bool {
        !skillMatches.isEmpty || !expertMatches.isEmpty || !contractMatches.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 10) {
                Image(systemName: "books.vertical.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.teal)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(MTheme.teal.opacity(0.14))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("知识搜索")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("技能、专家、法规、合同一站直达")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 4)
                NavigationLink {
                    MobileKnowledge()
                        .environmentObject(state)
                } label: {
                    HStack(spacing: 3) {
                        Text("知识库")
                        Image(systemName: "chevron.right")
                            .scaledFont(size: 8, weight: .semibold)
                    }
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundStyle(MTheme.accent)
                }
                .buttonStyle(.plain)
            }

            searchBar

            if trimmed.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        Text("试试")
                            .scaledFont(size: 10)
                            .foregroundStyle(MTheme.muted)
                        ForEach(quickQueries, id: \.self) { item in
                            Button {
                                query = item
                            } label: {
                                Text(item)
                                    .scaledFont(size: 10.5, weight: .medium)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(MTheme.panelAlt))
                                    .overlay(Capsule().stroke(MTheme.border, lineWidth: 1))
                                    .foregroundStyle(MTheme.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), spacing: 8)], spacing: 8) {
                    NavigationLink {
                        MobileKnowledge()
                            .environmentObject(state)
                    } label: {
                        statTile(title: "技能", value: "\(LegalSkillLibrary.skills.count)", symbol: "sparkles", tint: MTheme.accent)
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        MobileKnowledge(initialMode: "experts")
                            .environmentObject(state)
                    } label: {
                        statTile(title: "专家", value: "\(LegalSkillLibrary.experts.count)", symbol: "person.crop.rectangle.stack.fill", tint: MTheme.purple)
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        MobileKnowledge(initialMode: "laws")
                            .environmentObject(state)
                    } label: {
                        statTile(title: "法规", value: "检索", symbol: "books.vertical.fill", tint: MTheme.teal)
                    }
                    .buttonStyle(.plain)

                    NavigationLink {
                        MobileContracts()
                            .environmentObject(state)
                    } label: {
                        statTile(title: "合同", value: "\(state.contractTemplates.count)", symbol: "signature", tint: MTheme.amber)
                    }
                    .buttonStyle(.plain)
                }

                NavigationLink {
                    MobileKnowledge(initialMode: "cases")
                        .environmentObject(state)
                } label: {
                    HStack(spacing: 9) {
                        Image(systemName: "building.columns.fill")
                            .scaledFont(size: 12, weight: .semibold)
                            .foregroundStyle(MTheme.amber)
                            .frame(width: 28, height: 28)
                            .background(RoundedRectangle(cornerRadius: 8).fill(MTheme.amber.opacity(0.13)))
                        VStack(alignment: .leading, spacing: 1) {
                            Text("裁判文书网案例检索")
                                .scaledFont(size: 11.5, weight: .medium)
                                .foregroundStyle(MTheme.text)
                            Text("多选案例交给小文分析")
                                .scaledFont(size: 9.5)
                                .foregroundStyle(MTheme.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .scaledFont(size: 9, weight: .semibold)
                            .foregroundStyle(MTheme.muted)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 9).fill(MTheme.panelAlt.opacity(0.72)))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(MTheme.border.opacity(0.75), lineWidth: 1))
                }
                .buttonStyle(.plain)
            } else {
                searchResults
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 16)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .scaledFont(size: 12, weight: .medium)
                .foregroundStyle(MTheme.teal)
            TextField("搜索技能、专家、法规、合同…", text: $query)
                .textFieldStyle(.plain)
                .scaledFont(size: 12.5)
                .foregroundStyle(MTheme.text)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .scaledFont(size: 13)
                        .foregroundStyle(MTheme.muted)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(MTheme.bg.opacity(0.8))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(MTheme.border, lineWidth: 1)
        )
    }

    private func statTile(title: String, value: String, symbol: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol)
                .scaledFont(size: 10, weight: .semibold)
                .foregroundStyle(tint)
            Text(value)
                .scaledFont(size: 17, weight: .semibold, design: .rounded)
                .foregroundStyle(MTheme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(title)
                .scaledFont(size: 10)
                .foregroundStyle(MTheme.secondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(MTheme.panelAlt.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(MTheme.border.opacity(0.75), lineWidth: 1)
        )
    }

    @ViewBuilder
    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !hasLocalMatches {
                VStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .scaledFont(size: 20, weight: .light)
                        .foregroundStyle(MTheme.muted)
                    Text("技能、专家与合同里没有匹配项")
                        .scaledFont(size: 11.5, weight: .medium)
                        .foregroundStyle(MTheme.secondary)
                    Text("可以继续在法规库里搜索，或换个关键词")
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            if !skillMatches.isEmpty {
                resultHeader("技能", count: skillMatches.count, symbol: "sparkles", tint: MTheme.accent)
                ForEach(skillMatches) { skill in
                    NavigationLink {
                        MobileLegalDetailView(selection: .skill(skill))
                            .environmentObject(state)
                    } label: {
                        resultRow(symbol: "sparkles", tint: MTheme.accent, title: skill.name, subtitle: skill.summary, tag: skill.categoryName)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !expertMatches.isEmpty {
                resultHeader("专家", count: expertMatches.count, symbol: "person.crop.rectangle.stack.fill", tint: MTheme.purple)
                ForEach(expertMatches) { expert in
                    NavigationLink {
                        MobileLegalDetailView(selection: .expert(expert))
                            .environmentObject(state)
                    } label: {
                        resultRow(symbol: "person.crop.rectangle.stack.fill", tint: MTheme.purple, title: expert.name, subtitle: expert.summary, tag: expert.categoryName)
                    }
                    .buttonStyle(.plain)
                }
            }

            if !contractMatches.isEmpty {
                resultHeader("合同", count: contractMatches.count, symbol: "signature", tint: MTheme.amber)
                ForEach(contractMatches) { template in
                    NavigationLink {
                        MobileContracts()
                            .environmentObject(state)
                    } label: {
                        resultRow(symbol: "signature", tint: MTheme.amber, title: template.name, subtitle: template.summary, tag: template.category)
                    }
                    .buttonStyle(.plain)
                }
            }

            NavigationLink {
                MobileKnowledge(initialMode: "laws", initialQuery: trimmed)
                    .environmentObject(state)
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: "books.vertical.fill")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(MTheme.teal)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("在法规库搜索「\(trimmed)」")
                            .scaledFont(size: 11.5, weight: .medium)
                            .foregroundStyle(MTheme.text)
                            .lineLimit(1)
                        Text(state.hubConnected ? "查询 Mac 上的离线法规库" : "连接 Mac 后可查询法规")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(MTheme.muted)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .scaledFont(size: 10, weight: .semibold)
                        .foregroundStyle(MTheme.muted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 9)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(MTheme.teal.opacity(0.08))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(MTheme.teal.opacity(0.25), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

    private func resultHeader(_ title: String, count: Int, symbol: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .scaledFont(size: 10, weight: .semibold)
                .foregroundStyle(tint)
            Text(title)
                .scaledFont(size: 11.5, weight: .semibold)
                .foregroundStyle(MTheme.text)
            Text("\(count)")
                .scaledMono(9)
                .foregroundStyle(MTheme.muted)
            Spacer(minLength: 0)
        }
        .padding(.top, 2)
    }

    private func resultRow(symbol: String, tint: Color, title: String, subtitle: String, tag: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: symbol)
                .scaledFont(size: 11, weight: .medium)
                .foregroundStyle(tint)
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(tint.opacity(0.12))
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(MTheme.text)
                    .lineLimit(1)
                Text(subtitle)
                    .scaledFont(size: 10)
                    .foregroundStyle(MTheme.muted)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 4)
            Text(tag)
                .scaledMono(8.5)
                .foregroundStyle(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(Capsule().fill(tint.opacity(0.11)))
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(MTheme.panelAlt.opacity(0.62))
        )
        .contentShape(Rectangle())
    }
}

// MARK: - Common skills card

struct MobileWorkbenchCommonSkillsCard: View {
    @EnvironmentObject var state: MobileState

    private let commonSkillIDs = [
        "nonlit-review-contract",
        "contract-comment-review",
        "legal-lawyer-letter",
        "lit-build-evidence-list",
        "util-legal-calculator",
        "lit-case-intake",
        "util-anonymize",
        "legal-deadline-extractor"
    ]

    private var commonSkills: [LegalSkill] {
        commonSkillIDs.compactMap { LegalSkillLibrary.skill(id: $0) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(MTheme.purple)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(MTheme.purple.opacity(0.13))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text("常用技能")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("点开看规范，右侧箭头直接交给助理")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 4)
                NavigationLink {
                    MobileKnowledge()
                        .environmentObject(state)
                } label: {
                    HStack(spacing: 3) {
                        Text("全部")
                        Image(systemName: "chevron.right")
                            .scaledFont(size: 8, weight: .semibold)
                    }
                    .scaledFont(size: 11, weight: .medium)
                    .foregroundStyle(MTheme.accent)
                }
                .buttonStyle(.plain)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 164), spacing: 8, alignment: .leading)],
                alignment: .leading,
                spacing: 8
            ) {
                ForEach(commonSkills) { skill in
                    commonSkillRow(skill)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 16)
    }

    private func commonSkillRow(_ skill: LegalSkill) -> some View {
        HStack(spacing: 5) {
            NavigationLink {
                MobileLegalDetailView(selection: .skill(skill))
                    .environmentObject(state)
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "sparkles")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(MTheme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(skill.name)
                            .scaledFont(size: 11.5, weight: .medium)
                            .foregroundStyle(MTheme.text)
                            .lineLimit(1)
                        Text(skill.categoryName)
                            .scaledMono(9)
                            .foregroundStyle(MTheme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                state.useLegalSkill(kind: "skill", id: skill.id, name: skill.name)
            } label: {
                Image(systemName: "arrow.up.right.circle.fill")
                    .scaledFont(size: 16)
                    .foregroundStyle(MTheme.accent)
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(MTheme.panelAlt.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(MTheme.border.opacity(0.75), lineWidth: 1)
        )
    }
}
