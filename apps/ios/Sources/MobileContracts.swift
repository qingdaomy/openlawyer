import SwiftUI
import UIKit
import OpenLawyerCore

struct MobileContracts: View {
    @EnvironmentObject var state: MobileState
    @State private var query = ""
    @State private var active: HubContractTemplate?

    private var filtered: [HubContractTemplate] {
        guard !query.isEmpty else { return state.contractTemplates }
        return state.contractTemplates.filter {
            $0.name.localizedCaseInsensitiveContains(query)
                || $0.category.localizedCaseInsensitiveContains(query)
                || $0.summary.localizedCaseInsensitiveContains(query)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if !state.hubConnected {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("未连接 Mac Hub")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MTheme.text)
                            Text("合同配方和远程生成需要 Mac 在线。请到设置重新连接。")
                                .font(.system(size: 10.5))
                                .foregroundStyle(MTheme.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .mCard()
                    }

                    ForEach(filtered) { template in
                        Button { active = template } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(template.name)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(MTheme.text)
                                    Spacer()
                                    MChip(text: template.category, tint: MTheme.purple)
                                }
                                Text(template.summary)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(MTheme.secondary)
                                    .lineLimit(2)
                                HStack(spacing: 10) {
                                    Label("\(template.sections.count) 条", systemImage: "list.number")
                                    Label("\(template.fields.count) 项", systemImage: "square.and.pencil")
                                    Spacer()
                                    Text(template.source)
                                        .lineLimit(1)
                                }
                                .font(.mono(8))
                                .foregroundStyle(MTheme.muted)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .mCard()
                        }
                        .buttonStyle(.plain)
                    }

                    if filtered.isEmpty && state.hubConnected {
                        Text("Mac 上还没有合同配方，可在知识库批量导入合同。")
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.muted)
                            .frame(maxWidth: .infinity, minHeight: 160)
                    }
                }
                .padding(14)
            }
            .background(MTheme.bg)
            .navigationTitle("合同")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "搜索合同配方")
            .refreshable { await state.loadContracts() }
            .onAppear { Task { await state.loadContracts() } }
        }
        .sheet(item: $active) { template in
            MobileContractDetail(template: template)
                .environmentObject(state)
        }
    }
}

struct MobileContractDetail: View {
    let template: HubContractTemplate
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    @State private var instruction = ""
    @State private var clientID = ""
    @State private var busy = false
    @State private var status = ""
    @State private var showClients = false
    @State private var pendingContact: Contact?
    @State private var showConfirm = false
    @State private var pdfURL: URL?
    @State private var showShare = false

    private var selectedClient: Contact? {
        state.contacts.first { $0.id == clientID }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(template.name)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                        Text("\(template.category) · \(template.sections.count) 条 · \(template.source)")
                            .font(.mono(9))
                            .foregroundStyle(MTheme.muted)
                        Text(template.summary)
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("服务客户")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                        if state.contacts.isEmpty {
                            Text("还没有客户，请先在客户页添加。")
                                .font(.system(size: 10))
                                .foregroundStyle(MTheme.amber)
                        } else {
                            Picker("服务客户", selection: $clientID) {
                                ForEach(state.contacts) { contact in
                                    Text(contact.company.isEmpty ? contact.name : "\(contact.name) · \(contact.company)")
                                        .tag(contact.id)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(MTheme.accent)
                            if let client = selectedClient {
                                Text("合同任务和结果会记录到 \(client.name) 的客户时间线。")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(MTheme.muted)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()

                    VStack(alignment: .leading, spacing: 8) {
                        Text("条款结构")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                        ForEach(Array(template.sections.enumerated()), id: \.offset) { index, section in
                            HStack(alignment: .top, spacing: 7) {
                                Text("\(index + 1)")
                                    .font(.mono(9))
                                    .foregroundStyle(MTheme.accent)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(section.heading)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(MTheme.text)
                                    Text(section.guidance)
                                        .font(.system(size: 10))
                                        .foregroundStyle(MTheme.muted)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()

                    VStack(alignment: .leading, spacing: 6) {
                        Text("交给小文的修改要求")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                        TextEditor(text: $instruction)
                            .font(.system(size: 11))
                            .frame(height: 110)
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .background(MTheme.panelAlt)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(MTheme.border, lineWidth: 1)
                            )
                    }
                    .mCard()

                    if busy {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(status.isEmpty ? "处理中…" : status)
                                .font(.system(size: 10.5))
                                .foregroundStyle(MTheme.accent)
                        }
                    } else if !status.isEmpty {
                        Text(status)
                            .font(.system(size: 10.5))
                            .foregroundStyle(MTheme.secondary)
                    }

                    VStack(spacing: 8) {
                        Button {
                            sendToChat()
                        } label: {
                            Label("交给小文生成", systemImage: "paperplane")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(MTheme.accent)

                        Button {
                            guard let client = selectedClient else {
                                state.show(ToastText: "请先选择服务客户")
                                return
                            }
                            pendingContact = client
                            showConfirm = true
                        } label: {
                            Label("生成并发送给客户", systemImage: "envelope")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        Button {
                            UIPasteboard.general.string = template.recipeText
                            state.show(ToastText: "配方已复制")
                        } label: {
                            Label("复制配方", systemImage: "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }
                    .disabled(busy || !state.hubConnected)
                }
                .padding(14)
            }
            .background(MTheme.bg)
            .navigationTitle("合同配方")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .alert("确认发送", isPresented: $showConfirm) {
                Button("取消", role: .cancel) { pendingContact = nil }
                Button(pendingContact?.email.isEmpty == false ? "确认发送" : "下载 PDF") {
                    if let contact = pendingContact {
                        Task { await deliver(to: contact) }
                    }
                }
            } message: {
                if let contact = pendingContact {
                    if contact.email.isEmpty {
                        Text("\(contact.name) 没有邮箱，将生成 PDF 供你下载或分享。")
                    } else {
                        Text("将《\(template.name)》作为 PDF 附件发送给 \(contact.name)（\(contact.email)）？")
                    }
                }
            }
            .sheet(isPresented: $showShare) {
                if let url = pdfURL {
                    ActivityView(items: [url])
                }
            }
        }
    }

    private func sendToChat() {
        guard state.hubConnected, let client = state.hubClient else { return }
        guard let serviceClient = selectedClient else {
            state.show(ToastText: "请先选择服务客户")
            return
        }
        busy = true
        status = "已发送给小文，正在生成…"
        let text = recipeText
        Task {
            do {
                let response = try await client.send(
                    text: text,
                    assistantId: nil,
                    threadId: "group",
                    contactId: serviceClient.id
                )
                await MainActor.run {
                    state.isThinking = false
                    status = "小文已生成，可在群聊查看。"
                    busy = false
                }
                _ = response
                await state.refreshFromHub()
                await MainActor.run { state.tab = .chat }
            } catch {
                await MainActor.run {
                    busy = false
                    status = "发送失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private var recipeText: String {
        var text = template.recipeText
        if let client = selectedClient {
            var line = "本次服务客户：\(client.name)"
            if !client.company.isEmpty { line += "（\(client.company)）" }
            if !client.email.isEmpty { line += " · \(client.email)" }
            text += "\n\n\(line)"
        }
        let extra = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        if !extra.isEmpty {
            text += "\n\n律师补充要求：\n\(extra)"
        }
        return text
    }

    private func deliver(to contact: Contact) async {
        guard let client = state.hubClient else { return }
        await MainActor.run {
            busy = true
            status = "小文正在按配方生成合同…"
            pendingContact = nil
        }
        do {
            let response = try await client.send(
                text: recipeText,
                assistantId: nil,
                threadId: "group",
                contactId: contact.id
            )
            let title = template.name

            if contact.email.contains("@") {
                await MainActor.run { status = "正在通过 Mac 发送邮件…" }
                let result = try await client.sendContract(
                    recipient: contact.email,
                    recipientName: contact.name,
                    title: title,
                    body: response.text,
                    reference: "",
                    subject: "《\(title)》请查收",
                    message: "\(contact.name)您好：\n\n附件为《\(title)》，请查收。如有疑问，随时联系。\n\n\(state.settings.lawyerName)",
                    contactId: contact.id
                )
                await MainActor.run {
                    busy = false
                    status = result.ok ? "已发送给 \(contact.name)" : result.message
                    state.show(ToastText: status)
                }
            } else {
                await MainActor.run { status = "正在生成 PDF…" }
                let data = try await client.contractPDF(
                    title: title,
                    body: response.text,
                    reference: "",
                    contactId: contact.id
                )
                let url = FileManager.default.temporaryDirectory
                    .appendingPathComponent("\(title)-\(Int(Date().timeIntervalSince1970)).pdf")
                try data.write(to: url)
                await MainActor.run {
                    busy = false
                    status = "客户没有邮箱，PDF 已生成，可直接分享或存储。"
                    pdfURL = url
                    showShare = true
                }
            }
        } catch {
            await MainActor.run {
                busy = false
                status = "生成失败：\(error.localizedDescription)"
            }
        }
    }
}

struct MobileContractClientPicker: View {
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss
    let onSelect: (Contact) -> Void

    var body: some View {
        NavigationStack {
            List(state.contacts) { contact in
                Button {
                    onSelect(contact)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(contact.name)
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(MTheme.text)
                            Text(contact.displayCompany)
                                .font(.system(size: 10))
                                .foregroundStyle(MTheme.muted)
                        }
                        Spacer()
                        Text(contact.email.isEmpty ? "无邮箱" : contact.email)
                            .font(.mono(9))
                            .foregroundStyle(contact.email.isEmpty ? MTheme.amber : MTheme.green)
                            .lineLimit(1)
                    }
                    .padding(.vertical, 3)
                    .listRowBackground(MTheme.panel)
                }
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("选择客户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
