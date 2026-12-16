import SwiftUI
import OpenLawyerCore

struct MobileDashboard: View {
    @EnvironmentObject var state: MobileState
    @State private var showApprovals = false

    private var calendar: Calendar { Calendar.current }

    private var todayEvents: [WorkEvent] {
        state.events
            .filter { $0.status != "cancelled" && calendar.isDateInToday($0.start) }
            .sorted { $0.start < $1.start }
    }

    private var nextEvent: WorkEvent? {
        let now = Date()
        return state.events
            .filter { $0.status != "cancelled" && $0.end >= now }
            .sorted { $0.start < $1.start }
            .first
    }

    private var maintenanceContacts: [Contact] {
        let end = calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: Date())) ?? Date()
        return state.contacts
            .filter { ($0.nextFollowupAt ?? .distantFuture) <= end }
            .sorted { ($0.nextFollowupAt ?? .distantFuture) < ($1.nextFollowupAt ?? .distantFuture) }
    }

    private var activeMatters: [Matter] {
        state.matters.filter(\.isActive)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("今日工作入口")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MTheme.text)

                    VStack(spacing: 9) {
                        NavigationLink {
                            MobileCalendarView()
                                .environmentObject(state)
                        } label: {
                            DashboardEntryCard(
                                symbol: "calendar",
                                tint: MTheme.teal,
                                title: "今日日程",
                                detail: nextEvent.map {
                                    "\($0.start.formatted(date: .omitted, time: .shortened)) · \($0.title)"
                                } ?? "今天没有安排，点开查看完整日历",
                                badge: "\(todayEvents.count) 项"
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.tab = .clients
                        } label: {
                            DashboardEntryCard(
                                symbol: "person.crop.circle.badge.clock",
                                tint: maintenanceContacts.contains(where: { $0.isFollowupDue }) ? MTheme.amber : MTheme.green,
                                title: "本周待维护客户",
                                detail: maintenanceContacts.first.map {
                                    "\($0.name) · 下次 \(($0.nextFollowupAt ?? Date()).formatted(date: .abbreviated, time: .omitted))"
                                } ?? "本周没有到期维护",
                                badge: "\(maintenanceContacts.count) 位"
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.tab = .clients
                        } label: {
                            DashboardEntryCard(
                                symbol: "briefcase",
                                tint: MTheme.accent,
                                title: "在办事项",
                                detail: activeMatters.first?.title ?? "暂无在办事项，在客户页建立",
                                badge: "\(activeMatters.count) 件"
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            showApprovals = true
                        } label: {
                            DashboardEntryCard(
                                symbol: "checkmark.shield",
                                tint: MTheme.amber,
                                title: "待处理事项",
                                detail: state.pending.first?.title ?? "没有待处理事项",
                                badge: "\(state.pending.count) 条"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if !todayEvents.isEmpty {
                        Text("今日日程")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                            .padding(.top, 2)

                        VStack(spacing: 8) {
                            ForEach(todayEvents) { event in
                                HStack(alignment: .top, spacing: 10) {
                                    Button {
                                        var updated = event
                                        updated.status = event.isDone ? "scheduled" : "done"
                                        state.updateEvent(updated)
                                    } label: {
                                        Image(systemName: event.isDone ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 15))
                                            .foregroundStyle(event.isDone ? MTheme.green : MTheme.muted)
                                    }
                                    .buttonStyle(.plain)

                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(event.title)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(event.isDone ? MTheme.muted : MTheme.text)
                                            .strikethrough(event.isDone)
                                        HStack(spacing: 6) {
                                            Text("\(event.start.formatted(date: .omitted, time: .shortened))–\(event.end.formatted(date: .omitted, time: .shortened))")
                                                .font(.mono(9))
                                                .foregroundStyle(MTheme.secondary)
                                            if let contact = state.contacts.first(where: { $0.id == event.contactId }) {
                                                Text(contact.name)
                                                    .font(.system(size: 10))
                                                    .foregroundStyle(MTheme.accent)
                                            }
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .mCard(padding: 11)
                            }
                        }
                    }

                    if !maintenanceContacts.isEmpty {
                        Text("本周待维护")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                            .padding(.top, 2)

                        VStack(spacing: 8) {
                            ForEach(maintenanceContacts.prefix(6)) { contact in
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(contact.name)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(MTheme.text)
                                        Text("每 \(contact.followupCycleDays) 天维护 · \(contact.isFollowupDue ? "已到期" : (contact.nextFollowupAt?.formatted(date: .abbreviated, time: .omitted) ?? "—"))")
                                            .font(.mono(9))
                                            .foregroundStyle(contact.isFollowupDue ? MTheme.amber : MTheme.muted)
                                    }
                                    Spacer()
                                    Button("已联系") {
                                        state.recordContact(contact, note: "手机端快捷记录")
                                    }
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(MTheme.accent)
                                }
                                .mCard(padding: 11)
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 96)
            }
            .background(MTheme.bg)
            .refreshable { await refresh() }
            .navigationTitle("工作台")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showApprovals) {
                NavigationStack {
                    MobileApprovalsList()
                        .environmentObject(state)
                }
            }
        }
    }

    private func refresh() async {
        if state.hubConnected {
            await state.refreshFromHub()
        } else {
            state.reload()
        }
        state.toast = "已刷新"
    }
}

struct DashboardEntryCard: View {
    let symbol: String
    let tint: Color
    let title: String
    let detail: String
    let badge: String

    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(tint)
                .frame(width: 38, height: 38)
                .background(Circle().fill(tint.opacity(0.13)))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            Text(badge)
                .font(.mono(9))
                .foregroundStyle(tint)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(MTheme.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mCard(padding: 13)
        .contentShape(Rectangle())
    }
}

struct MobileApprovalsList: View {
    @EnvironmentObject var state: MobileState
    @State private var selectedApproval: Approval?
    @State private var selectedSection: BriefSection?
    @State private var showApprovals = false

    private var handled: [Approval] {
        state.approvals.filter { !$0.isPending }.prefix(12).map { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if state.pending.isEmpty {
                    Text("没有待审批事项")
                        .font(.system(size: 12))
                        .foregroundStyle(MTheme.muted)
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .mCard()
                } else {
                    ForEach(state.pending) { approval in
                        approvalRow(approval)
                    }
                }

                if !handled.isEmpty {
                    Text("最近处理")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MTheme.text)
                        .padding(.top, 4)
                    ForEach(handled) { approval in
                        approvalRow(approval)
                    }
                }
            }
            .padding(14)
        }
        .background(MTheme.bg)
        .navigationTitle("待审批")
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable {
            if state.hubConnected { await state.refreshFromHub() }
        }
        .sheet(item: $selectedApproval) { approval in
            ApprovalDetailSheet(approval: approval)
                .environmentObject(state)
        }
    }

    private func approvalRow(_ approval: Approval) -> some View {
        Button {
            selectedApproval = approval
        } label: {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: kindSymbol(approval.kind))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(approval.isPending ? MTheme.amber : MTheme.muted)
                    .frame(width: 24, height: 24)
                    .background(Circle().fill((approval.isPending ? MTheme.amber : MTheme.muted).opacity(0.12)))

                VStack(alignment: .leading, spacing: 4) {
                    Text(approval.title)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(MTheme.text)
                        .multilineTextAlignment(.leading)
                    Text(approval.detail)
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                    Text("完成时间：\(approval.createdAt.formatted(date: .abbreviated, time: .shortened))")
                        .font(.mono(9))
                        .foregroundStyle(MTheme.muted)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(MTheme.muted)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mCard(padding: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func kindSymbol(_ kind: String) -> String {
        switch kind {
        case "email": return "envelope"
        case "publish": return "paperplane"
        case "message": return "bubble.left"
        default: return "checkmark.shield"
        }
    }
}

struct ApprovalDetailSheet: View {
    let approval: Approval
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 8) {
                        Text(kindLabel)
                            .font(.mono(9))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(MTheme.amber.opacity(0.14)))
                            .foregroundStyle(MTheme.amber)
                        Spacer()
                        Text("完成时间：\(approval.createdAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.mono(9))
                            .foregroundStyle(MTheme.muted)
                    }

                    Text(approval.title)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(MTheme.text)

                    Text(approval.detail)
                        .font(.system(size: 13))
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(5)

                    Divider().overlay(MTheme.border)

                    VStack(alignment: .leading, spacing: 6) {
                        Text("处理说明")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                        Text("批准后由对应助理执行；驳回后动作不会发生。所有决定都会写入审计记录。")
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.secondary)
                            .lineSpacing(4)
                    }

                    if state.hubConnected {
                        Text("当前连接：Mac Hub")
                            .font(.mono(9))
                            .foregroundStyle(MTheme.green)
                    } else {
                        Text("未连接 Mac，决定仅保存在本机")
                            .font(.mono(9))
                            .foregroundStyle(MTheme.muted)
                    }
                }
                .padding(20)
            }
            .background(MTheme.bg)
            .navigationTitle("审批详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Button("驳回") {
                        state.decide(approval, status: "rejected")
                        dismiss()
                    }
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(MTheme.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 11).fill(MTheme.red.opacity(0.14)))

                    Button("批准") {
                        state.decide(approval, status: "approved")
                        dismiss()
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x0B0D12))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(RoundedRectangle(cornerRadius: 11).fill(MTheme.accent))
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .background(MTheme.bg)
            }
        }
    }

    private var kindLabel: String {
        switch approval.kind {
        case "email": return "邮件"
        case "publish": return "发布"
        case "message": return "消息"
        default: return "动作"
        }
    }
}


struct BriefDetailSheet: View {
    let section: BriefSection
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    private var tint: Color {
        switch section.kind {
        case "intel": return MTheme.red
        case "content": return MTheme.accent
        case "goal": return MTheme.purple
        default: return MTheme.secondary
        }
    }

    private var symbol: String {
        switch section.kind {
        case "intel": return "antenna.radiowaves.left.and.right"
        case "content": return "play.rectangle"
        case "goal": return "target"
        default: return "doc.text"
        }
    }

    private var lines: [String] {
        section.body
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Image(systemName: symbol)
                            .font(.system(size: 18, weight: .medium))
                            .foregroundStyle(tint)
                            .frame(width: 42, height: 42)
                            .background(Circle().fill(tint.opacity(0.13)))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(section.title)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(MTheme.text)
                            Text(kindLabel)
                                .font(.mono(9))
                                .foregroundStyle(tint)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()

                    VStack(alignment: .leading, spacing: 9) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(index + 1)")
                                    .font(.mono(9))
                                    .foregroundStyle(tint)
                                    .frame(width: 18, alignment: .leading)
                                Text(line)
                                    .font(.system(size: 12))
                                    .foregroundStyle(MTheme.secondary)
                                    .lineSpacing(3)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            if index < lines.count - 1 {
                                Divider().overlay(MTheme.border)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()

                    Button {
                        askAssistant()
                    } label: {
                        Label(actionTitle, systemImage: "paperplane")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(tint)

                    Button {
                        UIPasteboard.general.string = section.body
                        state.show(ToastText: "已复制")
                    } label: {
                        Label("复制内容", systemImage: "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Text("详情来自每日简报。需要来源链接或进一步核实，可交给对应助理继续。")
                        .font(.system(size: 9.5))
                        .foregroundStyle(MTheme.muted)
                }
                .padding(14)
            }
            .background(MTheme.bg)
            .navigationTitle("详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private var kindLabel: String {
        switch section.kind {
        case "intel": return "资讯 · 小讯"
        case "content": return "内容 · 小媒"
        case "goal": return "目标进度"
        default: return section.kind
        }
    }

    private var actionTitle: String {
        switch section.kind {
        case "intel": return "让小讯补全来源并核实"
        case "content": return "继续推进今日内容"
        case "goal": return "让小律分析目标差距"
        default: return "交给助理继续"
        }
    }

    private func askAssistant() {
        let prompt: String
        switch section.kind {
        case "intel":
            prompt = "请核实以下资讯的来源、发布时间和现行有效性，并补全可点击来源：\n\(section.body)"
        case "content":
            prompt = "请继续推进今日内容，当前进度：\n\(section.body)\n先给出下一步动作，等我确认。"
        case "goal":
            prompt = "请分析本月目标进度与差距，给出可执行的补足计划：\n\(section.body)"
        default:
            prompt = "请继续处理：\n\(section.body)"
        }
        state.send(prompt)
        state.tab = .chat
        dismiss()
    }
}
