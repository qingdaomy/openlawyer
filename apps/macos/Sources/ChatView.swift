import SwiftUI
import AppKit
import UniformTypeIdentifiers
import OpenLawyerCore

struct ChatView: View {
    @EnvironmentObject var app: AppState
    @State private var input = ""
    @State private var imageData: Data?
    @State private var imagePreview: NSImage?
    @State private var viewerImage: NSImage?
    @State private var viewerTitle: String = ""
    @State private var mentionQuery: String?
    @FocusState private var inputFocused: Bool

    private var quickPrompts: [String] {
        guard let last = app.threadMessages.last(where: { $0.role == "assistant" }) else {
            return ["帮我看看今天的待办", "客户跟进", "内容选题"]
        }

        let text = last.text

        if text.contains("选择要发布的平台") || text.contains("全部发布 /") {
            return ["全部发布", "抖音", "小红书"]
        }

        if text.contains("还没有可发布的成片") || text.contains("还没有可审的成片") {
            return ["直接进成片", "先出文案", "先不做"]
        }

        if text.contains("标题：") && text.count > 100 && !text.contains("分镜脚本") {
            return ["直接进成片", "自定义片头片尾", "再改一版"]
        }

        if text.contains("已按配方")
            || (text.contains("合同编号") && text.contains("第一条"))
            || (text.contains("第一条") && (text.contains("合同") || text.contains("协议"))) {
            return ["再改一版", "检查合同风险", "先这样"]
        }

        if (text.contains("沿用") && text.contains("文案"))
            || text.contains("直接进成片") || text.contains("先出文案") {
            return ["直接进成片", "先出文案", "先暂停"]
        }
        if text.contains("替换还是") || (text.contains("是指") && text.contains("替换")) {
            return ["对，替换", "不是，各出一条", "先不出这条"]
        }
        if text.contains("审片") && (text.contains("确认") || text.contains("通过")) {
            return ["审片通过", "重做", "先不发布"]
        }
        if text.contains("审片已通过")
            || text.contains("发布已确认")
            || text.contains("发布：内容成片")
            || text.contains("发布审批") {
            return ["确认发布", "稍后发布", "先不发布"]
        }
        if text.contains("可拍") && !text.contains("收到") {
            return ["可拍", "再改一版", "先不拍"]
        }
        if let phrase = quotedReplyPhrase(in: text) {
            return [phrase, "再改一版", "先不"]
        }
        if text.contains("三组") || text.contains("3 组") || text.contains("三个版本") || text.contains("3 个版本") {
            return ["用第 1 组", "用第 2 组", "用第 3 组"]
        }
        if text.contains("逐字稿") || text.contains("分镜") || text.contains("第二版") || text.contains("第一版") {
            return ["确认这版", "再改一版", "先不拍"]
        }
        if text.contains("确认文案") || (text.contains("文案") && text.contains("确认")) {
            return ["确认文案", "再改一版", "先看分镜"]
        }
        if text.contains("您是指") || text.contains("是指") || text.contains("是不是") || text.contains("是否")
            || text.contains("对吗") || text.contains("回复我") || text.contains("吗？") {
            return ["对，立刻做", "不是，我再说明", "先算了"]
        }
        if text.contains("选题") && (text.contains("1.") || text.contains("第 1")) {
            return ["按第 1 条做视频", "换一批", "先不拍"]
        }
        if text.contains("成片") || text.contains("审片") {
            return ["确认成片", "重做", "先不发布"]
        }
        if text.contains("补充") || text.contains("具体") || text.contains("没太清楚") {
            return ["我再补充一下", "先看客户", "稍后再说"]
        }
        return ["继续", "帮我拆成步骤", "先看今日待办"]
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Theme.border)
            if let production = app.production {
                productionCard(production)
                Divider().overlay(Theme.border)
            }
            messageList
            composer
        }
        .background(Theme.bg)
        .overlay {
            if let viewerImage {
                ImagePreviewOverlay(image: viewerImage, title: viewerTitle) {
                    self.viewerImage = nil
                }
                .zIndex(10)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(app.chatThread == "group" ? "群聊 · 总控" : (app.assistants.first { $0.id == app.chatThread }?.name ?? "单聊"))
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.text)
                Text(app.chatThread == "group"
                     ? "总控统一跟进 · @助理可点名 · 发送、发布、交付前都会先给你预览"
                     : "只和该助理对话 · 反馈与任务留在这个线程")
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.muted)
            }
            Spacer()
            if app.chatThread != "group" {
                Button("群聊") { app.openChat(threadId: "group") }
                    .buttonStyle(GhostButtonStyle())
            }
            HStack(spacing: 6) {
                ForEach(app.assistants.filter { $0.enabled }) { assistant in
                    Button {
                        appendMention(assistant)
                    } label: {
                        AssistantAvatar(assistant: assistant, size: 22)
                    }
                    .buttonStyle(.plain)
                    .help("点一下 @\(assistant.name)")
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
    }

    private func productionCard(_ production: AppState.ProductionState) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "film")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.amber)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.amber.opacity(0.14)))

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("内容助理正在制作成片")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Text("预计 \(AppState.timeString(production.eta))")
                        .font(.mono(9))
                        .foregroundStyle(Theme.muted)
                }
                ProgressView(value: production.progress)
                    .tint(Theme.amber)
                Text(production.stage)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.secondary)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 10)
        .background(Theme.panel)
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 16) {
                    ForEach(app.threadMessages) { message in
                        messageRow(message)
                    }

                    if app.isThinking {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text("助理正在处理…")
                                .font(.system(size: 11))
                                .foregroundStyle(Theme.secondary)
                        }
                        .padding(.leading, 4)
                    }

                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }
            .onChange(of: app.threadMessages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: app.isThinking) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onAppear {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    @ViewBuilder
    private func messageRow(_ message: ChatMessage) -> some View {
        if message.role == "user" {
            HStack(spacing: 8) {
                Spacer(minLength: 80)
                Text(message.text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.text)
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Theme.accent.opacity(0.16))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .stroke(Theme.accent.opacity(0.22), lineWidth: 1)
                    )

                lawyerAvatar
            }
        } else {
            HStack(alignment: .top, spacing: 10) {
                if let assistant = assistantFor(message) {
                    AssistantAvatar(assistant: assistant, size: 26)
                }
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Text(assistantFor(message)?.name ?? "助理")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.secondary)
                        Text(message.createdAt.formatted(date: .omitted, time: .shortened))
                            .font(.mono(9))
                            .foregroundStyle(Theme.muted)
                    }
                    Text(message.text)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Theme.text)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(Theme.panel)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(Theme.border, lineWidth: 1)
                        )
                        .contextMenu {
                            Button {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(message.text, forType: .string)
                                app.showToast("已复制")
                            } label: {
                                Label("复制", systemImage: "doc.on.doc")
                            }
                            Button {
                                app.exportPDF(
                                    title: assistantFor(message)?.name == "小文" ? "法律文书" : "对话记录",
                                    body: message.text
                                )
                            } label: {
                                Label("导出 PDF", systemImage: "doc.richtext")
                            }
                        }

                    if let path = message.mediaPath {
                        if message.mediaKind == "image", let image = NSImage(contentsOfFile: path) {
                            Button {
                                viewerTitle = (path as NSString).lastPathComponent
                                viewerImage = image
                            } label: {
                                Image(nsImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 320, maxHeight: 240)
                                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                                    .overlay(alignment: .bottomTrailing) {
                                        Text("点击放大")
                                            .font(.system(size: 9))
                                            .foregroundStyle(.white.opacity(0.85))
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 3)
                                            .background(Capsule().fill(.black.opacity(0.45)))
                                            .padding(6)
                                    }
                            }
                            .buttonStyle(.plain)
                            .help("打开原图")
                        } else if message.mediaKind == "file" {
                            Button {
                                NSWorkspace.shared.open(URL(fileURLWithPath: path))
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "doc.richtext")
                                        .foregroundStyle(Theme.accent)
                                    Text("打开文件")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Theme.text)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(Theme.panelAlt)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        } else if message.mediaKind == "video" {
                            Button {
                                NSWorkspace.shared.open(URL(fileURLWithPath: path))
                            } label: {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(Theme.panelAlt)
                                    VStack(spacing: 6) {
                                        Image(systemName: "play.rectangle.fill")
                                            .font(.system(size: 26))
                                            .foregroundStyle(Theme.accent)
                                        Text("成片已生成 · 点击预览")
                                            .font(.system(size: 10))
                                            .foregroundStyle(Theme.secondary)
                                    }
                                }
                                .frame(width: 300, height: 170)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .stroke(Theme.border, lineWidth: 1)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                Spacer(minLength: 60)
            }
        }
    }

    private var lawyerAvatar: some View {
        Group {
            if let avatar = ProfileStore.loadAvatar() {
                Image(nsImage: avatar)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 26, height: 26)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(Theme.panelAlt)
                    .frame(width: 26, height: 26)
                    .overlay(
                        Image(systemName: "person")
                            .font(.system(size: 11))
                            .foregroundStyle(Theme.muted)
                    )
            }
        }
    }

    private func assistantFor(_ message: ChatMessage) -> Assistant? {
        guard let id = message.assistantId else { return nil }
        return app.assistants.first { $0.id == id }
    }

    private var composer: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                ForEach(quickPrompts, id: \.self) { prompt in
                    Button(prompt) {
                        app.send(prompt)
                    }
                    .buttonStyle(GhostButtonStyle())
                    .disabled(app.isThinking)
                }
                Spacer()
            }
            .padding(.horizontal, 22)

            if let imagePreview {
                HStack(spacing: 8) {
                    Image(nsImage: imagePreview)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Button("移除图片") {
                        imageData = nil
                        self.imagePreview = nil
                    }
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.red)
                    Spacer()
                }
                .padding(.horizontal, 22)
            }

            if mentionQuery != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(mentionMatches) { assistant in
                            Button("@\(assistant.name)") {
                                insertMention(assistant)
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 22)
                }
            }

            HStack(spacing: 10) {
                Button {
                    pickImage()
                } label: {
                    Image(systemName: "photo")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.panel))
                }
                .buttonStyle(.plain)
                .help("添加图片")

                TextField(
                    app.chatThread == "group"
                        ? "输入 @小媒 可指定助理，或直接说需求…"
                        : "给 \(app.assistants.first { $0.id == app.chatThread }?.name ?? "助理") 发消息…",
                    text: $input,
                    axis: .vertical
                )
                    .lineLimit(1...4)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5))
                    .foregroundStyle(Theme.text)
                    .onSubmit(send)
                    .focused($inputFocused)
                    .onChange(of: input) { _, value in
                        updateMention(value)
                    }

                Button {
                    send()
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(Color(hex: 0x0B0D12))
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.accent))
                }
                .buttonStyle(.plain)
                .disabled((input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && imageData == nil) || app.isThinking)
                .opacity((input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && imageData == nil) ? 0.4 : 1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Theme.panel)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .stroke(Theme.border, lineWidth: 1)
            )
            .padding(.horizontal, 22)
            .padding(.bottom, 18)
        }
        .padding(.top, 10)
        .background(Theme.bg)
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty || imageData != nil, !app.isThinking else { return }
        let image = imageData
        input = ""
        imageData = nil
        imagePreview = nil
        app.send(text, imageData: image)
    }

    private func quotedReplyPhrase(in text: String) -> String? {
        let patterns = [
            "回复[^「“\"]*[「“\"]([^」”\"]+)[」”\"]",
            "回复我[^「“\"]*[「“\"]([^」”\"]+)[」”\"]"
        ]
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(text.startIndex..., in: text)
            guard let match = regex.firstMatch(in: text, range: range),
                  match.numberOfRanges > 1,
                  let captured = Range(match.range(at: 1), in: text) else { continue }
            return String(text[captured])
        }
        return nil
    }

    private var mentionMatches: [Assistant] {
        guard let query = mentionQuery else { return [] }
        if query.isEmpty { return app.assistants }
        return app.assistants.filter {
            $0.name.contains(query) || $0.roleKey.contains(query.lowercased()) || $0.tagline.contains(query)
        }
    }

    private func updateMention(_ value: String) {
        guard let at = value.lastIndex(of: "@") else {
            mentionQuery = nil
            return
        }
        let tail = value[value.index(after: at)...]
        if tail.contains(" ") || tail.contains("\n") || tail.count > 12 {
            mentionQuery = nil
            return
        }
        mentionQuery = String(tail)
    }

    private func appendMention(_ assistant: Assistant) {
        if !input.isEmpty && !input.hasSuffix(" ") { input += " " }
        input += "@\(assistant.name) "
        mentionQuery = nil
        inputFocused = true
    }

    private func insertMention(_ assistant: Assistant) {
        if let at = input.lastIndex(of: "@") {
            input = String(input[..<at])
        }
        input += "@\(assistant.name) "
        mentionQuery = nil
    }

    private func pickImage() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url, let data = try? Data(contentsOf: url) {
            let image = NSImage(data: data)
            imagePreview = image

            if let image,
               let tiff = image.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8]) {
                imageData = jpeg
            } else {
                imageData = data
            }
        }
    }
}
