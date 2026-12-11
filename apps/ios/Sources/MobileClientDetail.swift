import SwiftUI
import OpenLawyerCore

struct MobileClientDetail: View {
    let contact: Contact
    @EnvironmentObject var state: MobileState
    @State private var activities: [ClientActivity] = []
    @State private var loading = false

    var body: some View {
        List {
            Section("客户") {
                infoRow("姓名", contact.name)
                infoRow("公司", contact.displayCompany)
                infoRow("类型", contact.type)
                infoRow("电话", contact.phone.isEmpty ? "未填写" : contact.phone)
                infoRow("微信", contact.wechat.isEmpty ? "未填写" : contact.wechat)
                infoRow("邮箱", contact.email.isEmpty ? "未填写 · 合同可下载 PDF" : contact.email)
                if !contact.tags.isEmpty {
                    infoRow("标签", contact.tags)
                }
                if !contact.note.isEmpty {
                    Text(contact.note)
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.secondary)
                }
            }
            .listRowBackground(MTheme.panel)

            Section("快捷指令") {
                Button {
                    send("给客户\(contact.name)生成一份法律服务方案，先了解需求并给出服务目标、服务内容、交付物、响应机制、报价和下一步。")
                } label: {
                    Label("生成客户方案", systemImage: "doc.text.magnifyingglass")
                }
                Button {
                    send("帮我跟进客户\(contact.name)：梳理最近沟通、待办事项和下一步回访建议。")
                } label: {
                    Label("跟进与回访", systemImage: "phone.arrow.up.right")
                }
            }
            .listRowBackground(MTheme.panel)

            Section("服务日志") {
                if loading && activities.isEmpty {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("同步中…")
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.muted)
                    }
                } else if activities.isEmpty {
                    Text("还没有服务记录")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.muted)
                } else {
                    ForEach(activities) { activity in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: symbol(activity.kind))
                                .font(.system(size: 12))
                                .foregroundStyle(MTheme.accent)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(MTheme.accent.opacity(0.12)))
                            VStack(alignment: .leading, spacing: 3) {
                                Text(activity.title)
                                    .font(.system(size: 12, weight: .medium))
                                    .foregroundStyle(MTheme.text)
                                if !activity.detail.isEmpty {
                                    Text(activity.detail)
                                        .font(.system(size: 10))
                                        .foregroundStyle(MTheme.secondary)
                                }
                                Text(activity.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.mono(8))
                                    .foregroundStyle(MTheme.muted)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .listRowBackground(MTheme.panel)
        }
        .scrollContentBackground(.hidden)
        .background(MTheme.bg)
        .navigationTitle(contact.name)
        .toolbar(.hidden, for: .tabBar)
        .navigationBarTitleDisplayMode(.inline)
        .refreshable { await load() }
        .task { await load() }
    }

    private func infoRow(_ label: String, _ value: String) -> some View {
        HStack {
            Text(label)
                .font(.system(size: 11))
                .foregroundStyle(MTheme.muted)
            Spacer()
            Text(value)
                .font(.system(size: 11))
                .foregroundStyle(MTheme.text)
                .multilineTextAlignment(.trailing)
        }
    }

    private func symbol(_ kind: String) -> String {
        switch kind {
        case "email": return "envelope"
        case "call": return "phone"
        case "meeting": return "person.2"
        case "document": return "doc.text"
        case "delivery": return "shippingbox"
        case "consult": return "bubble.left"
        case "court": return "building.columns"
        default: return "note.text"
        }
    }

    private func send(_ text: String) {
        state.send(text, contactId: contact.id)
        state.tab = .chat
    }

    private func load() async {
        guard let client = state.hubClient else { return }
        await MainActor.run { loading = true }
        do {
            let items = try await client.activities(contactId: contact.id)
            await MainActor.run {
                activities = items
                loading = false
            }
        } catch {
            await MainActor.run { loading = false }
        }
    }
}
