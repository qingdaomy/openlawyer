import SwiftUI
import OpenLawyerCore

private enum ContentSheet: Identifiable {
    case bind(PlatformTarget)
    case multiPublish
    case douyin

    var id: String {
        switch self {
        case .bind(let platform): return "bind-\(platform.rawValue)"
        case .multiPublish: return "multi"
        case .douyin: return "douyin"
        }
    }
}

struct ContentHubViewContent: View {
    @EnvironmentObject var app: AppState
    @State private var activeSheet: ContentSheet?
    @State private var bindings: [String: SocialBinding] = SocialBindingStore.all()
    @State private var dataPlatform: PlatformTarget = .douyin

    private var todayContentMessages: [ChatMessage] {
        app.messages.filter {
            Calendar.current.isDateInToday($0.createdAt)
                && ($0.assistantId == "content" || $0.assistantId == app.assistants.first(where: { $0.roleKey == "content" })?.id)
        }
    }

    private var lastContentMessage: ChatMessage? {
        todayContentMessages.last
    }

    private var lastVideoMessage: ChatMessage? {
        app.messages.last {
            Calendar.current.isDateInToday($0.createdAt)
                && $0.mediaKind == "video"
                && $0.text.contains("请审片")
        }
    }

    private var pipelineSteps: [(time: String, title: String, state: String, tint: Color)] {
        let contentTask = app.assistants.first(where: { $0.roleKey == "content" })?.currentTask ?? ""
        let hasTask = lastContentMessage != nil || app.production != nil
        let hasScript = lastContentMessage.map {
            $0.text.contains("逐字稿") || $0.text.contains("文案") || $0.text.contains("分镜")
        } ?? false
        let hasVideo = lastVideoMessage != nil
        let videoState: String
        let videoTint: Color
        if app.production != nil {
            videoState = "生成中"
            videoTint = Theme.amber
        } else if hasVideo {
            videoState = "已完成"
            videoTint = Theme.green
        } else if contentTask.contains("审片") || contentTask.contains("成片") {
            videoState = "缺少成片"
            videoTint = Theme.amber
        } else {
            videoState = "等待中"
            videoTint = Theme.muted
        }
        let time = lastContentMessage?.createdAt.formatted(date: .omitted, time: .shortened) ?? "--:--"

        return [
            (time, "选题", hasTask ? "已完成" : "未开始", hasTask ? Theme.green : Theme.muted),
            (time, "文案与分镜", hasScript ? "已完成" : (hasTask ? "处理中" : "未开始"),
             hasScript ? Theme.green : (hasTask ? Theme.amber : Theme.muted)),
            (time, "成片", videoState, videoTint),
            (time, "审片", hasVideo ? "待你确认" : (contentTask.contains("审片") ? "待补发" : "等待中"),
             hasVideo || contentTask.contains("审片") ? Theme.amber : Theme.muted),
            (time, "发布", hasVideo ? "等待确认发布" : "等待中", hasVideo ? Theme.amber : Theme.muted)
        ]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "内容",
                    subtitle: "选题 · 文案 · 成片 · 发布 · 评论 · 全部经过你的确认"
                )

                platformRow

                dataSection

                HStack(alignment: .top, spacing: 12) {
                    pipelineCard
                    accountCard
                }

                draftSection
                publishedSection
            }
            .padding(24)
        }
        .onAppear {
            handleContentRequest()
            app.reloadSocialMetrics()
            app.refreshPlatformSessions()
        }
        .onChange(of: app.contentRequest) { _, _ in
            handleContentRequest()
        }
    }

    private func handleContentRequest() {
        guard let request = app.contentRequest else { return }
        app.contentRequest = nil
        switch request {
        case "multiPublish":
            activeSheet = .multiPublish
        case "bind:douyin":
            activeSheet = .douyin
        default:
            if request.hasPrefix("bind:"),
               let platform = PlatformTarget(rawValue: String(request.dropFirst("bind:".count))) {
                activeSheet = .bind(platform)
            }
        }
    }

    private var platformRow: some View {
        HStack(spacing: 10) {
            ForEach(PlatformTarget.allCases) { platform in
                platformCard(platform)
            }
            Button("多平台发布") { activeSheet = .multiPublish }
                .buttonStyle(GhostButtonStyle())
            Button(app.platformChecking ? "检测中…" : "重新检测") {
                app.refreshPlatformSessions()
            }
            .buttonStyle(GhostButtonStyle())
            .disabled(app.platformChecking)
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .bind(let platform):
                PlatformBindSheet(target: platform)
                    .environmentObject(app)
                    .onDisappear { bindings = SocialBindingStore.all() }
            case .multiPublish:
                MultiPlatformPublishSheet()
                    .environmentObject(app)
            case .douyin:
                DouyinBindSheet(existing: SocialBindingStore.all()["douyin"]) {
                    bindings = SocialBindingStore.all()
                    app.refreshPlatformSessions()
                }
                .environmentObject(app)
            }
        }
    }

    private var dataSection: some View {
        let snapshot = app.platformMetrics[dataPlatform.rawValue]
        let plays = snapshot?.items.reduce(0) { $0 + $1.stats.play_count }
        let comments = snapshot?.items.reduce(0) { $0 + $1.stats.comment_count }
        let likes = snapshot?.items.reduce(0) { $0 + $1.stats.digg_count }
        let collect = snapshot?.items.reduce(0) { $0 + $1.stats.collect_count }
        let share = snapshot?.items.reduce(0) { $0 + $1.stats.share_count }

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("平台数据")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text(snapshot == nil ? "暂无数据" : "已采集")
                    .scaledMono(8)
                    .foregroundStyle(snapshot == nil ? Theme.muted : Theme.green)
                if let snapshot {
                    Text(Date(timeIntervalSince1970: snapshot.ts / 1000).formatted(date: .omitted, time: .shortened))
                        .scaledMono(8)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("刷新数据") { app.collectSocialMetrics() }
                    .buttonStyle(GhostButtonStyle())
                ForEach(PlatformTarget.allCases) { platform in
                    Button {
                        dataPlatform = platform
                    } label: {
                        HStack(spacing: 4) {
                            PlatformLogo(platform: platform, size: 12)
                            Text(platform.name)
                                .scaledFont(size: 10, weight: .medium)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(dataPlatform == platform ? platform.tint.opacity(0.16) : Theme.panelAlt)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(dataPlatform == platform ? platform.tint.opacity(0.4) : Theme.border, lineWidth: 1)
                        )
                        .foregroundStyle(dataPlatform == platform ? Theme.text : Theme.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 10) {
                dataMetric("播放", plays.map(String.init) ?? "--", tint: Theme.accent)
                dataMetric("评论", comments.map(String.init) ?? "--", tint: Theme.teal)
                dataMetric("点赞", likes.map(String.init) ?? "--", tint: Theme.red)
                dataMetric("收藏", collect.map(String.init) ?? "--", tint: Theme.purple)
                dataMetric("分享", share.map(String.init) ?? "--", tint: Theme.green)
            }

            if snapshot == nil {
                Text("\(dataPlatform.name)还没有采集到数据。登录后等待下一轮采集。")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
            }
        }
        .panel()
    }

    private func dataMetric(_ label: String, _ value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .scaledMono(8)
                .foregroundStyle(Theme.muted)
            Text(value)
                .scaledFont(size: 18, weight: .semibold, design: .rounded)
                .foregroundStyle(value == "--" ? Theme.muted : Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.panelAlt)
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(tint.opacity(value == "--" ? 0.08 : 0.22), lineWidth: 1)
        )
    }

    private func platformCard(_ platform: PlatformTarget) -> some View {
        let bound = bindings[platform.rawValue] != nil
        let session = app.platformSessions[platform.rawValue]
        let statusText: String = {
            if let session {
                if session.loggedIn { return "已登录" }
                if session.reason == "browser_unavailable" { return "浏览器未启动" }
                if session.reason == "creator_ui_not_ready" { return "页面未就绪" }
                return "登录失效"
            }
            return bound ? "已绑定" : "待绑定"
        }()
        let statusTint: Color = {
            if let session {
                if session.loggedIn { return Theme.green }
                return session.reason == "browser_unavailable" ? Theme.muted : Theme.amber
            }
            return bound ? platform.tint : Theme.muted
        }()
        return Button {
            if platform == .douyin {
                activeSheet = .douyin
            } else {
                activeSheet = .bind(platform)
            }
        } label: {
            HStack(spacing: 9) {
                PlatformLogo(platform: platform, size: 30)
                    .opacity(bound ? 1 : 0.55)
                VStack(alignment: .leading, spacing: 2) {
                    Text(platform.name)
                        .scaledFont(size: 11, weight: .medium)
                        .foregroundStyle(Theme.text)
                    Text(statusText)
                        .scaledMono(8)
                        .foregroundStyle(statusTint)
                }
                Spacer(minLength: 4)
            }
            .padding(9)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(bound ? platform.tint.opacity(0.3) : Theme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var publishedSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("已发布作品")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                if let metrics = app.douyinMetrics {
                    Text("抖音 · \(metrics.latest.items.count) 条")
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                }
            }

            if let metrics = app.douyinMetrics {
                ForEach(metrics.latest.items) { item in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.desc.isEmpty ? item.aweme_id : item.desc)
                                .scaledFont(size: 11.5, weight: .medium)
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                            Text(Date(timeIntervalSince1970: item.create_time).formatted(date: .abbreviated, time: .shortened))
                                .scaledMono(8)
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        smallStat("播放", item.stats.play_count)
                        smallStat("评论", item.stats.comment_count)
                        smallStat("点赞", item.stats.digg_count)
                    }
                    .padding(.vertical, 6)
                }
            } else {
                Text("暂无数据，等待每小时采集。")
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.muted)
            }
        }
        .panel()
    }

    private func smallStat(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .trailing, spacing: 1) {
            Text("\(value)")
                .scaledFont(size: 13, weight: .semibold, design: .rounded)
                .foregroundStyle(Theme.text)
            Text(label)
                .scaledMono(8)
                .foregroundStyle(Theme.muted)
        }
        .frame(width: 46, alignment: .trailing)
    }

    private var pipelineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今日流水线")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                Text(Date().formatted(date: .abbreviated, time: .omitted))
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }

            ForEach(Array(pipelineSteps.enumerated()), id: \.offset) { _, step in
                HStack(spacing: 10) {
                    Text(step.time)
                        .scaledMono(10)
                        .foregroundStyle(Theme.muted)
                        .frame(width: 38, alignment: .leading)

                    Circle()
                        .fill(step.tint)
                        .frame(width: 6, height: 6)

                    Text(step.title)
                        .scaledFont(size: 12)
                        .foregroundStyle(Theme.text)

                    Spacer()

                    Text(step.state)
                        .scaledMono(9)
                        .foregroundStyle(step.tint)
                }
                .padding(.vertical, 3)
            }

            if lastVideoMessage == nil {
                HStack {
                    Text(app.production == nil ? "还没有成片，先用当前文案生成一版。" : "正在生成成片…")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Button("生成成片") { app.startProduction() }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(app.production != nil)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("发布账号")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(Theme.green).frame(width: 5, height: 5)
                    Text("已连接")
                        .scaledMono(9)
                        .foregroundStyle(Theme.green)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                accountRow("平台", "\(bindings.count) / 4 已绑定")
                accountRow("抖音", bindings["douyin"] == nil ? "未绑定" : "已绑定")
                accountRow("视频号", bindings["wechat"] == nil ? "未绑定" : "已绑定")
                accountRow("小红书", bindings["xiaohongshu"] == nil ? "未绑定" : "已绑定")
                accountRow("快手", bindings["kuaishou"] == nil ? "未绑定" : "已绑定")
            }

            Text("发布前会先给你预览。账号受限时会自动暂停并在页面显示状态，不会静默重试。")
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
                .lineSpacing(3)
        }
        .frame(width: 250, alignment: .leading)
        .panel()
    }

    private func accountRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .scaledFont(size: 11)
                .foregroundStyle(Theme.secondary)
            Spacer()
            Text(value)
                .scaledMono(10)
                .foregroundStyle(Theme.text)
        }
    }

    private var draftSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今日选题")
                    .scaledFont(size: 13, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Spacer()
                Button {
                    app.generateTopics()
                } label: {
                    HStack(spacing: 6) {
                        if app.isThinking {
                            ProgressView().controlSize(.small)
                        }
                        Text(app.contentDraft.isEmpty ? "让内容助理出 3 个选题" : "换一批")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(app.isThinking)

                Button("查看图文") { app.previewMedia(kind: "image") }
                    .buttonStyle(GhostButtonStyle())
                Button("查看成片") { app.previewMedia(kind: "video") }
                    .buttonStyle(GhostButtonStyle())
            }

            if app.contentDraft.isEmpty {
                EmptyHint(
                    symbol: "sparkles",
                    title: "还没有选题",
                    detail: "内容助理会结合你的执业方向、客户行业与今日热点给出候选，并说明推荐理由"
                )
            } else {
                Text(app.contentDraft)
                    .scaledFont(size: 12)
                    .foregroundStyle(Theme.text)
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .panel()
            }
        }
    }
}
