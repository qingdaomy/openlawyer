import SwiftUI
import AppKit
import OpenLawyerCore

// MARK: - Shared

struct WorkbenchSectionTitle: View {
    let title: String
    let symbol: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .scaledFont(size: 12, weight: .semibold)
                .foregroundStyle(tint)
            Text(title)
                .scaledFont(size: 13.5, weight: .semibold)
                .foregroundStyle(Theme.text)
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }
}

struct WorkbenchQuickEntry: View {
    let title: String
    let symbol: String
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .scaledFont(size: 12, weight: .semibold)
                    .foregroundStyle(tint)
                    .frame(width: 28, height: 28)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(tint.opacity(0.13))
                    )
                Text(title)
                    .scaledFont(size: 12, weight: .medium)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(hovering ? Theme.panelAlt : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(hovering ? tint.opacity(0.4) : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct WorkbenchAgentEntry: View {
    let assistant: Assistant
    let unread: Bool
    let action: () -> Void
    @State private var hovering = false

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
            HStack(spacing: 9) {
                AssistantAvatar(assistant: assistant, size: 30)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(assistant.name)
                            .scaledFont(size: 12, weight: .medium)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                        if unread {
                            Circle().fill(Theme.red).frame(width: 5, height: 5)
                        }
                    }
                    Text(roleTitle)
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(hovering ? Theme.panelAlt : Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(hovering ? Theme.accent.opacity(0.35) : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

private func shortCount(_ value: Int) -> String {
    if value >= 10_000 {
        return String(format: "%.1f万", Double(value) / 10_000)
    }
    return "\(value)"
}

// MARK: - Media data

struct WorkbenchMediaDataPanel: View {
    @EnvironmentObject var app: AppState
    @State private var dataPlatform: PlatformTarget = .douyin
    @State private var bindings: [String: SocialBinding] = SocialBindingStore.all()

    private var snapshot: HubMetricSnapshot? {
        app.platformMetrics[dataPlatform.rawValue]
    }

    private var metrics: [(label: String, value: String, tint: Color)] {
        let plays = snapshot?.items.reduce(0) { $0 + $1.stats.play_count }
        let comments = snapshot?.items.reduce(0) { $0 + $1.stats.comment_count }
        let likes = snapshot?.items.reduce(0) { $0 + $1.stats.digg_count }
        let collect = snapshot?.items.reduce(0) { $0 + $1.stats.collect_count }
        let share = snapshot?.items.reduce(0) { $0 + $1.stats.share_count }
        return [
            ("播放", plays.map(shortCount) ?? "--", Theme.accent),
            ("评论", comments.map(shortCount) ?? "--", Theme.teal),
            ("点赞", likes.map(shortCount) ?? "--", Theme.red),
            ("收藏", collect.map(shortCount) ?? "--", Theme.purple),
            ("分享", share.map(shortCount) ?? "--", Theme.green)
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.amber.opacity(0.14))
                    Image(systemName: "megaphone.fill")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.amber)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text("新媒体运营 · 拓展客户")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("平台数据与账号状态")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)

                Button {
                    app.reloadSocialMetrics()
                    app.collectSocialMetrics()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .scaledFont(size: 11, weight: .medium)
                }
                .buttonStyle(GhostButtonStyle())
                .help("刷新新媒体数据")

                Button("内容中心") { app.section = .content }
                    .buttonStyle(GhostButtonStyle())
            }

            platformSelector
            metricRow

            HStack(spacing: 7) {
                Text("\(dataPlatform.name)数据")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
                Text(snapshot == nil ? "暂无采集" : "已采集")
                    .scaledMono(9)
                    .foregroundStyle(snapshot == nil ? Theme.muted : Theme.green)
                if let snapshot {
                    Text(Date(timeIntervalSince1970: snapshot.ts / 1000).formatted(date: .omitted, time: .shortened))
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 0)
                Button("发布账号与全部数据") { app.section = .content }
                    .scaledFont(size: 11, weight: .medium)
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .panel(padding: 18)
        .onAppear {
            bindings = SocialBindingStore.all()
            app.reloadSocialMetrics()
        }
    }

    private var platformSelector: some View {
        HStack(spacing: 8) {
            ForEach(PlatformTarget.allCases) { platform in
                let status = platformStatus(platform)
                let selected = dataPlatform == platform
                Button {
                    dataPlatform = platform
                } label: {
                    HStack(spacing: 6) {
                        PlatformLogo(platform: platform, size: 17)
                            .opacity(status.tint == Theme.muted ? 0.55 : 1)
                        Text(platform.name)
                            .scaledFont(size: 11, weight: selected ? .semibold : .medium)
                            .lineLimit(1)
                        Circle()
                            .fill(status.tint)
                            .frame(width: 5, height: 5)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(selected ? platform.tint.opacity(0.14) : Theme.panelAlt)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(selected ? platform.tint.opacity(0.42) : Theme.border, lineWidth: 1)
                    )
                    .foregroundStyle(selected ? Theme.text : Theme.secondary)
                }
                .buttonStyle(.plain)
                .help("\(platform.name)：\(status.text)")
            }
        }
    }

    private func platformStatus(_ platform: PlatformTarget) -> (text: String, tint: Color) {
        if let session = app.platformSessions[platform.rawValue] {
            if session.loggedIn { return ("已登录", Theme.green) }
            if session.reason == "browser_unavailable" { return ("浏览器未启动", Theme.muted) }
            if session.reason == "creator_ui_not_ready" { return ("页面未就绪", Theme.amber) }
            return ("登录失效", Theme.amber)
        }
        if bindings[platform.rawValue] != nil {
            return ("已绑定", platform.tint)
        }
        return ("待绑定", Theme.muted)
    }

    private var metricRow: some View {
        HStack(spacing: 9) {
            ForEach(Array(metrics.enumerated()), id: \.offset) { _, item in
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.label)
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                    Text(item.value)
                        .scaledFont(size: 18, weight: .semibold, design: .rounded)
                        .foregroundStyle(item.value == "--" ? Theme.muted : Theme.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 11)
                .padding(.vertical, 10)
                .background(Theme.panelAlt)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(item.tint.opacity(item.value == "--" ? 0.08 : 0.22), lineWidth: 1)
                )
            }
        }
    }
}

// MARK: - Today topics

struct WorkbenchTopicsPanel: View {
    @EnvironmentObject var app: AppState
    @State private var showTopicsPreview = false
    @State private var pendingTopicPreview = false

    private var contentAssistantName: String {
        app.assistants.first { $0.roleKey == "content" }?.name ?? "内容助理"
    }

    private var contentId: String {
        app.assistants.first { $0.roleKey == "content" }?.id ?? "content"
    }

    private var topicDraft: String {
        if !app.contentDraft.isEmpty { return app.contentDraft }
        let contentId = app.assistants.first(where: { $0.roleKey == "content" })?.id
        return app.messages.last { message in
            Calendar.current.isDateInToday(message.createdAt)
                && message.role == "assistant"
                && (message.assistantId == "content" || message.assistantId == contentId)
                && message.text.contains("选题")
        }?.text ?? ""
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.accent.opacity(0.13))
                    Image(systemName: "sparkles")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text("今日选题")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("按所选方向抓取当前热点，直接给 3 个选题")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)

                if !topicDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button("预览选题") { showTopicsPreview = true }
                        .buttonStyle(GhostButtonStyle())
                }

                Button {
                    app.generateTopics(openChat: false)
                } label: {
                    HStack(spacing: 6) {
                        if app.topicsGenerating {
                            ProgressView().controlSize(.small)
                        }
                        Text(app.topicsGenerating ? "生成中…" : (topicDraft.isEmpty ? "生成选题" : "换一批"))
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(app.topicsGenerating)
            }

            if !app.hotTopics.isEmpty {
                VStack(alignment: .leading, spacing: 7) {
                    HStack {
                        Text("当前热点 · 左右滑动查看")
                            .scaledFont(size: 10.5, weight: .medium)
                            .foregroundStyle(Theme.secondary)
                        Spacer()
                        Text("共 \(app.hotTopics.count) 条")
                            .scaledMono(8.5)
                            .foregroundStyle(Theme.muted)
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 9) {
                            ForEach(Array(app.hotTopics.enumerated()), id: \.element.id) { index, item in
                                hotTopicCard(item, rank: index + 1)
                            }
                        }
                        .padding(.vertical, 1)
                    }
                }
            }

            if topicDraft.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("还没有今日选题")
                        .scaledFont(size: 12.5, weight: .medium)
                        .foregroundStyle(Theme.secondary)
                    Text("点右上角「生成选题」，\(contentAssistantName)会按设置里的热点方向抓取当前最热内容，直接给 3 个选题结果。")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(4)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(14)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.panelAlt.opacity(0.7))
                )
            } else {
                ScrollView {
                    Text(topicDraft)
                        .scaledFont(size: 12)
                        .foregroundStyle(Theme.text)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                }
                .frame(maxHeight: 220)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.panelAlt.opacity(0.7))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Theme.border.opacity(0.7), lineWidth: 1)
                )
                .overlay(alignment: .topTrailing) {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .scaledFont(size: 8.5, weight: .semibold)
                        Text("点击预览")
                            .scaledMono(8)
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.panel))
                    .overlay(Capsule().stroke(Theme.accent.opacity(0.3), lineWidth: 1))
                    .padding(8)
                    .allowsHitTesting(false)
                }
                .contentShape(Rectangle())
                .onTapGesture { showTopicsPreview = true }
                .help("点击打开今日选题阅读窗口")
            }

            HStack(spacing: 8) {
                Button("查看图文") { app.previewMedia(kind: "image") }
                    .buttonStyle(GhostButtonStyle())
                Button("查看成片") { app.previewMedia(kind: "video") }
                    .buttonStyle(GhostButtonStyle())
                if app.production != nil {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.small)
                        Text("成片生成中…")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.amber)
                    }
                    .padding(.leading, 4)
                } else {
                    Button("生成成片") { app.startProduction() }
                        .buttonStyle(GhostButtonStyle())
                }
                Spacer(minLength: 0)
                Button("问\(contentAssistantName)") {
                    sendTopicsToAssistant()
                }
                .buttonStyle(GhostButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .panel(padding: 18)
        .onChange(of: app.topicsGenerating) { _, generating in
            if generating {
                pendingTopicPreview = true
            } else if pendingTopicPreview {
                pendingTopicPreview = false
                if !topicDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    showTopicsPreview = true
                }
            }
        }
        .sheet(isPresented: $showTopicsPreview) {
            TopicReadingSheet(
                content: topicDraft,
                assistantName: contentAssistantName
            ) {
                showTopicsPreview = false
                DispatchQueue.main.async {
                    sendTopicsToAssistant()
                }
            }
        }
    }

    private func sendTopicsToAssistant() {
        let draft = topicDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if draft.isEmpty {
            app.openChat(threadId: contentId)
            return
        }
        let prompt = """
        基于我刚生成的今日选题继续帮我：
        \(draft)

        请先帮我比较这 3 个选题，再挑一个最适合拍的，直接写成 60 秒可拍口播文案。
        """
        app.openChat(threadId: contentId)
        app.send(prompt, imageData: nil, thread: contentId, echoUserMessage: true)
    }

    private func hotTopicCard(_ item: HotTopicItem, rank: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text("#\(rank)")
                    .scaledMono(9)
                    .foregroundStyle(Theme.amber)
                Text(item.platformName)
                    .scaledFont(size: 9.5, weight: .semibold)
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(Theme.accent.opacity(0.12)))
                Spacer(minLength: 0)
            }
            Text(item.title)
                .scaledFont(size: 11.5, weight: .medium)
                .foregroundStyle(Theme.text)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
            if !item.snippet.isEmpty {
                Text(item.snippet)
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
        }
        .padding(10)
        .frame(width: 220, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }
}


/// 今日选题阅读窗口：工作台或聊天生成选题后自动弹出，可阅读全文、关闭或转给内容助理继续。
private struct TopicReadingSheet: View {
    @Environment(\.dismiss) private var dismiss
    let content: String
    let assistantName: String
    let onSendToAssistant: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.accent.opacity(0.14))
                    Image(systemName: "sparkles")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("今日选题阅读")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("可在这里查看完整选题；关闭不影响工作台预览，也可以直接转给\(assistantName)继续比较和写口播文案。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 13)

            Divider().overlay(Theme.border)

            ScrollView {
                LegalMarkdownView(markdown: content, tint: Theme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(22)
            }
            .background(Theme.bg)

            Divider().overlay(Theme.border)
            HStack(spacing: 10) {
                Button("复制全部") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(content, forType: .string)
                }
                .buttonStyle(GhostButtonStyle())
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("转\(assistantName)") {
                    onSendToAssistant()
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
        }
        .frame(width: 760, height: 680)
        .background(Theme.bg)
    }
}

// MARK: - Leads

struct WorkbenchLeadsPanel: View {
    @EnvironmentObject var app: AppState

    private var pipelineContacts: [Contact] {
        app.contacts
            .filter { $0.stage == "潜在客户" || $0.stage == "在谈" }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.green.opacity(0.13))
                    Image(systemName: "person.crop.circle.badge.plus")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.green)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text("拓展客户")
                            .scaledFont(size: 15, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("潜在 / 在谈 \(pipelineContacts.count)")
                            .scaledMono(9)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Theme.green.opacity(0.13)))
                            .foregroundStyle(Theme.green)
                    }
                    Text("把内容带来的咨询沉淀为客户")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)

                Button("新增客户") { app.showAddContact = true }
                    .buttonStyle(GhostButtonStyle())
                Button("全部客户") { app.section = .clients }
                    .buttonStyle(GhostButtonStyle())
            }

            if pipelineContacts.isEmpty {
                Text("有咨询进来时，在这里把潜在客户和在谈客户接下来。")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
                    .lineSpacing(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.panelAlt.opacity(0.65))
                    )
            } else {
                VStack(spacing: 9) {
                    ForEach(pipelineContacts.prefix(4)) { contact in
                        Button {
                            app.selectedContactID = contact.id
                            app.section = .clients
                        } label: {
                            HStack(spacing: 10) {
                                Text(String(contact.name.prefix(1)))
                                    .scaledFont(size: 11.5, weight: .semibold)
                                    .foregroundStyle(Theme.accent)
                                    .frame(width: 28, height: 28)
                                    .background(Circle().fill(Theme.accentSoft))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(contact.name)
                                        .scaledFont(size: 12, weight: .medium)
                                        .foregroundStyle(Theme.text)
                                        .lineLimit(1)
                                    Text(contact.displayCompany == "—" ? contact.source : contact.displayCompany)
                                        .scaledFont(size: 10)
                                        .foregroundStyle(Theme.muted)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 4)
                                Text(contact.stage)
                                    .scaledMono(9)
                                    .foregroundStyle(contact.stage == "在谈" ? Theme.amber : Theme.green)
                            }
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Theme.panelAlt.opacity(0.65))
                            )
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .panel(padding: 18)
    }
}

// MARK: - Knowledge search

struct WorkbenchKnowledgeSearchPanel: View {
    @EnvironmentObject var app: AppState
    @State private var query = ""
    @State private var detail: LegalDetailSelection?
    @State private var lawDetail: LegalArticle?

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

    private var lawMatches: [LegalArticle] {
        Array(LegalKnowledge.search(trimmed, limit: 4))
    }

    private var documentMatches: [KnowledgeDocument] {
        Array(app.documents.filter { document in
            document.title.localizedCaseInsensitiveContains(trimmed)
                || document.type.localizedCaseInsensitiveContains(trimmed)
                || document.tags.localizedCaseInsensitiveContains(trimmed)
                || document.body.localizedCaseInsensitiveContains(trimmed)
        }.prefix(3))
    }

    private var contractMatches: [ContractTemplate] {
        Array(app.contractTemplates.filter { template in
            template.name.localizedCaseInsensitiveContains(trimmed)
                || template.category.localizedCaseInsensitiveContains(trimmed)
                || template.summary.localizedCaseInsensitiveContains(trimmed)
        }.prefix(3))
    }

    private var recipeMatches: [Recipe] {
        Array(app.recipes.filter { recipe in
            recipe.name.localizedCaseInsensitiveContains(trimmed)
                || recipe.scenario.localizedCaseInsensitiveContains(trimmed)
                || recipe.prompt.localizedCaseInsensitiveContains(trimmed)
        }.prefix(3))
    }

    private var hasResults: Bool {
        !skillMatches.isEmpty || !expertMatches.isEmpty || !lawMatches.isEmpty
            || !documentMatches.isEmpty || !contractMatches.isEmpty || !recipeMatches.isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.teal.opacity(0.14))
                    Image(systemName: "books.vertical.fill")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.teal)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text("知识搜索")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("技能、专家、法规、文书、合同，一次搜到")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)

                Button("知识中心") { app.section = .knowledge }
                    .buttonStyle(GhostButtonStyle())
            }

            searchBar

            if trimmed.isEmpty {
                defaultContent
            } else {
                searchContent
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .panel(padding: 18)
        .onAppear { LegalKnowledge.ensureInstalled() }
        .sheet(item: $detail) { selection in
            LegalDetailSheet(initial: selection)
                .environmentObject(app)
        }
        .sheet(item: $lawDetail) { article in
            WorkbenchLawSheet(article: article)
                .environmentObject(app)
        }
    }

    private var searchBar: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .scaledFont(size: 12, weight: .medium)
                .foregroundStyle(Theme.teal)
            TextField("搜索技能、专家、法规、文书、合同…", text: $query)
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
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Theme.bg.opacity(0.78))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private var defaultContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    Text("试试")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                    ForEach(quickQueries, id: \.self) { item in
                        Button {
                            query = item
                        } label: {
                            Text(item)
                                .scaledFont(size: 10.5, weight: .medium)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(Theme.panelAlt))
                                .overlay(Capsule().stroke(Theme.border, lineWidth: 1))
                                .foregroundStyle(Theme.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            knowledgeStats

            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.teal.opacity(0.12))
                    Image(systemName: "building.columns.fill")
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.teal)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    Text("在线案例检索")
                        .scaledFont(size: 12.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("在群聊输入「检索类案：关键词」；登录入口在设置 → 案例检索")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(2)
                }
                Spacer(minLength: 8)
                Button("进入案例检索") { app.openKnowledge("cases") }
                    .buttonStyle(GhostButtonStyle())
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.panelAlt.opacity(0.68))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.border.opacity(0.8), lineWidth: 1)
            )
        }
    }

    private var knowledgeStats: some View {
        let lawStats = LegalKnowledge.stats()
        let items: [(title: String, value: String, symbol: String, tint: Color, mode: String)] = [
            ("技能", "\(LegalSkillLibrary.skills.count)", "sparkles", Theme.accent, "skills"),
            ("专家", "\(LegalSkillLibrary.experts.count)", "person.crop.rectangle.stack.fill", Theme.purple, "experts"),
            ("法规", "\(lawStats.laws)", "books.vertical.fill", Theme.teal, "laws"),
            ("文书", "\(app.documents.count)", "doc.text.fill", Theme.green, "documents"),
            ("合同", "\(app.contractTemplates.count)", "signature", Theme.amber, "contracts"),
            ("配方", "\(app.recipes.count)", "square.stack.3d.up.fill", Theme.red, "recipes")
        ]
        return LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 94), spacing: 8, alignment: .leading)],
            alignment: .leading,
            spacing: 8
        ) {
            ForEach(items, id: \.mode) { item in
                Button {
                    app.openKnowledge(item.mode)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Image(systemName: item.symbol)
                            .scaledFont(size: 10, weight: .semibold)
                            .foregroundStyle(item.tint)
                        Text(item.value)
                            .scaledFont(size: 17, weight: .semibold, design: .rounded)
                            .foregroundStyle(Theme.text)
                        Text(item.title)
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.secondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Theme.panelAlt.opacity(0.72))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(Theme.border.opacity(0.75), lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private var searchContent: some View {
        if !hasResults {
            EmptyHint(
                symbol: "magnifyingglass",
                title: "没有找到相关内容",
                detail: "换一个关键词，或到知识中心查看全部技能、法规与文书"
            )
            .padding(.vertical, 10)
        } else {
            VStack(alignment: .leading, spacing: 11) {
                if !skillMatches.isEmpty {
                    resultHeader("技能", count: skillMatches.count, symbol: "sparkles", tint: Theme.accent)
                    ForEach(skillMatches) { skill in
                        resultRow(symbol: "sparkles", tint: Theme.accent, title: skill.name, subtitle: skill.summary, tag: skill.categoryName) {
                            detail = .skill(skill)
                        }
                    }
                }
                if !expertMatches.isEmpty {
                    resultHeader("专家", count: expertMatches.count, symbol: "person.crop.rectangle.stack.fill", tint: Theme.purple)
                    ForEach(expertMatches) { expert in
                        resultRow(symbol: "person.crop.rectangle.stack.fill", tint: Theme.purple, title: expert.name, subtitle: expert.summary, tag: expert.categoryName) {
                            detail = .expert(expert)
                        }
                    }
                }
                if !lawMatches.isEmpty {
                    resultHeader("法规", count: lawMatches.count, symbol: "books.vertical.fill", tint: Theme.teal)
                    ForEach(lawMatches) { article in
                        resultRow(
                            symbol: "text.book.closed.fill",
                            tint: Theme.teal,
                            title: "\(article.lawName) \(article.articleNo)",
                            subtitle: article.text,
                            tag: article.status.isEmpty ? "离线法规" : article.status
                        ) {
                            lawDetail = article
                        }
                    }
                }
                if !documentMatches.isEmpty {
                    resultHeader("文书", count: documentMatches.count, symbol: "doc.text.fill", tint: Theme.green)
                    ForEach(documentMatches) { document in
                        resultRow(symbol: "doc.text", tint: Theme.green, title: document.title, subtitle: document.tags.isEmpty ? "个人知识资产" : document.tags, tag: document.type) {
                            app.openKnowledge("documents")
                        }
                    }
                }
                if !contractMatches.isEmpty {
                    resultHeader("合同", count: contractMatches.count, symbol: "signature", tint: Theme.amber)
                    ForEach(contractMatches) { template in
                        resultRow(symbol: "signature", tint: Theme.amber, title: template.name, subtitle: template.summary, tag: template.category) {
                            app.openKnowledge("contracts")
                        }
                    }
                }
                if !recipeMatches.isEmpty {
                    resultHeader("配方", count: recipeMatches.count, symbol: "square.stack.3d.up.fill", tint: Theme.red)
                    ForEach(recipeMatches) { recipe in
                        resultRow(symbol: "square.stack.3d.up.fill", tint: Theme.red, title: recipe.name, subtitle: recipe.scenario, tag: "v\(recipe.version)") {
                            app.openKnowledge("recipes")
                        }
                    }
                }
                HStack {
                    Text("搜索范围：技能与专家目录、离线法规、你的文书、合同模板与配方")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Button("在知识中心查看") { app.section = .knowledge }
                        .scaledFont(size: 11, weight: .medium)
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.accent)
                }
                .padding(.top, 4)
            }
        }
    }

    private func resultHeader(_ title: String, count: Int, symbol: String, tint: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol)
                .scaledFont(size: 10, weight: .semibold)
                .foregroundStyle(tint)
            Text(title)
                .scaledFont(size: 12, weight: .semibold)
                .foregroundStyle(Theme.text)
            Text("\(count)")
                .scaledMono(9)
                .foregroundStyle(Theme.muted)
            Spacer(minLength: 0)
        }
        .padding(.top, 3)
    }

    private func resultRow(
        symbol: String,
        tint: Color,
        title: String,
        subtitle: String,
        tag: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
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
                        .foregroundStyle(Theme.text)
                        .lineLimit(1)
                    Text(subtitle)
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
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
                    .fill(Theme.panelAlt.opacity(0.62))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Common skills

struct WorkbenchCommonSkillsPanel: View {
    @EnvironmentObject var app: AppState
    @Environment(\.fontScale) private var fontScale
    @State private var detail: LegalDetailSelection?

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
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .center, spacing: 11) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Theme.purple.opacity(0.13))
                    Image(systemName: "sparkles.rectangle.stack.fill")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.purple)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 3) {
                    Text("常用技能")
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("点开看规范 · 右侧箭头直接交给助理")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer(minLength: 8)

                Button("全部技能") { app.openKnowledge("skills") }
                    .buttonStyle(GhostButtonStyle())
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: max(190, 190 * fontScale * 0.9)), spacing: 9, alignment: .leading)],
                alignment: .leading,
                spacing: 9
            ) {
                ForEach(commonSkills) { skill in
                    commonSkillRow(skill)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .panel(padding: 18)
        .sheet(item: $detail) { selection in
            LegalDetailSheet(initial: selection)
                .environmentObject(app)
        }
    }

    private func commonSkillRow(_ skill: LegalSkill) -> some View {
        HStack(spacing: 6) {
            Button {
                detail = .skill(skill)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(skill.name)
                            .scaledFont(size: 11.5, weight: .medium)
                            .foregroundStyle(Theme.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text(skill.categoryName)
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                app.useLegalSkill(kind: "skill", id: skill.id, name: skill.name)
            } label: {
                Image(systemName: "arrow.up.right.circle.fill")
                    .scaledFont(size: 14)
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
            .help("在对话中使用「\(skill.name)」")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Theme.panelAlt.opacity(0.72))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Theme.border.opacity(0.75), lineWidth: 1)
        )
    }
}

// MARK: - Law detail sheet

private struct WorkbenchLawSheet: View {
    let article: LegalArticle
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(article.lawName) \(article.articleNo)")
                        .scaledFont(size: 17, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    HStack(spacing: 6) {
                        Text("离线法规")
                            .scaledMono(9)
                            .foregroundStyle(Theme.teal)
                        if !article.status.isEmpty {
                            Text(article.status)
                                .scaledMono(9)
                                .foregroundStyle(Theme.muted)
                        }
                    }
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }

            Divider().overlay(Theme.border)

            ScrollView {
                Text(article.text)
                    .scaledFont(size: 12.5)
                    .foregroundStyle(Theme.text)
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.panelAlt.opacity(0.72))
            )

            HStack {
                Text("内容来自离线法规包，引用前请核对现行有效版本。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString("\(article.lawName) \(article.articleNo)\n\(article.text)", forType: .string)
                } label: {
                    Label("复制法条", systemImage: "doc.on.doc")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(20)
        .frame(width: 620, height: 480)
        .background(Theme.bg)
    }
}
