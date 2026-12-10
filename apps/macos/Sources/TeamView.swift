import SwiftUI
import OpenLawyerCore

struct TeamView: View {
    @EnvironmentObject var app: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                PageHeader(
                    title: "你的助理团队",
                    subtitle: "六个助理，一套引擎 · 可改名，但能力与权限不随之改变"
                )

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 268), spacing: 14, alignment: .top)],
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
    @State private var showRename = false
    @State private var draftName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                    Text(roleLabel)
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }

                Spacer(minLength: 0)

                Toggle("", isOn: Binding(
                    get: { assistant.enabled },
                    set: { _ in app.toggle(assistant) }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
            }

            Text(assistant.tagline)
                .font(.system(size: 11.5))
                .foregroundStyle(Theme.secondary)
                .lineSpacing(3)
                .frame(maxWidth: .infinity, alignment: .leading)

            Divider().overlay(Theme.border)

            HStack(spacing: 8) {
                Picker("", selection: Binding(
                    get: { assistant.trustLevel },
                    set: { app.setTrust(assistant, $0) }
                )) {
                    ForEach(TrustLevel.allCases, id: \.self) { level in
                        Text(level.label).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 118)

                Spacer()

                Button("重命名") {
                    draftName = assistant.name
                    showRename = true
                }
                .buttonStyle(GhostButtonStyle())

                Button {
                    app.selectedAssistantID = assistant.id
                    app.section = .chat
                } label: {
                    Image(systemName: "bubble.left")
                        .font(.system(size: 11, weight: .medium))
                }
                .buttonStyle(GhostButtonStyle())
                .help("与 \(assistant.name) 对话")
            }
        }
        .panel(padding: 14)
        .cardHover()
        .sheet(isPresented: $showRename) {
            RenameAssistantSheet(assistant: assistant, draft: $draftName)
        }
    }

    private var roleLabel: String {
        switch assistant.roleKey {
        case "chief": return "总控 · Chief of Staff"
        case "content": return "内容 · Content"
        case "client": return "客户 · CRM"
        case "document": return "文书 · Documents"
        case "schedule": return "日程 · Scheduling"
        case "intel": return "资讯 · Intelligence"
        default: return assistant.roleKey
        }
    }
}

struct RenameAssistantSheet: View {
    let assistant: Assistant
    @Binding var draft: String
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("重命名助理")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)

            Text("只改变称呼，不改变能力与权限。通知里仍会保留 AI 标识。")
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)

            LabeledInput(label: "名称", text: $draft, placeholder: assistant.name)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("保存") {
                    app.rename(assistant, to: draft)
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 380)
        .background(Theme.bg)
    }
}
