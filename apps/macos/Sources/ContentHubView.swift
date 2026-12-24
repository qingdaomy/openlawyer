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
    @State private var activeGuide: String = "content-data"
    @State private var showContentStylePicker = false

    private var contentId: String {
        app.assistants.first(where: { $0.roleKey == "content" })?.id ?? "content"
    }

    private var contentAssistantName: String {
        app.assistants.first { $0.roleKey == "content" }?.name ?? "内容助理"
    }

    private var todayContentMessages: [ChatMessage] {
        app.messages.filter {
            Calendar.current.isDateInToday($0.createdAt)
                && ($0.assistantId == "content" || $0.assistantId == contentId)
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

    private var loggedInCount: Int {
        PlatformTarget.allCases.filter { app.platformSessions[$0.rawValue]?.loggedIn == true }.count
    }

    private var collectedPlatformCount: Int {
        PlatformTarget.allCases.filter { app.platformMetrics[$0.rawValue] != nil }.count
    }

    private var pipelineSteps: [(title: String, state: String, tint: Color, symbol: String)] {
        let contentTask = app.assistants.first(where: { $0.roleKey == "content" })?.currentTask ?? ""
        let hasTask = lastContentMessage != nil || app.production != nil || !app.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
        return [
            ("选题", hasTask ? "已完成" : "待开始", hasTask ? Theme.green : Theme.muted, "sparkles"),
            ("文案与分镜", hasScript ? "已完成" : (hasTask ? "处理中" : "待开始"),
             hasScript ? Theme.green : (hasTask ? Theme.amber : Theme.muted), "text.alignleft"),
            ("成片", videoState, videoTint, "film"),
            ("审片", hasVideo ? "待确认" : (contentTask.contains("审片") ? "待补发" : "等待中"),
             hasVideo || contentTask.contains("审片") ? Theme.amber : Theme.muted, "checkmark.seal"),
            ("发布", hasVideo ? "待发布" : "等待中", hasVideo ? Theme.amber : Theme.muted, "paperplane")
        ]
    }

    private var nextWorkHint: String {
        if app.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && lastContentMessage == nil {
            return "今天还没有选题：先打开今日选题，看一看热点，选一个最值得拍的。"
        }
        if !pipelineSteps[1].state.contains("已完成") {
            return "选题已有：下一步让\(contentAssistantName)把选中的选题写成 60 秒口播文案。"
        }
        if app.production != nil {
            return "成片正在生成中，完成后会回到对话里请你审片。"
        }
        if lastVideoMessage == nil {
            return "文案已就绪：下一步生成成片，再请你审片确认。"
        }
        return "成片已生成：请审片，确认后才会进入发布。"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "内容",
                    subtitle: "先看平台数据，再做今天的内容：选题 → 文案 → 成片 → 审片 → 发布"
                ) {
                    HStack(spacing: 8) {
                        Button {
                            showContentStylePicker = true
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "paintpalette.fill")
                                    .scaledFont(size: 10, weight: .semibold)
                                    .foregroundStyle(Theme.purple)
                                Text("小媒风格：\(app.selectedContentStyle.name)")
                                    .scaledFont(size: 10.5, weight: .semibold)
                                    .foregroundStyle(Theme.text)
                            }
                        }
                        .buttonStyle(GhostButtonStyle())
                        .help("选择或新建小媒风格，文案与成片会按该风格输出")
                        platformStatusPill
                        Button {
                            app.openPlatformSettings()
                        } label: {
                            Label("平台设置", systemImage: "gearshape")
                                .scaledFont(size: 11.5, weight: .medium)
                        }
                        .buttonStyle(GhostButtonStyle())
                        .help("前往 设置 → 自动化 → 发布平台，管理各平台绑定与登录")
                    }
                }

                guideBar

                activeSection
                    .id(activeGuide)
                    .transition(.opacity)
            }
            .padding(24)
        }
        .onAppear {
            handleContentRequest()
            bindings = SocialBindingStore.all()
            app.reloadSocialMetrics()
            app.refreshPlatformSessions()
        }
        .onChange(of: app.contentRequest) { _, _ in
            handleContentRequest()
        }
        .sheet(isPresented: $showContentStylePicker) {
            ContentStylePickerSheet()
                .environmentObject(app)
        }
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .bind(let platform):
                PlatformBindSheet(target: platform)
                    .environmentObject(app)
                    .onDisappear {
                        bindings = SocialBindingStore.all()
                        app.refreshPlatformSessions()
                    }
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

    // MARK: 顶部导视

    private var platformStatusPill: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(loggedInCount > 0 ? Theme.green : Theme.muted)
                .frame(width: 6, height: 6)
            Text("平台账号 \(loggedInCount)/\(PlatformTarget.allCases.count) 已登录")
                .scaledFont(size: 10.5, weight: .medium)
                .foregroundStyle(loggedInCount > 0 ? Theme.secondary : Theme.muted)
            if bindings.count > 0 && loggedInCount == 0 {
                Text("· 已绑定 \(bindings.count)")
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border, lineWidth: 1))
        .help("平台绑定与登录统一在 设置 → 自动化 → 发布平台 管理")
    }

    @ViewBuilder
    private var activeSection: some View {
        switch activeGuide {
        case "content-today":
            todayWorkSection
        case "content-topics":
            WorkbenchTopicsPanel()
        case "content-published":
            publishedSection
        default:
            dataSection
        }
    }

    private var guideBar: some View {
        let topicCount = app.contentDraft.isEmpty ? "待生成" : "已就绪"
        let publishedCount: String = {
            if let metrics = app.douyinMetrics { return "\(metrics.latest.items.count) 条" }
            return "暂无"
        }()
        let items: [(id: String, number: String, title: String, detail: String, symbol: String, tint: Color)] = [
            ("content-data", "01", "平台数据", collectedPlatformCount == 0 ? "尚未采集" : "\(collectedPlatformCount) 个平台已采集", "chart.bar.fill", Theme.accent),
            ("content-today", "02", "今日工作", app.production != nil ? "成片生成中" : nextWorkTitle, "sun.max.fill", Theme.amber),
            ("content-topics", "03", "今日选题", topicCount, "sparkles", Theme.purple),
            ("content-published", "04", "已发布作品", publishedCount, "square.stack.3d.up.fill", Theme.green)
        ]
        return HStack(spacing: 10) {
            ForEach(items, id: \.id) { item in
                let selected = activeGuide == item.id
                Button {
                    guard activeGuide != item.id else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        activeGuide = item.id
                    }
                } label: {
                    HStack(spacing: 9) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(item.tint.opacity(selected ? 0.22 : 0.12))
                            Image(systemName: item.symbol)
                                .scaledFont(size: 12, weight: .semibold)
                                .foregroundStyle(selected ? item.tint : Theme.secondary)
                        }
                        .frame(width: 30, height: 30)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text(item.number)
                                    .scaledMono(8.5)
                                    .foregroundStyle(selected ? item.tint : Theme.muted)
                                Text(item.title)
                                    .scaledFont(size: 12, weight: selected ? .bold : .semibold)
                                    .foregroundStyle(selected ? Theme.text : Theme.secondary)
                            }
                            Text(item.detail)
                                .scaledFont(size: 9.5)
                                .foregroundStyle(selected ? Theme.secondary : Theme.muted)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 2)
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .scaledFont(size: 11, weight: .semibold)
                                .foregroundStyle(item.tint)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(selected ? item.tint.opacity(0.10) : Theme.panel)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(selected ? item.tint.opacity(0.65) : Theme.border, lineWidth: selected ? 1.6 : 1)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("切换到：\(item.title)")
            }
        }
    }

    private var nextWorkTitle: String {
        if app.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && lastContentMessage == nil { return "待生成选题" }
        if !pipelineSteps[1].state.contains("已完成") { return "待写口播文案" }
        if lastVideoMessage != nil { return "待审片确认" }
        return "待生成成片"
    }

    // MARK: 平台数据

    private var dataSection: some View {
        let snapshot = app.platformMetrics[dataPlatform.rawValue]
        let plays = snapshot?.items.reduce(0) { $0 + $1.stats.play_count }
        let comments = snapshot?.items.reduce(0) { $0 + $1.stats.comment_count }
        let likes = snapshot?.items.reduce(0) { $0 + $1.stats.digg_count }
        let collect = snapshot?.items.reduce(0) { $0 + $1.stats.collect_count }
        let share = snapshot?.items.reduce(0) { $0 + $1.stats.share_count }

        return VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center, spacing: 8) {
                Text("平台数据")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text(snapshot == nil ? "暂无数据" : "已采集")
                    .scaledMono(8.5)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill((snapshot == nil ? Theme.muted : Theme.green).opacity(0.12)))
                    .foregroundStyle(snapshot == nil ? Theme.muted : Theme.green)
                if let snapshot {
                    Text(Date(timeIntervalSince1970: snapshot.ts / 1000).formatted(date: .omitted, time: .shortened))
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button(app.platformChecking ? "检测中…" : "检测登录") { app.refreshPlatformSessions(interactive: true) }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(app.platformChecking)
                Button(app.socialCollecting ? "采集中…" : "采集数据") { app.collectSocialMetrics() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(app.socialCollecting)
            }

            HStack(spacing: 6) {
                ForEach(PlatformTarget.allCases) { platform in
                    let selected = dataPlatform == platform
                    let hasData = app.platformMetrics[platform.rawValue] != nil
                    Button {
                        dataPlatform = platform
                    } label: {
                        HStack(spacing: 5) {
                            PlatformLogo(platform: platform, size: 13)
                            Text(platform.name)
                                .scaledFont(size: 11, weight: selected ? .semibold : .medium)
                            if hasData {
                                Circle().fill(platform.tint).frame(width: 4, height: 4)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(selected ? platform.tint.opacity(0.15) : Theme.panelAlt)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(selected ? platform.tint.opacity(0.45) : Theme.border, lineWidth: 1)
                        )
                        .foregroundStyle(selected ? Theme.text : Theme.secondary)
                    }
                    .buttonStyle(.plain)
                }
                Spacer()
            }

            HStack(spacing: 10) {
                dataMetric("播放", plays.map(String.init) ?? "--", tint: Theme.accent)
                dataMetric("评论", comments.map(String.init) ?? "--", tint: Theme.teal)
                dataMetric("点赞", likes.map(String.init) ?? "--", tint: Theme.red)
                dataMetric("收藏", collect.map(String.init) ?? "--", tint: Theme.purple)
                dataMetric("分享", share.map(String.init) ?? "--", tint: Theme.green)
            }

            if !app.socialMetricsStatus.isEmpty {
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: app.socialCollecting ? "arrow.triangle.2.circlepath" : "info.circle")
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 1)
                    Text(app.socialMetricsStatus)
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if snapshot == nil {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                    Text("\(dataPlatform.name)还没有采集到数据；如需登录或绑定账号，请点右上角「平台设置」到 设置 → 发布平台 管理。")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    if bindings.count > 0 || loggedInCount > 0 {
                        Button(app.socialCollecting ? "采集中…" : "去采集") { app.collectSocialMetrics() }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(app.socialCollecting)
                    }
                }
            }
        }
        .panel(padding: 16)
    }

    private func dataMetric(_ label: String, _ value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .scaledMono(8.5)
                .foregroundStyle(Theme.muted)
            Text(value)
                .scaledFont(size: 20, weight: .semibold, design: .rounded)
                .foregroundStyle(value == "--" ? Theme.muted : Theme.text)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(11)
        .background(Theme.panelAlt)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(tint.opacity(value == "--" ? 0.08 : 0.22), lineWidth: 1)
        )
    }

    // MARK: 今日工作

    private var todayWorkSection: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack(alignment: .center, spacing: 8) {
                Text("今日工作")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("今天要做什么内容")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
                Spacer()
                Text(Date().formatted(date: .abbreviated, time: .omitted))
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }

            HStack(spacing: 8) {
                ForEach(Array(pipelineSteps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: 6) {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: step.symbol)
                                    .scaledFont(size: 11, weight: .semibold)
                                    .foregroundStyle(step.tint)
                                Text("0\(index + 1)")
                                    .scaledMono(8)
                                    .foregroundStyle(Theme.muted)
                                Text(step.title)
                                    .scaledFont(size: 11.5, weight: .semibold)
                                    .foregroundStyle(Theme.text)
                                    .lineLimit(1)
                                Spacer(minLength: 2)
                            }
                            Text(step.state)
                                .scaledFont(size: 10, weight: .medium)
                                .foregroundStyle(step.tint)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(step.tint.opacity(step.tint == Theme.muted ? 0.04 : 0.08))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(step.tint.opacity(step.tint == Theme.muted ? 0.18 : 0.35), lineWidth: 1)
                        )
                        if index < pipelineSteps.count - 1 {
                            Image(systemName: "chevron.right")
                                .scaledFont(size: 9, weight: .semibold)
                                .foregroundStyle(Theme.muted.opacity(0.65))
                                .frame(width: 8)
                        }
                    }
                }
            }

            HStack(spacing: 9) {
                Image(systemName: "lightbulb.fill")
                    .scaledFont(size: 11, weight: .semibold)
                    .foregroundStyle(Theme.amber)
                Text(nextWorkHint)
                    .scaledFont(size: 11)
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
                Spacer(minLength: 8)
                nextActionButton
            }
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panelAlt.opacity(0.75)))

            if app.production != nil {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text("正在生成成片…完成后会回到对话里请你审片")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.amber)
                }
            }
        }
        .panel(padding: 16)
    }

    @ViewBuilder
    private var nextActionButton: some View {
        if app.contentDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && lastContentMessage == nil {
            Button {
                app.generateTopics(openChat: false)
            } label: {
                Label("生成今日选题", systemImage: "sparkles")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(app.topicsGenerating)
        } else if !pipelineSteps[1].state.contains("已完成") {
            Button {
                app.openChat(threadId: contentId)
            } label: {
                Label("去写口播文案", systemImage: "square.and.pencil")
            }
            .buttonStyle(PrimaryButtonStyle())
        } else if lastVideoMessage != nil {
            Button {
                app.previewMedia(kind: "video")
            } label: {
                Label("预览成片 / 审片", systemImage: "play.rectangle.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
        } else {
            Button {
                app.startProduction()
            } label: {
                Label("生成成片", systemImage: "film.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(app.production != nil)
        }
    }

    // MARK: 已发布作品

    private var publishedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("已发布作品")
                    .scaledFont(size: 14, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("发布后的数据会在这里汇总")
                    .scaledFont(size: 10)
                    .foregroundStyle(Theme.muted)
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
                    if item.id != metrics.latest.items.last?.id {
                        Divider().overlay(Theme.border.opacity(0.7))
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "tray")
                        .scaledFont(size: 12)
                        .foregroundStyle(Theme.muted)
                    Text("暂无已发布作品数据，等待平台采集。")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.vertical, 6)
            }
        }
        .panel(padding: 16)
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
}
