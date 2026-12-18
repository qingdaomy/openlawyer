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
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("不用填表。直接告诉小媒要什么，它会用你的资料生成，并把结果发回对话。")
                        .scaledFont(size: 10.5)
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
                    detail: "生成 Tailscale 公网 HTTPS 页面，并配一张带二维码的海报"
                ) {
                    send("帮我做一个对外展示的律师个人 H5 页面，带服务方向、服务流程和联系方式。")
                }

                if !state.deliverables.isEmpty {
                    Text("已生成")
                        .scaledFont(size: 12, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    ForEach(state.deliverables) { item in
                        HStack(spacing: 10) {
                            if (item.type == "poster" || item.type == "h5"),
                               let path = item.path, !path.isEmpty {
                                RemoteImage(path: path, maxWidth: 54, maxHeight: 68)
                            } else {
                                Image(systemName: item.type == "h5" ? "safari" : "doc.richtext")
                                    .scaledFont(size: 18)
                                    .foregroundStyle(MTheme.accent)
                                    .frame(width: 36, height: 36)
                                    .background(Circle().fill(MTheme.accent.opacity(0.10)))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .scaledFont(size: 11.5, weight: .medium)
                                    .foregroundStyle(MTheme.text)
                                Text(item.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    .scaledMono(8)
                                    .foregroundStyle(MTheme.muted)
                                if let url = item.url, !url.isEmpty {
                                    Text(url)
                                        .scaledMono(8)
                                        .foregroundStyle(MTheme.accent)
                                        .lineLimit(1)
                                }
                            }
                            Spacer(minLength: 4)
                            VStack(alignment: .trailing, spacing: 6) {
                                if let url = item.url, !url.isEmpty, let destination = URL(string: url) {
                                    Link("打开 H5", destination: destination)
                                        .scaledFont(size: 10, weight: .medium)
                                }
                                if let path = item.path, !path.isEmpty {
                                    Button(item.type == "h5" ? "保存海报" : "下载") {
                                        Task { await download(path) }
                                    }
                                    .scaledFont(size: 10)
                                    .buttonStyle(.bordered)
                                }
                            }
                        }
                        .mCard(padding: 10)
                    }
                }

                Text("生成结果会回到群聊或小媒对话，并自动汇总到这里。")
                    .scaledFont(size: 9.5)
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
                    .scaledFont(size: 16, weight: .medium)
                    .foregroundStyle(tint)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(tint.opacity(0.13)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .scaledFont(size: 13, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text(detail)
                        .scaledFont(size: 10)
                        .foregroundStyle(MTheme.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .scaledFont(size: 10, weight: .semibold)
                    .foregroundStyle(MTheme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .mCard(padding: 13)
        }
        .buttonStyle(.plain)
        .disabled(!state.hubConnected)
    }
}
