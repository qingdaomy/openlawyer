import SwiftUI
import OpenLawyerCore

struct MobileKnowledge: View {
    @EnvironmentObject var state: MobileState
    @State private var query = ""
    @State private var results: [LegalSearchResult] = []
    @State private var loading = false
    @State private var searched = false
    @State private var errorText = ""

    private let examples = ["竞业限制", "试用期", "房屋租赁", "民间借贷"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    TextField("搜索法条或法规名，例如：竞业限制", text: $query)
                        .textFieldStyle(.roundedBorder)
                        .submitLabel(.search)
                        .onSubmit { search() }
                    Button(loading ? "查询中…" : "检索") { search() }
                        .buttonStyle(.borderedProminent)
                        .tint(MTheme.accent)
                        .disabled(loading || query.trimmingCharacters(in: .whitespaces).isEmpty)
                }

                if !state.hubConnected {
                    Text("未连接 Mac。法规库在 Mac 本地，需要 Hub 在线才能查询。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MTheme.amber)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .mCard(padding: 12)
                }

                if !searched {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("常用查询")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(MTheme.text)
                        HStack(spacing: 6) {
                            ForEach(examples, id: \.self) { item in
                                Button(item) {
                                    query = item
                                    search()
                                }
                                .font(.system(size: 10))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .background(Capsule().fill(MTheme.panelAlt))
                                .foregroundStyle(MTheme.secondary)
                                .buttonStyle(.plain)
                            }
                        }
                        Text("查询走 Mac 上的离线法规库，不把问题发到第三方。")
                            .font(.system(size: 9.5))
                            .foregroundStyle(MTheme.muted)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()
                }

                if !errorText.isEmpty {
                    Text(errorText)
                        .font(.system(size: 10.5))
                        .foregroundStyle(MTheme.red)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .mCard(padding: 12)
                }

                if searched && results.isEmpty && !loading && errorText.isEmpty {
                    Text("没有匹配的法条。换一个关键词，或在 Mac 知识库确认法规库已安装。")
                        .font(.system(size: 11))
                        .foregroundStyle(MTheme.muted)
                        .frame(maxWidth: .infinity, minHeight: 110)
                        .mCard()
                }

                ForEach(results) { article in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 7) {
                            Text(article.lawName)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MTheme.text)
                            Text(article.articleNo)
                                .font(.mono(9))
                                .foregroundStyle(MTheme.accent)
                            Spacer()
                            Text(article.status)
                                .font(.mono(8))
                                .foregroundStyle(MTheme.muted)
                        }
                        Text(article.text)
                            .font(.system(size: 11.5))
                            .foregroundStyle(MTheme.secondary)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                        HStack {
                            Spacer()
                            Button {
                                UIPasteboard.general.string = "\(article.lawName) \(article.articleNo)\n\(article.text)"
                                state.show(ToastText: "已复制法条")
                            } label: {
                                Label("复制", systemImage: "doc.on.doc")
                                    .font(.system(size: 10))
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .mCard()
                }

                if searched && !results.isEmpty {
                    Text("来源：Mac 离线法规库 · 引用前请核对现行有效版本")
                        .font(.system(size: 9))
                        .foregroundStyle(MTheme.muted)
                }
            }
            .padding(14)
        }
        .background(MTheme.bg)
        .navigationTitle("法律知识库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private func search() {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let client = state.hubClient else { return }
        loading = true
        searched = true
        errorText = ""
        Task {
            do {
                let items = try await client.searchLegal(query: trimmed)
                await MainActor.run {
                    results = items
                    loading = false
                }
            } catch {
                await MainActor.run {
                    results = []
                    loading = false
                    errorText = "查询失败：\(error.localizedDescription)"
                }
            }
        }
    }
}
