import SwiftUI
import OpenLawyerCore

struct DashboardView: View {
    @EnvironmentObject var app: AppState
    @State private var showCalendar = false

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
                    StatCard(value: "\(app.pendingApprovals.count)", label: "待你审批",
                             symbol: "checkmark.shield", tint: Theme.amber)
                    StatCard(value: "\(app.contacts.count)", label: "客户",
                             symbol: "person.2", tint: Theme.green)
                    StatCard(value: "\(app.documents.count)", label: "知识文档",
                             symbol: "doc.text", tint: Theme.purple)
                    StatCard(value: "\(app.recipes.count)", label: "交付配方",
                             symbol: "square.stack.3d.up", tint: Theme.accent)
                }

                if let brief = app.brief {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 280), spacing: 12, alignment: .top)],
                        alignment: .leading,
                        spacing: 12
                    ) {
                        ForEach(brief.sections) { section in
                            SectionCard(section: section)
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
    }

    private var approvalPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("待你审批")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("\(app.pendingApprovals.count)")
                    .font(.mono(10))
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
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Button("去知识库") { app.section = .knowledge }
                    .font(.system(size: 11))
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
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Theme.text)
                            Text("\(run.model) · \(run.createdAt.formatted(date: .omitted, time: .shortened))")
                                .font(.mono(9))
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
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Theme.text)
                Text(approval.detail)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(3)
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
