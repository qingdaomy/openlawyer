import SwiftUI
import AppKit
import OpenLawyerCore

struct ContractStudioSection: View {
    @EnvironmentObject var app: AppState
    @State private var activeTemplate: ContractTemplate?
    @State private var showImport = false

    private var templateDocuments: [KnowledgeDocument] {
        app.documents.filter { document in
            document.type == "合同"
                || (document.type == "范本" && (document.title.contains("合同") || document.title.contains("协议")))
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("标准模板 + 律师范本学习 + AI 诊断")
                        .scaledFont(size: 12.5, weight: .medium)
                        .foregroundStyle(Theme.text)
                    Text("先用标准结构起草，再由模型按清单审查风险，最后导出规范排版 PDF / Word。")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                }
                Spacer()
                Button("批量导入合同") { showImport = true }
                    .buttonStyle(GhostButtonStyle())
                Text("\(app.contractTemplates.count) 个模板")
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }
            .panel(padding: 14)

            if !templateDocuments.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("从你上传的范本提炼")
                        .scaledFont(size: 11.5, weight: .medium)
                        .foregroundStyle(Theme.text)
                    ForEach(templateDocuments.prefix(4)) { document in
                        HStack(spacing: 8) {
                            Image(systemName: "doc.text")
                                .scaledFont(size: 11)
                                .foregroundStyle(Theme.purple)
                            Text(document.title)
                                .scaledFont(size: 11.5)
                                .foregroundStyle(Theme.secondary)
                                .lineLimit(1)
                            Spacer()
                            Button("提炼为模板") {
                                app.learnContractTemplate(from: document)
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                    }
                }
                .panel(padding: 14)
            }

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)],
                alignment: .leading,
                spacing: 12
            ) {
                ForEach(app.contractTemplates) { template in
                    ContractTemplateCard(template: template) {
                        activeTemplate = template
                    }
                }
            }
        }
        .sheet(item: $activeTemplate) { template in
            ContractComposeSheet(template: template)
                .environmentObject(app)
        }
        .sheet(isPresented: $showImport) {
            ImportContractsSheet()
                .environmentObject(app)
        }
    }
}

private struct ContractTemplateCard: View {
    let template: ContractTemplate
    let onUse: () -> Void
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(template.name)
                        .scaledFont(size: 13.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text(template.category)
                        .scaledMono(9)
                        .foregroundStyle(template.builtin ? Theme.accent : Theme.purple)
                }
                Spacer()
                Text(template.builtin ? "标准" : "我的")
                    .scaledMono(8)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 3)
                    .background(Capsule().fill((template.builtin ? Theme.accent : Theme.purple).opacity(0.14)))
                    .foregroundStyle(template.builtin ? Theme.accent : Theme.purple)
            }

            Text(template.summary)
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.secondary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                Label("\(template.sections.count) 条", systemImage: "list.number")
                Label("\(template.fields.count) 项", systemImage: "square.and.pencil")
            }
            .scaledMono(9)
            .foregroundStyle(Theme.muted)

            Text(template.source)
                .scaledFont(size: 9)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)

            HStack(spacing: 6) {
                Button("使用模板") { onUse() }
                    .buttonStyle(PrimaryButtonStyle())
                Button("复制配方") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(ContractRecipeCodec.encode(template), forType: .string)
                    app.showToast("配方已复制，粘贴到群聊并告诉小文要改什么")
                }
                .buttonStyle(GhostButtonStyle())
                Spacer()
                if !template.builtin {
                    Button("删除") { app.deleteContractTemplate(template) }
                        .buttonStyle(DangerButtonStyle())
                }
            }
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .panel(padding: 14)
    }
}

struct ContractComposeSheet: View {
    let template: ContractTemplate
    var initialBrief: String = ""
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var extraInstructions: String = ""
    @State private var values: [String: String] = [:]
    @State private var reference = ""
    @State private var draft = ""
    @State private var issues: [ContractIssue] = []
    @State private var busy = false
    @State private var status = ""
    @State private var showSend = false
    @State private var clientID = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Divider().overlay(Theme.border)

            HSplitView {
                fieldsPane
                    .frame(minWidth: 280, idealWidth: 310, maxWidth: 360)
                resultPane
                    .frame(minWidth: 460)
            }
        }
        .padding(20)
        .frame(width: 1040, height: 720)
        .background(Theme.bg)
        .sheet(isPresented: $showSend) {
            SendContractSheet(
                title: template.name,
                contractBody: draft,
                reference: reference,
                initialContactID: clientID
            )
            .environmentObject(app)
        }
        .onAppear {
            if extraInstructions.isEmpty { extraInstructions = initialBrief }
            if clientID.isEmpty { clientID = app.contacts.first?.id ?? "" }
            if reference.isEmpty {
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyyMMdd"
                reference = "OL-\(formatter.string(from: Date()))-\(Int.random(in: 100...999))"
            }
            for field in template.fields where values[field.key] == nil {
                values[field.key] = ""
            }
            applyClientIfNeeded()
        }
        .onChange(of: clientID) { _, _ in
            applyClientIfNeeded(force: true)
        }
    }

    private var selectedClient: Contact? {
        app.contacts.first { $0.id == clientID }
    }

    private func applyClientIfNeeded(force: Bool = false) {
        guard let client = selectedClient else { return }
        let keys = ["client", "partyA", "party1", "employer", "lessor", "lender", "discloser", "party"]
        guard let field = template.fields.first(where: { keys.contains($0.key) })
            ?? template.fields.first(where: { $0.label.contains("甲方") || $0.label.contains("委托") }) else {
            return
        }
        if force || (values[field.key] ?? "").isEmpty {
            var value = client.name
            if !client.company.isEmpty { value += "（\(client.company)）" }
            if !client.email.isEmpty { value += " · \(client.email)" }
            values[field.key] = value
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(template.name)
                    .scaledFont(size: 16, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("\(template.category) · \(template.sections.count) 条 · \(template.source)")
                    .scaledMono(9)
                    .foregroundStyle(Theme.muted)
            }
            Spacer()

            TextField("合同编号", text: $reference)
                .textFieldStyle(.roundedBorder)
                .frame(width: 190)

            Button("AI 生成 + 诊断") {
                generate()
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(busy)

            Button("关闭") { dismiss() }
                .buttonStyle(GhostButtonStyle())
        }
    }

    private var fieldsPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("服务客户")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.secondary)
                    if app.contacts.isEmpty {
                        Text("还没有客户，请先到客户页添加。")
                            .scaledFont(size: 10)
                            .foregroundStyle(Theme.amber)
                    } else {
                        Picker("", selection: $clientID) {
                            ForEach(app.contacts) { contact in
                                Text(contact.company.isEmpty ? contact.name : "\(contact.name) · \(contact.company)")
                                    .tag(contact.id)
                            }
                        }
                        .labelsHidden()
                    }
                    if let client = selectedClient {
                        Text("合同任务会记录到 \(client.name) 的客户时间线。")
                            .scaledFont(size: 9.5)
                            .foregroundStyle(Theme.muted)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("律师补充要求（可修改）")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.secondary)
                    ZStack(alignment: .topLeading) {
                        if extraInstructions.isEmpty {
                            Text("例如：我方是买方，重点关注交付验收与违约责任；来自工作台的输入会自动带入此处")
                                .scaledFont(size: 10)
                                .foregroundStyle(Theme.muted.opacity(0.75))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 7)
                                .allowsHitTesting(false)
                        }
                        TextEditor(text: $extraInstructions)
                            .scaledFont(size: 11)
                            .scrollContentBackground(.hidden)
                            .padding(4)
                            .frame(minHeight: 62, maxHeight: 92)
                    }
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.panelAlt))
                    .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.border, lineWidth: 1))
                }

                Text("填写要素")
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("留空的项会用【待补充】标注，不会编造。")
                    .scaledFont(size: 9.5)
                    .foregroundStyle(Theme.muted)

                ForEach(template.fields) { field in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(field.label)
                            .scaledFont(size: 10.5, weight: .medium)
                            .foregroundStyle(Theme.secondary)
                        if field.multiline {
                            TextEditor(text: binding(for: field.key))
                                .scaledFont(size: 11)
                                .frame(height: 62)
                                .scrollContentBackground(.hidden)
                                .padding(5)
                                .background(Theme.panelAlt)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(Theme.border, lineWidth: 1)
                                )
                        } else {
                            TextField(field.placeholder, text: binding(for: field.key))
                                .textFieldStyle(.roundedBorder)
                                .scaledFont(size: 11)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("诊断清单")
                        .scaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    ForEach(template.checklist, id: \.self) { item in
                        HStack(alignment: .top, spacing: 5) {
                            Image(systemName: "checkmark.seal")
                                .scaledFont(size: 9)
                                .foregroundStyle(Theme.green)
                            Text(item)
                                .scaledFont(size: 9.5)
                                .foregroundStyle(Theme.secondary)
                        }
                    }
                }
                .padding(.top, 6)
            }
            .padding(.trailing, 10)
        }
    }

    private var resultPane: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("合同正文")
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                if busy {
                    ProgressView().controlSize(.small)
                    Text(status)
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.accent)
                }
                Spacer()
                Button("导出 PDF") { exportPDF() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("导出 Word") { exportWord() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("发送给客户") { showSend = true }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("存入知识库") { saveToLibrary() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(draft.isEmpty)
                Button("发送到对话") { sendToChat() }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(draft.isEmpty)
            }

            TextEditor(text: $draft)
                .scaledFont(size: 12)
                .lineSpacing(3)
                .scrollContentBackground(.hidden)
                .padding(10)
                .background(Theme.panel)
                .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .stroke(Theme.border, lineWidth: 1)
                )

            HStack {
                Text("AI 诊断")
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                if !issues.isEmpty {
                    Text("\(issues.count) 项")
                        .scaledMono(9)
                        .foregroundStyle(Theme.amber)
                }
                Spacer()
                if !issues.isEmpty {
                    Button("按诊断修订") { revise() }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(busy || draft.isEmpty)
                }
            }

            ScrollView {
                if issues.isEmpty {
                    Text(draft.isEmpty ? "填写左侧要素后点「AI 生成 + 诊断」" : "尚无诊断结果，点上方重新生成，或再次运行诊断")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.muted)
                        .padding(8)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(issues) { issue in
                            HStack(alignment: .top, spacing: 7) {
                                Text(issue.level)
                                    .scaledMono(8)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(issueColor(issue).opacity(0.15)))
                                    .foregroundStyle(issueColor(issue))
                                Text(issue.text)
                                    .scaledFont(size: 10.5)
                                    .foregroundStyle(Theme.secondary)
                                    .textSelection(.enabled)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(8)
                }
            }
            .frame(height: 148)
            .background(Theme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { values[key] ?? "" },
            set: { values[key] = $0 }
        )
    }

    private func issueColor(_ issue: ContractIssue) -> Color {
        switch issue.tintKey {
        case "high": return Theme.red
        case "mid": return Theme.amber
        case "low": return Theme.teal
        default: return Theme.secondary
        }
    }

    // MARK: - Actions

    private func generate() {
        guard !busy else { return }
        guard let client = selectedClient else {
            app.showToast("请先选择服务客户")
            return
        }
        busy = true
        status = "起草中…"
        issues = []
        app.logClientActivity(
            contactID: client.id,
            kind: "document",
            title: "合同任务开始 · \(template.name)",
            detail: "按配方起草，客户：\(client.name)"
        )
        Task {
            do {
                let text = try await ContractDrafter.draft(
                    template: template,
                    values: values,
                    reference: reference,
                    settings: app.settings,
                    instructions: extraInstructions,
                    clientName: client.name,
                    clientCompany: client.company
                )
                draft = text
                status = "审查中…"
                let found = try await ContractDrafter.diagnose(
                    draft: text,
                    template: template,
                    settings: app.settings
                )
                issues = found
                status = ""
                app.logClientActivity(
                    contactID: client.id,
                    kind: "document",
                    title: "合同草稿完成 · \(template.name)",
                    detail: "发现 \(found.count) 项审查意见，等待确认"
                )
                app.showToast(found.isEmpty ? "合同已生成" : "合同已生成，发现 \(found.count) 项风险")
            } catch {
                status = ""
                app.showToast("生成失败：\(error.localizedDescription)")
            }
            busy = false
        }
    }

    private func revise() {
        guard !busy, !issues.isEmpty else { return }
        busy = true
        status = "按诊断修订中…"
        let current = draft
        let currentIssues = issues
        Task {
            do {
                let revised = try await ContractDrafter.revise(
                    draft: current,
                    issues: currentIssues,
                    template: template,
                    settings: app.settings
                )
                draft = revised
                status = "复核中…"
                issues = (try? await ContractDrafter.diagnose(
                    draft: revised,
                    template: template,
                    settings: app.settings
                )) ?? []
                status = ""
                app.showToast("已按诊断修订")
            } catch {
                status = ""
                app.showToast("修订失败：\(error.localizedDescription)")
            }
            busy = false
        }
    }

    private func exportPDF() {
        app.exportPDF(title: template.name, body: draft, reference: reference)
        if !issues.isEmpty {
            let lines = issues.map { "【\($0.level)】\($0.text)" }
            app.showToast("PDF 已导出；另有 \(lines.count) 项诊断意见待处理")
        }
    }

    private func exportWord() {
        app.exportWord(title: template.name, body: draft)
        if !issues.isEmpty {
            let lines = issues.map { "【\($0.level)】\($0.text)" }
            app.showToast("Word 已按规范排版导出；另有 \(lines.count) 项诊断意见待处理")
        }
    }

    private func saveToLibrary() {
        let document = KnowledgeDocument(
            title: "\(template.name)（\(reference)）",
            type: "合同",
            body: draft,
            tags: "\(template.category),AI起草"
        )
        app.addDocument(document)
    }

    private func sendToChat() {
        let message = ChatMessage(
            role: "assistant",
            assistantId: "document",
            text: "合同已起草：\(template.name)（\(reference)）\n\n\(draft)",
            threadId: "group"
        )
        app.messages.append(message)
        try? app.store.appendMessage(message)
        app.openChat(threadId: "group")
        app.showToast("已发送到群聊")
        dismiss()
    }
}
