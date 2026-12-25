import SwiftUI
import AppKit
import OpenLawyerCore

enum WorkbenchGenerationKind: String, Equatable {
    case document
    case contract
    case recipe
    case skill

    var title: String {
        switch self {
        case .document: return "生成文书"
        case .contract: return "生成合同"
        case .recipe: return "创建配方"
        case .skill: return "创建技能"
        }
    }
}

struct WorkbenchGenerationRequest: Identifiable, Equatable {
    let id = UUID()
    let kind: WorkbenchGenerationKind
    let seed: String
}

/// 工作台「生成」类动作：直接在当前工作台弹出文档/合同/配方/技能生成窗口，不跳转到模块首页。
struct WorkbenchGenerationSheet: View {
    @EnvironmentObject var app: AppState
    let request: WorkbenchGenerationRequest

    var body: some View {
        Group {
            switch request.kind {
            case .document:
                DocumentDraftingSheet(reviewRecord: nil, initialFacts: request.seed)
                    .environmentObject(app)
            case .contract:
                WorkbenchContractTemplateSheet(seed: request.seed)
                    .environmentObject(app)
            case .recipe:
                AddRecipeSheet(initialIdea: request.seed)
                    .environmentObject(app)
            case .skill:
                CustomSkillEditor(existing: nil, initialIdea: request.seed, autoGenerateFromIdea: true)
                    .environmentObject(app)
            }
        }
    }
}

private struct WorkbenchContractTemplateSheet: View {
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    let seed: String

    @State private var query = ""
    @State private var activeTemplate: ContractTemplate?

    private var filteredTemplates: [ContractTemplate] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return app.contractTemplates }
        return app.contractTemplates.filter { item in
            [item.name, item.category, item.summary, item.source].joined(separator: "\n").lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.purple.opacity(0.14))
                    Image(systemName: "signature")
                        .scaledFont(size: 14, weight: .semibold)
                        .foregroundStyle(Theme.purple)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text("生成合同 · 选择合同模板")
                        .scaledFont(size: 15.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Text("选择模板后将直接进入合同生成；工作台输入内容会自动带入「律师补充要求」")
                        .scaledFont(size: 10)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                }
                Spacer()
                Button("关闭") { dismiss() }
                    .buttonStyle(GhostButtonStyle())
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Theme.panel)

            Divider().overlay(Theme.border)

            VStack(alignment: .leading, spacing: 10) {
                if !seed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "text.quote")
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.accent)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("已带入工作台输入内容")
                                .scaledFont(size: 10.5, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            Text(String(seed.prefix(180)) + (seed.count > 180 ? "…" : ""))
                                .scaledFont(size: 10)
                                .foregroundStyle(Theme.secondary)
                                .lineLimit(3)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.accent.opacity(0.07)))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.accent.opacity(0.25), lineWidth: 1))
                }

                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .scaledFont(size: 11)
                        .foregroundStyle(Theme.muted)
                    TextField("搜索合同模板：名称、类别或关键词，例如：买卖、租赁、劳动、股权…", text: $query)
                        .textFieldStyle(.plain)
                        .scaledFont(size: 11.5)
                        .foregroundStyle(Theme.text)
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .scaledFont(size: 11)
                                .foregroundStyle(Theme.muted)
                        }
                        .buttonStyle(.plain)
                    }
                    Text("\(filteredTemplates.count) / \(app.contractTemplates.count)")
                        .scaledMono(8.5)
                        .foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border, lineWidth: 1))

                if filteredTemplates.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .scaledFont(size: 24, weight: .light)
                            .foregroundStyle(Theme.muted)
                        Text("没有匹配的合同模板")
                            .scaledFont(size: 12.5, weight: .semibold)
                            .foregroundStyle(Theme.text)
                        Text("可以换个关键词，或到「办案 → 合同」导入自己的合同范本。")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(
                            columns: [GridItem(.adaptive(minimum: 280), spacing: 12, alignment: .top)],
                            alignment: .leading,
                            spacing: 12
                        ) {
                            ForEach(filteredTemplates) { template in
                                contractCard(template)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .padding(18)
        }
        .frame(width: 1020, height: 720)
        .background(Theme.bg)
        .sheet(item: $activeTemplate) { template in
            ContractComposeSheet(template: template, initialBrief: seed)
                .environmentObject(app)
        }
    }

    private func contractCard(_ template: ContractTemplate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(template.name)
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(Theme.text)
                        .lineLimit(2)
                    Text(template.category)
                        .scaledMono(8.5)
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
            HStack(spacing: 9) {
                Label("\(template.sections.count) 条", systemImage: "list.number")
                Label("\(template.fields.count) 项", systemImage: "square.and.pencil")
                Spacer()
            }
            .scaledMono(8.5)
            .foregroundStyle(Theme.muted)
            Button("使用此模板生成合同") {
                activeTemplate = template
            }
            .buttonStyle(PrimaryButtonStyle())
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .panel(padding: 13)
    }
}
