import SwiftUI
import OpenLawyerCore

struct MobileDeliverables: View {
    @EnvironmentObject var state: MobileState

    @State private var shareURL: URL?
    @State private var showShare = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("让小媒直接做")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(MTheme.text)
                    Text("不用填表。直接告诉小媒要什么，它会用你的资料生成，并把结果发回对话。")
                        .font(.system(size: 10.5))
                        .foregroundStyle(MTheme.secondary)
                        .lineSpacing(3)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .mCard()

                action(
                    symbol: "photo.on.rectangle",
                    tint: MTheme.purple,
                    title: "做一张专属海报",
                    detail: "用当前内容标题或律师资料生成竖版海报"
                ) {
                    send("帮我做一张律师个人专属海报，用我的姓名、律所和执业方向，风格专业克制。")
                }

                action(
                    symbol: "rectangle.on.rectangle",
                    tint: MTheme.accent,
                    title: "做一份介绍 PPT",
                    detail: "用个人资料生成 16:9 律师介绍演示文稿"
                ) {
                    send("帮我做一份律师个人介绍 PPT，用我的姓名、律所、执业方向和服务内容。")
                }

                action(
                    symbol: "safari",
                    tint: MTheme.green,
                    title: "做一个对外展示 H5",
                    detail: "生成可演示页面，通过 Mac 和 Tailscale 打开"
                ) {
                    send("帮我做一个对外展示的律师个人 H5 页面，带服务方向、服务流程和联系方式。")
                }

                if !state.deliverables.isEmpty {
                    Text("已生成")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(MTheme.text)
                    ForEach(state.deliverables) { item in
                        HStack(spacing: 9) {
                            if item.type == "poster", let path = item.path {
                                RemoteImage(path: path, maxWidth: 44, maxHeight: 56)
                            } else {
                                Image(systemName: item.type == "h5" ? "safari" : "doc.richtext")
                                    .foregroundStyle(MTheme.accent)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(MTheme.text)
                                Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.mono(8))
                                    .foregroundStyle(MTheme.muted)
                                if let url = item.url, !url.isEmpty {
                                    Text(url)
                                        .font(.mono(8))
                                        .foregroundStyle(MTheme.accent)
                                        .lineLimit(1)
                                }
                            }
                            Spacer()
                            if let url = item.url, !url.isEmpty {
                                Link("打开", destination: URL(string: url) ?? URL(string: "https://example.com")!)
                                    .font(.system(size: 10))
                            } else if let path = item.path, !path.isEmpty {
                                Button("下载") { Task { await download(path) } }
                                    .font(.system(size: 10))
                                    .buttonStyle(.bordered)
                            }
                        }
                        .mCard(padding: 10)
                    }
                }

                Text("生成结果会回到群聊或小媒对话，并自动汇总到这里。")
                    .font(.system(size: 9.5))
                    .foregroundStyle(MTheme.muted)
            }
            .padding(14)
        }
        .background(MTheme.bg)
        .navigationTitle("交付物")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await state.loadDeliverables() }
        .sheet(isPresented: $showShare) {
            if let url = shareURL {
                ActivityView(items: [url])
            }
        }
    }

    private func download(_ path: String) async {
        guard let client = state.hubClient else { return }
        do {
            let data = try await client.downloadMedia(path: path)
            let ext = (path as NSString).pathExtension.isEmpty ? "bin" : (path as NSString).pathExtension
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("deliverable-\(Int(Date().timeIntervalSince1970)).\(ext)")
            try data.write(to: url)
            await MainActor.run {
                shareURL = url
                showShare = true
            }
        } catch {
            await MainActor.run { state.show(ToastText: "下载失败") }
        }
    }

    private func send(_ text: String) {
        state.send(text)
        state.tab = .chat
    }

    private func action(
        symbol: String,
        tint: Color,
        title: String,
        detail: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 11) {
                Image(systemName: symbol)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(tint.opacity(0.13)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(MTheme.text)
                    Text(detail)
                        .font(.system(size: 10))
                        .foregroundStyle(MTheme.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(MTheme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mCard(padding: 13)
        }
        .buttonStyle(.plain)
        .disabled(!state.hubConnected)
    }
}
