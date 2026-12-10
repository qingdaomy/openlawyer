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
    @State private var tags = ""
    @State private var note = ""
    @State private var source = "手动录入"
    @State private var customSource = ""

    private let types = ["个人客户", "企业客户", "同行", "其他"]
    private let sources = ["手动录入", "电子名片扫码", "抖音内容", "转介绍", "线下活动", "公众号", "其他"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("新增客户")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)

            HStack(spacing: 12) {
                LabeledInput(label: "姓名", text: $name, placeholder: "张伟")
                LabeledInput(label: "公司", text: $company, placeholder: "杭州某科技有限公司")
            }

            HStack(spacing: 12) {
                LabeledInput(label: "电话", text: $phone, placeholder: "138-0000-0000")
                LabeledInput(label: "微信", text: $wechat, placeholder: "微信号")
            }

            HStack(spacing: 12) {
                LabeledInput(label: "邮箱", text: $email, placeholder: "name@example.com")

                VStack(alignment: .leading, spacing: 6) {
                    Text("客户类型")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $type) {
                        ForEach(types, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }
            }

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("客户来源")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Theme.secondary)
                    Picker("", selection: $source) {
                        ForEach(sources, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                }

                if source == "其他" {
                    LabeledInput(label: "自定义来源", text: $customSource, placeholder: "例如：老客户转介")
                }
            }

            LabeledInput(label: "标签（逗号分隔）", text: $tags, placeholder: "劳动纠纷, 仲裁, 重点客户")
            LabeledTextEditor(label: "备注", text: $note, placeholder: "背景、诉求、下一步…", height: 80)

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
                        tags: tags,
                        source: source == "其他"
                            ? (customSource.trimmingCharacters(in: .whitespaces).isEmpty ? "其他" : customSource)
                            : source,
                        note: note
                    ))
                    dismiss()
                }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(22)
        .frame(width: 560)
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
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.text)

            Text("先支持粘贴文本。docx / pdf 解析在后续版本接入。")
                .font(.system(size: 10.5))
                .foregroundStyle(Theme.muted)

            HStack(spacing: 12) {
                LabeledInput(label: "标题", text: $title, placeholder: "律师函（催收）范本")

                VStack(alignment: .leading, spacing: 6) {
                    Text("类型")
                        .font(.system(size: 10.5))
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
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("\(recipe.scenario) · 填 \(recipe.variables.count) 个字段，助理出稿")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                if app.settings.apiKey.isEmpty {
                    TagChip(text: "本地演示", tint: Theme.amber)
                }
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
                            .font(.mono(9))
                            .foregroundStyle(Theme.muted)
                        HStack(spacing: 5) {
                            ForEach(recipe.checklist, id: \.self) { item in
                                TagChip(text: item, tint: Theme.green)
                            }
                        }
                    }

                    Text("生成后仍须由你核对事实、金额与法条时效。")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.muted)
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
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("请核对事实、金额与法条时效后使用")
                        .font(.system(size: 10))
                        .foregroundStyle(Theme.amber)
                }
                Spacer()
                Button("复制全文") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(app.lastOutput, forType: .string)
                    app.showToast("已复制到剪贴板")
                }
                .buttonStyle(GhostButtonStyle())
                Button("关闭") { dismiss() }
                    .buttonStyle(PrimaryButtonStyle())
            }

            ScrollView {
                Text(app.lastOutput)
                    .font(.system(size: 12.5))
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

    @State private var name = ""
    @State private var scenario = "律师函"
    @State private var prompt = ""
    @State private var variables = "client=委托人\ncounterparty=相对方"
    @State private var checklist = "当事人完整, 金额一致, 法条格式, 免责提示"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("新建交付配方")
                .font(.system(size: 15, weight: .semibold))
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
    }
}
