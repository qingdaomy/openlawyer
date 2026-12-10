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
        .sheet(item: $selectedMessage) { message in
            MessageDetailSheet(
                message: message,
                assistant: state.assistants.first { $0.id == message.assistantId }
            )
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
        if last.contains("审批") || last.contains("预览") || last.contains("确认") {
            return ["先预览", "批准", "驳回"]
        }
        switch assistant.roleKey {
        case "content":
            return ["换一个选题", "直接出文案", "再给 3 个"]
        case "client":
            return ["看客户详情", "先预览", "发跟进消息"]
        case "document":
            return ["直接出稿", "换成律师函", "检查法条"]
        case "schedule":
            return ["排到明天", "加一个提醒", "看本周"]
        case "intel":
            return ["转成选题", "继续跟踪", "只看官方的"]
        default:
            return ["先做第一步", "帮我拆解", "看今日待办"]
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
