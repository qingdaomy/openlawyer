import SwiftUI
import OpenLawyerCore

struct MobileDashboard: View {
    @EnvironmentObject var state: MobileState
    @State private var selectedApproval: Approval?

    private var nextEvent: WorkEvent? {
        let now = Date()
        return state.events
            .filter { $0.end >= now }
            .sorted { $0.start < $1.start }
            .first
    }

    private var leadCount: Int {
        state.contacts.filter {
            $0.tags.contains("线索") || $0.source.contains("抖音") || $0.note.contains("线索")
        }.count
    }

    private var briefSections: [BriefSection] {
        let entryKinds: Set<String> = ["schedule", "approval", "lead"]
        let entryTitles: Set<String> = ["今日日程", "待你审批", "客户与线索"]
        return state.brief?.sections.filter {
            !entryKinds.contains($0.kind) && !entryTitles.contains($0.title)
        } ?? []
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("今天先处理这三件事")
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
                                title: "日程",
                                detail: nextEvent.map {
                                    "\($0.start.formatted(date: .omitted, time: .shortened)) · \($0.title)"
                                } ?? "今天没有安排，点开查看完整日历",
                                badge: "\(state.events.filter { Calendar.current.isDateInToday($0.start) }.count) 项"
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink {
                            MobileApprovalsList()
                                .environmentObject(state)
                        } label: {
                            DashboardEntryCard(
                                symbol: "checkmark.shield",
                                tint: MTheme.amber,
                                title: "待审批",
                                detail: state.pending.first?.title ?? "没有待审批事项",
                                badge: "\(state.pending.count) 条"
                            )
                        }
                        .buttonStyle(.plain)

                        Button {
                            state.tab = .clients
                        } label: {
                            DashboardEntryCard(
                                symbol: "person.2",
                                tint: MTheme.green,
                                title: "客户与线索",
                                detail: "\(state.contacts.count) 位客户 · \(leadCount) 条线索",
                                badge: "查看"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    if !briefSections.isEmpty {
                        Text("资讯与进展")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                            .padding(.top, 2)

                        ForEach(briefSections) { section in
                            MSectionCard(section: section)
                                .contentShape(Rectangle())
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
        }
    }

    private func refresh() async {
        if state.hubConnected {
            await state.refreshFromHub()
        } else {
            state.brief = BriefBuilder.build(store: state.store, settings: state.settings)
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
                        Text(approval.createdAt.formatted(date: .abbreviated, time: .shortened))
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
                        Text("当前为本地模式，决定只写入本机")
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
