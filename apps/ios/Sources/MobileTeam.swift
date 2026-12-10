import SwiftUI
import OpenLawyerCore

struct MobileTeam: View {
    @EnvironmentObject var state: MobileState
    @State private var renaming: Assistant?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("六个助理，一套引擎。可改名，但能力与权限不变。")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(3)

                    ForEach(state.assistants) { assistant in
                        card(assistant)
                    }

                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.shield")
                            .font(.system(size: 12))
                            .foregroundStyle(MTheme.amber)
                        Text("出庭、签字、最终法律意见、利益冲突判断，永远由你本人完成。")
                            .font(.system(size: 10))
                            .foregroundStyle(MTheme.muted)
                            .lineSpacing(3)
                    }
                    .mCard(padding: 12)
                }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 96)
            }
            .background(MTheme.bg)
            .navigationTitle("团队")
            .navigationBarTitleDisplayMode(.inline)
        }
        .sheet(item: $renaming) { assistant in
            MobileRenameSheet(assistant: assistant)
                .environmentObject(state)
        }
    }

    private func card(_ assistant: Assistant) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                MAvatar(assistant: assistant, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(assistant.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                        Text("AI")
                            .font(.mono(8))
                            .foregroundStyle(MTheme.muted)
                    }
                    Text(assistant.tagline)
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.muted)
                }
                Spacer()
                Button {
                    renaming = assistant
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.secondary)
                }
            }

            HStack {
                Picker("", selection: Binding(
                    get: { assistant.trustLevel },
                    set: { state.setTrust(assistant, $0) }
                )) {
                    ForEach(TrustLevel.allCases, id: \.self) { level in
                        Text(level.label).tag(level)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Button {
                    state.selectedAssistantID = assistant.id
                    state.tab = .chat
                } label: {
                    Image(systemName: "bubble.left")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.accent)
                        .padding(8)
                        .background(Circle().fill(MTheme.accentSoft))
                }
            }
        }
        .mCard(padding: 12)
    }
}

struct MobileRenameSheet: View {
    let assistant: Assistant
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("名称") {
                    TextField(assistant.name, text: $name)
                }
                Section {
                    Text("只改变称呼，不改变能力与权限。通知中仍保留 AI 标识。")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("重命名助理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        state.rename(assistant, to: name)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { name = assistant.name }
        }
    }
}
