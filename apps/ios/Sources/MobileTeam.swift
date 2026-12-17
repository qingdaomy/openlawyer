import SwiftUI
import OpenLawyerCore

struct MobileTeam: View {
    @EnvironmentObject var state: MobileState
    @State private var showManage = false
    @State private var showScanner = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !state.hubConnected {
                        connectBanner
                    }

                    if let chief = state.assistants.first(where: { $0.roleKey == "chief" }) {
                        NavigationLink {
                            MobileChat(assistant: chief, isGroup: true)
                        } label: {
                            groupCard
                        }
                        .buttonStyle(.plain)
                    }

                    if !state.teamConfigured {
                        setupCard
                    }

                    ForEach(state.assistants) { assistant in
                        NavigationLink {
                            MobileChat(assistant: assistant)
                                .environmentObject(state)
                        } label: {
                            assistantCard(assistant)
                        }
                        .buttonStyle(.plain)
                    }

                    settingsEntry
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 96)
            }
            .background(MTheme.bg)
            .navigationTitle("对话")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $state.openDocumentChat) {
                if let document = state.assistants.first(where: { $0.roleKey == "document" }) {
                    MobileChat(assistant: document)
                        .environmentObject(state)
                }
            }
            .sheet(isPresented: $showManage) {
                TeamManageSheet(assistants: state.assistants) { updated in
                    state.saveTeam(updated)
                }
                .environmentObject(state)
            }
            .sheet(isPresented: $showScanner) {
                QRScannerSheet { code in
                    state.pair(with: code)
                }
            }
        }
    }

    private var connectBanner: some View {
        Button {
            showScanner = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "qrcode.viewfinder")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(MTheme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("未连接 Mac")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MTheme.text)
                }
                Spacer()
                if state.hubStatus == "连接中…" {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(MTheme.muted)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(MTheme.accent.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(MTheme.accent.opacity(0.24), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var groupCard: some View {
        HStack(spacing: 10) {
            Image(systemName: "bubble.left.and.bubble.right.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(MTheme.accent)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10).fill(MTheme.accent.opacity(0.14)))

            VStack(alignment: .leading, spacing: 2) {
                Text("群聊 · 总控")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MTheme.text)
                Text("所有助理都在，总控统一跟进")
                    .font(.system(size: 10))
                    .foregroundStyle(MTheme.muted)
            }
            Spacer()
            if state.unreadThreads.contains("group") {
                Circle().fill(MTheme.red).frame(width: 7, height: 7)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(MTheme.muted)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(MTheme.panel))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(MTheme.accent.opacity(0.22), lineWidth: 1))
    }

    private var setupCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(MTheme.accent)
                Text("助理团队还未设置")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(MTheme.text)
            }

            Text("先为每位助理选择工作方式：协助（出草稿等你确认）或自动（按你设定的节奏执行）。设置一次即可，之后不用每次再选。")
                .font(.system(size: 11))
                .foregroundStyle(MTheme.secondary)
                .lineSpacing(4)

            Button("开始设置") { showManage = true }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(MTheme.onAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 9).fill(MTheme.accent))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MTheme.accent.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(MTheme.accent.opacity(0.25), lineWidth: 1)
        )
    }

    private func assistantCard(_ assistant: Assistant) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                MAvatar(assistant: assistant, size: 36)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(assistant.name)
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                        if state.unreadThreads.contains(assistant.id) {
                            Circle().fill(MTheme.red).frame(width: 7, height: 7)
                        }
                        Text("AI")
                            .font(.mono(8))
                            .foregroundStyle(MTheme.muted)
                    }
                    Text(roleLabel(assistant.roleKey))
                        .font(.mono(9))
                        .foregroundStyle(MTheme.muted)
                }

                Spacer(minLength: 4)

                modeChip(assistant.trustLevel)

                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(MTheme.muted)
                    .padding(.top, 3)
            }

            HStack(alignment: .top, spacing: 8) {
                Circle()
                    .fill(assistant.enabled ? MTheme.green : MTheme.muted)
                    .frame(width: 5, height: 5)
                    .padding(.top, 5)

                VStack(alignment: .leading, spacing: 2) {
                    Text("正在做")
                        .font(.mono(8))
                        .foregroundStyle(MTheme.muted)
                    Text(assistant.currentTask.isEmpty ? "待命中" : assistant.currentTask)
                        .font(.system(size: 11.5))
                        .foregroundStyle(MTheme.text)
                        .lineLimit(2)
                }

                Spacer(minLength: 4)
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 9))
                    .foregroundStyle(MTheme.muted)
                    .padding(.top, 3)

                Text("接下来：\(assistant.nextTask.isEmpty ? "等待你的指令" : assistant.nextTask)")
                    .font(.system(size: 11))
                    .foregroundStyle(MTheme.secondary)
                    .lineLimit(2)
            }

            if assistant.trustLevel == .auto {
                HStack(spacing: 5) {
                    Image(systemName: "clock")
                        .font(.system(size: 9))
                    Text(assistant.autoWindowLabel)
                        .font(.mono(9))
                }
                .foregroundStyle(MTheme.green)
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(MTheme.panel)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(MTheme.border, lineWidth: 1)
        )
    }

    private func modeChip(_ level: TrustLevel) -> some View {
        Text(level.label)
            .font(.mono(9))
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(
                Capsule().fill((level == .assist ? MTheme.accent : MTheme.green).opacity(0.14))
            )
            .foregroundStyle(level == .assist ? MTheme.accent : MTheme.green)
    }

    private var settingsEntry: some View {
        Button {
            showManage = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "gearshape")
                    .font(.system(size: 11))
                Text("助理设置")
                    .font(.system(size: 11))
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(MTheme.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(MTheme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(MTheme.border, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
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
        NavigationStack {
            List {
                Section {
                    Text("设置一次即可。选择「自动」后设定节奏；「协助」只出草稿，等你确认。")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.secondary)
                }
                .listRowBackground(MTheme.panel)

                ForEach($draft) { $assistant in
                    Section {
                        HStack(spacing: 10) {
                            MAvatar(assistant: assistant, size: 28)
                            TextField("名称", text: $assistant.name)
                                .font(.system(size: 13))
                        }

                        Picker("模式", selection: $assistant.trustLevel) {
                            ForEach(TrustLevel.allCases, id: \.self) { level in
                                Text(level.label).tag(level)
                            }
                        }
                        .pickerStyle(.segmented)

                        if assistant.trustLevel == .auto {
                            Picker("适用日期", selection: $assistant.autoDays) {
                                ForEach(days, id: \.self) { Text($0).tag($0) }
                            }

                            HStack {
                                Picker("开始", selection: $assistant.autoStart) {
                                    ForEach(times, id: \.self) { Text($0).tag($0) }
                                }
                                .pickerStyle(.menu)

                                Picker("结束", selection: $assistant.autoEnd) {
                                    ForEach(times, id: \.self) { Text($0).tag($0) }
                                }
                                .pickerStyle(.menu)
                            }

                            Picker("执行节奏", selection: $assistant.autoCadence) {
                                ForEach(cadences, id: \.self) { Text($0).tag($0) }
                            }
                        }
                    } header: {
                        Text(roleLabel(assistant.roleKey))
                    } footer: {
                        if assistant.trustLevel == .auto {
                            Text("自动只覆盖读资讯、拉评论、生成草稿；发送、发布、交付仍需你确认。")
                                .font(.system(size: 10))
                        }
                    }
                    .listRowBackground(MTheme.panel)
                }
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("统一管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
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
