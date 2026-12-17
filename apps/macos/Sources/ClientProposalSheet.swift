import SwiftUI
import OpenLawyerCore

struct ClientProposalSheet: View {
    let contact: Contact
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var serviceType = "常年法律顾问"
    @State private var needs = ""
    @State private var budget = ""
    @State private var term = "一年"
    @State private var output = ""
    @State private var busy = false
    @State private var status = ""
    @State private var showSend = false

    private let types = ["常年法律顾问", "专项法律服务", "诉讼 / 仲裁代理", "合规体系搭建", "合同审查打包"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("客户方案 · \(contact.name)")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("根据客户情况生成可发送的服务方案")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }

            HSplitView {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("服务类型")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Theme.secondary)
                            Picker("", selection: $serviceType) {
                                ForEach(types, id: \.self) { Text($0).tag($0) }
                            }
                            .labelsHidden()
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text("客户需求 / 背景")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(Theme.secondary)
                            TextEditor(text: $needs)
                                .font(.system(size: 11))
                                .frame(height: 110)
                                .scrollContentBackground(.hidden)
                                .padding(6)
                                .background(Theme.panelAlt)
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .stroke(Theme.border, lineWidth: 1)
                                )
                        }

                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("预算")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Theme.secondary)
                                TextField("例如 5 万 / 年", text: $budget)
                                    .textFieldStyle(.roundedBorder)
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                Text("周期")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Theme.secondary)
                                TextField("例如 一年", text: $term)
                                    .textFieldStyle(.roundedBorder)
                            }
                        }

                        if !status.isEmpty {
                            Text(status)
                                .font(.system(size: 10))
                                .foregroundStyle(busy ? Theme.accent : Theme.red)
                        }

                        Button(busy ? "生成中…" : "生成客户方案") { generate() }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(busy || !app.settings.isModelConfigured)
                        if !app.settings.isModelConfigured {
                            Text("模型未配置，请先在设置中填写模型接口地址、模型名称和 API Key。")
                                .font(.system(size: 9.5))
                                .foregroundStyle(Theme.amber)
                        }
                    }
                    .padding(.trailing, 8)
                }
                .frame(minWidth: 260, idealWidth: 290, maxWidth: 330)

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("方案正文")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(Theme.text)
                        Spacer()
                        Button("导出 PDF") {
                            app.exportPDF(title: "\(contact.name)法律服务方案", body: output)
                        }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(output.isEmpty)
                        Button("发送给客户") { showSend = true }
                            .buttonStyle(GhostButtonStyle())
                            .disabled(output.isEmpty)
                        Button("存入知识库") {
                            app.addDocument(KnowledgeDocument(
                                title: "\(contact.name)法律服务方案",
                                type: "方案",
                                body: output,
                                tags: "客户方案,\(serviceType)"
                            ))
                        }
                        .buttonStyle(GhostButtonStyle())
                        .disabled(output.isEmpty)
                    }

                    TextEditor(text: $output)
                        .font(.system(size: 12))
                        .lineSpacing(3)
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(Theme.panel)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Theme.border, lineWidth: 1)
                        )
                }
                .frame(minWidth: 420)
            }
        }
        .padding(20)
        .frame(width: 980, height: 640)
        .background(Theme.bg)
        .onAppear {
            if needs.isEmpty {
                needs = contact.note
            }
        }
        .sheet(isPresented: $showSend) {
            SendContractSheet(
                title: "\(contact.name)法律服务方案",
                contractBody: output,
                reference: "",
                initialContactID: contact.id
            )
            .environmentObject(app)
        }
    }

    private func generate() {
        guard !busy else { return }
        busy = true
        status = "正在生成…"
        let type = serviceType
        let need = needs
        let price = budget
        let period = term
        let clientName = contact.name
        let company = contact.company
        let lawyer = app.settings.lawyerName
        let firm = app.settings.firmName

        Task {
            do {
                let text = try await LLMClient().complete(
                    settings: app.settings,
                    system: """
                    你是一名中国执业律师，正在向潜在客户提交法律服务方案。
                    要求：专业、克制、具体，突出对客户业务的理解；不得承诺办案结果；
                    不得虚构法条、案例或资质；不写空话。只输出方案正文纯文本，不要 Markdown 标题符号。
                    """,
                    user: """
                    客户：\(clientName)\(company.isEmpty ? "" : "（\(company)）")
                    服务类型：\(type)
                    已知需求：\(need.isEmpty ? "暂未提供，请按常见场景合理假设并标注待确认" : need)
                    预算：\(price.isEmpty ? "待确认" : price)
                    服务周期：\(period)
                    经办律师：\(lawyer)\(firm.isEmpty ? "" : " · \(firm)")

                    方案结构：
                    一、我们对客户需求的理解
                    二、服务目标与边界
                    三、服务内容（分项列出交付物）
                    四、工作方式与响应机制
                    五、项目团队与分工
                    六、报价与付款安排
                    七、客户需要配合的事项
                    八、下一步安排
                    """,
                    temperature: 0.3
                )
                output = DocumentTextCleaner.clean(text)
                status = ""
                app.logClientActivity(
                    contactID: contact.id,
                    kind: "document",
                    title: "客户方案生成 · \(type)",
                    detail: "已生成方案，等待发送或确认"
                )
                app.showToast("客户方案已生成")
            } catch {
                status = "生成失败：\(error.localizedDescription)"
            }
            busy = false
        }
    }
}
