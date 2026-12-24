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
    @State private var activeSkill: AppState.ChatComposerSeed?
    @State private var showTaskHistory = false
    @State private var showAssistantSettings = false
    @State private var taskDeleteTarget: ChatTaskSummary?
    @State private var messageDeleteTarget: ChatMessage?
    @State private var articleSheet: CaseArticleSheetData?
    @State private var articleLoadingID: String?
    @State private var documentAttachments: [ChatAttachment] = []
    @State private var readingAttachment = false
    @State private var attachmentError: String?
    @State private var showContentStylePicker = false
    @State private var selectedCaseIDsByMessage: [String: Set<String>] = [:]
    @FocusState private var inputFocused: Bool

    private var activeTask: ChatTaskSnapshot? {
        app.activeChatTaskSnapshot
    }

    private var quickPrompts: [String] {
        guard let task = activeTask, !task.isAwaitingReply, let last = task.lastReply else {
            return []
        }
        let roleKey = app.assistants.first { $0.id == last.assistantId }?.roleKey
        return ChatQuickReplies.suggestions(for: last, assistantRoleKey: roleKey)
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
        .onAppear { consumeChatSeed() }
        .onChange(of: app.chatSeed?.id) { _, _ in consumeChatSeed() }
        .onChange(of: app.chatThread) { _, newValue in
            if let skill = activeSkill, skill.threadId != newValue {
                activeSkill = nil
            }
        }
        .sheet(isPresented: $showTaskHistory) {
            ChatTaskHistorySheet(threadId: app.chatThread)
                .environmentObject(app)
        }
        .sheet(isPresented: $showAssistantSettings) {
            TeamManageSheet(assistants: app.assistants) { updated in
                app.saveTeam(updated)
            }
        }
        .sheet(item: $articleSheet) { data in
            CaseArticleSheet(title: data.title, text: data.text)
        }
        .sheet(isPresented: $showContentStylePicker) {
            ContentStylePickerSheet()
                .environmentObject(app)
        }
        .alert("删除任务", isPresented: Binding(
            get: { taskDeleteTarget != nil },
            set: { if !$0 { taskDeleteTarget = nil } }
        )) {
            Button("取消", role: .cancel) { taskDeleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = taskDeleteTarget {
                    app.deleteChatTask(threadId: target.threadId, taskId: target.taskId)
                }
                taskDeleteTarget = nil
            }
        } message: {
            Text("确认删除任务「\(taskDeleteTarget?.title ?? "")」？删除后无法恢复。")
        }
        .alert("删除消息", isPresented: Binding(
            get: { messageDeleteTarget != nil },
            set: { if !$0 { messageDeleteTarget = nil } }
        )) {
            Button("取消", role: .cancel) { messageDeleteTarget = nil }
            Button("删除", role: .destructive) {
                if let target = messageDeleteTarget {
                    app.deleteChatMessage(id: target.id)
                }
                messageDeleteTarget = nil
            }
        } message: {
            Text("确认删除这条消息？删除后无法恢复。")
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerTitle
                .frame(maxWidth: .infinity, alignment: .leading)
            headerControls
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 14)
    }

    private var headerTitle: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(app.chatThread == "group" ? "群聊 · 总控" : (app.assistants.first { $0.id == app.chatThread }?.name ?? "单聊"))
                .scaledFont(size: 15, weight: .semibold)
                .foregroundStyle(Theme.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(app.chatThread == "group"
                 ? "总控统一跟进 · @助理可点名 · 发送、发布、交付前都会先给你预览"
                 : "只和该助理对话 · 反馈与任务留在这个线程")
                .scaledFont(size: 10)
                .foregroundStyle(Theme.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var headerControls: some View {
        HStack(spacing: 6) {
            Button {
                app.startNewChatTask(threadId: app.chatThread)
            } label: {
                Label("新任务", systemImage: "plus")
                    .scaledFont(size: 11, weight: .medium)
            }
            .buttonStyle(GhostButtonStyle())
            .help("结束当前任务，开始一个新对话")
            Button {
                showTaskHistory = true
            } label: {
                Label("任务记录", systemImage: "tray.full")
                    .scaledFont(size: 11, weight: .medium)
            }
            .buttonStyle(GhostButtonStyle())
            .help("查看、归档或删除历史任务")
            Button {
                showAssistantSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .scaledFont(size: 12, weight: .medium)
            }
            .buttonStyle(GhostButtonStyle())
            .help("管理助理与改名")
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
        .fixedSize(horizontal: true, vertical: false)
    }

    private func productionCard(_ production: AppState.ProductionState) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "film")
                .scaledFont(size: 13, weight: .medium)
                .foregroundStyle(Theme.amber)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Theme.amber.opacity(0.14)))

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("内容助理正在制作成片")
                        .scaledFont(size: 11.5, weight: .semibold)
                        .foregroundStyle(Theme.text)
                    Spacer()
                    Text("预计 \(AppState.timeString(production.eta))")
                        .scaledMono(9)
                        .foregroundStyle(Theme.muted)
                }
                ProgressView(value: production.progress)
                    .tint(Theme.amber)
                Text(production.stage)
                    .scaledFont(size: 10)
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
                    if app.visibleThreadMessages.isEmpty, !app.isThinking(in: app.chatThread) {
                        VStack(spacing: 10) {
                            Image(systemName: "plus.bubble")
                                .scaledFont(size: 24, weight: .light)
                                .foregroundStyle(Theme.muted)
                            Text("开始一个新任务")
                                .scaledFont(size: 14, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            Text("当前对话只显示这一个任务。历史任务可在「任务记录」中随时打开、归档或删除。")
                                .scaledFont(size: 10.5)
                                .foregroundStyle(Theme.muted)
                                .multilineTextAlignment(.center)
                                .lineSpacing(3)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 90)
                    }

                    ForEach(app.visibleThreadMessages) { message in
                        messageRow(message)
                    }

                    if app.isThinking(in: app.chatThread) {
                        HStack(alignment: .top, spacing: 8) {
                            ProgressView().controlSize(.small)
                            VStack(alignment: .leading, spacing: 5) {
                                Text(app.caseSearchStatus ?? app.thoughtMapStatus ?? "助理正在处理当前任务…")
                                    .scaledFont(size: 11.5)
                                    .foregroundStyle(Theme.secondary)
                                    .lineSpacing(3)
                                if let startedAt = app.caseSearchProgressStartedAt {
                                    CaseSearchCountdownView(startedAt: startedAt)
                                }
                            }
                        }
                        .padding(.leading, 4)
                    }

                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 22)
                .padding(.vertical, 18)
            }
            .onChange(of: app.visibleThreadMessages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("bottom", anchor: .bottom)
                }
            }
            .onChange(of: app.activeChatTaskId) { _, _ in
                proxy.scrollTo("bottom", anchor: .bottom)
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
                Text(displayText(for: message))
                    .scaledFont(size: 12.5)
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
                    .contextMenu {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(displayText(for: message), forType: .string)
                            app.showToast("已复制")
                        } label: {
                            Label("复制", systemImage: "doc.on.doc")
                        }
                        Divider()
                        Button {
                            archiveTask(containing: message)
                        } label: {
                            Label("归档此任务", systemImage: "archivebox")
                        }
                        Button(role: .destructive) {
                            taskDeleteTarget = taskSummary(containing: message)
                        } label: {
                            Label("删除此任务", systemImage: "trash")
                        }
                        Button(role: .destructive) {
                            messageDeleteTarget = message
                        } label: {
                            Label("删除消息", systemImage: "trash")
                        }
                    }
                    .onLongPressGesture(minimumDuration: 0.65, maximumDistance: 8) {
                        archiveTask(containing: message)
                    }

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
                            .scaledFont(size: 11, weight: .semibold)
                            .foregroundStyle(Theme.secondary)
                        Text(message.createdAt.formatted(date: .omitted, time: .shortened))
                            .scaledMono(9)
                            .foregroundStyle(Theme.muted)
                    }
                    if let context = requestContext(for: message) {
                        Text("回复：\(context)")
                            .scaledFont(size: 9.5, weight: .medium)
                            .foregroundStyle(Theme.accent.opacity(0.9))
                            .lineLimit(1)
                    }
                    Group {
                        if MarkdownDocumentExporter.looksLikeMarkdown(message.text) {
                            LegalMarkdownView(markdown: message.text, tint: Theme.accent)
                        } else {
                            Text(message.text)
                                .scaledFont(size: 12.5)
                                .foregroundStyle(Theme.text)
                                .lineSpacing(5)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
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
                            Button {
                                app.exportWord(
                                    title: assistantFor(message)?.name == "小文" ? "法律文书" : "对话记录",
                                    body: message.text
                                )
                            } label: {
                                Label("导出 Word", systemImage: "doc.text")
                            }
                            Button {
                                ThoughtMapWindowPresenter.shared.open(message: message, app: app)
                            } label: {
                                Label("思路脑图", systemImage: "map")
                            }
                            Divider()
                            Button {
                                archiveTask(containing: message)
                            } label: {
                                Label("归档此任务", systemImage: "archivebox")
                            }
                            Button(role: .destructive) {
                                taskDeleteTarget = taskSummary(containing: message)
                            } label: {
                                Label("删除此任务", systemImage: "trash")
                            }
                            Button(role: .destructive) {
                                messageDeleteTarget = message
                            } label: {
                                Label("删除消息", systemImage: "trash")
                            }
                        }
                        .onLongPressGesture(minimumDuration: 0.65, maximumDistance: 8) {
                            archiveTask(containing: message)
                        }

                    assistantActionRow(message)

                    if let items = message.caseItems, !items.isEmpty {
                        caseItemsCard(for: message, items: items)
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
                                            .scaledFont(size: 9)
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
                                        .scaledFont(size: 11)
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
                                            .scaledFont(size: 26)
                                            .foregroundStyle(Theme.accent)
                                        Text("成片已生成 · 点击预览")
                                            .scaledFont(size: 10)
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

    @ViewBuilder
    private func assistantActionRow(_ message: ChatMessage) -> some View {
        if message.text.count >= 60 || !(message.caseItems ?? []).isEmpty {
            HStack(spacing: 8) {
                exportActionButton("复制", symbol: "doc.on.doc", tint: Theme.secondary) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(message.text, forType: .string)
                    app.showToast("已复制")
                }
                exportActionButton("导出 PDF", symbol: "doc.richtext.fill", tint: Theme.amber) {
                    app.exportPDF(
                        title: assistantFor(message)?.name == "小文" ? "法律文书" : "对话记录",
                        body: message.text
                    )
                }
                exportActionButton("导出 Word", symbol: "doc.text.fill", tint: Theme.accent) {
                    app.exportWord(
                        title: assistantFor(message)?.name == "小文" ? "法律文书" : "对话记录",
                        body: message.text
                    )
                }
                exportActionButton("思路脑图", symbol: "map.fill", tint: Theme.purple) {
                    ThoughtMapWindowPresenter.shared.open(message: message, app: app)
                }
                .help("查看本次交付的工作思路脑图；可拖拽调整节点后重新整理")
                Spacer()
            }
            .padding(.top, 2)
        }
    }

    private func exportActionButton(_ title: String, symbol: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(tint)
                Text(title)
                    .scaledFont(size: 11.5, weight: .semibold)
                    .foregroundStyle(Theme.text)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(Theme.panelAlt)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(tint.opacity(0.35), lineWidth: 1)
            )
            .shadow(color: Color.black.opacity(0.06), radius: 3, y: 1)
        }
        .buttonStyle(.plain)
    }

    private func caseItemsCard(for message: ChatMessage, items: [CaseSearchItem]) -> some View {
        let selected = selectedCaseIDsByMessage[message.id] ?? []
        let selectedItems = items.filter { selected.contains($0.id) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label("检索文书 \(items.count) 篇", systemImage: "building.columns")
                    .scaledFont(size: 10.5, weight: .semibold)
                    .foregroundStyle(Theme.secondary)
                Spacer()
                Button(selected.count == items.count ? "取消全选" : "全选") {
                    if selected.count == items.count {
                        selectedCaseIDsByMessage[message.id] = []
                    } else {
                        selectedCaseIDsByMessage[message.id] = Set(items.map(\.id))
                    }
                }
                .buttonStyle(.plain)
                .scaledFont(size: 10, weight: .medium)
                .foregroundStyle(Theme.accent)
                Button {
                    analyzeSelectedCases(for: message, items: selectedItems)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "text.bubble.fill")
                            .scaledFont(size: 9.5)
                        Text("让小文分析所选案例（\(selectedItems.count)）")
                            .scaledFont(size: 10.5, weight: .semibold)
                    }
                    .foregroundStyle(selectedItems.isEmpty ? Theme.muted : Theme.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(selectedItems.isEmpty ? Theme.panelAlt : Theme.accent)
                    )
                }
                .buttonStyle(.plain)
                .disabled(selectedItems.isEmpty)
            }

            VStack(spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HStack(alignment: .top, spacing: 8) {
                        Button {
                            toggleCaseSelection(item.id, messageId: message.id)
                        } label: {
                            Image(systemName: selected.contains(item.id) ? "checkmark.square.fill" : "square")
                                .scaledFont(size: 13, weight: .medium)
                                .foregroundStyle(selected.contains(item.id) ? Theme.accent : Theme.muted)
                                .padding(.top, 2)
                        }
                        .buttonStyle(.plain)
                        .help(selected.contains(item.id) ? "取消选择" : "选择交给小文分析")

                        Button {
                            openCaseArticle(item)
                        } label: {
                            HStack(alignment: .top, spacing: 8) {
                                Text("\(index + 1)")
                                    .scaledMono(8.5)
                                    .foregroundStyle(Theme.muted)
                                    .frame(width: 22, alignment: .trailing)
                                    .padding(.top, 2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.title)
                                        .scaledFont(size: 11.5, weight: .medium)
                                        .foregroundStyle(Theme.text)
                                        .multilineTextAlignment(.leading)
                                        .lineLimit(2)
                                    HStack(spacing: 6) {
                                        if !item.caseNo.isEmpty {
                                            Text(item.caseNo)
                                                .scaledMono(8.5)
                                                .foregroundStyle(Theme.accent)
                                        }
                                        if !item.court.isEmpty {
                                            Text(item.court)
                                                .scaledFont(size: 9.5)
                                                .foregroundStyle(Theme.muted)
                                                .lineLimit(1)
                                        }
                                        if !item.judgmentDate.isEmpty {
                                            Text(item.judgmentDate)
                                                .scaledMono(8.5)
                                                .foregroundStyle(Theme.muted)
                                        }
                                    }
                                }
                                Spacer(minLength: 6)
                                if articleLoadingID == item.id {
                                    ProgressView().controlSize(.mini)
                                } else {
                                    HStack(spacing: 3) {
                                        Text("查看原文")
                                            .scaledFont(size: 9.5, weight: .medium)
                                        Image(systemName: "chevron.right")
                                            .scaledFont(size: 8, weight: .semibold)
                                    }
                                    .foregroundStyle(Theme.accent)
                                    .padding(.top, 2)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 7)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(selected.contains(item.id) ? Theme.accent.opacity(0.08) : Theme.panelAlt)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .stroke(selected.contains(item.id) ? Theme.accent.opacity(0.35) : Theme.border.opacity(0.7), lineWidth: 1)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(item.url.isEmpty || articleLoadingID == item.id)
                    }
                }
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(Theme.bg.opacity(0.55))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .stroke(Theme.border, lineWidth: 1)
        )
    }

    private func toggleCaseSelection(_ itemID: String, messageId: String) {
        var selected = selectedCaseIDsByMessage[messageId] ?? []
        if selected.contains(itemID) {
            selected.remove(itemID)
        } else {
            selected.insert(itemID)
        }
        selectedCaseIDsByMessage[messageId] = selected
    }

    private func openCaseArticle(_ item: CaseSearchItem) {
        guard !item.url.isEmpty else { return }
        articleLoadingID = item.id
        Task {
            let response = await app.fetchCaseArticle(url: item.url)
            await MainActor.run {
                articleLoadingID = nil
                if response.ok {
                    articleSheet = CaseArticleSheetData(title: item.title, text: response.text)
                } else if response.restricted == true || response.message.contains("不公开") {
                    app.articleNotice = response.message.isEmpty ? "该文书属于依法不公开内容，中国裁判文书网不提供原文查看。" : response.message
                } else {
                    app.showToast(response.message.isEmpty ? "原文加载失败" : response.message)
                }
            }
        }
    }

    private func analyzeSelectedCases(for message: ChatMessage, items: [CaseSearchItem]) {
        guard !items.isEmpty else { return }
        let list = app.messages.filter { $0.threadId == message.threadId }
        let taskId = ChatTaskResolver.resolvedTaskId(for: message, in: list)
        app.continueCaseAnalysis(
            query: requestQuery(for: message),
            items: items,
            focus: items.count == 1 ? "分析所选案例" : "分析所选案例（\(items.count) 篇）",
            thread: message.threadId,
            taskId: taskId
        )
    }

    private func requestQuery(for message: ChatMessage) -> String {
        let list = app.messages.filter { $0.threadId == message.threadId }
        guard let index = list.firstIndex(where: { $0.id == message.id }) else { return "" }
        for i in stride(from: index - 1, through: 0, by: -1) where list[i].role == "user" {
            return String(list[i].text.prefix(320))
        }
        return ""
    }

    private func taskSummary(containing message: ChatMessage) -> ChatTaskSummary? {
        let allThread = app.messages.filter { $0.threadId == message.threadId }
        let taskId = ChatTaskResolver.resolvedTaskId(for: message, in: allThread)
        return app.chatTasks(for: message.threadId, archived: false).first { $0.taskId == taskId }
            ?? app.chatTasks(for: message.threadId, archived: true).first { $0.taskId == taskId }
    }

    private func archiveTask(containing message: ChatMessage) {
        let allThread = app.messages.filter { $0.threadId == message.threadId }
        let taskId = ChatTaskResolver.resolvedTaskId(for: message, in: allThread)
        guard !app.isTaskArchived(threadId: message.threadId, taskId: taskId) else {
            app.showToast("这个任务已经归档")
            return
        }
        app.archiveChatTask(threadId: message.threadId, taskId: taskId)
    }

    private func displayText(for message: ChatMessage) -> String {
        guard message.role == "user", message.text.count > 4000 else { return message.text }
        if let compact = AppState.compactedAttachmentText(message.text) { return compact }
        return String(message.text.prefix(3000)) + "\n…（内容过长，仅显示前部分）"
    }

    private func requestContext(for message: ChatMessage) -> String? {
        guard message.role == "assistant" else { return nil }
        let list = app.threadMessages
        guard let index = list.firstIndex(where: { $0.id == message.id }) else { return nil }
        var nearestUser: ChatMessage?
        if index > 0 {
            for i in stride(from: index - 1, through: 0, by: -1) where list[i].role == "user" {
                nearestUser = list[i]
                break
            }
        }
        let taskId = ChatTaskResolver.resolvedTaskId(for: message, in: list)
        let nearestTask = nearestUser.map { ChatTaskResolver.resolvedTaskId(for: $0, in: list) }
        guard nearestTask != taskId,
              let snapshot = ChatTaskResolver.task(taskId: taskId, in: list) else { return nil }
        let flat = snapshot.request.text
            .replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !flat.isEmpty else { return nil }
        let excerpt = String(flat.prefix(26))
        return flat.count > excerpt.count ? excerpt + "…" : excerpt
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
                            .scaledFont(size: 11)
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
            if !quickPrompts.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(quickPrompts, id: \.self) { prompt in
                            Button(prompt) {
                                app.send(prompt, taskId: activeTask?.taskId)
                            }
                            .buttonStyle(GhostButtonStyle())
                        }
                    }
                    .padding(.horizontal, 22)
                }
            }

            if isContentThread {
                HStack(spacing: 8) {
                    Button {
                        showContentStylePicker = true
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "paintpalette.fill")
                                .scaledFont(size: 10, weight: .semibold)
                                .foregroundStyle(Theme.purple)
                            Text("小媒风格：\(app.selectedContentStyle.name)")
                                .scaledFont(size: 10.5, weight: .semibold)
                                .foregroundStyle(Theme.text)
                            Text(app.selectedContentStyle.visualStyleTitle)
                                .scaledMono(8.5)
                                .foregroundStyle(Theme.muted)
                            Image(systemName: "chevron.down")
                                .scaledFont(size: 8, weight: .semibold)
                                .foregroundStyle(Theme.muted)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Theme.purple.opacity(0.09)))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Theme.purple.opacity(0.25), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .help("选择/新建小媒风格：文案与成片会按所选风格输出")
                    Text(app.selectedContentStyle.prompt)
                        .scaledFont(size: 9.5)
                        .foregroundStyle(Theme.muted)
                        .lineLimit(1)
                    Spacer()
                }
                .padding(.horizontal, 22)
            }

            if !documentAttachments.isEmpty || readingAttachment || attachmentError != nil {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(documentAttachments) { item in
                            HStack(spacing: 5) {
                                Image(systemName: "doc.richtext.fill")
                                    .scaledFont(size: 10, weight: .semibold)
                                    .foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.name)
                                        .scaledFont(size: 10.5, weight: .medium)
                                        .foregroundStyle(Theme.text)
                                        .lineLimit(1)
                                    Text("已读取 \(item.text.count) 字")
                                        .scaledMono(8)
                                        .foregroundStyle(Theme.green)
                                }
                                Button {
                                    documentAttachments.removeAll { $0.id == item.id }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .scaledFont(size: 10)
                                        .foregroundStyle(Theme.muted)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Theme.panel))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Theme.border, lineWidth: 1))
                        }
                        if readingAttachment {
                            HStack(spacing: 5) {
                                ProgressView().controlSize(.mini)
                                Text("正在读取文档…").scaledFont(size: 10).foregroundStyle(Theme.secondary)
                            }
                        }
                        if let attachmentError {
                            Text(attachmentError).scaledFont(size: 10).foregroundStyle(Theme.red)
                        }
                    }
                    .padding(.horizontal, 22)
                }
            }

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
                    .scaledFont(size: 10)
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

            if let skill = activeSkill {
                HStack(spacing: 7) {
                    Image(systemName: skill.skillKind == "expert" ? "person.crop.rectangle.stack.fill" : "sparkles")
                        .scaledFont(size: 10.5, weight: .semibold)
                        .foregroundStyle(Theme.accent)
                    Text("正在使用\(skill.skillKind == "expert" ? "专家" : "技能")：\(skill.skillName ?? "")")
                        .scaledFont(size: 10.5, weight: .medium)
                        .foregroundStyle(Theme.text)
                    Button {
                        activeSkill = nil
                    } label: {
                        Image(systemName: "xmark")
                            .scaledFont(size: 8.5, weight: .bold)
                            .foregroundStyle(Theme.secondary)
                            .frame(width: 18, height: 18)
                            .background(Circle().fill(Theme.panelAlt))
                    }
                    .buttonStyle(.plain)
                    .help("退出当前技能")
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Theme.accent.opacity(0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(Theme.accent.opacity(0.24), lineWidth: 1)
                )
                .padding(.horizontal, 22)
            }

            HStack(spacing: 10) {
                Button {
                    pickDocuments()
                } label: {
                    if readingAttachment {
                        ProgressView().controlSize(.mini)
                            .frame(width: 30, height: 30)
                    } else {
                        Image(systemName: "paperclip")
                            .scaledFont(size: 12, weight: .medium)
                            .foregroundStyle(Theme.accent)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.panel))
                    }
                }
                .buttonStyle(.plain)
                .disabled(readingAttachment)
                .help("添加 Word / PDF / Excel / 文本文件，读取文档内容后由小媒输出文案")

                Button {
                    pickImage()
                } label: {
                    Image(systemName: "photo")
                        .scaledFont(size: 12, weight: .medium)
                        .foregroundStyle(Theme.accent)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Theme.panel))
                }
                .buttonStyle(.plain)
                .help("添加图片")

                TextField(
                    composerPlaceholder,
                    text: $input,
                    axis: .vertical
                )
                    .lineLimit(1...4)
                    .textFieldStyle(.plain)
                    .scaledFont(size: 12.5)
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
                        .scaledFont(size: 12, weight: .bold)
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(Theme.accent))
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .opacity(canSend ? 1 : 0.4)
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

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || imageData != nil || activeSkill != nil || !documentAttachments.isEmpty
    }

    private var contentAssistantID: String {
        app.assistants.first { $0.roleKey == "content" }?.id ?? "content"
    }

    private var isContentThread: Bool {
        app.chatThread == "content" || app.chatThread == contentAssistantID
    }

    private var composerPlaceholder: String {
        if let skill = activeSkill {
            return "描述你要「\(skill.skillName ?? "这个技能")」处理的具体需求…"
        }
        let contentName = app.assistants.first { $0.roleKey == "content" }?.name ?? "内容助理"
        return app.chatThread == "group"
            ? "输入 @\(contentName) 可指定助理，或直接说需求…"
            : "给 \(app.assistants.first { $0.id == app.chatThread }?.name ?? "助理") 发消息…"
    }

    private func consumeChatSeed() {
        guard let seed = app.chatSeed, seed.threadId == app.chatThread else { return }
        app.chatSeed = nil
        input = seed.text
        if let kind = seed.skillKind, let id = seed.skillId, let name = seed.skillName {
            activeSkill = AppState.ChatComposerSeed(
                threadId: seed.threadId,
                text: seed.text,
                skillKind: kind,
                skillId: id,
                skillName: name
            )
        } else {
            activeSkill = nil
        }
        inputFocused = true
    }

    private func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let skill = activeSkill
        let attachments = documentAttachments
        guard !text.isEmpty || imageData != nil || skill != nil || !attachments.isEmpty else { return }
        let image = imageData
        input = ""
        imageData = nil
        imagePreview = nil
        activeSkill = nil
        documentAttachments = []
        attachmentError = nil
        var outgoing = text
        var visible = text
        if !attachments.isEmpty {
            var docs = attachments.map { "【律师上传文档：\($0.name)】\n\($0.text)" }.joined(separator: "\n\n")
            if docs.count > 120_000 {
                docs = String(docs.prefix(120_000)) + "\n（文档总内容较长，已截取前部分）"
            }
            let ask = text.isEmpty ? "请阅读上面的文档内容，按当前风格整理成可直接拍摄的 60 秒口播文案。需要引用文档事实时不得编造，缺失处标注【待补充】。" : text
            outgoing = "请阅读以下律师上传的文档内容，并据此完成律师要求。\n\n\(docs)\n\n律师要求：\(ask)"
            let names = attachments.map(\.name).joined(separator: "、")
            let requirement = text.isEmpty ? "按当前风格整理成 60 秒口播文案" : text
            visible = "📎 上传文档：\(names)\n律师要求：\(requirement)"
        }
        if let skill, let kind = skill.skillKind, let id = skill.skillId, let name = skill.skillName {
            // 专家/技能调用走结构化协议，气泡中展示友好的自然语言。
            let encoded = LegalSkillCodec.encode(kind: kind, id: id, name: name, task: outgoing)
            app.send(encoded, imageData: image, visibleText: visible, intentText: text)
        } else {
            app.send(outgoing, imageData: image, visibleText: visible, intentText: text)
        }
    }

    private func pickDocuments() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = DocumentAttachmentReader.allowedTypes
        panel.allowsMultipleSelection = true
        panel.canChooseDirectories = false
        guard panel.runModal() == .OK else { return }
        let urls = panel.urls
        guard !urls.isEmpty else { return }
        readingAttachment = true
        attachmentError = nil
        Task { @MainActor in
            var failures: [String] = []
            for url in urls {
                let result = await Task.detached(priority: .userInitiated) {
                    DocumentAttachmentReader.read(url: url)
                }.value
                switch result {
                case .success(let (text, truncated)):
                    let note = truncated ? "（内容超长，已截取前部分）" : ""
                    documentAttachments.append(ChatAttachment(name: url.lastPathComponent + note, text: text))
                case .failure(let error):
                    failures.append(error.localizedDescription)
                }
            }
            readingAttachment = false
            if !failures.isEmpty { attachmentError = failures.first }
        }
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


private struct CaseSearchCountdownView: View {
    let startedAt: Date

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let elapsed = max(0, context.date.timeIntervalSince(startedAt))
            let total: TimeInterval = 45
            let remaining = max(0, 45 - Int(elapsed))
            HStack(spacing: 8) {
                ProgressView(value: min(elapsed, total), total: total)
                    .tint(Theme.amber)
                    .frame(width: 110)
                Text(remaining > 0 ? "预计剩余 \(remaining) 秒" : "正在收尾，请稍候…")
                    .scaledMono(8.5)
                    .foregroundStyle(Theme.muted)
                    .monospacedDigit()
                Text("最多等待约 45 秒")
                    .scaledMono(8)
                    .foregroundStyle(Theme.muted)
            }
        }
    }
}


private struct ChatAttachment: Identifiable {
    let id = UUID()
    let name: String
    let text: String
}
