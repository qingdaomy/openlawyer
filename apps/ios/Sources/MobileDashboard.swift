import SwiftUI
import OpenLawyerCore

struct MobileDashboard: View {
    @EnvironmentObject var state: MobileState
    @State private var selectedApproval: Approval?
    @State private var selectedDay = Date()
    @State private var showTimeline = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        MStat(value: "\(state.pending.count)", label: "待你审批",
                              symbol: "checkmark.shield", tint: MTheme.amber)
                        MStat(value: "\(state.contacts.count)", label: "客户",
                              symbol: "person.2", tint: MTheme.green)
                    }
                    HStack(spacing: 10) {
                        MStat(value: "\(state.assistants.count)", label: "助理",
                              symbol: "person.3", tint: MTheme.accent)
                        MStat(value: "\(state.settings.dailyIntelLimit)", label: "资讯上限",
                              symbol: "antenna.radiowaves.left.and.right", tint: MTheme.red)
                    }

                    calendarCard

                    if let brief = state.brief {
                        ForEach(brief.sections) { section in
                            MSectionCard(section: section)
                                .contentShape(Rectangle())
                        }
                    }

                    approvalSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 96)
            }
            .background(MTheme.bg)
            .refreshable { await refresh() }
            .navigationTitle("工作台")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(item: $selectedApproval) { approval in
                ApprovalDetailSheet(approval: approval)
                    .environmentObject(state)
            }
            .sheet(isPresented: $showTimeline) {
                WorkTimelineView(events: state.events)
            }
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

    private var calendarCard: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let days = (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let dayEvents = state.events
            .filter { calendar.isDate($0.start, inSameDayAs: selectedDay) }
            .sorted { $0.start < $1.start }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("工作安排")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Spacer()
                Button("时间轴") { showTimeline = true }
                    .font(.system(size: 11))
                    .foregroundStyle(MTheme.accent)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(days, id: \.self) { day in
                        let selected = calendar.isDate(day, inSameDayAs: selectedDay)
                        Button { selectedDay = day } label: {
                            VStack(spacing: 3) {
                                Text(day.formatted(.dateTime.weekday(.narrow)))
                                    .font(.mono(9))
                                Text(day.formatted(.dateTime.day()))
                                    .font(.system(size: 15, weight: .semibold))
                            }
                            .frame(width: 38, height: 48)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(selected ? MTheme.accent : MTheme.panelAlt)
                            )
                            .foregroundStyle(selected ? Color(hex: 0x0B0D12) : MTheme.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            if dayEvents.isEmpty {
                Text("这一天没有安排")
                    .font(.system(size: 11))
                    .foregroundStyle(MTheme.muted)
                    .padding(.vertical, 6)
            } else {
                ForEach(Array(dayEvents.prefix(3))) { event in
                    HStack(spacing: 8) {
                        Text(event.start.formatted(date: .omitted, time: .shortened))
                            .font(.mono(9))
                            .foregroundStyle(MTheme.muted)
                            .frame(width: 42, alignment: .leading)
                        Circle()
                            .fill(eventTint(event.kind))
                            .frame(width: 5, height: 5)
                        Text(event.title)
                            .font(.system(size: 11.5))
                            .foregroundStyle(MTheme.text)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                }
                if dayEvents.count > 3 {
                    Text("还有 \(dayEvents.count - 3) 项 · 点时间轴查看全部")
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.muted)
                }
            }
        }
        .mCard(padding: 12)
    }

    private var approvalSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("待你审批")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Text("\(state.pending.count)")
                    .font(.mono(10))
                    .foregroundStyle(MTheme.amber)
                Spacer()
            }
            .padding(.top, 4)

            if state.pending.isEmpty {
                Text("没有待审批事项")
                    .font(.system(size: 12))
                    .foregroundStyle(MTheme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
                    .mCard(padding: 12)
            } else {
                ForEach(state.pending) { approval in
                    Button {
                        selectedApproval = approval
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: kindSymbol(approval.kind))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(MTheme.amber)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(MTheme.amber.opacity(0.12)))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(approval.title)
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(MTheme.text)
                                    .multilineTextAlignment(.leading)
                                Text(approval.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(MTheme.secondary)
                                    .lineSpacing(3)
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
            }
        }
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
