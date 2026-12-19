import SwiftUI
import OpenLawyerCore

private enum MobileDeliverableFilter: String, CaseIterable, Identifiable {
    case all
    case poster
    case ppt
    case h5

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .poster: return "海报"
        case .ppt: return "PPT"
        case .h5: return "H5"
        }
    }

    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .poster: return "photo.on.rectangle"
        case .ppt: return "rectangle.on.rectangle"
        case .h5: return "safari"
        }
    }

    var tint: Color {
        switch self {
        case .all: return MTheme.accent
        case .poster: return MTheme.purple
        case .ppt: return MTheme.accent
        case .h5: return MTheme.green
        }
    }

    func matches(_ type: String) -> Bool {
        self == .all || rawValue == type
    }
}

struct MobileDeliverables: View {
    @EnvironmentObject var state: MobileState

    private var contentName: String {
        state.assistants.first { $0.roleKey == "content" }?.name ?? "内容助理"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("让\(contentName)直接做")
                        .scaledFont(size: 16, weight: .semibold)
                        .foregroundStyle(MTheme.text)
                    Text("不用填表。直接告诉\(contentName)要什么，它会用你的资料生成，并把结果发回对话。")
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

                NavigationLink {
                    MobileDeliverablesList()
                        .environmentObject(state)
                } label: {
                    HStack(spacing: 11) {
                        Image(systemName: "square.stack.3d.up.fill")
                            .scaledFont(size: 16, weight: .medium)
                            .foregroundStyle(MTheme.accent)
                            .frame(width: 38, height: 38)
                            .background(Circle().fill(MTheme.accent.opacity(0.13)))
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 7) {
                                Text("已生成")
                                    .scaledFont(size: 13, weight: .semibold)
                                    .foregroundStyle(MTheme.text)
                                Text("\(state.deliverables.count) 项")
                                    .scaledMono(9)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(MTheme.accent.opacity(0.12)))
                                    .foregroundStyle(MTheme.accent)
                            }
                            Text("按海报、PPT、H5 分类查看")
                                .scaledFont(size: 10)
                                .foregroundStyle(MTheme.secondary)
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

                Text("生成结果会回到群聊或\(contentName)对话，并在「已生成」里按海报、PPT、H5 分类汇总。")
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

struct MobileDeliverablesList: View {
    @EnvironmentObject var state: MobileState
    @State private var filter: MobileDeliverableFilter = .all
    @State private var shareURL: URL?
    @State private var showShare = false

    private var contentName: String {
        state.assistants.first { $0.roleKey == "content" }?.name ?? "内容助理"
    }

    private var sortedItems: [DeliverableItem] {
        state.deliverables.sorted { $0.createdAt > $1.createdAt }
    }

    private var filteredItems: [DeliverableItem] {
        sortedItems.filter { filter.matches($0.type) }
    }

    private func count(_ filter: MobileDeliverableFilter) -> Int {
        sortedItems.filter { filter.matches($0.type) }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MobileDeliverableFilter.allCases) { item in
                            let selected = filter == item
                            Button {
                                filter = item
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: item.symbol)
                                        .scaledFont(size: 10.5, weight: .semibold)
                                    Text(item.title)
                                        .scaledFont(size: 11.5, weight: selected ? .semibold : .medium)
                                    Text("\(count(item))")
                                        .scaledMono(9)
                                        .opacity(0.8)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(
                                    Capsule().fill(selected ? item.tint.opacity(0.16) : MTheme.panel)
                                )
                                .overlay(
                                    Capsule().stroke(selected ? item.tint.opacity(0.45) : MTheme.border, lineWidth: 1)
                                )
                                .foregroundStyle(selected ? MTheme.text : MTheme.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                if filteredItems.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "square.stack.3d.up")
                            .scaledFont(size: 24, weight: .light)
                            .foregroundStyle(MTheme.muted)
                        Text("还没有\(filter == .all ? "交付物" : filter.title)")
                            .scaledFont(size: 12.5, weight: .medium)
                            .foregroundStyle(MTheme.secondary)
                        Text("在对话里让\(contentName)生成海报、PPT 或 H5，完成后会自动出现在这里")
                            .scaledFont(size: 10.5)
                            .foregroundStyle(MTheme.muted)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 40)
                    .mCard(padding: 14)
                } else {
                    ForEach(filteredItems) { item in
                        row(item)
                    }
                }
            }
            .padding(14)
        }
        .background(MTheme.bg)
        .navigationTitle("已生成")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task { await state.loadDeliverables() }
        .refreshable { await state.loadDeliverables(force: true) }
        .sheet(isPresented: $showShare) {
            if let url = shareURL {
                ActivityView(items: [url])
            }
        }
    }

    private func row(_ item: DeliverableItem) -> some View {
        HStack(spacing: 10) {
            if (item.type == "poster" || item.type == "h5"),
               let path = item.path, !path.isEmpty {
                RemoteImage(path: path, maxWidth: 54, maxHeight: 68)
            } else {
                Image(systemName: item.type == "h5" ? "safari" : (item.type == "poster" ? "photo.on.rectangle" : "rectangle.on.rectangle"))
                    .scaledFont(size: 18)
                    .foregroundStyle(MTheme.accent)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(MTheme.accent.opacity(0.10)))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .scaledFont(size: 11.5, weight: .medium)
                    .foregroundStyle(MTheme.text)
                    .lineLimit(2)
                Text("\(typeLabel(item.type)) · \(item.createdAt.formatted(date: .abbreviated, time: .shortened))")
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
        .contentShape(Rectangle())
        .mCard(padding: 10)
        .contextMenu {
            Button(role: .destructive) {
                state.deleteDeliverable(item)
            } label: {
                Label("删除", systemImage: "trash")
            }
        }
    }

    private func typeLabel(_ type: String) -> String {
        switch type {
        case "poster": return "海报"
        case "ppt": return "PPT"
        case "h5": return "H5"
        default: return "文件"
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
}
