import SwiftUI
import OpenLawyerCore

struct TeamView: View {
    @EnvironmentObject var app: AppState
    @State private var showManage = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(
                    title: "你的助理团队",
                    subtitle: "设置一次 · 之后只看它们在做什么、接下来做什么"
                ) {
                    Button {
                        showManage = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .buttonStyle(GhostButtonStyle())
                    .help("统一管理助理")
                }

                if !app.teamConfigured {
                    setupCard
                }

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 288), spacing: 14, alignment: .top)],
                    alignment: .leading,
                    spacing: 14
                ) {
                    ForEach(app.assistants) { assistant in
                        AssistantCard(assistant: assistant)
                    }
                }

                boundaryNote
            }
            .padding(24)
        }
        .sheet(isPresented: $showManage) {
            TeamManageSheet(assistants: app.assistants) { updated in
                app.saveTeam(updated)
            }
        }
    }

    private var setupCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.accent)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.accent.opacity(0.12)))

            VStack(alignment: .leading, spacing: 6) {
                Text("助理团队还未设置")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("先为每位助理选择工作方式：协助（出草稿等你确认）或自动（按你设定的节奏执行）。设置一次即可，之后不用每次再选。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
            }

            Spacer()

            Button("开始设置") { showManage = true }
                .buttonStyle(PrimaryButtonStyle())
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.accent.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.accent.opacity(0.24), lineWidth: 1)
        )
    }

    private var boundaryNote: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.shield")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(Theme.amber)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Theme.amber.opacity(0.12)))

            VStack(alignment: .leading, spacing: 5) {
                Text("责任边界")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("助理负责事务性工作。出庭、签字盖章、最终法律意见、利益冲突判断，永远由律师本人完成。所有发送、发布、交付动作默认需要你确认。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .lineSpacing(4)
            }
            Spacer()
        }
        .panel(padding: 14)
    }
}

struct AssistantCard: View {
    let assistant: Assistant
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .top, spacing: 10) {
                AssistantAvatar(assistant: assistant, size: 38)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(assistant.name)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Text("AI")
                            .font(.mono(8))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 3).fill(Theme.panelAlt))
                            .foregroundStyle(Theme.muted)
                    }
                    Text(roleLabel(assistant.roleKey))
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }

                Spacer(minLength: 0)

                modeChip(assistant.trustLevel)

                Button {
                    app.openChat(threadId: "group")
                } label: {
                    Image(systemName: "bubble.left")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(GhostButtonStyle())
                .help("与 \(assistant.name) 对话")
            }

            HStack(alignment: .top, spacing: 7) {
                Circle()
                    .fill(assistant.enabled ? Theme.green : Theme.muted)
                    .frame(width: 5, height: 5)
                    .padding(.top, 5)
                VStack(alignment: .leading, spacing: 2) {
                    Text("正在做")
                        .font(.mono(8))
                        .foregroundStyle(Theme.muted)
                    Text(assistant.currentTask.isEmpty ? "待命中" : assistant.currentTask)
                        .font(.system(size: 11.5))
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
            }

            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.muted)
                    .padding(.top, 3)
                Text("接下来：\(assistant.nextTask.isEmpty ? "等待你的指令" : assistant.nextTask)")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
                    .lineLimit(2)
                Spacer(minLength: 0)
            }

            if assistant.trustLevel == .auto {
                HStack(spacing: 5) {
                    Image(systemName: "clock")
                        .font(.system(size: 9))
                    Text(assistant.autoWindowLabel)
                        .font(.mono(9))
                }
                .foregroundStyle(Theme.green)
            }
        }
        .panel(padding: 14)
        .cardHover()
        .contentShape(Rectangle())
        .onTapGesture {
            app.selectedAssistantID = assistant.id
        }
    }

    private func modeChip(_ level: TrustLevel) -> some View {
        Text(level.label)
            .font(.mono(9))
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(
                Capsule().fill((level == .assist ? Theme.accent : Theme.green).opacity(0.14))
            )
            .foregroundStyle(level == .assist ? Theme.accent : Theme.green)
    }
}

struct TeamManageSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: [Assistant]
    private let onSave: ([Assistant]) -> Void

    private let days = ["工作日", "每天", "仅周末"]
    private let cadences = ["每小时", "每 2 小时", "每天一次", "手动"]
    private let times = stride(from: 6, through: 23, by: 1).map { String(format: "%02d:00", $0) }

    init(assistants: [Assistant], onSave: @escaping ([Assistant]) -> Void) {
        _draft = State(initialValue: assistants)
        self.onSave = onSave
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("统一管理助理")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("设置一次即可。选择「自动」后设定节奏；「协助」只出草稿，等你确认。")
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.secondary)
            }

            ScrollView {
                VStack(spacing: 10) {
                    ForEach($draft) { $assistant in
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 10) {
                                AssistantAvatar(assistant: assistant, size: 30)
                                TextField("名称", text: $assistant.name)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Spacer()
                                Picker("", selection: $assistant.trustLevel) {
                                    ForEach(TrustLevel.allCases, id: \.self) { level in
                                        Text(level.label).tag(level)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .labelsHidden()
                                .frame(width: 130)
                            }

                            if assistant.trustLevel == .auto {
                                HStack(spacing: 10) {
                                    Picker("日期", selection: $assistant.autoDays) {
                                        ForEach(days, id: \.self) { Text($0).tag($0) }
                                    }
                                    .frame(width: 110)

                                    Picker("开始", selection: $assistant.autoStart) {
                                        ForEach(times, id: \.self) { Text($0).tag($0) }
                                    }
                                    .frame(width: 96)

                                    Picker("结束", selection: $assistant.autoEnd) {
                                        ForEach(times, id: \.self) { Text($0).tag($0) }
                                    }
                                    .frame(width: 96)

                                    Picker("节奏", selection: $assistant.autoCadence) {
                                        ForEach(cadences, id: \.self) { Text($0).tag($0) }
                                    }
                                    .frame(width: 130)

                                    Spacer()
                                }
                                .font(.system(size: 11))

                                Text("自动只覆盖读资讯、拉评论、生成草稿；发送、发布、交付仍需你确认。")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Theme.muted)
                            }
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Theme.panelAlt.opacity(0.5))
                        )
                    }
                }
            }
            .frame(maxHeight: 420)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("保存") {
                    onSave(draft)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 660, height: 620)
        .background(Theme.bg)
    }
}

private func roleLabel(_ roleKey: String) -> String {
    switch roleKey {
    case "chief": return "总控 · Chief of Staff"
    case "content": return "内容 · Content"
    case "client": return "客户 · CRM"
    case "document": return "文书 · Documents"
    case "schedule": return "日程 · Scheduling"
    case "intel": return "资讯 · Intelligence"
    default: return roleKey
    }
}
