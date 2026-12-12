import SwiftUI
import OpenLawyerCore

struct SidebarView: View {
    @EnvironmentObject var app: AppState

    private let primarySections: [AppSection] = [.dashboard, .chat, .clients, .knowledge, .content, .deliverables]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            brand

            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    sectionLabel("工作")
                    ForEach(primarySections) { item in
                        navRow(item)
                    }

                    sectionLabel("团队")
                        .padding(.top, 14)

                    ForEach(app.assistants) { assistant in
                        assistantRow(assistant)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }

            Spacer(minLength: 0)
            footer
        }
        .background(Theme.sidebar)
    }

    private var brand: some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Theme.accent.opacity(0.16))
                .overlay(
                    Image(systemName: "scale.3d")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                )
                .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1) {
                Text("OpenLawyer")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text("本地优先 · 助理团队")
                    .font(.mono(9))
                    .foregroundStyle(Theme.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 18)
        .padding(.bottom, 16)
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.mono(9))
            .foregroundStyle(Theme.muted)
            .padding(.horizontal, 9)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    private func navRow(_ item: AppSection) -> some View {
        Button {
            if item == .chat {
                app.openChat(threadId: "group")
            } else {
                app.section = item
            }
        } label: {
            HStack(spacing: 9) {
                Image(systemName: item.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 16)
                Text(item.title)
                    .font(.system(size: 12.5, weight: app.section == item ? .semibold : .regular))
                Spacer(minLength: 4)
                if item == .dashboard, !app.pendingApprovals.isEmpty {
                    Text("\(app.pendingApprovals.count)")
                        .font(.mono(9))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(Theme.amber.opacity(0.18)))
                        .foregroundStyle(Theme.amber)
                }
                if item == .clients {
                    Text("\(app.contacts.count)")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }
                if item == .chat, app.unreadThreads.contains("group") {
                    Circle()
                        .fill(Theme.red)
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(app.section == item ? Theme.panelAlt : Color.clear)
            )
            .foregroundStyle(app.section == item ? Theme.text : Theme.secondary)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func assistantRow(_ assistant: Assistant) -> some View {
        Button {
            app.selectedAssistantID = assistant.id
            app.openChat(threadId: assistant.id)
        } label: {
            HStack(spacing: 9) {
                AssistantAvatar(assistant: assistant, size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(assistant.name)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Theme.text)
                    Text(assistant.roleKey == "chief" ? "总控" : assistant.tagline)
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if app.unreadThreads.contains(assistant.id) {
                    Circle()
                        .fill(Theme.red)
                        .frame(width: 6, height: 6)
                }
                Circle()
                    .fill(assistant.enabled ? Theme.green : Theme.muted)
                    .frame(width: 5, height: 5)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider().overlay(Theme.border)
            Button {
                app.section = .settings
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 12))
                    Text("设置")
                        .font(.system(size: 12))
                    Spacer()
                    Text("v0.1")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .foregroundStyle(Theme.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
