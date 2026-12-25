import SwiftUI
import AppKit
import OpenLawyerCore

// MARK: - Add contact

struct AddContactSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var company = ""
    @State private var phone = ""
    @State private var wechat = ""
    @State private var email = ""
    @State private var type = "个人客户"
    @State private var note = ""
    @State private var source = "手动录入"
    @State private var customSource = ""
    @State private var selectedTags: Set<String> = []
    @State private var stage = "潜在客户"
    @State private var cycleDays = 30

    private let types = ["个人客户", "企业客户", "同行", "其他"]
    private let stages = ["潜在客户", "在谈", "在办", "已结案", "长期维护"]
    private let sources = ["手动录入", "电子名片扫码", "抖音内容", "转介绍", "线下活动", "公众号", "其他"]
    private let tagOptions = [
        "劳动纠纷", "合同纠纷", "婚姻家事", "刑事辩护", "公司法务",
        "知识产权", "房产纠纷", "交通事故", "债权债务", "继承",
        "行政诉讼", "仲裁", "企业顾问", "合规", "股权",
        "工伤", "民间借贷", "建设工程", "侵权", "劳动争议"
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("新增客户")
                .scaledFont(size: 15, weight: .semibold)
                .foregroundStyle(Theme.text)

            HStack(spacing: 12) {
                LabeledInput(label: "姓名", text: $name, placeholder: "张伟")
                LabeledInput(label: "公司", text: $company, placeholder: "杭州某科技有限公司")
            }

            HStack(spacing: 12) {
                LabeledInput(label: "电话", text: $phone, placeholder: "138-0000-0000")
                LabeledInput(label: "微信", text: $wechat, placeholder: "微信号")
            }

            LabeledInput(label: "邮箱", text: $email, placeholder: "name@example.com")

            Divider().overlay(Theme.border)

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("客户类型")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $type) {
                        ForEach(types, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("客户来源")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $source) {
                        ForEach(sources, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }
            }

            if source == "其他" {
                LabeledInput(label: "自定义来源", text: $customSource, placeholder: "例如：老客户转介")
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("客户阶段")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $stage) {
                        ForEach(stages, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text("维护周期（天）")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                    HStack(spacing: 8) {
                        TextField("30", value: $cycleDays, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 70)
                        Text("天")
                            .scaledFont(size: 11)
                            .foregroundStyle(Theme.secondary)
                        Spacer()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("客户标签")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)

                ScrollView {
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 78), spacing: 6, alignment: .leading)],
                        alignment: .leading,
                        spacing: 6
                    ) {
                        ForEach(tagOptions, id: \.self) { tag in
                            Button {
                                if selectedTags.contains(tag) {
                                    selectedTags.remove(tag)
                                } else {
                                    selectedTags.insert(tag)
                                }
                            } label: {
                                Text(tag)
                                    .scaledFont(size: 10)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(selectedTags.contains(tag) ? Theme.accent.opacity(0.18) : Theme.panelAlt)
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .stroke(selectedTags.contains(tag) ? Theme.accent.opacity(0.4) : Theme.border, lineWidth: 1)
                                    )
                                    .foregroundStyle(selectedTags.contains(tag) ? Theme.accent : Theme.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 96)

                Text("点击添加，再点一次移除")
                    .scaledFont(size: 9)
                    .foregroundStyle(Theme.muted)
            }

            LabeledTextEditor(label: "备注", text: $note, placeholder: "背景、诉求、下一步…", height: 72)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("保存") {
                    app.addContact(Contact(
                        name: name,
                        company: company,
                        phone: phone,
                        wechat: wechat,
                        email: email,
                        type: type,
                        tags: selectedTags.sorted().joined(separator: ","),
                        source: source == "其他"
                            ? (customSource.trimmingCharacters(in: .whitespaces).isEmpty ? "其他" : customSource)
                            : source,
                        note: note,
                        stage: stage,
                        followupCycleDays: max(1, min(cycleDays, 3650))
                    ))
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 600)
        .background(Theme.bg)
    }
}

// MARK: - Add document

struct AddDocumentSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var title = ""
    @State private var type = "范本"
    @State private var tags = ""
    @State private var documentBody = ""

    private let types = ["范本", "合同", "意见书", "律师函", "其他"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("导入知识文档")
                .scaledFont(size: 15, weight: .semibold)
                .foregroundStyle(Theme.text)

            Text("先支持粘贴文本。docx / pdf 解析在后续版本接入。")
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.muted)

            HStack(spacing: 12) {
                LabeledInput(label: "标题", text: $title, placeholder: "律师函（催收）范本")

                VStack(alignment: .leading, spacing: 6) {
                    Text("类型")
                        .scaledFont(size: 10.5)
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $type) {
                        ForEach(types, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                }
            }

            LabeledInput(label: "标签（逗号分隔）", text: $tags, placeholder: "催收, 合同, 律师函")
            LabeledTextEditor(label: "正文", text: $documentBody, placeholder: "粘贴文书全文…", height: 220)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("入库") {
                    app.addDocument(KnowledgeDocument(
                        title: title,
                        type: type,
                        body: documentBody,
                        tags: tags
                    ))
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 620)
        .background(Theme.bg)
    }
}

// MARK: - Run recipe

struct RunRecipeSheet: View {
    let recipe: Recipe
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var inputs: [String: String] = [:]
    @State private var generating = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text(recipe.name)
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("\(recipe.scenario) · 填 \(recipe.variables.count) 个字段，助理出稿")
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(recipe.variables) { variable in
                        if variable.multiline {
                            LabeledTextEditor(
                                label: variable.label,
                                text: binding(for: variable.key),
                                placeholder: variable.placeholder,
                                height: 82
                            )
                        } else {
                            LabeledInput(
                                label: variable.label,
                                text: binding(for: variable.key),
                                placeholder: variable.placeholder
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text("质检清单")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                        HStack(spacing: 5) {
                            ForEach(recipe.checklist, id: \.self) { item in
                                TagChip(text: item, tint: Theme.green)
                            }
                        }
                    }

                }
            }
            .frame(maxHeight: 380)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button {
                    generating = true
                    app.execute(recipe: recipe, inputs: inputs)
                    dismiss()
                } label: {
                    HStack(spacing: 6) {
                        if generating { ProgressView().controlSize(.small) }
                        Text("生成")
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 600)
        .background(Theme.bg)
        .onAppear {
            for variable in recipe.variables {
                inputs[variable.key] = inputs[variable.key] ?? ""
            }
        }
    }

    private func binding(for key: String) -> Binding<String> {
        Binding(
            get: { inputs[key] ?? "" },
            set: { inputs[key] = $0 }
        )
    }
}

// MARK: - Output

struct OutputSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(app.lastOutputTitle)
                        .scaledFont(size: 15, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("可复制、导出 PDF 或发送给客户")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Button("复制全文") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(app.lastOutput, forType: .string)
                    app.showToast("已复制到剪贴板")
                }
                .buttonStyle(GhostButtonStyle())
                Button("导出 PDF") {
                    app.exportPDF(title: app.lastOutputTitle, body: app.lastOutput)
                }
                .buttonStyle(GhostButtonStyle())
                Button("关闭") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
            }

            ScrollView {
                Text(app.lastOutput)
                    .scaledFont(size: 12.5)
                    .foregroundStyle(Theme.text)
                    .lineSpacing(6)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
        }
        .padding(22)
        .frame(width: 720, height: 620)
        .background(Theme.bg)
    }
}

// MARK: - Add recipe

struct AddRecipeSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    var initialIdea: String = ""

    @State private var name = ""
    @State private var scenario = "律师函"
    @State private var prompt = ""
    @State private var variables = "client=委托人\ncounterparty=相对方"
    @State private var checklist = "当事人完整, 金额一致, 法条格式, 免责提示"
    @State private var didPrefill = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("新建交付配方")
                .scaledFont(size: 15, weight: .semibold)
                .foregroundStyle(Theme.text)

            HStack(spacing: 12) {
                LabeledInput(label: "名称", text: $name, placeholder: "律师函 · 催收")
                LabeledInput(label: "场景", text: $scenario, placeholder: "催收")
            }

            LabeledTextEditor(label: "提示词", text: $prompt,
                              placeholder: "你是一名中国律师。请以……", height: 140)

            LabeledTextEditor(label: "变量（每行 key=标签）", text: $variables,
                              placeholder: "client=委托人", height: 80)

            LabeledInput(label: "质检清单（逗号分隔）", text: $checklist,
                         placeholder: "当事人完整, 金额一致")

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
                Button("保存") {
                    let parsed = variables
                        .split(separator: "\n")
                        .compactMap { line -> RecipeVariable? in
                            let parts = line.split(separator: "=", maxSplits: 1).map(String.init)
                            guard parts.count == 2 else { return nil }
                            return RecipeVariable(key: parts[0], label: parts[1])
                        }
                    app.addRecipe(Recipe(
                        name: name,
                        scenario: scenario,
                        prompt: prompt,
                        variables: parsed,
                        checklist: checklist.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
                    ))
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.isEmpty || prompt.isEmpty)
            }
        }
        .padding(22)
        .frame(width: 620)
        .background(Theme.bg)
        .onAppear {
            guard !didPrefill else { return }
            didPrefill = true
            let seed = initialIdea.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !seed.isEmpty else { return }
            prompt = seed
            let flat = seed.replacingOccurrences(of: "\n", with: " ")
            if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                name = String(flat.prefix(16))
            }
            if seed.contains("交通事故") || seed.contains("人伤") { scenario = "交通事故" }
            else if seed.contains("劳动") { scenario = "劳动争议" }
            else if seed.contains("合同") { scenario = "合同" }
            else if seed.contains("证据") || seed.contains("阅卷") { scenario = "证据整理" }
            else if seed.contains("起诉") { scenario = "起诉状" }
            else { scenario = "自定义" }
        }
    }
}
