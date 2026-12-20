import SwiftUI
import OpenLawyerCore

/// 律师自定义技能编辑器：创建或修改自己的私有技能规范。
struct CustomSkillEditor: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss

    let existing: CustomSkill?

    @State private var name: String = ""
    @State private var summary: String = ""
    @State private var bodyText: String = ""
    @State private var loaded = false

    private var isEditing: Bool { existing != nil }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider().overlay(Theme.border)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    field(
                        title: "技能名称",
                        hint: "必填，例如：交通事故人伤索赔清单、民间借贷利息复核"
                    ) {
                        TextField("给技能起一个律师一眼能懂的名字", text: $name)
                            .textFieldStyle(.plain)
                            .scaledFont(size: 13, weight: .medium)
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    }

                    field(
                        title: "一句话摘要（可选）",
                        hint: "显示在技能卡片与列表里，说明这个技能解决什么问题"
                    ) {
                        TextField("例如：审查借贷合同利息条款是否超过法定保护上限", text: $summary)
                            .textFieldStyle(.plain)
                            .scaledFont(size: 12.5)
                            .foregroundStyle(Theme.text)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 9)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    }

                    field(
                        title: "技能规范",
                        hint: "必填。描述适用场景、工作步骤、输出格式、必须核对的事项和禁止事项；对话中选中该技能后，会严格按这里的规范执行"
                    ) {
                        ZStack(alignment: .topLeading) {
                            if bodyText.isEmpty {
                                Text(Self.template)
                                    .scaledFont(size: 12)
                                    .foregroundStyle(Theme.muted.opacity(0.65))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 11)
                                    .allowsHitTesting(false)
                            }
                            TextEditor(text: $bodyText)
                                .scaledFont(size: 12)
                                .foregroundStyle(Theme.text)
                                .scrollContentBackground(.hidden)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 5)
                                .frame(minHeight: 300)
                        }
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Theme.panel))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Theme.border, lineWidth: 1))
                    }

                    HStack(spacing: 8) {
                        Button {
                            if bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                bodyText = Self.template
                            }
                            if summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                               !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                summary = "律师自定义技能：\(name.trimmingCharacters(in: .whitespacesAndNewlines))"
                            }
                        } label: {
                            Label("填入规范模板", systemImage: "doc.badge.plus")
                        }
                        .buttonStyle(GhostButtonStyle())
                        .help("填入一份律师工作规范模板，可按自己的经验修改")

                        Spacer()
                        Text("\(bodyText.count) 字")
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                    }
                }
                .padding(20)
            }
            Divider().overlay(Theme.border)
            footer
        }
        .frame(minWidth: 720, idealWidth: 780, minHeight: 620, idealHeight: 700)
        .background(Theme.bg)
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let existing {
                name = existing.name
                summary = existing.summary
                bodyText = existing.body
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(Theme.purple.opacity(0.15))
                Image(systemName: isEditing ? "square.and.pencil" : "plus.circle.fill")
                    .scaledFont(size: 16, weight: .semibold)
                    .foregroundStyle(Theme.purple)
            }
            .frame(width: 38, height: 38)

            VStack(alignment: .leading, spacing: 2) {
                Text(isEditing ? "编辑自定义技能" : "新建自定义技能")
                    .scaledFont(size: 16, weight: .semibold)
                    .foregroundStyle(Theme.text)
                Text("保存为本地私有技能，可在「知识中心 → 技能库 → 我的技能」中查看并一键在对话中使用")
                    .scaledFont(size: 10.5)
                    .foregroundStyle(Theme.secondary)
            }
            Spacer()
            Button("取消") { dismiss() }
                .buttonStyle(GhostButtonStyle())
                .keyboardShortcut(.cancelAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
    }

    private var footer: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .scaledFont(size: 10.5)
                .foregroundStyle(Theme.muted)
            Text("自定义技能仅保存在本机数据库，不上传云端；对话中调用时与内置技能使用同一套防幻觉护栏。")
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button {
                save()
            } label: {
                Label(isEditing ? "保存修改" : "创建技能", systemImage: "checkmark.circle.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!canSave)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func field<Content: View>(
        title: String,
        hint: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .scaledFont(size: 12, weight: .semibold)
                .foregroundStyle(Theme.text)
            Text(hint)
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
                .lineSpacing(2)
            content()
        }
    }

    private func save() {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = bodyText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedBody.isEmpty else { return }
        var skill = existing ?? CustomSkill(name: trimmedName, summary: summary, body: trimmedBody)
        skill.name = trimmedName
        skill.summary = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        skill.body = trimmedBody
        if app.saveCustomSkill(skill) {
            dismiss()
        }
    }

    private static let template = """
    # 适用场景
    - 何时使用本技能：
    - 不适用/应转交其他技能的情形：

    # 必要材料与事实
    1. 
    2. 

    # 工作步骤
    1. 先确认事实与立场，材料不足处列为【待补充材料/待核验】，不得编造。
    2. 
    3. 

    # 输出格式
    - 先给结论摘要，再给逐项分析（问题点 / 依据 / 风险 / 建议）。
    - 涉及法条、案号、金额、期限的，写明依据与计算过程，无法核验的标注【待核验】。

    # 禁止事项
    - 不得虚构法条、案例、案号、当事人、金额或裁判观点。
    - 不得承诺办案结果；不得把当事人主张写成法院认定。
    """
}
