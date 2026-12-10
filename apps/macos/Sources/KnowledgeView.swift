import SwiftUI
import OpenLawyerCore

private enum KnowledgeMode: String, CaseIterable, Identifiable {
    case documents = "文档"
    case recipes = "配方"
    case runs = "出稿记录"

    var id: String { rawValue }
}

struct KnowledgeView: View {
    @EnvironmentObject var app: AppState
    @State private var mode: KnowledgeMode = .documents

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(
                    title: "知识",
                    subtitle: "用你自己的文书，生成你自己的风格"
                ) {
                    if mode == .documents {
                        Button {
                            app.showAddDocument = true
                        } label: {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 12, weight: .medium))
                        }
                        .buttonStyle(GhostButtonStyle())
                        .help("导入文档")
                    }
                }

                Picker("", selection: $mode) {
                    ForEach(KnowledgeMode.allCases) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                switch mode {
                case .documents:
                    documentsSection
                case .recipes:
                    recipesSection
                case .runs:
                    runsSection
                }
            }
            .padding(24)
        }
    }

    private var documentsSection: some View {
        Group {
            if app.documents.isEmpty {
                EmptyHint(symbol: "doc.badge.plus", title: "知识库还是空的",
                          detail: "把你的范本、合同、意见书导进来，助理会从中提炼风格")
            } else {
                VStack(spacing: 8) {
                    ForEach(app.documents) { document in
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Text(document.title)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Text(document.type)
                                    .font(.mono(9))
                                    .foregroundStyle(Theme.purple)
                                Spacer()
                                Text(document.createdAt.formatted(date: .numeric, time: .omitted))
                                    .font(.mono(9))
                                    .foregroundStyle(Theme.muted)
                                Button("删除") { app.deleteDocument(document) }
                                    .buttonStyle(DangerButtonStyle())
                            }
                            Text(document.body.replacingOccurrences(of: "\n", with: "  "))
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.secondary)
                                .lineLimit(2)
                            HStack(spacing: 5) {
                                ForEach(document.tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }, id: \.self) { tag in
                                    TagChip(text: tag, tint: Theme.purple)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .panel(padding: 13)
                    }
                }
            }
        }
    }

    private var recipesSection: some View {
        Group {
            if app.recipes.isEmpty {
                EmptyHint(symbol: "square.stack.3d.up", title: "还没有交付配方",
                          detail: "配方 = 场景 + 风格 + 变量 + 质检清单")
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)],
                    alignment: .leading,
                    spacing: 12
                ) {
                    ForEach(app.recipes) { recipe in
                        RecipeCard(recipe: recipe)
                    }
                }
            }
        }
    }

    private var runsSection: some View {
        Group {
            if app.runs.isEmpty {
                EmptyHint(symbol: "clock.arrow.circlepath", title: "还没有出稿记录",
                          detail: "运行任一配方后，记录会出现在这里")
            } else {
                VStack(spacing: 8) {
                    ForEach(app.runs) { run in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(run.recipeName)
                                    .font(.system(size: 13, weight: .medium))
                                    .foregroundStyle(Theme.text)
                                Text("\(run.model) · \(run.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.mono(9))
                                    .foregroundStyle(Theme.muted)
                                Text(run.output.replacingOccurrences(of: "\n", with: " "))
                                    .font(.system(size: 11))
                                    .foregroundStyle(Theme.secondary)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Button("查看") {
                                app.lastOutput = run.output
                                app.lastOutputTitle = run.recipeName
                                app.showOutput = true
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                        .panel(padding: 13)
                    }
                }
            }
        }
    }
}

struct RecipeCard: View {
    let recipe: Recipe
    @EnvironmentObject var app: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(recipe.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Text("\(recipe.scenario) · v\(recipe.version) · \(recipe.variables.count) 个变量")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "doc.text.fill")
                    .font(.system(size: 14))
                    .foregroundStyle(Theme.accent)
            }

            Text(recipe.prompt)
                .font(.system(size: 11))
                .foregroundStyle(Theme.secondary)
                .lineSpacing(3)
                .lineLimit(3)

            HStack(spacing: 5) {
                ForEach(recipe.checklist.prefix(3), id: \.self) { item in
                    TagChip(text: item, tint: Theme.green)
                }
            }

            HStack {
                Spacer()
                Button("运行配方") { app.runRecipe = recipe }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .panel(padding: 14)
        .cardHover()
    }
}
