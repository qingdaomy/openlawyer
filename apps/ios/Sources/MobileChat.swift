import SwiftUI
import UIKit
import AVKit
import PhotosUI
import OpenLawyerCore

struct MobileChat: View {
    let assistant: Assistant
    var isGroup: Bool = false
    @EnvironmentObject var state: MobileState
    @State private var input = ""
    @State private var selectedMessage: ChatMessage?
    @State private var selectedImage: PhotosPickerItem?
    @State private var imageData: Data?
    @State private var imagePreview: UIImage?
    @State private var showAssistants = false
    @State private var previewURL: URL?
    @State private var showPreview = false
    @State private var previewImage: UIImage?
    @State private var shareFile: URL?
    @State private var showShareFile = false

    var body: some View {
        VStack(spacing: 0) {
            statusStrip

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(state.threadMessages) { message in
                            row(message)
                        }
                        if state.isThinking {
                            HStack(spacing: 7) {
                                ProgressView().controlSize(.small)
                                Text("\(assistant.name) 正在处理…")
                                    .font(.system(size: 11))
                                    .foregroundStyle(MTheme.secondary)
                            }
                        }
                        Color.clear.frame(height: 1).id("bottom")
                    }
                    .padding(14)
                }
                .onChange(of: state.threadMessages.count) { _, _ in
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                .onChange(of: state.isThinking) { _, _ in
                    withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
            }

            composer
        }
        .background(MTheme.bg)
        .navigationTitle(isGroup ? "群聊 · 总控" : assistant.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if isGroup {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAssistants = true
                    } label: {
                        Image(systemName: "person.3")
                    }
                }
            }
        }
        .sheet(isPresented: $showAssistants) {
            AssistantListSheet()
                .environmentObject(state)
        }
        .sheet(isPresented: $showPreview) {
            if let url = previewURL {
                NavigationStack {
                    VideoPlayer(player: AVPlayer(url: url))
                        .ignoresSafeArea()
                        .toolbar {
                            Button("关闭") { showPreview = false }
                        }
                }
            }
        }
        .onAppear {
            state.chatThread = isGroup ? "group" : assistant.id
            state.selectedAssistantID = assistant.id
        }
        .sheet(item: Binding(
            get: { previewImage.map { PreviewImageBox(image: $0) } },
            set: { if $0 == nil { previewImage = nil } }
        )) { box in
            ImageViewerSheet(image: box.image)
        }
        .sheet(isPresented: $showShareFile) {
            if let shareFile {
                ActivityView(items: [shareFile])
            }
        }
        .sheet(item: $selectedMessage) { message in
            MessageDetailSheet(
                message: message,
                assistant: state.assistants.first { $0.id == message.assistantId }
            )
        }
    }

    private func downloadAndShare(_ path: String) async {
        guard let client = HubClient(baseURL: state.hubURL, token: state.hubToken) else { return }
        do {
            let data = try await client.downloadMedia(path: path)
            let ext = (path as NSString).pathExtension.isEmpty ? "bin" : (path as NSString).pathExtension
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("chat-\(Int(Date().timeIntervalSince1970)).\(ext)")
            try data.write(to: url)
            await MainActor.run {
                shareFile = url
                showShareFile = true
            }
        } catch {
            await MainActor.run { state.toast = "文件下载失败" }
        }
    }

    private func previewVideo(path: String) {
        guard let client = HubClient(baseURL: state.hubURL, token: state.hubToken) else { return }
        Task {
            do {
                let data = try await client.downloadMedia(path: path)
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("preview.mp4")
                try data.write(to: url)
                self.previewURL = url
                self.showPreview = true
            } catch {
                state.toast = "成片下载失败：\(error.localizedDescription)"
            }
        }
    }

    private var statusStrip: some View {
        HStack(alignment: .top, spacing: 8) {
            MAvatar(assistant: assistant, size: 22)
            VStack(alignment: .leading, spacing: 2) {
                Text("正在做 · \(assistant.currentTask.isEmpty ? "待命中" : assistant.currentTask)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(MTheme.text)
                    .lineLimit(1)
                Text("接下来：\(assistant.nextTask.isEmpty ? "等待你的指令" : assistant.nextTask)")
                    .font(.mono(9))
                    .foregroundStyle(MTheme.muted)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if assistant.trustLevel == .auto {
                Text("自动")
                    .font(.mono(8))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(MTheme.green.opacity(0.14)))
                    .foregroundStyle(MTheme.green)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(MTheme.panel)
        .overlay(alignment: .bottom) {
            Rectangle().fill(MTheme.border).frame(height: 1)
        }
    }

    @ViewBuilder
    private func row(_ message: ChatMessage) -> some View {
        if message.role == "user" {
            HStack {
                Spacer(minLength: 40)
                Text(message.text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(MTheme.text)
                    .lineSpacing(4)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(MTheme.accent.opacity(0.17))
                    )
                    .onTapGesture { selectedMessage = message }
                    .contextMenu {
                        Button {
                            UIPasteboard.general.string = message.text
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                        }
                        ShareLink(item: message.text) {
                            Label("分享", systemImage: "square.and.arrow.up")
                        }
                    }
            }
        } else {
            HStack(alignment: .top, spacing: 8) {
                if let author = state.assistants.first(where: { $0.id == message.assistantId }) {
                    MAvatar(assistant: author, size: 24)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(state.assistants.first(where: { $0.id == message.assistantId })?.name ?? "助理")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(MTheme.secondary)
                    Text(message.text)
                        .font(.system(size: 12.5))
                        .foregroundStyle(MTheme.text)
                        .lineSpacing(5)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(MTheme.panel)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(MTheme.border, lineWidth: 1)
                        )
                        .onTapGesture { selectedMessage = message }
                        .contextMenu {
                            Button {
                                UIPasteboard.general.string = message.text
                            } label: {
                                Label("复制", systemImage: "doc.on.doc")
                            }
                            ShareLink(item: message.text) {
                                Label("分享", systemImage: "square.and.arrow.up")
                            }
                        }

                    if let path = message.mediaPath, message.mediaKind == "image" {
                        RemoteImage(path: path) { image in
                            previewImage = image
                        }
                    } else if let path = message.mediaPath, message.mediaKind == "file" {
                        Button {
                            Task { await downloadAndShare(path) }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "doc.richtext")
                                Text("打开 / 分享文件")
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(MTheme.accent.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }

                    if let path = message.mediaPath, message.mediaKind == "video" {
                        Button {
                            previewVideo(path: path)
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: "play.rectangle.fill")
                                Text("预览成片")
                            }
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(MTheme.accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(Capsule().fill(MTheme.accent.opacity(0.12)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer(minLength: 30)
            }
        }
    }

    private var quickReplies: [String] {
        let last = state.threadMessages.last(where: { $0.role == "assistant" })?.text ?? ""

        if last.contains("选择要发布的平台") || last.contains("全部发布 /") {
            return ["全部发布", "抖音", "小红书"]
        }
        if last.contains("还没有可发布的成片") || last.contains("还没有可审的成片") {
            return ["直接进成片", "先出文案", "先不做"]
        }
        if last.contains("标题：") && last.count > 100 && !last.contains("分镜脚本") {
            return ["直接进成片", "自定义片头片尾", "再改一版"]
        }
        if last.contains("已按配方")
            || (last.contains("合同编号") && last.contains("第一条")) {
            return ["再改一版", "检查合同风险", "先这样"]
        }
        if (last.contains("沿用") && last.contains("文案"))
            || last.contains("直接进成片") || last.contains("先出文案") {
            return ["直接进成片", "先出文案", "先暂停"]
        }
        if last.contains("替换还是") || (last.contains("是指") && last.contains("替换")) {
            return ["对，替换", "不是，各出一条", "先不出这条"]
        }
        if last.contains("审片") && (last.contains("确认") || last.contains("通过")) {
            return ["审片通过", "重做", "先不发布"]
        }
        if last.contains("审片已通过")
            || last.contains("发布已确认")
            || last.contains("发布：内容成片") {
            return ["确认发布", "稍后发布", "先不发布"]
        }
        if last.contains("可拍") && !last.contains("收到") {
            return ["可拍", "再改一版", "先不拍"]
        }
        if last.contains("三组") || last.contains("3 组")
            || last.contains("三个版本") || last.contains("3 个版本") {
            return ["用第 1 组", "用第 2 组", "用第 3 组"]
        }
        if last.contains("逐字稿") || last.contains("分镜")
            || last.contains("第二版") || last.contains("第一版") {
            return ["确认这版", "再改一版", "先不拍"]
        }
        if last.contains("确认文案") || (last.contains("文案") && last.contains("确认")) {
            return ["确认文案", "再改一版", "先看分镜"]
        }
        if last.contains("您是指") || last.contains("是指") || last.contains("是不是")
            || last.contains("是否") || last.contains("对吗") || last.contains("吗？") {
            return ["对，立刻做", "不是，我再说明", "先算了"]
        }
        if last.contains("选题") && (last.contains("1.") || last.contains("第 1")) {
            return ["按第 1 条做视频", "换一批", "先不拍"]
        }
        if last.contains("成片") || last.contains("审片") {
            return ["确认成片", "重做", "先不发布"]
        }
        if last.contains("补充") || last.contains("具体") || last.contains("没太清楚") {
            return ["我再补充一下", "先看客户", "稍后再说"]
        }

        switch assistant.roleKey {
        case "content": return ["直接出文案", "再给 3 个选题", "换一个角度"]
        case "client": return ["看客户详情", "先预览", "发跟进消息"]
        case "document": return ["直接出稿", "检查法条", "再改一版"]
        case "schedule": return ["排到明天", "加一个提醒", "看本周"]
        case "intel": return ["转成选题", "继续跟踪", "只看官方的"]
        default: return ["先做第一步", "帮我拆解", "看今日待办"]
        }
    }

    private var composer: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 7) {
                    ForEach(quickReplies, id: \.self) { prompt in
                        Button(prompt) { state.send(prompt) }
                            .font(.system(size: 11))
                            .foregroundStyle(MTheme.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(MTheme.panel))
                            .overlay(Capsule().stroke(MTheme.border, lineWidth: 1))
                            .disabled(state.isThinking)
                    }
                }
                .padding(.horizontal, 14)
            }

            if let imagePreview {
                HStack(spacing: 8) {
                    Image(uiImage: imagePreview)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Button("移除图片") {
                        self.imageData = nil
                        self.imagePreview = nil
                        self.selectedImage = nil
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(MTheme.red)
                    Spacer()
                }
                .padding(.horizontal, 14)
            }

            HStack(spacing: 8) {
                PhotosPicker(selection: $selectedImage, matching: .images) {
                    Image(systemName: "photo")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(MTheme.accent)
                        .frame(width: 32, height: 32)
                        .background(Circle().fill(MTheme.panel))
                }
                .onChange(of: selectedImage) { _, item in
                    Task {
                        guard let data = try? await item?.loadTransferable(type: Data.self) else { return }
                        let compressed = compressImage(data)
                        self.imageData = compressed
                        self.imagePreview = UIImage(data: compressed ?? data)
                    }
                }

                TextField("告诉\(assistant.name)你要做什么…", text: $input, axis: .vertical)
                    .lineLimit(1...4)
                    .font(.system(size: 12.5))
                    .foregroundStyle(MTheme.text)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(MTheme.panel)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(MTheme.border, lineWidth: 1)
                    )

                Button {
                    let text = input
                    let image = imageData
                    input = ""
                    imageData = nil
                    imagePreview = nil
                    selectedImage = nil
                    state.send(text, imageData: image)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(hex: 0x0B0D12))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(MTheme.accent))
                }
                .disabled((input.trimmingCharacters(in: .whitespaces).isEmpty && imageData == nil) || state.isThinking)
                .opacity((input.trimmingCharacters(in: .whitespaces).isEmpty && imageData == nil) ? 0.45 : 1)
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
        .padding(.top, 6)
        .background(MTheme.bg)
    }
}


struct MessageDetailSheet: View {
    let message: ChatMessage
    let assistant: Assistant?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        if let assistant {
                            MAvatar(assistant: assistant, size: 32)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(assistant?.name ?? (message.role == "user" ? "我" : "助理"))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(MTheme.text)
                            Text(message.createdAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.mono(9))
                                .foregroundStyle(MTheme.muted)
                        }
                        Spacer()
                        Text(message.role == "user" ? "我的输入" : "助理输出")
                            .font(.mono(9))
                            .foregroundStyle(MTheme.muted)
                    }

                    Divider().overlay(MTheme.border)

                    Text(message.text)
                        .font(.system(size: 13))
                        .foregroundStyle(MTheme.text)
                        .lineSpacing(6)
                        .textSelection(.enabled)
                }
                .padding(20)
            }
            .background(MTheme.bg)
            .navigationTitle("消息详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: message.text) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
        }
    }
}


private func compressImage(_ data: Data) -> Data? {
    guard let image = UIImage(data: data) else { return nil }
    let maxSide: CGFloat = 1280
    let scale = min(1, maxSide / max(image.size.width, image.size.height))
    let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
    return UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.7) { _ in
        image.draw(in: CGRect(origin: .zero, size: size))
    }
}


struct AssistantListSheet: View {
    @EnvironmentObject var state: MobileState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(state.assistants) { assistant in
                HStack(spacing: 10) {
                    MAvatar(assistant: assistant, size: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(assistant.name)
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(MTheme.text)
                        Text(assistant.currentTask.isEmpty ? assistant.tagline : assistant.currentTask)
                            .font(.system(size: 10))
                            .foregroundStyle(MTheme.muted)
                            .lineLimit(1)
                    }
                    Spacer()
                    Text(assistant.trustLevel.label)
                        .font(.mono(9))
                        .foregroundStyle(MTheme.secondary)
                }
                .listRowBackground(MTheme.panel)
            }
            .scrollContentBackground(.hidden)
            .background(MTheme.bg)
            .navigationTitle("助理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
