import SwiftUI
import OpenLawyerCore

struct DashboardView: View {
    @EnvironmentObject var app: AppState
    @State private var showCalendar = false
    @State private var showApprovals = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(
                    title: "今日工作台",
                    subtitle: "\(BriefBuilder.displayDate()) · \(app.settings.lawyerName)"
                ) {
                    HStack(spacing: 6) {
                        Button {
                            showCalendar = true
                        } label: {
                            Image(systemName: "calendar")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(GhostButtonStyle())
                        .help("日历")

                        Button {
                            app.refreshBrief()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(GhostButtonStyle())
                        .help("刷新简报")
                    }
                }

                HStack(spacing: 12) {
                    Button { showApprovals = true } label: {
                        StatCard(value: "\(app.pendingApprovals.count)", label: "待你审批",
                                 symbol: "checkmark.shield", tint: Theme.amber)
                    }
                    .buttonStyle(.plain)

                    Button { app.section = .clients } label: {
                        StatCard(value: "\(app.contacts.count)", label: "客户",
                                 symbol: "person.2", tint: Theme.green)
                    }
                    .buttonStyle(.plain)

                    Button { app.openKnowledge("文档") } label: {
                        StatCard(value: "\(app.documents.count)", label: "知识文档",
                                 symbol: "doc.text", tint: Theme.purple)
                    }
                    .buttonStyle(.plain)

                    Button { app.openKnowledge("配方") } label: {
                        StatCard(value: "\(app.recipes.count)", label: "交付配方",
                                 symbol: "square.stack.3d.up", tint: Theme.accent)
                    }
                    .buttonStyle(.plain)
                }

                socialDataCard
                workflowPanel

                if let brief = app.brief {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 330), spacing: 14, alignment: .top)],
                        alignment: .leading,
                        spacing: 12
                    ) {
                        ForEach(brief.sections) { section in
                            SectionCard(section: section)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    app.lastOutput = section.body
                                    app.lastOutputTitle = section.title
                                    app.showOutput = true
                                }
                        }
                    }
                }

                approvalPanel
                runPanel
            }
            .padding(24)
        }
        .sheet(isPresented: $showCalendar) {
            DesktopCalendarView()
                .environmentObject(app)
        }
        .sheet(isPresented: $showApprovals) {
            ApprovalsOverviewSheet()
                .environmentObject(app)
        }
    }

    private var workflowPanel: some View {
        let active = app.workflows.filter { $0.status == "pending" }
        return Group {
            if !active.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("进行中的工作")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text("\(active.count)")
                            .font(.mono(10))
                            .foregroundStyle(Theme.amber)
                        Spacer()
                    }
                    ForEach(active) { task in
                        HStack {
                            Circle().fill(Theme.amber).frame(width: 6, height: 6)
                            Text(task.title)
                                .font(.system(size: 11.5))
                                .foregroundStyle(Theme.text)
                            Spacer()
                            Text("已等待 \(Int(Date().timeIntervalSince(task.createdAt) / 60)) 分钟")
                                .font(.mono(9))
                                .foregroundStyle(Theme.muted)
                            Button("取消") { app.cancelWorkflow(id: task.id) }
                                .buttonStyle(DangerButtonStyle())
                        }
                    }
                }
                .panel(padding: 14)
            }
        }
    }

    private var socialDataCard: some View {
        let bindings = SocialBindingStore.all()
        let douyin = app.platformMetrics["douyin"]
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("新媒体数据")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("\(bindings.count) / 4 已绑定")
                    .font(.mono(10))
                    .foregroundStyle(bindings.count == 4 ? Theme.green : Theme.amber)
                Spacer()
                if let douyin {
                    Text("更新 \(Date(timeIntervalSince1970: douyin.ts / 1000).formatted(date: .omitted, time: .shortened))")
                        .font(.mono(10))
                        .foregroundStyle(Theme.muted)
                }
                Button("查看详情") { app.section = .content }
                    .buttonStyle(GhostButtonStyle())
            }

            HStack(spacing: 10) {
                ForEach(PlatformTarget.allCases) { platform in
                    platformDataTile(platform, bindings: bindings)
                }
            }
        }
        .panel(padding: 16)
    }

    private func platformDataTile(
        _ platform: PlatformTarget,
        bindings: [String: SocialBinding]
    ) -> some View {
        let bound = bindings[platform.rawValue] != nil
        let session = app.platformSessions[platform.rawValue]
        let snapshot = app.platformMetrics[platform.rawValue]
        let plays = snapshot?.items.reduce(0) { $0 + $1.stats.play_count }
        let comments = snapshot?.items.reduce(0) { $0 + $1.stats.comment_count }
        let likes = snapshot?.items.reduce(0) { $0 + $1.stats.digg_count }

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                PlatformLogo(platform: platform, size: 18)
                    .opacity(bound ? 1 : 0.55)
                Text(platform.name)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Circle()
                    .fill(session?.loggedIn == true ? Theme.green : (bound ? Theme.amber : Theme.muted))
                    .frame(width: 6, height: 6)
            }

            HStack(spacing: 10) {
                miniMetric("播放", plays)
                miniMetric("评论", comments)
                miniMetric("点赞", likes)
            }

            Text(snapshot == nil ? "待采集" : "已采集")
                .font(.mono(8))
                .foregroundStyle(snapshot == nil ? Theme.muted : Theme.green)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Theme.panelAlt)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(bound ? platform.tint.opacity(0.25) : Theme.border, lineWidth: 1)
        )
    }

    private func miniMetric(_ label: String, _ value: Int?) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value.map(String.init) ?? "--")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(value == nil ? Theme.muted : Theme.text)
            Text(label)
                .font(.mono(8))
                .foregroundStyle(Theme.muted)
        }
    }

    private func metricBlock(_ label: String, _ value: String, delta: Int?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.text)
            HStack(spacing: 5) {
                Text(label)
                    .font(.system(size: 11.5))
                    .foregroundStyle(Theme.secondary)
                if let delta, delta != 0 {
                    Text(delta > 0 ? "+\(delta)" : "\(delta)")
                        .font(.mono(9))
                        .foregroundStyle(delta > 0 ? Theme.green : Theme.red)
                }
            }
        }
    }

    private var approvalPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("待你审批")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("\(app.pendingApprovals.count)")
                    .font(.mono(11))
                    .foregroundStyle(Theme.amber)
                Spacer()
            }

            if app.pendingApprovals.isEmpty {
                EmptyHint(symbol: "checkmark.seal", title: "没有待审批事项",
                          detail: "需要你决定时，助理会把卡片放到这里")
            } else {
                ForEach(app.pendingApprovals) { approval in
                    ApprovalRow(approval: approval)
                }
            }
        }
        .panel()
    }

    private var runPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近出稿")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Button("去知识库") { app.section = .knowledge }
                    .font(.system(size: 12))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }

            if app.runs.isEmpty {
                EmptyHint(symbol: "doc.text", title: "还没有生成记录",
                          detail: "在知识库里选择配方，填几个字段就能出稿")
            } else {
                ForEach(app.runs.prefix(3)) { run in
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(run.recipeName)
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(Theme.text)
                            Text("\(run.model) · \(run.createdAt.formatted(date: .omitted, time: .shortened))")
                                .font(.mono(10))
                                .foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        Button("查看") {
                            app.lastOutput = run.output
                            app.lastOutputTitle = run.recipeName
                            app.showOutput = true
                        }
                        .buttonStyle(GhostButtonStyle())
                    }
                    .padding(.vertical, 6)
                }
            }
        }
        .panel()
    }
}

struct ApprovalRow: View {
    let approval: Approval
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: kindSymbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.amber)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Theme.amber.opacity(0.12)))

            VStack(alignment: .leading, spacing: 4) {
                Text(approval.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.text)
                Text(approval.detail)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
                Text("完成时间：\(approval.createdAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.mono(9))
                    .foregroundStyle(Theme.muted)
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                Button("驳回") { app.decide(approval, status: "rejected") }
                    .buttonStyle(DangerButtonStyle())
                Button("批准") { app.decide(approval, status: "approved") }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Theme.panelAlt.opacity(0.55))
        )
    }

    private var kindSymbol: String {
        switch approval.kind {
        case "email": return "envelope"
        case "publish": return "paperplane"
        case "message": return "bubble.left"
        default: return "checkmark.shield"
        }
    }
}


struct ApprovalsOverviewSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("待你审批")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("\(app.pendingApprovals.count) 条待处理")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            ScrollView {
                VStack(spacing: 8) {
                    if app.pendingApprovals.isEmpty {
                        EmptyHint(symbol: "checkmark.seal", title: "没有待审批事项",
                                  detail: "需要你决定时，助理会把卡片放到这里")
                    } else {
                        ForEach(app.pendingApprovals) { approval in
                            ApprovalRow(approval: approval)
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(width: 620, height: 520)
        .background(Theme.bg)
    }
}
