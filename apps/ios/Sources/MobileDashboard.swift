import SwiftUI
import OpenLawyerCore

struct MobileDashboard: View {
    @EnvironmentObject var state: MobileState

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header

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

                    if let brief = state.brief {
                        ForEach(brief.sections) { section in
                            MSectionCard(section: section)
                        }
                    }

                    approvalSection
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 96)
            }
            .background(MTheme.bg)
            .navigationTitle("工作台")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        state.brief = BriefBuilder.build(store: state.store, settings: state.settings)
                        state.toast = "简报已刷新"
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(BriefBuilder.displayDate())
                .font(.mono(10))
                .foregroundStyle(MTheme.muted)
            Text("早上好，\(state.settings.lawyerName)")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(MTheme.text)
            Text("今天有 \(state.pending.count) 件事等你确认")
                .font(.system(size: 12))
                .foregroundStyle(MTheme.secondary)
        }
        .padding(.bottom, 2)
    }

    private var approvalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("待你审批")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Text("\(state.pending.count)")
                    .font(.mono(10))
                    .foregroundStyle(MTheme.amber)
                Spacer()
            }

            if state.pending.isEmpty {
                Text("没有待审批事项")
                    .font(.system(size: 12))
                    .foregroundStyle(MTheme.muted)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 18)
            } else {
                ForEach(state.pending) { approval in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(approval.title)
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(MTheme.text)
                        Text(approval.detail)
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.secondary)
                            .lineSpacing(3)
                        HStack(spacing: 8) {
                            Spacer()
                            Button("驳回") { state.decide(approval, status: "rejected") }
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(MTheme.red)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(MTheme.red.opacity(0.14)))
                            Button("批准") { state.decide(approval, status: "approved") }
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(hex: 0x0B0D12))
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(MTheme.accent))
                        }
                    }
                    .mCard(padding: 12)
                }
            }
        }
        .mCard(padding: 12)
    }
}
