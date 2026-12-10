import SwiftUI
import OpenLawyerCore

struct ContentHubViewContent: View {
    @EnvironmentObject var app: AppState

    private let steps: [(time: String, title: String, state: String, tint: Color)] = [
        ("07:30", "抓取热点与法规动态", "已完成", Theme.green),
        ("08:00", "选题确认", "待你确认", Theme.amber),
        ("10:00", "文案与分镜", "等待中", Theme.muted),
        ("12:00", "成片审片", "等待中", Theme.muted),
        ("12:30", "定时发布", "等待中", Theme.muted)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "内容",
                    subtitle: "选题 · 文案 · 成片 · 发布 · 评论 · 全部经过你的确认"
                )

                HStack(alignment: .top, spacing: 12) {
                    pipelineCard
                    accountCard
                }

                draftSection
            }
            .padding(24)
        }
    }

    private var pipelineCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今日流水线")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                Text("7 月 12 日")
                    .font(.mono(9))
                    .foregroundStyle(Theme.muted)
            }

            ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                HStack(spacing: 10) {
                    Text(step.time)
                        .font(.mono(10))
                        .foregroundStyle(Theme.muted)
                        .frame(width: 38, alignment: .leading)

                    Circle()
                        .fill(step.tint)
                        .frame(width: 6, height: 6)

                    Text(step.title)
                        .font(.system(size: 12))
                        .foregroundStyle(Theme.text)

                    Spacer()

                    Text(step.state)
                        .font(.mono(9))
                        .foregroundStyle(step.tint)
                }
                .padding(.vertical, 3)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel()
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("发布账号")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Spacer()
                HStack(spacing: 4) {
                    Circle().fill(Theme.green).frame(width: 5, height: 5)
                    Text("已连接")
                        .font(.mono(9))
                        .foregroundStyle(Theme.green)
                }
            }

            VStack(alignment: .leading, spacing: 7) {
                accountRow("平台", "抖音")
                accountRow("今日剩余", "3 条")
                accountRow("会话有效期", "43 天")
                accountRow("后端", "自动选择")
            }

            Text("发布前会先给你预览。账号受限时会自动暂停并提醒，不会静默重试。")
                .font(.system(size: 10))
                .foregroundStyle(Theme.muted)
                .lineSpacing(3)
        }
        .frame(width: 250, alignment: .leading)
        .panel()
    }

    private func accountRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
            Spacer()
            Text(value)
                .font(.mono(10))
                .foregroundStyle(Theme.text)
        }
    }

    private var draftSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("今日选题")
                    .font(.system(size: 13, weight: .semibold))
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
            }

            if app.contentDraft.isEmpty {
                EmptyHint(
                    symbol: "sparkles",
                    title: "还没有选题",
                    detail: "内容助理会结合你的执业方向、客户行业与今日热点给出候选，并说明推荐理由"
                )
            } else {
                Text(app.contentDraft)
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.text)
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .panel()
            }
        }
    }
}
