import SwiftUI
import OpenLawyerCore

struct DashboardView: View {
    @EnvironmentObject var app: AppState
    @State private var showCalendar = false
    @State private var showApprovals = false
    @State private var quickText = ""
    @State private var showNewMatter = false

    private var calendar: Calendar { Calendar.current }
    private var todayEvents: [WorkEvent] {
        app.events
            .filter { $0.status != "cancelled" && calendar.isDate($0.start, inSameDayAs: Date()) }
            .sorted { $0.start < $1.start }
    }
    private var upcomingEvents: [WorkEvent] {
        let now = Date()
        return app.events
            .filter { $0.status == "scheduled" && $0.end >= now && !calendar.isDate($0.start, inSameDayAs: now) }
            .sorted { $0.start < $1.start }
            .prefix(3)
            .map { $0 }
    }
    private var activeMatters: [Matter] {
        app.matters.filter(\.isActive)
    }
    private var maintenanceContacts: [Contact] {
        let end = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: Date())) ?? Date()
        return app.contacts
            .filter { contact in
                guard let next = contact.nextFollowupAt else { return false }
                return next <= end
            }
            .sorted { ($0.nextFollowupAt ?? .distantFuture) < ($1.nextFollowupAt ?? .distantFuture) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(
                    title: "今日工作台",
                    subtitle: "\(BriefBuilder.displayDate()) · \(app.settings.lawyerName)"
                ) {
                    HStack(spacing: 6) {
                        Button {
                            app.showAddContact = true
                        } label: {
                            Label("新增客户", systemImage: "person.badge.plus")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(GhostButtonStyle())

                        Button {
                            showCalendar = true
                        } label: {
                            Label("日历", systemImage: "calendar")
                                .font(.system(size: 11.5, weight: .medium))
                        }
                        .buttonStyle(GhostButtonStyle())
                    }
                }

                quickCapture

                HStack(spacing: 12) {
                    Button { showCalendar = true } label: {
                        StatCard(value: "\(todayEvents.count)", label: "今日日程",
                                 symbol: "calendar", tint: Theme.teal)
                    }
                    .buttonStyle(.plain)

                    Button { app.section = .clients } label: {
                        StatCard(value: "\(maintenanceContacts.count)", label: "本周待维护",
                                 symbol: "person.crop.circle.badge.clock",
                                 tint: maintenanceContacts.contains(where: { $0.isFollowupDue }) ? Theme.amber : Theme.green)
                    }
                    .buttonStyle(.plain)

                    Button { app.section = .clients } label: {
                        StatCard(value: "\(activeMatters.count)", label: "在办事项",
                                 symbol: "briefcase", tint: Theme.accent)
                    }
                    .buttonStyle(.plain)

                    Button { showApprovals = true } label: {
                        StatCard(value: "\(app.pendingApprovals.count)", label: "待处理",
                                 symbol: "checkmark.shield", tint: Theme.amber)
                    }
                    .buttonStyle(.plain)
                }

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 340), spacing: 14, alignment: .top)],
                    alignment: .leading,
                    spacing: 14
                ) {
                    todayPanel
                    maintenancePanel
                    mattersPanel
                    approvalPanel
                }

                if !app.runs.isEmpty {
                    runPanel
                }

                if !app.workflows.filter({ $0.status == "pending" }).isEmpty {
                    workflowPanel
                }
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
        .sheet(isPresented: $showNewMatter) {
            AddMatterSheet(contact: app.selectedContact)
                .environmentObject(app)
        }
    }

    private var quickCapture: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 12))
                .foregroundStyle(Theme.accent)
            TextField("说一句话：新增客户李总，某某科技公司，每 30 天维护；明天上午 10 点和张先生面谈；已联系王总…", text: $quickText)
                .textFieldStyle(.plain)
                .font(.system(size: 12.5))
                .foregroundStyle(Theme.text)
                .onSubmit { runQuickCommand() }
            if !quickText.isEmpty {
                Button("执行") { runQuickCommand() }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Theme.panel))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Theme.border, lineWidth: 1))
    }

    private func runQuickCommand() {
        let text = quickText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        quickText = ""
        app.quickCommand(text)
    }

    private func panelHeader(_ title: String, count: Int? = nil, actionTitle: String? = nil, action: (() -> Void)? = nil) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(Theme.text)
            if let count {
                Text("\(count)")
                    .font(.mono(10))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.accent)
            }
        }
    }

    private var todayPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            panelHeader("今日日程", count: todayEvents.count, actionTitle: "打开日历") { showCalendar = true }
            if todayEvents.isEmpty {
                EmptyHint(symbol: "calendar", title: "今天没有日程",
                          detail: "在日历里新建，或直接对工作台说“明天上午 10 点和张先生面谈”")
            } else {
                ForEach(todayEvents) { event in
                    HStack(alignment: .top, spacing: 9) {
                        Button {
                            app.toggleEventDone(event)
                        } label: {
                            Image(systemName: event.isDone ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 13))
                                .foregroundStyle(event.isDone ? Theme.green : Theme.muted)
                        }
                        .buttonStyle(.plain)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(event.title)
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(event.isDone ? Theme.muted : Theme.text)
                                .strikethrough(event.isDone)
                            HStack(spacing: 6) {
                                Text("\(event.start.formatted(date: .omitted, time: .shortened))–\(event.end.formatted(date: .omitted, time: .shortened))")
                                    .font(.mono(9))
                                    .foregroundStyle(Theme.secondary)
                                if let contact = app.contacts.first(where: { $0.id == event.contactId }) {
                                    Text(contact.name)
                                        .font(.system(size: 10))
                                        .foregroundStyle(Theme.accent)
                                }
                            }
                        }
                        Spacer(minLength: 0)
                        Text(eventKindLabel(event.kind))
                            .font(.mono(8))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(eventTint(event.kind).opacity(0.14)))
                            .foregroundStyle(eventTint(event.kind))
                    }
                    .padding(.vertical, 4)
                }
                if !upcomingEvents.isEmpty {
                    Divider().overlay(Theme.border)
                    Text("接下来")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                    ForEach(upcomingEvents) { event in
                        HStack(spacing: 8) {
                            Text(event.start.formatted(.dateTime.month().day().hour().minute()))
                                .font(.mono(9))
                                .foregroundStyle(Theme.secondary)
                                .frame(width: 96, alignment: .leading)
                            Text(event.title)
                                .font(.system(size: 11.5))
                                .foregroundStyle(Theme.text)
                                .lineLimit(1)
                            Spacer()
                        }
                    }
                }
            }
        }
        .panel()
    }

    private var maintenancePanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            panelHeader("本周待维护客户", count: maintenanceContacts.count, actionTitle: "全部客户") {
                app.section = .clients
            }
            if maintenanceContacts.isEmpty {
                EmptyHint(symbol: "person.2", title: "本周没有到期维护",
                          detail: "客户维护周期到期后会自动出现在这里，不再发通知打扰")
            } else {
                ForEach(maintenanceContacts.prefix(8)) { contact in
                    HStack(alignment: .center, spacing: 9) {
                        Button {
                            app.selectedContactID = contact.id
                            app.section = .clients
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(contact.name)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Text("\(contact.displayCompany) · 每 \(contact.followupCycleDays) 天维护")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(1)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Spacer(minLength: 4)

                        if let next = contact.nextFollowupAt {
                            Text(contact.isFollowupDue ? "已到期" : next.formatted(.dateTime.month().day()))
                                .font(.mono(9))
                                .foregroundStyle(contact.isFollowupDue ? Theme.amber : Theme.secondary)
                        }
                        Button("已联系") {
                            app.recordContact(contact, note: "工作台快捷记录")
                        }
                        .buttonStyle(GhostButtonStyle())
                    }
                    .padding(.vertical, 3)
                }
            }
        }
        .panel()
    }

    private var mattersPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            panelHeader("在办事项", count: activeMatters.count, actionTitle: "新增事项") {
                if app.selectedContact == nil, let first = app.contacts.first {
                    app.selectedContactID = first.id
                }
                if app.contacts.isEmpty {
                    app.showAddContact = true
                } else {
                    showNewMatter = true
                }
            }
            if activeMatters.isEmpty {
                EmptyHint(symbol: "briefcase", title: "暂无在办事项",
                          detail: "在客户页为客户建立事项，关联日程、期限和产出")
            } else {
                ForEach(activeMatters.prefix(8)) { matter in
                    Button {
                        if !matter.contactId.isEmpty {
                            app.selectedContactID = matter.contactId
                        }
                        app.section = .clients
                    } label: {
                        HStack(alignment: .top, spacing: 9) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(matter.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                HStack(spacing: 6) {
                                    if let contact = app.contacts.first(where: { $0.id == matter.contactId }) {
                                        Text(contact.name)
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.accent)
                                    }
                                    Text(matter.category)
                                        .font(.mono(9))
                                        .foregroundStyle(Theme.muted)
                                    Text(matter.stage)
                                        .font(.mono(9))
                                        .foregroundStyle(Theme.secondary)
                                }
                            }
                            Spacer(minLength: 0)
                            if let deadline = matter.nextDeadlineAt {
                                Text(deadline.formatted(.dateTime.month().day()))
                                    .font(.mono(9))
                                    .foregroundStyle(deadline < Date() ? Theme.red : Theme.amber)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, 4)
                }
            }
        }
        .panel()
    }

    private var approvalPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            panelHeader("待处理事项", count: app.pendingApprovals.count)
            if app.pendingApprovals.isEmpty {
                EmptyHint(symbol: "checkmark.seal", title: "没有待处理事项",
                          detail: "需要你确认的发布、发送等动作会出现在这里")
            } else {
                ForEach(app.pendingApprovals.prefix(5)) { approval in
                    ApprovalRow(approval: approval)
                }
            }
        }
        .panel()
    }

    private var workflowPanel: some View {
        let active = app.workflows.filter { $0.status == "pending" }
        return VStack(alignment: .leading, spacing: 8) {
            panelHeader("进行中的工作", count: active.count)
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

    private var runPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            panelHeader("最近出稿", actionTitle: "去知识库") { app.section = .knowledge }
            ForEach(app.runs.prefix(3)) { run in
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(run.recipeName)
                            .font(.system(size: 13, weight: .medium))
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
                .padding(.vertical, 4)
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
