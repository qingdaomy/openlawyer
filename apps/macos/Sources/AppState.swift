import SwiftUI
import AppKit
import CoreImage
import OpenLawyerCore

enum AppSection: String, CaseIterable, Identifiable {
    case dashboard
    case chat
    case team
    case clients
    case knowledge
    case practice
    case content
    case deliverables
    case settings

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dashboard: return "工作台"
        case .chat: return "对话"
        case .team: return "团队"
        case .clients: return "客户"
        case .knowledge: return "知识"
        case .practice: return "办案"
        case .content: return "内容"
        case .deliverables: return "交付"
        case .settings: return "设置"
        }
    }

    var symbol: String {
        switch self {
        case .dashboard: return "square.grid.2x2"
        case .chat: return "bubble.left.and.bubble.right"
        case .team: return "person.3"
        case .clients: return "person.crop.rectangle.stack"
        case .knowledge: return "books.vertical"
        case .practice: return "briefcase.fill"
        case .content: return "play.rectangle"
        case .deliverables: return "square.stack.3d.up.fill"
        case .settings: return "gearshape"
        }
    }
}

struct ModelProviderPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let baseURL: String
    let model: String
}

enum ModelProviderPresets {
    static let all: [ModelProviderPreset] = [
        ModelProviderPreset(
            id: "opencode-go",
            name: "OpenCode Go 订阅 · DeepSeek V4.1 Flash",
            baseURL: "https://opencode.ai/zen/go/v1",
            model: "deepseek-v4.1-flash"
        )
    ]
}

struct ChatTaskSummary: Identifiable, Hashable {
    let id: String
    let threadId: String
    let taskId: String
    let title: String
    let preview: String
    let updatedAt: Date
    let messageCount: Int
    let isArchived: Bool
}

@MainActor
final class AppState: ObservableObject {
    @Published var section: AppSection = .dashboard
    @Published var chatThread: String = "group"
    /// 每个线程当前选中的任务；空字符串表示“新任务”（尚未发送第一条消息）。
    @Published var chatTaskSelection: [String: String] = [:]
    @Published var archivedTaskKeys: Set<String> = []
    @Published var assistants: [Assistant] = []
    @Published var customSkills: [CustomSkill] = []
    @Published var favoriteSkillIDs: Set<String> = []
    @Published var contentStyles: [ContentStyle] = ContentStyleStore.load()
    @Published var selectedContentStyleID: String = ContentStyleStore.selectedID {
        didSet { ContentStyleStore.saveSelectedID(selectedContentStyleID) }
    }
    @Published var contacts: [Contact] = []
    @Published var documents: [KnowledgeDocument] = []
    @Published var contractTemplates: [ContractTemplate] = []
    @Published var documentTemplates: [LegalDocumentTemplate] = []
    @Published var recipes: [Recipe] = []
    @Published var approvals: [Approval] = []
    @Published var events: [WorkEvent] = []
    @Published var matters: [Matter] = []
    @Published var douyinMetrics: DouyinMetricsSummary?
    @Published var platformMetrics: [String: HubMetricSnapshot] = [:]
    @Published var socialCollecting = false
    @Published var socialMetricsStatus = ""
    @Published var platformBrowser: String = UserDefaults.standard.string(forKey: "openlawyer.platform_browser") ?? "system"
    @Published var production: ProductionState?
    private var productionTimer: Timer?
    @Published var runs: [GenerationRun] = []
    @Published var messages: [ChatMessage] = []
    @Published var settings: AppSettings = .default
    @Published var appearance: AppAppearance = AppearanceStore.load()
    @Published var fontSize: AppFontSize = FontSizeStore.load()
    @Published var brief: Brief?

    @Published var selectedContactID: String?
    @Published var selectedAssistantID: String?

    /// taskId -> threadId；支持同一线程内并行处理多个需求。
    @Published var pendingTasks: [String: String] = [:]
    private var pendingTaskStartedAt: [String: Date] = [:]
    private var thoughtMapRegenerationTokens: [String: UUID] = [:]
    private var thoughtMapTaskHandles: [String: Task<Void, Never>] = [:]
    private var thoughtMapWatchdogs: [String: Task<Void, Never>] = [:]
    var isThinking: Bool { !pendingTasks.isEmpty }
    func isThinking(in thread: String) -> Bool {
        pendingTasks.values.contains(thread)
    }
    func beginTask(_ taskId: String, thread: String) {
        pendingTasks[taskId] = thread
        pendingTaskStartedAt[taskId] = Date()
    }
    func endTask(_ taskId: String) {
        pendingTasks.removeValue(forKey: taskId)
        pendingTaskStartedAt.removeValue(forKey: taskId)
    }
    @Published var toast: String?
    @Published var contentDraft = ""
    @Published var hotTopics: [HotTopicItem] = []
    @Published var topicsGenerating = false
    private var hotTopicSeenTitles: [String] = []
    @Published var chatSeed: ChatComposerSeed?
    @Published var modelTestResult = ""
    @Published var caseSearchStatus: String?
    @Published var caseSearchProgressStartedAt: Date?
    @Published var thoughtMapStatus: String?
    @Published var articleNotice: String?

    struct ChatComposerSeed: Identifiable, Equatable {
        let id = UUID()
        let threadId: String
        let text: String
        let skillKind: String?
        let skillId: String?
        let skillName: String?

        init(
            threadId: String,
            text: String = "",
            skillKind: String? = nil,
            skillId: String? = nil,
            skillName: String? = nil
        ) {
            self.threadId = threadId
            self.text = text
            self.skillKind = skillKind
            self.skillId = skillId
            self.skillName = skillName
        }
    }

    @Published var lastOutput = ""
    @Published var lastOutputTitle = ""
    @Published var showOutput = false
    @Published var knowledgeRequest: String?
    @Published var practiceRequest: String?
    @Published var visualizationSeedText = ""
    @Published var visualizationRequestedModuleID: String?
    @Published var lastVisualizationWorkDir: URL?
    @Published var settingsAnchorRequest: String?
    @Published var showAddContact = false
    @Published var showAddDocument = false
    @Published var showAddRecipe = false
    @Published var runRecipe: Recipe?

    @Published var teamConfigured = false
    @Published var hubRunning = false
    @Published var hubURL = ""
    @Published var hubToken = ""
    @Published var hubQR: NSImage?
    @Published var hubError: String?
    @Published var onboardingComplete = UserDefaults.standard.bool(forKey: "openlawyer.onboarding_complete")
    @Published var remoteClientConnected = false
    @Published var platformSessions: [String: PlatformSession] = [:]
    @Published var platformChecking = false
    @Published var contentPublishing = false
    @Published var mcpStatus = "未启动"
    @Published var mcpTools: [MCPTool] = []
    @Published var workflows: [WorkflowTask] = []
    @Published var deliverables: [DeliverableItem] = []
    @Published var h5URL = ""
    @Published var h5Running = false
    @Published var wenshuBrowser: String = UserDefaults.standard.string(forKey: "openlawyer.wenshu_browser") ?? "system"
    @Published var quickActions: [QuickActionItem] = QuickActionsStore.load()
    @Published var contentRequest: String?
    @Published var evidenceSeedRequest: String?
    @Published var evidenceReview: EvidenceReviewRecord? = EvidenceReviewStore.load()
    @Published var caseSearchSeed: String?
    @Published var documentDraftingSeed: String?
    @Published var workbenchGeneration: WorkbenchGenerationRequest?
    @Published var evidenceFollowUpRunning = false
    @Published var evidenceFollowUpError: String?
    @Published var evidenceFollowUpStatus = ""
    @Published var evidenceFollowUpCurrentQuestion = ""
    @Published var evidenceFollowUpProgress: Double = 0
    private var evidenceFollowUpRunID = UUID()
    @Published var evidenceOpinionGenerating = false
    @Published var evidenceOpinionStatus = ""
    @Published var evidenceOpinionError: String?
    private var evidenceOpinionRunID = UUID()
    @Published var knowledgeSearchSeed: String?
    @Published var showWorkDocuments = false
    @Published var openCalendarRequested = false
    private let webServer = LocalWebServer()
    private var mcpClient: MCPClient?
    @Published var unreadThreads: Set<String> = []
    private var socialCollectInFlight = false
    private var knownMessageIDs: Set<String> = []
    private var didLoadMessages = false
    /// taskId -> "kind:id:name"，用于同一任务内的后续追问继续沿用技能/专家规范。
    private var taskSkillBindings: [String: String] = [:]
    /// 律师按参考图风格生成时，如果尚未配置 ComfyUI API，先保留原图与要求，接入后自动继续。
    private var awaitingComfyConfiguration = false
    private var pendingReferencePrompt: String?
    private var pendingReferenceImageData: Data?

    let store: Store
    let orchestrator: Orchestrator
    let dbPath: String

    init() {
        var loadedStore: Store
        var path: String
        do {
            path = try Store.defaultPath()
            loadedStore = try Store(path: path)
        } catch {
            loadedStore = try! Store.inMemory()
            path = "内存数据库"
        }
        // Install helper scripts/databases outside ~/Desktop before anything
        // tries to run them, so macOS never prompts for folder access.
        Toolbox.installIfNeeded()
        WorkDocumentsFolder.prepare()
        WorkDocumentHistoryStore.shared.start()

        store = loadedStore
        orchestrator = Orchestrator(store: loadedStore)
        orchestrator.caseSearchHandler = { request in
            await Self.searchWenshu(request: request, allowBroadening: false)
        }
        dbPath = path
        contractTemplates = ContractTemplateLibrary.all()
        documentTemplates = LegalDocumentTemplateLibrary.all()
        reload()
        if brief == nil {
            brief = BriefBuilder.build(store: loadedStore, settings: settings)
        }

        if let data = UserDefaults.standard.data(forKey: "openlawyer.platform_sessions"),
           let saved = try? JSONDecoder().decode([String: PlatformSession].self, from: data) {
            platformSessions = saved
        }
        if let data = UserDefaults.standard.data(forKey: "openlawyer.workflows"),
           let saved = try? JSONDecoder().decode([WorkflowTask].self, from: data) {
            workflows = saved
        }
        if let data = UserDefaults.standard.data(forKey: "openlawyer.task_skill_bindings"),
           let saved = try? JSONDecoder().decode([String: String].self, from: data) {
            taskSkillBindings = saved
        }
        deliverables = (try? loadedStore.deliverables()) ?? []
        if deliverables.isEmpty,
           let data = UserDefaults.standard.data(forKey: "openlawyer.deliverables"),
           let saved = try? JSONDecoder().decode([DeliverableItem].self, from: data), !saved.isEmpty {
            for item in saved { try? loadedStore.addDeliverable(item) }
            deliverables = (try? loadedStore.deliverables()) ?? saved
        }
        HubServer.shared.updateDeliverables(deliverables)
        LegalKnowledge.ensureInstalled()
        installHubContractHandlers()
        startHub()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            BuiltInBrowserController.shared.prewarm()
            DouyinBridgeRuntime.shared.prewarm()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self] in
            self?.refreshPlatformSessions()
        }
        Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.refreshPlatformSessions()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            self?.collectSocialMetrics(interactive: false)
        }
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.collectSocialMetrics(interactive: false) }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.startMCP()
        }

        Timer.scheduledTimer(withTimeInterval: 600, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.reloadSocialMetrics()
            }
        }

        NotificationCenter.default.addObserver(
            forName: .openLawyerDataChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.reload()
        }
        NotificationCenter.default.addObserver(
            forName: .openLawyerLegalStatsChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.objectWillChange.send()
        }
        NotificationCenter.default.addObserver(
            forName: .openLawyerRemoteClientConnected,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.remoteClientConnected = true
        }
    }

    struct WorkflowTask: Codable, Identifiable {
        var id: String
        var title: String
        var threadId: String
        var taskId: String?
        var createdAt: Date
        var lastChecked: Date
        var status: String
    }

    private func persistWorkflows() {
        if let data = try? JSONEncoder().encode(workflows) {
            UserDefaults.standard.set(data, forKey: "openlawyer.workflows")
        }
    }

    func startWorkflow(id: String, title: String, threadId: String = "content", taskId: String? = nil) {
        workflows.removeAll { $0.id == id && $0.status == "pending" }
        workflows.append(WorkflowTask(
            id: id, title: title, threadId: threadId, taskId: taskId,
            createdAt: Date(), lastChecked: Date(), status: "pending"
        ))
        persistWorkflows()
    }

    func finishWorkflow(id: String, result: String, announce: Bool = true) {
        guard let index = workflows.firstIndex(where: { $0.id == id && $0.status == "pending" }) else { return }
        workflows[index].status = "done"
        workflows[index].lastChecked = Date()
        persistWorkflows()
        guard announce else { return }
        appendAssistantMessage(ChatMessage(
            role: "assistant",
            assistantId: "content",
            text: "✅ \(workflows[index].title)：\(result)",
            threadId: workflows[index].threadId,
            taskId: workflows[index].taskId
        ))
    }

    func cancelWorkflow(id: String) {
        guard let index = workflows.firstIndex(where: { $0.id == id && $0.status == "pending" }) else { return }
        workflows[index].status = "cancelled"
        workflows[index].lastChecked = Date()
        persistWorkflows()
        if id == "production" { production = nil }
        appendAssistantMessage(ChatMessage(
            role: "assistant",
            assistantId: "content",
            text: "已取消：\(workflows[index].title)。需要时随时重新开始。",
            threadId: workflows[index].threadId,
            taskId: workflows[index].taskId
        ))
    }

    // MARK: - Hub

    func reloadSocialMetrics() {
        var metrics = SocialMetricsStore.load()
        let douyin = DouyinMetricsStore.load()
        douyinMetrics = douyin
        if let douyin {
            metrics["douyin"] = HubMetricSnapshot(
                ts: douyin.latest.ts,
                items: douyin.latest.items.map { item in
                    HubMetricItem(
                        aweme_id: item.aweme_id,
                        desc: item.desc,
                        create_time: item.create_time,
                        stats: HubMetricStats(
                            play_count: item.stats.play_count,
                            comment_count: item.stats.comment_count,
                            digg_count: item.stats.digg_count,
                            share_count: item.stats.share_count,
                            collect_count: item.stats.collect_count
                        )
                    )
                }
            )
        }
        platformMetrics = metrics
    }

    func setPlatformBrowser(_ value: String) {
        platformBrowser = value
        PlatformBrowserSettings.set(value)
    }

    func collectSocialMetrics(interactive: Bool = true) {
        guard !socialCollectInFlight else {
            if interactive { showToast("正在采集平台数据，请稍候…") }
            return
        }
        socialCollectInFlight = true
        if interactive {
            socialCollecting = true
            socialMetricsStatus = "正在通过内置浏览器会话采集平台数据…"
        }
        Task {
            let result = await SocialMetricsCollector.collect(interactive: interactive)
            await MainActor.run {
                self.socialCollectInFlight = false
                if interactive {
                    self.socialCollecting = false
                    self.socialMetricsStatus = result.message
                    self.reloadSocialMetrics()
                    self.showToast(result.message)
                } else if result.ok {
                    self.socialMetricsStatus = result.message
                    self.reloadSocialMetrics()
                }
            }
        }
    }

    func startMCP() {
        let path = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/OpenLawyer/mcp/openlawyer-mcp.mjs").path
        guard FileManager.default.fileExists(atPath: path) else {
            mcpStatus = "未安装本地 MCP"
            return
        }
        mcpStatus = "启动中…"
        Task.detached(priority: .utility) {
            do {
                let client = MCPClient(scriptPath: path)
                let tools = try client.start()
                await MainActor.run {
                    self.mcpClient = client
                    self.mcpTools = tools
                    self.mcpStatus = "已连接 · \(tools.count) 个工具"
                }
            } catch {
                await MainActor.run {
                    self.mcpStatus = "连接失败：\(error.localizedDescription)"
                }
            }
        }
    }

    func refreshPlatformSessions(interactive: Bool = false) {
        guard !platformChecking else { return }
        if !interactive, BuiltInBrowserController.shared.hasVisibleLoginWindow { return }
        platformChecking = true
        Task {
            let result = await PlatformSessionChecker.checkAll(interactive: interactive)
            await MainActor.run {
                self.platformSessions = result
                self.platformChecking = false
                if let data = try? JSONEncoder().encode(result) {
                    UserDefaults.standard.set(data, forKey: "openlawyer.platform_sessions")
                }
                for target in PlatformTarget.allCases {
                    guard let session = result[target.rawValue], session.loggedIn else { continue }
                    if SocialBindingStore.all()[target.rawValue] == nil {
                        SocialBindingStore.set(SocialBinding(
                            platform: target.rawValue,
                            handle: "\(target.name)账号"
                        ))
                    }
                }
            }
        }
    }

    private func installHubContractHandlers() {
        orchestrator.caseSearchProgressHandler = { [weak self] status in
            Task { @MainActor in
                guard let self else { return }
                self.caseSearchStatus = status
                self.caseSearchProgressStartedAt = status == nil ? nil : Date()
            }
        }
        HubServer.shared.messageHandler = { [weak self] request in
            guard let self else { return false }
            var handled = false
            DispatchQueue.main.sync {
                let data = request.imageBase64.flatMap { Data(base64Encoded: $0) }
                let text = request.text
                // Only claim messages that map to a real skill; everything else
                // still goes to the model.
                let thread = request.threadId ?? "group"
                let taskId = request.taskId ?? request.messageId ?? UUID().uuidString
                // Hub 已经写入了这条用户消息；本地补上同一条消息，保持界面与任务上下文一致。
                if !self.messages.contains(where: { $0.id == (request.messageId ?? "") }) {
                    let userMessage = ChatMessage(
                        id: request.messageId ?? UUID().uuidString,
                        role: "user",
                        text: text,
                        threadId: thread,
                        taskId: taskId
                    )
                    self.messages.append(userMessage)
                }
                self.beginTask(taskId, thread: thread)
                let wantsImage = ["海报", "封面", "配图", "文生图", "图生图", "生成图片", "封面图", "做一张图"].contains { text.contains($0) }
                    || (data != nil && (text.contains("风格") || text.contains("照着") || text.contains("参考这张") || text.contains("模仿")))
                let wantsDoc = ["PPT", "ppt", "演示文稿", "H5", "h5", "展示页"].contains { text.contains($0) }
                guarded: do {
                    if self.handleAPIConfigurationMessage(text, thread: thread, taskId: taskId) {
                        handled = true; break guarded
                    }
                    if self.handleBrandingResponse(text, thread: thread, taskId: taskId) {
                        handled = true; break guarded
                    }
                    if self.handleContentDecision(text, thread: thread, taskId: taskId) {
                        handled = true; break guarded
                    }
                    if wantsImage, self.handleMediaIntent(text, imageData: data, thread: thread, taskId: taskId) {
                        handled = true; break guarded
                    }
                    if wantsDoc, self.handleArtifactIntent(text, thread: thread, taskId: taskId) {
                        handled = true; break guarded
                    }
                    if self.handleProductionIntent(text, thread: thread, taskId: taskId) {
                        handled = true; break guarded
                    }
                }
                if !handled {
                    self.endTask(taskId)
                }
            }
            return handled
        }

        HubServer.shared.posterHandler = { request in
            let raw = LocalMediaRenderer.generateImage(
                prompt: request.subtitle.isEmpty ? request.title : "\(request.title) \(request.subtitle)",
                source: nil
            )
            let composed = raw.flatMap {
                LocalMediaRenderer.composeCover(background: $0,
                                                title: request.title,
                                                subtitle: request.subtitle,
                                                footer: self.settings.firmName)
            }
            let path = (composed ?? raw)?.path
            if let path {
                let name = request.title.isEmpty ? "专属海报" : request.title
                DispatchQueue.main.async {
                    self.recordDeliverable(type: "poster", title: name, path: path)
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "海报已完成：\(name)",
                        mediaPath: path,
                        mediaKind: "image",
                        threadId: "group"
                    ))
                }
            }
            return path
        }

        HubServer.shared.pptHandler = { request in
            guard let script = self.deliverableScript("make-ppt.mjs") else { return nil }
            let out = self.deliverablesDirectory
                .appendingPathComponent("profile-\(Int(Date().timeIntervalSince1970)).pptx")
            let ok = Self.runNode(script: script, arguments: [
                "--title", request.title, "--name", request.name, "--firm", request.firm,
                "--areas", request.areas, "--phone", request.phone, "--email", request.email,
                "--out", out.path
            ])
            guard ok, FileManager.default.fileExists(atPath: out.path) else { return nil }
            DispatchQueue.main.async {
                self.recordDeliverable(type: "ppt", title: request.title, path: out.path)
                self.appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "介绍 PPT 已完成：\(request.title)",
                    mediaPath: out.path,
                    mediaKind: "file",
                    threadId: "group"
                ))
            }
            return out.path
        }

        HubServer.shared.h5Handler = { request in
            guard let script = self.deliverableScript("make-h5.mjs") else { return nil }
            let site = self.deliverablesDirectory.appendingPathComponent("site", isDirectory: true)
            let ok = Self.runNode(script: script, arguments: [
                "--title", request.title, "--subtitle", request.subtitle,
                "--name", request.name, "--firm", request.firm, "--areas", request.areas,
                "--phone", request.phone, "--email", request.email, "--outDir", site.path
            ])
            guard ok, let url = self.webServer.start(directory: site) else { return nil }
            let poster = Self.makeH5PosterSync(
                url: url,
                title: request.title,
                subtitle: request.subtitle,
                firm: request.firm,
                areas: request.areas
            )
            let posterPath = poster?.path
            let warning = self.webServer.lastError
            DispatchQueue.main.async {
                self.recordDeliverable(type: "h5", title: request.title, path: posterPath, url: url)
                let addressNote = self.webServer.isPublic ? "Tailscale 公网 HTTPS" : "Tailscale HTTPS/本地地址"
                let extra = warning.map { "\n注意：\($0)" } ?? ""
                self.appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "对外 H5 已上线（\(addressNote)）：\n\(url)\n\n已生成带二维码的海报，可在交付物里查看或下载。\(extra)",
                    mediaPath: posterPath,
                    mediaKind: posterPath == nil ? nil : "image",
                    threadId: "group"
                ))
            }
            return H5DeliverableResult(url: url, posterPath: posterPath)
        }

        HubServer.shared.h5StopHandler = {
            self.webServer.stop()
            DispatchQueue.main.async {
                self.h5Running = false
                self.h5URL = ""
            }
        }

        HubServer.shared.workDirectoryRootProvider = {
            WorkDocumentsFolder.prepare()
        }

        HubServer.shared.scanUploadHandler = { request in
            let rawName = request.fileName.trimmingCharacters(in: .whitespacesAndNewlines)
            let baseName = rawName.isEmpty ? "扫描件-\(Int(Date().timeIntervalSince1970))" : (rawName as NSString).deletingPathExtension
            let safeBase = baseName
                .replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: ":", with: "-")
                .replacingOccurrences(of: "\\", with: "-")
            guard let data = Data(base64Encoded: request.pdfBase64), !data.isEmpty else {
                return ScanUploadResponse(ok: false, message: "扫描件 PDF 为空")
            }
            WorkDocumentsFolder.prepare()
            let dir = WorkDocumentsFolder.exports
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var candidate = dir.appendingPathComponent("\(safeBase.isEmpty ? "扫描件" : safeBase).pdf")
            var counter = 2
            while FileManager.default.fileExists(atPath: candidate.path) {
                candidate = dir.appendingPathComponent("\(safeBase.isEmpty ? "扫描件" : safeBase)-\(counter).pdf")
                counter += 1
            }
            do {
                try data.write(to: candidate, options: .atomic)
                WorkDocumentHistoryStore.shared.scanNow()
                return ScanUploadResponse(ok: true, fileName: candidate.lastPathComponent, path: candidate.path, message: "已保存到 Mac 工作文档")
            } catch {
                return ScanUploadResponse(ok: false, message: "保存失败：\(error.localizedDescription)")
            }
        }

        HubServer.shared.topicsGenerateHandler = { [weak self] in
            guard let self else { return nil }
            return await self.generateTopicsBundle()
        }

        HubServer.shared.contentProduceHandler = { request in
            Task { @MainActor in
                self.startProduction(script: request.script, thread: "group", taskId: UUID().uuidString)
            }
        }

        HubServer.shared.legalSearchHandler = { query in
            LegalKnowledge.search(query, limit: 30).map { article in
                LegalSearchResult(
                    lawName: article.lawName,
                    articleNo: article.articleNo,
                    text: article.text,
                    status: article.status
                )
            }
        }

        HubServer.shared.caseSearchHandler = { request in
            await Self.searchWenshu(request: request)
        }

        HubServer.shared.caseArticleHandler = { url in
            await Self.fetchWenshuArticle(url: url)
        }

        HubServer.shared.caseLoginHandler = {
            DispatchQueue.main.async {
                self.openWenshuLogin()
            }
        }

        HubServer.shared.contractPDFHandler = { request in
            let useMarkdown = request.title.contains("小文") || MarkdownDocumentExporter.looksLikeMarkdown(request.body)
            if useMarkdown {
                var pdfData: Data?
                if Thread.isMainThread {
                    pdfData = MarkdownDocumentExporter.pdfData(title: request.title, body: request.body)
                } else {
                    DispatchQueue.main.sync {
                        pdfData = MarkdownDocumentExporter.pdfData(title: request.title, body: request.body)
                    }
                }
                if let pdfData { return pdfData }
            }
            return ContractPDFExporter.data(ContractPDFExporter.Options(
                title: request.title,
                body: request.body,
                reference: request.reference
            ))
        }

        HubServer.shared.contractSendHandler = { request in
            guard let account = EmailAccountStore.load(), account.isValid else {
                return "发件邮箱未配置，请先在 Mac 设置中绑定邮箱。"
            }
            guard request.recipient.contains("@") else {
                return "客户没有邮箱地址。"
            }
            guard let data = ContractPDFExporter.data(ContractPDFExporter.Options(
                title: request.title,
                body: request.body,
                reference: request.reference
            )) else {
                return "PDF 生成失败。"
            }
            do {
                try EmailSender.send(
                    account: account,
                    to: request.recipient,
                    subject: request.subject,
                    body: request.message,
                    attachments: [(name: "\(request.title).pdf", data: data)]
                )
                return nil
            } catch {
                return error.localizedDescription
            }
        }
    }

    func startHub() {
        do {
            let info = try HubServer.shared.start(store: store)
            hubToken = info.token
            let saved = UserDefaults.standard.string(forKey: "hubURL") ?? ""
            let tailscale = tailscaleIPv4()
            let lan = localLANIPv4()
            // 自动优先使用手机可解析的地址：Tailscale IP > 局域网 IP > 已保存的非 .local 地址 > .local 兜底
            let resolvedURL: String
            if let tailscale {
                resolvedURL = "http://\(tailscale):8787"
            } else if saved.isEmpty || saved.contains(".local") {
                if let lan {
                    resolvedURL = "http://\(lan):8787"
                } else {
                    resolvedURL = saved.isEmpty ? info.url : saved
                }
            } else {
                resolvedURL = saved
            }
            hubURL = resolvedURL
            if saved != resolvedURL {
                UserDefaults.standard.set(resolvedURL, forKey: "hubURL")
            }
            hubRunning = true
            hubError = nil
            syncContractTemplatesToHub()
            HubServer.shared.updateDeliverables(deliverables)
            refreshQRCode()
        } catch {
            hubRunning = false
            hubError = error.localizedDescription
        }
    }

    func stopHub() {
        HubServer.shared.stop()
        hubRunning = false
        hubQR = nil
        showToast("Hub 服务已停止")
    }

    func useTailscaleAddress() {
        guard let ip = tailscaleIPv4() else {
            showToast("未检测到 Tailscale，请先打开 Tailscale 并登录")
            return
        }
        hubURL = "http://\(ip):8787"
        updateHubURL()
    }

    func useLANAddress() {
        guard let ip = localLANIPv4() else {
            showToast("未检测到局域网 IPv4 地址，请确认已连接 Wi-Fi 或网线")
            return
        }
        hubURL = "http://\(ip):8787"
        updateHubURL()
    }

    func tailscaleIPv4() -> String? {
        let candidates = [
            "/usr/local/bin/tailscale",
            "/opt/homebrew/bin/tailscale",
            "/Applications/Tailscale.app/Contents/MacOS/Tailscale"
        ]
        for path in candidates where FileManager.default.isExecutableFile(atPath: path) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: path)
            process.arguments = ["ip", "-4"]
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = Pipe()
            do {
                try process.run()
                process.waitUntilExit()
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                if let text = String(data: data, encoding: .utf8),
                   let first = text.split(separator: "\n").first {
                    let ip = first.trimmingCharacters(in: .whitespaces)
                    if !ip.isEmpty { return ip }
                }
            } catch {
                continue
            }
        }
        return nil
    }

    /// 获取本机局域网 IPv4（优先 en0 / Wi-Fi / 有线），供手机通过同一局域网连接 Hub。
    func localLANIPv4() -> String? {
        var addressList: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addressList) == 0, let first = addressList else { return nil }
        defer { freeifaddrs(first) }
        var candidates: [(name: String, ip: String)] = []
        var pointer: UnsafeMutablePointer<ifaddrs>? = first
        while let current = pointer {
            defer { pointer = current.pointee.ifa_next }
            let flags = Int32(current.pointee.ifa_flags)
            guard (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 else { continue }
            guard let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) else { continue }
            let name = String(cString: current.pointee.ifa_name)
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                addr,
                socklen_t(addr.pointee.sa_len),
                &host,
                socklen_t(host.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            guard result == 0 else { continue }
            let ip = String(cString: host)
            if ip.hasPrefix("169.254.") || ip.hasPrefix("127.") { continue }
            candidates.append((name, ip))
        }
        if let en0 = candidates.first(where: { $0.name == "en0" }) { return en0.ip }
        if let en = candidates.first(where: { $0.name.hasPrefix("en") }) { return en.ip }
        return candidates.first { !$0.name.hasPrefix("utun") && !$0.name.hasPrefix("bridge") && !$0.name.hasPrefix("lo") }?.ip
    }

    func updateHubURL() {
        let trimmed = hubURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        UserDefaults.standard.set(trimmed, forKey: "hubURL")
        refreshQRCode()
        showToast("Hub 地址已更新")
    }

    func refreshQRCode() {
        guard !hubToken.isEmpty else { return }
        let encodedURL = hubURL.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? hubURL
        let payload = "openlawyer://pair?url=\(encodedURL)&token=\(hubToken)"
        hubQR = Self.makeQRCode(payload)
    }

    static func makeQRCode(_ string: String) -> NSImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(string.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let representation = NSCIImageRep(ciImage: scaled)
        let image = NSImage(size: representation.size)
        image.addRepresentation(representation)
        return image
    }

    // MARK: - Loading

    func reload() {
        assistants = (try? store.assistants()) ?? []
        customSkills = (try? store.customSkills()) ?? []
        favoriteSkillIDs = Set((try? store.favoriteSkillIDs()) ?? [])
        contacts = (try? store.contacts()) ?? []
        documents = (try? store.documents()) ?? []
        recipes = (try? store.recipes()) ?? []
        approvals = (try? store.approvals()) ?? []
        events = (try? store.events()) ?? []
        matters = (try? store.matters()) ?? []
        deliverables = (try? store.deliverables()) ?? deliverables
        reloadSocialMetrics()
        runs = (try? store.runs()) ?? []
        var loadedMessages = (try? store.messages()) ?? []
        // 兼容旧版本：早期上传 Excel/文档时把整份文档写进了用户消息，重新进入对话会卡死。
        // 这里一次性迁移成简洁摘要并写回数据库，后续渲染和任务列表都不再处理超大文本。
        for index in loadedMessages.indices where loadedMessages[index].role == "user" {
            if let compact = Self.compactedAttachmentText(loadedMessages[index].text) {
                loadedMessages[index].text = compact
                try? store.updateMessageText(id: loadedMessages[index].id, text: compact)
            }
        }
        if didLoadMessages {
            for message in loadedMessages
            where !knownMessageIDs.contains(message.id) && message.role == "assistant" {
                markUnread(message.threadId)
            }
        }
        knownMessageIDs = Set(loadedMessages.map(\.id))
        didLoadMessages = true
        messages = loadedMessages
        let archived = (try? store.archivedTasks()) ?? []
        archivedTaskKeys = Set(archived.map { archiveKey(threadId: $0.threadId, taskId: $0.taskId) })
        settings = (try? store.loadSettings()) ?? .default
        LegalRegions.setCurrentCode(settings.effectiveLegalRegion)
        teamConfigured = (try? store.teamConfigured()) ?? false

        if selectedContactID == nil || !contacts.contains(where: { $0.id == selectedContactID }) {
            selectedContactID = contacts.first?.id
        }
        if selectedAssistantID == nil || !assistants.contains(where: { $0.id == selectedAssistantID }) {
            selectedAssistantID = assistants.first?.id
        }
        if pendingTasks.isEmpty {
            brief = BriefBuilder.build(store: store, settings: settings)
        }
    }

    var pendingApprovals: [Approval] { approvals.filter(\.isPending) }

    /// 当前线程正在查看的任务消息（跨群聊/私聊共享同一任务序列）。
    var threadMessages: [ChatMessage] {
        visibleThreadMessages
    }

    var selectedContentStyle: ContentStyle {
        contentStyles.first { $0.id == selectedContentStyleID }
            ?? contentStyles.first
            ?? ContentStyleStore.builtins[0]
    }

    func selectContentStyle(_ id: String) {
        if contentStyles.contains(where: { $0.id == id }) {
            selectedContentStyleID = id
            showToast("已切换小媒风格：\(selectedContentStyle.name)")
        }
    }

    func saveContentStyle(_ style: ContentStyle) {
        if let index = contentStyles.firstIndex(where: { $0.id == style.id }) {
            if contentStyles[index].isBuiltin {
                // 内置风格不可覆盖：复制为自定义风格
                var copy = style
                copy.id = "custom-\(UUID().uuidString)"
                copy.name = style.name + "（自定义）"
                copy.isBuiltin = false
                contentStyles.append(copy)
                selectedContentStyleID = copy.id
            } else {
                contentStyles[index] = style
                selectedContentStyleID = style.id
            }
        } else {
            contentStyles.append(style)
            selectedContentStyleID = style.id
        }
        ContentStyleStore.saveCustom(contentStyles)
        showToast("风格已保存")
    }

    func deleteContentStyle(_ id: String) {
        guard let style = contentStyles.first(where: { $0.id == id }), !style.isBuiltin else { return }
        contentStyles.removeAll { $0.id == id }
        ContentStyleStore.saveCustom(contentStyles)
        if selectedContentStyleID == id { selectedContentStyleID = ContentStyleStore.builtins[0].id }
        showToast("自定义风格已删除")
    }

    /// 小媒对话追加当前选中风格到系统提示词。
    func contentStyleContext(thread: String) -> String? {
        let contentID = assistants.first { $0.roleKey == "content" }?.id ?? "content"
        guard thread == "content" || thread == contentID else { return nil }
        let style = selectedContentStyle
        return "【当前律师选用的内容风格：\(style.name)】\n\(style.prompt)\n请在本次全部文案、口播稿、标题与视频脚本中严格体现该风格，并按该风格对应的画面风格「\(style.visualStyleTitle)」进行成片。"
    }

    func openPlatformSettings() {
        settingsAnchorRequest = "platform"
        section = .settings
    }

    func openVisualization(seed: String = "", moduleID: String? = nil) {
        visualizationSeedText = seed
        visualizationRequestedModuleID = moduleID
        openKnowledge("visualization")
    }

    func openKnowledge(_ mode: String) {
        // 工作性质入口归入「办案」；查询/查阅/资料型入口留在「知识」。
        if PracticeModeRequest.isWorkMode(mode) {
            practiceRequest = mode
            section = .practice
        } else {
            knowledgeRequest = mode
            section = .knowledge
        }
    }

    func openLawSearch(seed: String? = nil) {
        knowledgeSearchSeed = seed
        openKnowledge("laws")
    }

    func openEvidenceReading(seed: String? = nil) {
        evidenceSeedRequest = seed
        openKnowledge("evidence")
    }

    func openCalendar() {
        openCalendarRequested = true
        section = .dashboard
    }

    func openContent(_ request: String? = nil) {
        contentRequest = request
        section = .content
    }

    /// 开启一个独立新任务并把输入发送到指定线程（用于工作台智能搜索）。
    func sendInNewTask(thread: String, text: String) {
        chatTaskSelection[thread] = ""
        chatThread = thread
        section = .chat
        unreadThreads.remove(thread)
        send(text, imageData: nil, thread: thread, echoUserMessage: true)
    }

    /// 工作台第一智能搜索：识别律师工作意图并路由到对应业务模块/助理。
    func executeSmartSearch(_ raw: String, preferredAssistantID: String? = nil) {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if let preferred = preferredAssistantID, !preferred.isEmpty, preferred != "auto" {
            let assistant = assistants.first { $0.id == preferred || $0.roleKey == preferred }
            sendInNewTask(thread: assistant?.id ?? preferred, text: text)
            return
        }
        if let analysis = SmartSearchRouter.analyze(text) {
            executeSmartSearchRoute(analysis.route, rawText: text)
        } else {
            sendInNewTask(thread: "group", text: text)
        }
    }

    func openWorkbenchGeneration(_ kind: WorkbenchGenerationKind, seed: String) {
        workbenchGeneration = WorkbenchGenerationRequest(kind: kind, seed: seed)
    }

    /// 按已确认/已选择的业务路线直接进入对应办案或知识模块，并尽量把输入内容作为上下文带入。
    func executeSmartSearchRoute(_ route: SmartSearchRoute, rawText: String) {
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let bareModuleWords: Set<String> = [
            "文书", "文书起草", "文书模板", "进入文书", "打开文书", "文书起草工具",
            "打开文书模板", "证据阅卷", "阅卷", "可视化", "诉讼可视化", "打开可视化",
            "合同", "合同起草", "打开合同", "技能库", "技能", "专家", "专家工作流",
            "案例检索", "案例", "法规检索", "法规", "我的文档", "文档", "配方", "出稿"
        ]
        switch route.destination {
        case .evidenceReading:
            let seed = bareModuleWords.contains(text) ? nil : text
            openEvidenceReading(seed: seed)
        case .legalDocuments:
            let browseOnly = bareModuleWords.contains(text) || (text.contains("模板") && text.count <= 14)
            documentDraftingSeed = browseOnly ? nil : text
            openKnowledge("doc-templates")
        case .visualization:
            let seed = bareModuleWords.contains(text) ? "" : text
            openVisualization(seed: seed)
        case .contractStudio:
            openKnowledge("contracts")
        case .recipes:
            openKnowledge("recipes")
        case .runs:
            openKnowledge("runs")
        case .caseSearch:
            caseSearchSeed = (text.isEmpty || bareModuleWords.contains(text)) ? nil : text
            openKnowledge("cases")
        case .lawSearch:
            let bareLaw = ["法规", "法条", "法规检索", "查法条", "打开法规", "司法解释"].contains(text)
            let cleaned = SmartSearchRouter.cleanedLawQuery(from: text)
            let seed = bareLaw ? nil : (cleaned.isEmpty ? text : cleaned)
            openLawSearch(seed: (seed?.isEmpty ?? true) ? nil : seed)
        case .knowledge:
            openKnowledge(route.target ?? "skills")
        case .contentTask:
            let thread = assistants.first { $0.roleKey == "content" }?.id ?? "content"
            sendInNewTask(thread: thread, text: text)
        case .contentOverview:
            openContent(nil)
        case .calendar:
            let actionWords = ["新增", "添加", "新建", "安排", "预约", "提醒", "记一下", "帮我约", "改成", "删除", "取消", "面谈", "开庭", "开会"]
            if actionWords.contains(where: { text.contains($0) }) {
                sendInNewTask(thread: "group", text: text)
            } else {
                openCalendar()
            }
        case .clients:
            let actionWords = ["新增", "添加", "新建", "记录联系", "更新", "改成", "删除", "维护周期", "维护天数", "联系"]
            if actionWords.contains(where: { text.contains($0) }) {
                sendInNewTask(thread: "group", text: text)
            } else {
                section = .clients
            }
        case .deliverables:
            if ["生成", "做", "制作"].contains(where: { text.contains($0) }) {
                let thread = assistants.first { $0.roleKey == "content" }?.id ?? "content"
                sendInNewTask(thread: thread, text: text)
            } else {
                _ = WorkDocumentsFolder.prepare()
                showWorkDocuments = true
            }
        case .document:
            let thread = assistants.first { $0.roleKey == "document" }?.id ?? "document"
            sendInNewTask(thread: thread, text: text)
        case .chat, .general:
            sendInNewTask(thread: "group", text: text)
        }
    }

    func openChat(threadId: String) {
        let previousThread = chatThread
        let previousTask = activeTaskId(forThread: previousThread)
        chatThread = threadId
        section = .chat
        unreadThreads.remove(threadId)
        // 保留该线程上次选中的任务；普通切换助理/群聊不再重置上下文。
        // 群聊中刚交给某助理的任务，切到该助理私聊时自动续接；私聊里续写的群聊任务切回群聊也自动跟上。
        guard let previousTask, !isTaskArchived(threadId: previousThread, taskId: previousTask),
              ChatTaskResolver.task(taskId: previousTask, in: messages) != nil else { return }
        if let carried = ChatTaskResolver.carriedTaskId(
            fromThread: previousThread,
            toThread: threadId,
            activeTaskId: previousTask,
            in: messages
        ) {
            chatTaskSelection[threadId] = carried
        }
    }

    /// 带着当前内容/草稿打开对话：打开指定助理会话并把文本预填到输入框，不自动发送。
    func openChatWithDraft(threadId: String, text: String) {
        openChat(threadId: threadId)
        chatSeed = ChatComposerSeed(threadId: threadId, text: text)
    }

    // MARK: - Chat tasks (new task / archive / delete)

    private func archiveKey(threadId: String, taskId: String) -> String {
        "\(threadId)|\(taskId)"
    }

    func isTaskArchived(threadId: String, taskId: String) -> Bool {
        archivedTaskKeys.contains(archiveKey(threadId: threadId, taskId: taskId))
            || archivedTaskKeys.contains { $0.hasSuffix("|\(taskId)") }
    }

    private func allThreadMessages(_ threadId: String) -> [ChatMessage] {
        // 保留方法名兼容旧调用；返回全部消息以支持跨群聊/私聊的同一任务序列。
        messages
    }

    private func resolvedTaskId(for message: ChatMessage, in allMessages: [ChatMessage]) -> String {
        ChatTaskResolver.resolvedTaskId(for: message, in: allMessages)
    }

    private func archivedTaskIds() -> Set<String> {
        var result = Set<String>()
        for key in archivedTaskKeys {
            if let index = key.firstIndex(of: "|") {
                result.insert(String(key[key.index(after: index)...]))
            }
        }
        return result
    }

    /// 当前线程的任务摘要列表（按最近更新时间倒序）。
    /// 群聊中 @某个助理的任务会在该助理私聊中继续显示，私聊中同一任务的追问也会回到群聊序列。
    func chatTasks(for threadId: String, archived: Bool) -> [ChatTaskSummary] {
        let archivedIDs = archivedTaskIds()
        var result: [ChatTaskSummary] = []
        for taskId in ChatTaskResolver.taskIds(forThread: threadId, in: messages) {
            guard let snapshot = ChatTaskResolver.task(taskId: taskId, in: messages) else { continue }
            let isArchived = archivedIDs.contains(taskId) || isTaskArchived(threadId: threadId, taskId: taskId)
            guard isArchived == archived else { continue }
            let firstText = snapshot.request.text
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanTitle = firstText.isEmpty ? "未命名任务" : String(firstText.prefix(34))
            let last = snapshot.messages.last
            let previewText = (last?.text ?? "")
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            result.append(ChatTaskSummary(
                id: taskId,
                threadId: threadId,
                taskId: taskId,
                title: cleanTitle,
                preview: String(previewText.prefix(64)),
                updatedAt: last?.createdAt ?? snapshot.request.createdAt,
                messageCount: snapshot.messages.count,
                isArchived: isArchived
            ))
        }
        return result.sorted { $0.updatedAt > $1.updatedAt }
    }

    private func activeTaskId(forThread threadId: String) -> String? {
        ChatTaskResolver.activeTaskId(
            forThread: threadId,
            selection: chatTaskSelection[threadId],
            archivedTaskIds: archivedTaskIds(),
            in: messages
        )
    }

    /// 当前正在查看的任务 ID；没有选中时回退到该线程关联的最新未归档任务。
    var activeChatTaskId: String? {
        activeTaskId(forThread: chatThread)
    }

    var activeChatTaskSnapshot: ChatTaskSnapshot? {
        guard let taskId = activeChatTaskId else { return nil }
        return ChatTaskResolver.task(taskId: taskId, in: messages)
    }

    /// 只展示当前任务的消息（同一任务可跨群聊/私聊连续）。
    var visibleThreadMessages: [ChatMessage] {
        activeChatTaskSnapshot?.messages ?? []
    }

    /// 未归档的全部消息（跨线程），用于跨线程任务解析与模型历史。
    func nonArchivedThreadMessages(_ threadId: String) -> [ChatMessage] {
        let archivedIDs = archivedTaskIds()
        return messages.filter { message in
            let taskId = resolvedTaskId(for: message, in: messages)
            return !archivedIDs.contains(taskId)
        }
    }

    func activeThreadMessages(excludingArchived: Bool = true) -> [ChatMessage] {
        excludingArchived ? visibleThreadMessages : messages
    }

    func allMessagesForTask(_ taskId: String) -> [ChatMessage] {
        let all = messages
        return all.filter { resolvedTaskId(for: $0, in: all) == taskId }
    }

    func startNewChatTask(threadId: String? = nil) {
        let thread = threadId ?? chatThread
        chatTaskSelection[thread] = ""
        chatThread = thread
        section = .chat
        unreadThreads.remove(thread)
    }

    func openChatTask(threadId: String, taskId: String) {
        chatThread = threadId
        section = .chat
        unreadThreads.remove(threadId)
        chatTaskSelection[threadId] = taskId
    }

    func archiveChatTask(threadId: String, taskId: String) {
        do {
            try store.archiveTask(threadId: threadId, taskId: taskId)
        } catch {
            showToast("归档失败：\(error.localizedDescription)")
            return
        }
        archivedTaskKeys.insert(archiveKey(threadId: threadId, taskId: taskId))
        for (thread, selected) in chatTaskSelection where selected == taskId {
            chatTaskSelection[thread] = ""
        }
        showToast("任务已归档")
    }

    func deleteChatTask(threadId: String, taskId: String) {
        let all = messages
        let ids = all.filter { resolvedTaskId(for: $0, in: all) == taskId }.map(\.id)
        do {
            try store.deleteMessages(ids: ids)
            for key in archivedTaskKeys where key.hasSuffix("|\(taskId)") {
                if let index = key.firstIndex(of: "|") {
                    let ownerThread = String(key[..<index])
                    try? store.deleteArchivedTask(threadId: ownerThread, taskId: taskId)
                }
            }
            for id in ids { try? store.deleteThoughtMap(messageId: id) }
        } catch {
            showToast("删除失败：\(error.localizedDescription)")
            return
        }
        let removed = Set(ids)
        messages.removeAll { removed.contains($0.id) }
        archivedTaskKeys = archivedTaskKeys.filter { !$0.hasSuffix("|\(taskId)") }
        for (thread, selected) in chatTaskSelection where selected == taskId {
            chatTaskSelection[thread] = ""
        }
        showToast("任务已删除")
    }

    nonisolated static func compactedAttachmentText(_ text: String) -> String? {
        guard text.count > 3000,
              text.contains("【律师上传文档：") || text.contains("【律师上传文档】") || text.contains("请阅读以下律师上传的文档内容") else {
            return nil
        }
        var names: [String] = []
        if let regex = try? NSRegularExpression(pattern: #"【律师上传文档：([^】\n]+)】"#) {
            let ns = text as NSString
            for match in regex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
                let name = ns.substring(with: match.range(at: 1)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty, !names.contains(name) { names.append(name) }
            }
        }
        var requirement = ""
        if let range = text.range(of: "律师要求：", options: .backwards) {
            requirement = String(text[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if requirement.isEmpty { requirement = "按当前风格整理文案" }
        if requirement.count > 600 { requirement = String(requirement.prefix(600)) + "…" }
        let nameText = names.isEmpty ? "文档" : names.joined(separator: "、")
        return "📎 上传文档：\(nameText)\n律师要求：\(requirement)"
    }

    func deleteChatMessage(id: String) {
        guard let target = messages.first(where: { $0.id == id }) else { return }
        do {
            try store.deleteMessages(ids: [id])
        } catch {
            showToast("删除失败：\(error.localizedDescription)")
            return
        }
        try? store.deleteThoughtMap(messageId: id)
        messages.removeAll { $0.id == id }
        let taskId = target.taskId ?? ChatTaskResolver.resolvedTaskId(for: target, in: messages + [target])
        // 只删除这一条消息；仅当该任务已没有任何消息时才收起当前任务。
        if chatTaskSelection[target.threadId] == taskId,
           ChatTaskResolver.task(taskId: taskId, in: messages) == nil {
            chatTaskSelection[target.threadId] = ""
        }
        showToast("已删除消息")
    }

    func restoreChatTask(threadId: String, taskId: String) {
        for key in archivedTaskKeys where key.hasSuffix("|\(taskId)") {
            if let index = key.firstIndex(of: "|") {
                let ownerThread = String(key[..<index])
                try? store.unarchiveTask(threadId: ownerThread, taskId: taskId)
            }
        }
        try? store.unarchiveTask(threadId: threadId, taskId: taskId)
        archivedTaskKeys = archivedTaskKeys.filter { !$0.hasSuffix("|\(taskId)") }
        openChatTask(threadId: threadId, taskId: taskId)
        showToast("已恢复到对话")
    }

    // MARK: - 思路脑图

    func thoughtMap(for messageId: String) -> ThoughtMapDocument? {
        try? store.thoughtMap(messageId: messageId)
    }

    func thoughtMapRequest(for message: ChatMessage) -> String {
        let list = allThreadMessages(message.threadId)
        if let index = list.firstIndex(where: { $0.id == message.id }) {
            for i in stride(from: index - 1, through: 0, by: -1) where list[i].role == "user" {
                return list[i].text
            }
        }
        if let taskId = message.taskId, let snapshot = ChatTaskResolver.task(taskId: taskId, in: list) {
            return snapshot.request.text
        }
        return ""
    }

    /// 打开思路脑图时按需生成（同一回复只生成一次并缓存到本地数据库）；模型不可用时自动使用本地兜底结构。
    func loadOrGenerateThoughtMap(for message: ChatMessage) async -> ThoughtMapDocument {
        if let saved = try? store.thoughtMap(messageId: message.id) {
            return saved
        }
        let request = thoughtMapRequest(for: message)
        let assistant = assistants.first { $0.id == message.assistantId }
        let settings = (try? store.loadSettings()) ?? .default
        let list = allThreadMessages(message.threadId)
        let taskId = message.taskId ?? message.id
        let history = ChatTaskResolver.history(for: taskId, in: list, excludingMessageId: message.id, limit: 10)
        let root = await ThoughtMapGenerator.generate(
            settings: settings,
            request: request,
            reply: message.text,
            caseItems: message.caseItems ?? [],
            assistantName: assistant?.name ?? "助理",
            assistantRoleKey: assistant?.roleKey ?? "",
            history: history
        )
        let doc = ThoughtMapDocument(
            messageId: message.id,
            threadId: message.threadId,
            taskId: message.taskId,
            request: request,
            assistantId: message.assistantId,
            assistantName: assistant?.name ?? "助理",
            root: root
        )
        try? store.saveThoughtMap(doc)
        return doc
    }

    @discardableResult
    func saveThoughtMap(_ document: ThoughtMapDocument) -> ThoughtMapDocument {
        var updated = document
        updated.updatedAt = Date()
        updated.revisedByLawyer = true
        updated.revisionCount += 1
        try? store.saveThoughtMap(updated, source: .edited)
        return updated
    }

    /// 某条思路脑图的全部时间版本（从新到旧）；旧数据没有版本记录时，以当前脑图补一条初始版本。
    func thoughtMapVersions(for messageId: String) -> [ThoughtMapVersion] {
        var list = (try? store.thoughtMapVersions(messageId: messageId)) ?? []
        if list.isEmpty, let doc = try? store.thoughtMap(messageId: messageId) {
            let changes = ThoughtMapDiff.describeChanges(from: nil, to: doc.root)
            let seed = ThoughtMapVersion(
                messageId: messageId,
                savedAt: doc.updatedAt,
                root: doc.root,
                source: doc.revisedByLawyer ? .edited : .generated,
                changeSummary: changes.joined(separator: "；"),
                changes: changes,
                revisionCount: doc.revisionCount
            )
            try? store.saveThoughtMapVersion(seed)
            list = [seed]
        }
        return list
    }

    /// 恢复到指定时间的历史版本；会写回当前脑图并追加一条“恢复历史版本”记录。
    @discardableResult
    func restoreThoughtMapVersion(_ version: ThoughtMapVersion, for message: ChatMessage) -> ThoughtMapDocument? {
        guard let restored = try? store.restoreThoughtMap(messageId: message.id, versionId: version.id) else {
            showToast("恢复历史版本失败")
            return nil
        }
        showToast("已恢复到该时间点的思路版本")
        return restored
    }

    /// 律师保存修改后的思路脑图后，按新脑图重新整理交付内容并追加到同一对话任务。
    @discardableResult
    func regenerateWithThoughtMap(_ document: ThoughtMapDocument, for message: ChatMessage) -> Bool {
        let taskId = message.taskId ?? message.id
        // 任务可能跨越群聊/私聊：优先使用当前正在查看该任务的线程，保证返回的对话能看到进度与结果。
        let thread = (activeChatTaskId == taskId) ? chatThread : message.threadId
        if pendingTasks[taskId] != nil {
            let elapsed = pendingTaskStartedAt[taskId].map { Date().timeIntervalSince($0) } ?? 0
            if elapsed < 180 {
                showToast("当前任务正在处理中，请稍候")
                return false
            }
            // 清理异常残留的等待状态，避免任何情况下永久转圈。
            endTask(taskId)
        }
        // 取消同一任务旧的脑图重算请求，防止过期结果回写/覆盖。
        thoughtMapTaskHandles[taskId]?.cancel()
        thoughtMapWatchdogs[taskId]?.cancel()
        let all = nonArchivedThreadMessages(thread)
        let history = ChatTaskResolver.history(for: taskId, in: all, excludingMessageId: message.id, limit: 10)
        let request = document.request.isEmpty ? thoughtMapRequest(for: message) : document.request
        let skillContext = skillDirective(for: taskId)
        let token = UUID()
        thoughtMapRegenerationTokens[taskId] = token
        beginTask(taskId, thread: thread)
        thoughtMapStatus = "正在按修改后的思路重新整理…"
        selectedAssistantID = message.assistantId ?? selectedAssistantID
        let orchestrator = self.orchestrator
        let handle = Task { [weak self] in
            let reply = await orchestrator.reviseWithThoughtMap(
                request: request,
                previousReply: message.text,
                caseItems: message.caseItems ?? [],
                map: document,
                history: history,
                preferredAssistantId: message.assistantId,
                skillContext: skillContext,
                timeout: 90
            )
            await MainActor.run {
                guard let self, self.thoughtMapRegenerationTokens[taskId] == token else { return }
                self.thoughtMapRegenerationTokens.removeValue(forKey: taskId)
                self.thoughtMapTaskHandles.removeValue(forKey: taskId)
                self.thoughtMapWatchdogs[taskId]?.cancel()
                self.thoughtMapWatchdogs.removeValue(forKey: taskId)
                let replyMessage = ChatMessage(
                    role: "assistant",
                    assistantId: reply.assistant.id,
                    text: reply.text,
                    threadId: thread,
                    taskId: taskId
                )
                self.appendAssistantMessage(replyMessage)
                var revisedMap = document
                revisedMap.messageId = replyMessage.id
                revisedMap.threadId = thread
                revisedMap.taskId = taskId
                revisedMap.request = request
                revisedMap.assistantId = reply.assistant.id
                revisedMap.assistantName = reply.assistant.name
                revisedMap.updatedAt = Date()
                revisedMap.revisedByLawyer = true
                try? self.store.saveThoughtMap(revisedMap, source: .regenerated)
                // 确保无论成功/错误/超时，转圈状态一定结束。
                self.endTask(taskId)
                self.thoughtMapStatus = nil
                self.selectedAssistantID = reply.assistant.id
            }
        }
        thoughtMapTaskHandles[taskId] = handle
        // 双保险：即使底层模型请求或任务异常未返回，也会自动结束转圈并给出提示。
        let fallbackAssistantId = message.assistantId ?? "content"
        thoughtMapWatchdogs[taskId]?.cancel()
        thoughtMapWatchdogs[taskId] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 100 * 1_000_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run {
                guard let self, self.thoughtMapRegenerationTokens[taskId] == token else { return }
                self.thoughtMapTaskHandles[taskId]?.cancel()
                self.thoughtMapTaskHandles.removeValue(forKey: taskId)
                self.thoughtMapWatchdogs.removeValue(forKey: taskId)
                self.thoughtMapRegenerationTokens.removeValue(forKey: taskId)
                self.appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: fallbackAssistantId,
                    text: "按脑图重新整理超时，脑图修改已保存。请稍后重试，或直接告诉我需要改哪里。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ["重试整理", "先这样"]
                ))
                self.endTask(taskId)
                self.thoughtMapStatus = nil
            }
        }
        return true
    }

    func cancelThoughtMapRegeneration() {
        guard !thoughtMapTaskHandles.isEmpty || !thoughtMapWatchdogs.isEmpty || thoughtMapStatus != nil else { return }
        let handles = Array(thoughtMapTaskHandles.values) + Array(thoughtMapWatchdogs.values)
        let taskIds = Set(thoughtMapTaskHandles.keys).union(thoughtMapWatchdogs.keys)
        thoughtMapTaskHandles.removeAll()
        thoughtMapWatchdogs.removeAll()
        thoughtMapRegenerationTokens.removeAll()
        for handle in handles { handle.cancel() }
        for taskId in taskIds { endTask(taskId) }
        thoughtMapStatus = nil
        showToast("已取消重新整理，脑图修改已保存")
    }

    // MARK: - Right sidebar quick actions

    @discardableResult
    func addQuickAction(_ item: QuickActionItem) -> Bool {
        guard quickActions.count < QuickActionsStore.maxCount,
              !quickActions.contains(where: { $0.id == item.id }) else { return false }
        quickActions.append(item)
        QuickActionsStore.save(quickActions)
        return true
    }

    func removeQuickAction(_ item: QuickActionItem) {
        quickActions.removeAll { $0.id == item.id }
        QuickActionsStore.save(quickActions)
    }

    func saveQuickActions() {
        quickActions = Array(quickActions.prefix(QuickActionsStore.maxCount))
        QuickActionsStore.save(quickActions)
    }

    func performQuickAction(_ item: QuickActionItem) {
        switch item.kind {
        case "builtin":
            switch item.target {
            case "chat": openChat(threadId: "group")
            case "clients": section = .clients
            case "dashboard": section = .dashboard
            case "team": section = .team
            case "deliverables":
                _ = WorkDocumentsFolder.prepare()
                showWorkDocuments = true
            default: break
            }
        case "knowledge":
            openKnowledge(item.target)
        case "practice":
            openKnowledge(item.target)
        case "content":
            switch item.target {
            case "topics":
                generateTopics()
            case "production":
                startProduction()
            case "video":
                previewMedia(kind: "video")
            case "image":
                previewMedia(kind: "image")
            case "multiPublish":
                openContent("multiPublish")
            case "refreshMetrics":
                openContent(nil)
                collectSocialMetrics()
            case "refreshSessions":
                openContent(nil)
                refreshPlatformSessions(interactive: true)
            case "overview":
                openContent(nil)
            default:
                if item.target.hasPrefix("bind:") {
                    openContent(item.target)
                }
            }
        case "skill", "expert":
            useLegalSkill(kind: item.kind, id: item.target, name: item.title)
        default:
            break
        }
    }

    func markUnread(_ threadId: String) {
        guard !(section == .chat && chatThread == threadId) else { return }
        unreadThreads.insert(threadId)
    }

    func appendAssistantMessage(_ message: ChatMessage) {
        messages.append(message)
        knownMessageIDs.insert(message.id)
        try? store.appendMessage(message)
        markUnread(message.threadId)
    }

    var selectedContact: Contact? {
        contacts.first { $0.id == selectedContactID }
    }

    var selectedAssistant: Assistant? {
        assistants.first { $0.id == selectedAssistantID }
    }

    func refreshBrief() {
        brief = BriefBuilder.build(store: store, settings: settings)
        showToast("简报已刷新")
    }

    // MARK: - Chat

    private func handleCaseAnalysisQuickReply(_ text: String, thread: String) -> Bool {
        let actions = ["分析这些案例", "提炼裁判规则", "排查不利判例"]
        guard actions.contains(text) else { return false }
        let candidates = messages.filter {
            $0.role == "assistant" && !(($0.caseItems ?? []).isEmpty)
        }
        guard let target = candidates.last, let items = target.caseItems, !items.isEmpty else { return false }
        let list = messages
        let taskId = ChatTaskResolver.resolvedTaskId(for: target, in: list)
        var query = ""
        if let index = list.firstIndex(where: { $0.id == target.id }) {
            for i in stride(from: index - 1, through: 0, by: -1) where list[i].role == "user" {
                query = String(list[i].text.prefix(320))
                break
            }
        }
        // 快捷追问留在当前线程和当前任务里，不再跳转到小文线程另开任务丢失前面上下文。
        continueCaseAnalysis(
            query: query,
            items: items,
            focus: text,
            thread: thread,
            taskId: taskId
        )
        return true
    }

    /// 在当前对话/任务内继续分析案例（快捷回复“分析这些案例”等），保留前面消息与案例列表。
    func continueCaseAnalysis(
        query: String,
        items: [CaseSearchItem],
        focus: String? = nil,
        thread: String,
        taskId: String
    ) {
        guard !items.isEmpty else { return }
        let document = assistants.first { $0.roleKey == "document" }
        chatTaskSelection[thread] = taskId
        selectedAssistantID = document?.id
        unreadThreads.remove(thread)
        let display = focus ?? (items.count == 1 ? "分析所选案例" : "分析所选案例（\(items.count) 篇）")
        let userMessage = ChatMessage(
            id: UUID().uuidString,
            role: "user",
            text: display,
            threadId: thread,
            taskId: taskId
        )
        messages.append(userMessage)
        try? store.appendMessage(userMessage)
        beginTask(taskId, thread: thread)

        var prompt = CaseSearchPrompt.analysisPrompt(query: query, items: items)
        if let focus, !focus.isEmpty {
            prompt += "\n\n本次重点：请围绕「\(focus)」展开，但仍需遵守仅依据所给文书信息、不得编造的要求。"
        }
        let settingsSnapshot = (try? store.loadSettings()) ?? settings
        Task { [weak self] in
            guard let self else { return }
            guard settingsSnapshot.isModelConfigured else {
                await MainActor.run {
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "document",
                        text: "模型未配置，请先在 设置 → 模型 填写接口地址、模型名称和 API Key。",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: []
                    ))
                    self.endTask(taskId)
                }
                return
            }
            do {
                let reply = try await LLMClient().complete(
                    settings: settingsSnapshot,
                    system: "你是小文，中国执业律师的文书与案例助理。你只能依据提供的裁判文书检索结果进行分析总结，标明案号、法院、裁判日期；摘要不足时明确标注需打开原文核对；不得编造未出现的案号、当事人、法条或裁判观点。请始终使用规范、美观的 Markdown 排版输出：使用 ## 一级标题、### 二级标题、表格（列：案号 | 法院 | 裁判日期 | 裁判观点/摘要 | 与检索目的的关联）、要点列表和 **加粗重点**；不要输出原文 URL 或长串链接；表格内容较长时保持单元格简洁。",
                    user: prompt,
                    temperature: 0.25
                )
                await MainActor.run {
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "document",
                        text: reply,
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["提炼裁判规则", "排查不利判例", "再检索一次"]
                    ))
                    self.endTask(taskId)
                    self.selectedAssistantID = document?.id
                }
            } catch {
                await MainActor.run {
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "document",
                        text: "案例二次分析失败：\(error.localizedDescription)",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["重试一次", "先不用"]
                    ))
                    self.endTask(taskId)
                }
            }
        }
    }

    func send(_ text: String,
              imageData: Data? = nil,
              taskId explicitTaskId: String? = nil,
              visibleText: String? = nil,
              intentText: String? = nil) {
        send(text, imageData: imageData, thread: chatThread, echoUserMessage: true, taskId: explicitTaskId, visibleText: visibleText, intentText: intentText)
    }

    func send(_ text: String,
              imageData: Data?,
              thread overrideThread: String,
              echoUserMessage: Bool,
              taskId explicitTaskId: String? = nil,
              visibleText: String? = nil,
              intentText: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || imageData != nil else { return }

        // 上传文档时 trimmed 是包含整份 Excel/文档的模型上下文；
        // 意图识别只能看律师自己输入的要求，避免文档内容里的“出片/确认文案/封面”等字眼误触发本地流程。
        let intent: String = {
            if let intentText {
                return intentText.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if let visibleText, visibleText.contains("📎 上传文档："),
               let range = visibleText.range(of: "律师要求：") {
                return String(visibleText[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            return trimmed
        }()

        if handleCaseAnalysisQuickReply(intent, thread: overrideThread) {
            return
        }

        let prompt = trimmed.isEmpty ? "请看这张图片" : trimmed
        let recipe = imageData == nil ? ContractRecipeCodec.decode(from: prompt) : nil
        let skillUse = imageData == nil ? LegalSkillCodec.decode(prompt) : nil
        let display: String
        if let skillUse {
            display = skillUse.displayText
        } else if let recipe {
            let note = recipe.instruction.isEmpty ? "" : " · \(recipe.instruction.prefix(80))"
            display = "【合同配方】\(recipe.template.name)\(note)"
        } else if let visibleText, !visibleText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            display = visibleText
        } else {
            display = imageData == nil ? prompt : "\(prompt) [图片]"
        }
        let base64 = imageData?.base64EncodedString()

        let thread = overrideThread
        // 跨群聊/私聊使用全部未归档消息解析任务；只有点「新任务」才强制开启新任务。
        let eligibleMessages = nonArchivedThreadMessages(thread)
        let explicitNewTask = chatTaskSelection[thread] == ""
        let previousActive = activeTaskId(forThread: thread)
        let scopedTaskId: String? = {
            if let explicit = explicitTaskId?.trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
                return explicit
            }
            if explicitNewTask { return nil }
            if let resolved = ChatTaskResolver.resolveTaskId(
                for: intent,
                in: eligibleMessages,
                assistants: assistants,
                preferredTaskId: previousActive
            ) {
                return resolved
            }
            // 连续对话默认接着当前线程任务；私聊首次进入时会继承群聊中分配给该助理的最近任务。
            return previousActive
        }()
        let taskId = scopedTaskId ?? UUID().uuidString
        chatTaskSelection[thread] = taskId
        let userMessageId = scopedTaskId == nil ? taskId : UUID().uuidString
        let userMessage = ChatMessage(
            id: userMessageId,
            role: "user",
            text: display,
            contextText: (display != prompt && display.hasPrefix("📎 上传文档：")) ? prompt : nil,
            threadId: thread,
            taskId: taskId
        )
        if echoUserMessage {
            messages.append(userMessage)
            try? store.appendMessage(userMessage)
        }
        beginTask(taskId, thread: thread)

        if let skillUse {
            taskSkillBindings[taskId] = "\(skillUse.kind):\(skillUse.id):\(skillUse.name)"
            persistTaskSkillBindings()
            answerWithLegalSkill(skillUse, thread: thread, taskId: taskId, excludingMessageId: userMessageId)
            return
        }

        if handleAPIConfigurationMessage(intent, thread: thread, taskId: taskId) {
            return
        }

        if handleBrandingResponse(intent, thread: thread, taskId: taskId) {
            return
        }

        if handleContentDecision(intent, thread: thread, taskId: taskId) {
            return
        }

        if let recipe {
            answerWithRecipe(recipe, thread: thread, taskId: taskId)
            return
        }

        if handleArtifactIntent(intent, thread: thread, taskId: taskId) {
            return
        }

        if handleMediaIntent(intent, imageData: imageData, thread: thread, taskId: taskId) {
            return
        }

        if handleProductionIntent(intent, thread: thread, taskId: taskId) {
            return
        }

        if handleCaseSearchIntent(intent, thread: thread, taskId: taskId) {
            return
        }

        if let outcome = WorkbenchActions.handle(
            text: intent,
            store: store,
            defaultContactId: thread == "client" ? selectedContactID : nil
        ) {
            let replyMessage = ChatMessage(
                role: "assistant",
                assistantId: outcome.assistantId,
                text: outcome.reply,
                threadId: thread,
                taskId: taskId
            )
            appendAssistantMessage(replyMessage)
            endTask(taskId)
            reload()
            selectedAssistantID = outcome.assistantId
            return
        }

        Task {
            let preferred: String? = {
                if thread != "group" { return thread }
                if let explicit = self.preferredAssistantId(in: prompt) { return explicit }
                return ChatTaskResolver.lastAssistantId(forTaskId: taskId, in: self.messages)
            }()
            let history = ChatTaskResolver.history(
                for: taskId,
                in: self.nonArchivedThreadMessages(thread),
                excludingMessageId: userMessageId
            )
            let contentID = self.assistants.first { $0.roleKey == "content" }?.id ?? "content"
            let styleThread = (preferred == contentID || thread == contentID) ? contentID : thread
            let result = await orchestrator.respondDetailed(
                to: prompt,
                history: history,
                imageBase64: base64,
                mimeType: "image/jpeg",
                preferredAssistantId: preferred,
                skillContext: self.skillDirective(for: taskId),
                extraSystemContext: self.contentStyleContext(thread: styleThread)
            )
            let quickReplies: [String]? = result.caseSearchUsed
                ? (result.caseSearchItems.isEmpty ? ["再检索一次"] : ["分析这些案例", "提炼裁判规则", "排查不利判例", "再检索一次"])
                : nil
            let replyMessage = ChatMessage(
                role: "assistant",
                assistantId: result.assistant.id,
                text: result.text,
                threadId: thread,
                taskId: taskId,
                quickReplies: quickReplies,
                caseItems: result.caseSearchItems.isEmpty ? nil : result.caseSearchItems
            )
            self.appendAssistantMessage(replyMessage)
            self.endTask(taskId)
            self.selectedAssistantID = result.assistant.id
        }
    }

    private func answerWithLegalSkill(
        _ invocation: LegalSkillInvocation,
        thread: String,
        taskId: String,
        excludingMessageId: String
    ) {
        Task {
            let preferred = thread == "group" ? "document" : thread
            let history = ChatTaskResolver.history(
                for: taskId,
                in: self.nonArchivedThreadMessages(thread),
                excludingMessageId: excludingMessageId
            )
            let result = await orchestrator.respondDetailed(
                to: invocation.promptText,
                history: history,
                preferredAssistantId: preferred,
                skillContext: self.skillPromptContext(kind: invocation.kind, id: invocation.id)
            )
            let quickReplies: [String]? = result.caseSearchUsed
                ? (result.caseSearchItems.isEmpty ? ["再检索一次"] : ["分析这些案例", "提炼裁判规则", "排查不利判例", "再检索一次"])
                : nil
            let replyMessage = ChatMessage(
                role: "assistant",
                assistantId: result.assistant.id,
                text: result.text,
                threadId: thread,
                taskId: taskId,
                quickReplies: quickReplies,
                caseItems: result.caseSearchItems.isEmpty ? nil : result.caseSearchItems
            )
            self.appendAssistantMessage(replyMessage)
            self.endTask(taskId)
            self.selectedAssistantID = result.assistant.id
        }
    }

    /// 在知识库中点击“在对话中使用”：带着技能/专家进入文书助理对话并聚焦输入框。
    func useLegalSkill(kind: String, id: String, name: String) {
        let thread = "document"
        chatThread = thread
        section = .chat
        unreadThreads.remove(thread)
        chatSeed = ChatComposerSeed(
            threadId: thread,
            text: "",
            skillKind: kind,
            skillId: id,
            skillName: name
        )
    }

    /// 工作台「技能&应用」选中技能后：不跳转功能页面，直接在当前对话链路里由 AI 按技能协助处理。
    func sendWorkbenchSkill(kind: String?, id: String?, name: String?, thread: String, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let kind, let id, let name, ["skill", "expert", "custom"].contains(kind) {
            let targetThread = "document"
            chatTaskSelection[targetThread] = ""
            chatThread = targetThread
            section = .chat
            unreadThreads.remove(targetThread)
            let encoded = LegalSkillCodec.encode(kind: kind, id: id, name: name, task: trimmed)
            send(encoded, imageData: nil, thread: targetThread, echoUserMessage: true, visibleText: trimmed, intentText: trimmed)
        } else {
            let targetThread = thread.isEmpty ? "group" : thread
            sendInNewTask(thread: targetThread, text: trimmed)
        }
    }

    private func persistTaskSkillBindings() {
        if let data = try? JSONEncoder().encode(taskSkillBindings) {
            UserDefaults.standard.set(data, forKey: "openlawyer.task_skill_bindings")
        }
    }

    private func skillDirective(for taskId: String) -> String? {
        guard let binding = taskSkillBindings[taskId] else { return nil }
        let parts = binding.split(separator: ":", maxSplits: 2).map(String.init)
        guard parts.count == 3 else { return nil }
        return skillPromptContext(kind: parts[0], id: parts[1])
    }

    /// 统一获取技能/专家/律师自定义技能注入模型的规范。
    func skillPromptContext(kind: String, id: String) -> String? {
        if kind == "custom" {
            if let skill = customSkills.first(where: { $0.id == id }) ?? (try? store.customSkill(id: id)) {
                return LegalSkillLibrary.promptContext(customSkill: skill)
            }
            return nil
        }
        return LegalSkillLibrary.promptContext(kind: kind, id: id)
    }

    // MARK: - 律师自定义技能

    /// 大模型协助生成/完善自定义技能规范。
    func generateCustomSkillDraft(rough: String, existing: CustomSkill?) async -> CustomSkillDraft? {
        let snapshot = (try? store.loadSettings()) ?? settings
        return await CustomSkillDraftGenerator.generate(settings: snapshot, rough: rough, existing: existing)
    }

    @discardableResult
    func saveCustomSkill(_ skill: CustomSkill) -> Bool {
        let name = skill.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = skill.body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !body.isEmpty else {
            showToast("请填写技能名称和技能规范")
            return false
        }
        var saved = skill
        saved.name = name
        saved.summary = skill.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.body = body
        saved.updatedAt = Date()
        do {
            try store.saveCustomSkill(saved)
            customSkills = (try? store.customSkills()) ?? customSkills
            showToast("自定义技能已保存")
            return true
        } catch {
            showToast("保存自定义技能失败：\(error.localizedDescription)")
            return false
        }
    }

    func isFavoriteSkill(_ id: String) -> Bool {
        favoriteSkillIDs.contains(id)
    }

    func toggleFavoriteSkill(_ id: String) {
        do {
            let nowFavorite = try store.toggleFavoriteSkill(id: id)
            if nowFavorite {
                favoriteSkillIDs.insert(id)
            } else {
                favoriteSkillIDs.remove(id)
            }
            showToast(nowFavorite ? "已收藏为常用技能" : "已取消常用")
        } catch {
            showToast("收藏操作失败：\(error.localizedDescription)")
        }
    }

    func deleteCustomSkill(_ id: String) {
        try? store.deleteCustomSkill(id: id)
        customSkills = (try? store.customSkills()) ?? customSkills.filter { $0.id != id }
        favoriteSkillIDs.remove(id)
        // 清理历史任务中对该技能的绑定，避免下次追问引用已删除技能
        taskSkillBindings = taskSkillBindings.filter { !$0.value.hasPrefix("custom:\(id):") }
        persistTaskSkillBindings()
        showToast("自定义技能已删除")
    }

    private func callMCPCover(prompt: String) async -> URL? {
        guard let mcpClient else { return nil }
        return await Task.detached(priority: .userInitiated) {
            guard let text = try? mcpClient.callTool("generate_cover", arguments: ["prompt": prompt]),
                  let path = text.components(separatedBy: .newlines).last?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                  FileManager.default.fileExists(atPath: path) else {
                return nil
            }
            return URL(fileURLWithPath: path)
        }.value
    }

    private func describeCaseSearch(_ request: CaseSearchRequest) -> String {
        var parts: [String] = []
        if !request.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { parts.append(request.query) }
        if let cause = request.cause, !cause.isEmpty { parts.append("案由：\(cause)") }
        if let no = request.caseNo, !no.isEmpty { parts.append("案号：\(no)") }
        if let party = request.party, !party.isEmpty { parts.append("当事人：\(party)") }
        if let firm = request.lawFirm, !firm.isEmpty { parts.append("律所：\(firm)") }
        if let lawyer = request.lawyer, !lawyer.isEmpty { parts.append("律师：\(lawyer)") }
        if let province = request.province, !province.isEmpty { parts.append(province) }
        if let city = request.city, !city.isEmpty { parts.append(city) }
        if let court = request.courtName, !court.isEmpty { parts.append("法院：\(court)") }
        if let from = request.dateFrom, !from.isEmpty {
            parts.append("\(from) 至 \(request.dateTo?.isEmpty == false ? request.dateTo! : "今")")
        } else if let to = request.dateTo, !to.isEmpty {
            parts.append("截至 \(to)")
        }
        return parts.isEmpty ? "高级检索" : parts.joined(separator: " · ")
    }

    private func handleCaseSearchIntent(_ text: String, thread: String, taskId: String) -> Bool {
        guard let request = CaseSearchIntent.extractRequest(from: text, limit: 50) else { return false }
        let label = describeCaseSearch(request)
        guard !label.isEmpty else {
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "document",
                text: "你想检索什么案例？请给出关键词、案由或案号。",
                threadId: thread,
                taskId: taskId,
                quickReplies: []
            ))
            endTask(taskId)
            return true
        }
        caseSearchStatus = "正在通过你的中国裁判文书网登录会话检索「\(label)」"
        caseSearchProgressStartedAt = Date()
        appendAssistantMessage(ChatMessage(
            role: "assistant",
            assistantId: "document",
            text: "正在通过你的中国裁判文书网登录会话检索「\(label)」…",
            threadId: thread,
            taskId: taskId,
            quickReplies: []
        ))
        Task {
            let result = await Self.searchWenshu(request: request)
            await MainActor.run {
                self.caseSearchStatus = nil
                self.caseSearchProgressStartedAt = nil
                self.appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "document",
                    text: result.formattedReply(includeItems: false),
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: result.items.isEmpty ? ["再检索一次"] : ["分析这些案例", "提炼裁判规则", "排查不利判例", "再检索一次"],
                    caseItems: result.items.isEmpty ? nil : result.items
                ))
                self.endTask(taskId)
                self.selectedAssistantID = "document"
                if result.needLogin {
                    self.showToast("请先在 设置 → 案例检索 完成裁判文书网登录")
                }
            }
        }
        return true
    }

    func searchCasesOnline(query: String, limit: Int = 8) async -> CaseSearchResponse {
        await Self.searchWenshu(request: CaseSearchRequest(query: query, limit: limit))
    }

    func searchCasesOnline(_ request: CaseSearchRequest) async -> CaseSearchResponse {
        await Self.searchWenshu(request: request)
    }

    func fetchCaseArticle(url: String) async -> CaseArticleResponse {
        await Self.fetchWenshuArticle(url: url)
    }

    func analyzeCasesWithDocument(query: String, items: [CaseSearchItem], focus: String? = nil) {
        guard !items.isEmpty else { return }
        let document = assistants.first { $0.roleKey == "document" }
        let thread = document?.id ?? "document"
        selectedAssistantID = document?.id
        section = .chat
        chatThread = thread
        unreadThreads.remove(thread)
        chatTaskSelection[thread] = ""
        let taskId = UUID().uuidString
        chatTaskSelection[thread] = taskId
        let display = focus ?? (items.count == 1 ? "分析所选案例" : "分析所选案例（\(items.count) 篇）")
        let userMessage = ChatMessage(id: taskId, role: "user", text: display, threadId: thread, taskId: taskId)
        messages.append(userMessage)
        try? store.appendMessage(userMessage)
        beginTask(taskId, thread: thread)

        var prompt = CaseSearchPrompt.analysisPrompt(query: query, items: items)
        if let focus, !focus.isEmpty {
            prompt += "\n\n本次重点：请围绕「\(focus)」展开，但仍需遵守仅依据所给文书信息、不得编造的要求。"
        }
        let settingsSnapshot = settings
        Task {
            guard settingsSnapshot.isModelConfigured else {
                await MainActor.run {
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "document",
                        text: "模型未配置，请先在 设置 → 模型 填写接口地址、模型名称和 API Key。",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: []
                    ))
                    self.endTask(taskId)
                }
                return
            }
            do {
                let reply = try await LLMClient().complete(
                    settings: settingsSnapshot,
                    system: "你是小文，中国执业律师的文书与案例助理。你只能依据提供的裁判文书检索结果进行分析总结，标明案号、法院、裁判日期；摘要不足时明确标注需打开原文核对；不得编造未出现的案号、当事人、法条或裁判观点。请始终使用规范、美观的 Markdown 排版输出：使用 ## 一级标题、### 二级标题、表格（列：案号 | 法院 | 裁判日期 | 裁判观点/摘要 | 与检索目的的关联）、要点列表和 **加粗重点**；不要输出原文 URL 或长串链接；表格内容较长时保持单元格简洁。",
                    user: prompt,
                    temperature: 0.25
                )
                await MainActor.run {
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "document",
                        text: reply,
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["提炼裁判规则", "排查不利判例", "再检索一次"]
                    ))
                    self.endTask(taskId)
                    self.selectedAssistantID = document?.id
                }
            } catch {
                await MainActor.run {
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "document",
                        text: "案例二次分析失败：\(error.localizedDescription)",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["重试一次", "先不用"]
                    ))
                    self.endTask(taskId)
                }
            }
        }
    }

    nonisolated private static func searchWenshu(
        request: CaseSearchRequest,
        allowBroadening: Bool = true
    ) async -> CaseSearchResponse {
        guard let normalized = CaseSearchNaturalLanguage.refine(request) else {
            return CaseSearchResponse(ok: false, message: "请提供明确的案由、地区、时间、案号或关键词后再检索")
        }
        let direct = await runWenshuScript(normalized)
        guard allowBroadening, direct.ok, !direct.needLogin, direct.items.isEmpty else {
            return direct
        }
        var current = normalized
        var attempts: [(reason: String, request: CaseSearchRequest)] = []
        // 主体检索（律所/律师）优先尝试律所写法变体与字号全文交叉检索，避免丢失律所限定只查律师姓名。
        attempts.append(contentsOf: CaseSearchFallbackPlanner.entityAttempts(for: normalized))
        if let next = current.removingQuery() {
            current = next
            attempts.append(("去掉全文关键词", next))
        }
        if let next = current.removingDates() {
            current = next
            attempts.append(("放宽裁判日期", next))
        }
        if let next = current.removingRegion() {
            current = next
            attempts.append(("放宽地域至全国", next))
        }
        for attempt in attempts {
            let fallback = await runWenshuScript(attempt.request)
            if fallback.needLogin { return fallback }
            if fallback.ok && !fallback.items.isEmpty {
                return CaseSearchResponse(
                    ok: true,
                    count: fallback.count,
                    items: fallback.items,
                    needLogin: false,
                    message: "原条件 0 条，已自动放宽（\(attempt.reason)）后检索到 \(fallback.count) 篇",
                    query: fallback.query
                )
            }
        }
        return direct
    }

    nonisolated private static func runWenshuScript(_ request: CaseSearchRequest) async -> CaseSearchResponse {
        await BuiltInWenshu.search(request)
    }

    nonisolated private static func fetchWenshuArticle(url: String) async -> CaseArticleResponse {
        await BuiltInWenshu.fetchArticle(url: url)
    }

    nonisolated private static func parseCaseSearchOutput(
        _ result: (status: Int32, stdout: String, stderr: String)
    ) -> CaseSearchResponse {
        let lines = result.stdout
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        for line in lines.reversed() where line.hasPrefix("{") {
            if let data = line.data(using: .utf8),
               let decoded = try? JSONDecoder().decode(CaseSearchResponse.self, from: data) {
                return decoded
            }
        }
        let detail = result.stderr.isEmpty ? result.stdout : result.stderr
        return CaseSearchResponse(
            ok: false,
            needLogin: detail.contains("登录") || detail.contains("验证"),
            message: detail.isEmpty ? "裁判文书网检索脚本执行失败" : String(detail.prefix(240))
        )
    }

    private func handleArtifactIntent(_ text: String, thread: String, taskId: String) -> Bool {
        let isPPT = text.contains("PPT") || text.contains("ppt") || text.contains("演示文稿")
        let isH5 = text.contains("H5") || text.contains("h5") || text.contains("展示页")
        guard isPPT || isH5 else { return false }

        let lawyer = settings.lawyerName
        let firm = settings.firmName
        let areas = PracticeAreaStore.load().sorted().joined(separator: "、")
        let title = isPPT ? "\(lawyer)律师 · 专业服务介绍" : "\(lawyer)律师 · 法律服务"
        let subtitle = "把复杂法律问题，变成可执行方案"

        if isPPT {
            startWorkflow(id: "ppt", title: "介绍 PPT · \(title)", threadId: thread, taskId: taskId)
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "好，我用你的资料直接做一份介绍 PPT，完成后发到这里。",
                threadId: thread,
                taskId: taskId,
                quickReplies: []
            ))
            Task {
                let url = await makePPTFile(
                    title: title, name: lawyer, firm: firm,
                    areas: areas.isEmpty ? "公司商事、劳动用工" : areas,
                    phone: "", email: ""
                )
                await MainActor.run {
                    if let url {
                        self.finishWorkflow(id: "ppt", result: "已生成，可打开查看", announce: false)
                        self.recordDeliverable(type: "ppt", title: "介绍 PPT", path: url.path)
                        self.appendAssistantMessage(ChatMessage(
                            role: "assistant",
                            assistantId: "content",
                            text: "介绍 PPT 已生成，点击打开即可编辑。",
                            mediaPath: url.path,
                            mediaKind: "file",
                            threadId: thread,
                            taskId: taskId,
                            quickReplies: ["再改一版", "先这样"]
                        ))
                    } else {
                        self.finishWorkflow(id: "ppt", result: "生成失败", announce: false)
                        self.appendAssistantMessage(ChatMessage(
                            role: "assistant",
                            assistantId: "content",
                            text: "PPT 生成失败，请稍后重试。",
                            threadId: thread,
                            taskId: taskId,
                            quickReplies: ["重试一次", "先不做"]
                        ))
                    }
                }
            }
            endTask(taskId)
            return true
        }

        startWorkflow(id: "h5", title: "对外 H5 · \(title)", threadId: thread, taskId: taskId)
        appendAssistantMessage(ChatMessage(
            role: "assistant",
            assistantId: "content",
            text: "好，我生成一页对外展示 H5，并通过 Tailscale 公网地址发布，同时做一张带二维码的海报。",
            threadId: thread,
            taskId: taskId,
            quickReplies: []
        ))
        Task {
            let result = await makeH5Site(title: title, subtitle: subtitle, name: lawyer, firm: firm, areas: areas)
            await MainActor.run {
                if let result {
                    self.h5URL = result.url
                    self.h5Running = true
                    self.recordDeliverable(type: "h5", title: "对外 H5", path: result.poster?.path, url: result.url)
                    self.finishWorkflow(id: "h5", result: "已启动：\(result.url)", announce: false)
                    let addressNote = self.webServer.isPublic ? "Tailscale 公网 HTTPS" : "Tailscale HTTPS/本地地址"
                    let warning = self.webServer.lastError.map { "\n注意：\($0)" } ?? ""
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "对外 H5 已生成并启动（\(addressNote)）：\n\(result.url)\n\n已生成带二维码的海报，可在交付物里查看或下载。\(warning)",
                        mediaPath: result.poster?.path,
                        mediaKind: result.poster == nil ? nil : "image",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["再改一版", "先这样"]
                    ))
                } else {
                    self.finishWorkflow(id: "h5", result: "生成失败", announce: false)
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "H5 生成失败，请检查本地服务或 Tailscale。",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["重试一次", "先不做"]
                    ))
                }
            }
        }
        endTask(taskId)
        return true
    }

    private func makePPTFile(title: String, name: String, firm: String, areas: String, phone: String, email: String) async -> URL? {
        guard let script = deliverableScript("make-ppt.mjs") else { return nil }
        let out = deliverablesDirectory.appendingPathComponent("profile-\(Int(Date().timeIntervalSince1970)).pptx")
        let ok = await Task.detached(priority: .userInitiated) {
            Self.runNode(script: script, arguments: [
                "--title", title, "--name", name, "--firm", firm,
                "--areas", areas, "--phone", phone, "--email", email, "--out", out.path
            ])
        }.value
        return ok && FileManager.default.fileExists(atPath: out.path) ? out : nil
    }

    private func makeH5Site(title: String,
                            subtitle: String,
                            name: String,
                            firm: String,
                            areas: String) async -> (url: String, poster: URL?)? {
        guard let script = deliverableScript("make-h5.mjs") else { return nil }
        let site = deliverablesDirectory.appendingPathComponent("site", isDirectory: true)
        let ok = await Task.detached(priority: .userInitiated) {
            Self.runNode(script: script, arguments: [
                "--title", title, "--subtitle", subtitle, "--name", name,
                "--firm", firm, "--areas", areas, "--phone", "", "--email", "",
                "--outDir", site.path
            ])
        }.value
        guard ok, let url = webServer.start(directory: site) else { return nil }
        let poster = await makeH5Poster(url: url, title: title, subtitle: subtitle, firm: firm, areas: areas)
        return (url, poster)
    }

    private func makeH5Poster(url: String,
                              title: String,
                              subtitle: String,
                              firm: String,
                              areas: String) async -> URL? {
        await Task.detached(priority: .userInitiated) {
            Self.makeH5PosterSync(url: url, title: title, subtitle: subtitle, firm: firm, areas: areas)
        }.value
    }

    nonisolated private static func makeH5PosterSync(url: String,
                                                     title: String,
                                                     subtitle: String,
                                                     firm: String,
                                                     areas: String) -> URL? {
        let prompt = areas.isEmpty ? title : "\(title) \(areas)"
        guard let background = LocalMediaRenderer.generateImage(prompt: prompt, source: nil) else {
            return nil
        }
        return LocalMediaRenderer.composeCover(
            background: background,
            title: title,
            subtitle: subtitle,
            footer: firm,
            qrPayload: url
        )
    }

    private func isReferenceStyleRequest(_ text: String, hasImage: Bool) -> Bool {
        guard hasImage else { return false }
        if text.contains("图生图") { return true }
        let hasStyle = text.contains("风格") || text.contains("同款") || text.contains("模仿")
        let hasReference = text.contains("照着") || text.contains("照这个") || text.contains("照这")
            || text.contains("参考这张") || text.contains("参考这个") || text.contains("参考图")
            || text.contains("按这张") || text.contains("按照这") || text.contains("模仿")
        return hasStyle && hasReference
    }

    private func handleMediaIntent(_ text: String, imageData: Data?, thread: String, taskId: String) -> Bool {
        let imageWords = ["生成封面", "做一张封面", "文生图", "图生图", "生成图片",
                          "做海报", "封面图", "海报", "生成配图", "配一张图", "做张图",
                          "做一张图", "照着这个风格", "照这个风格", "参考这张图", "参考图"]
        let hasStyleIntent = isReferenceStyleRequest(text, hasImage: imageData != nil)
        guard hasStyleIntent || imageWords.contains(where: { text.contains($0) }) else { return false }
        if hasStyleIntent, let imageData {
            return startReferenceStyleFlow(prompt: text, imageData: imageData, thread: thread, taskId: taskId)
        }
        let source = imageData.flatMap { NSImage(data: $0) }
        let personal = text.contains("个人") || text.contains("专属") || text.contains("律师形象")
        let lawyer = settings.lawyerName
        let firm = settings.firmName
        let areas = PracticeAreaStore.load().sorted().prefix(3).joined(separator: " · ")
        Task {
            var generated = await Task.detached(priority: .userInitiated) {
                LocalMediaRenderer.generateImage(prompt: text, source: source)
            }.value
            if generated == nil, source == nil {
                generated = await callMCPCover(prompt: text)
            }
            var posterTitle = personal && !lawyer.isEmpty ? "\(lawyer)律师" : "封面"
            var posterSubtitle = personal && !areas.isEmpty ? areas : ""
            if personal, let raw = generated {
                generated = await Task.detached(priority: .userInitiated) {
                    LocalMediaRenderer.composeCover(background: raw,
                                                   title: posterTitle,
                                                   subtitle: posterSubtitle,
                                                   footer: firm) ?? raw
                }.value
            }
            let url = generated
            await MainActor.run {
                if let url {
                    let name = personal && !lawyer.isEmpty ? "\(lawyer)律师 · 个人海报" : "封面"
                    self.recordDeliverable(type: "poster", title: name, path: url.path)
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: source == nil ? "\(name)已完成。" : "已基于上传图片生成新封面。",
                        mediaPath: url.path,
                        mediaKind: "image",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["再生成一张", "先这样"]
                    ))
                } else {
                    let reason = ComfyImageClient.lastError
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: reason.isEmpty
                            ? "封面生成失败，请检查图片素材或稍后重试。"
                            : "封面生成失败：\(reason)",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["重试一次", "先不做"]
                    ))
                }
                self.endTask(taskId)
            }
        }
        return true
    }

    // MARK: - 对话内自动接入第三方 API

    private func handleAPIConfigurationMessage(_ text: String, thread: String, taskId: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed == "先不用" || trimmed == "取消接入" || trimmed == "先取消" {
            guard awaitingComfyConfiguration || pendingReferencePrompt != nil else { return false }
            awaitingComfyConfiguration = false
            pendingReferencePrompt = nil
            pendingReferenceImageData = nil
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "好的，已取消这次接入。",
                threadId: thread,
                taskId: taskId,
                quickReplies: []
            ))
            endTask(taskId)
            return true
        }
        if trimmed == "读取剪贴板并接入" || trimmed == "读取剪贴板" {
            guard awaitingComfyConfiguration || pendingReferencePrompt != nil else { return false }
            let pasted = NSPasteboard.general.string(forType: .string) ?? ""
            if let info = ComfyConfigParser.parse(pasted) {
                startComfyConfiguration(info, thread: thread, taskId: taskId)
            } else {
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "剪贴板里没有识别到可用的接入信息。请先把服务商发给你的那一整段文字复制下来（里面通常有 http 开头的地址和 key），再点一次；也可以直接粘贴到对话框发给我。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ["读取剪贴板并接入", "先不用"]
                ))
                endTask(taskId)
            }
            return true
        }
        if trimmed == "配置好了，重新生成" || trimmed == "重新生成参考风格图" || trimmed == "重试一次" {
            guard let prompt = pendingReferencePrompt, let data = pendingReferenceImageData else { return false }
            awaitingComfyConfiguration = false
            return runReferenceStyleGeneration(prompt: prompt, imageData: data, thread: thread, taskId: taskId)
        }
        if awaitingComfyConfiguration || pendingReferencePrompt != nil || trimmed.lowercased().contains("comfyui") {
            if let info = ComfyConfigParser.parse(trimmed) {
                startComfyConfiguration(info, thread: thread, taskId: taskId)
                return true
            }
        }
        let lower = trimmed.lowercased()
        if !trimmed.contains("http") && (lower.contains("comfyui") || lower.contains("comfy ui")
            || trimmed.contains("接入图像生成") || trimmed.contains("配置图像生成") || trimmed.contains("接入绘图")) {
            awaitingComfyConfiguration = true
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: """
                好的，我们来接入图像生成服务（ComfyUI 或第三方兼容 API）。

                你不用自己去设置里填：把服务商给你的接入信息整段复制，直接粘贴到对话框发给我，或者复制后点下面的按钮，我会自动识别地址和密钥并填好。

                示例：ComfyUI地址：http://100.118.184.70:8189 密钥：sk-xxxx
                """,
                threadId: thread,
                taskId: taskId,
                quickReplies: ["读取剪贴板并接入", "先不用"]
            ))
            endTask(taskId)
            return true
        }
        if awaitingComfyConfiguration {
            if trimmed.count <= 100 {
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "我没有识别到 API 地址。你可以直接把服务商给你的接入信息整段粘贴发我（需要包含 http:// 或 https:// 开头的地址），或者复制后点下面的按钮，我来自动填写。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ["读取剪贴板并接入", "先不用"]
                ))
                endTask(taskId)
                return true
            }
            awaitingComfyConfiguration = false
        }
        return false
    }

    private func startComfyConfiguration(_ info: ComfyConnectionInfo, thread: String, taskId: String) {
        ComfyImageStore.save(endpoint: info.endpoint)
        ComfyImageStore.save(apiKey: info.apiKey)
        MediaProviderStore.select(MediaProviderStore.comfyImage, for: .textToImage)
        MediaProviderStore.select(MediaProviderStore.comfyImage, for: .imageToImage)
        awaitingComfyConfiguration = false
        appendAssistantMessage(ChatMessage(
            role: "assistant",
            assistantId: "content",
            text: "已自动识别并填入 ComfyUI API 地址：\(info.endpoint)\n正在检测连接…",
            threadId: thread,
            taskId: taskId,
            quickReplies: []
        ))
        let endpoint = info.endpoint
        Task {
            let probe = await Task.detached(priority: .userInitiated) {
                ComfyImageClient.probe(endpoint: endpoint)
            }.value
            await MainActor.run {
                if probe.ok {
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "ComfyUI API 已自动填好，连接成功：\(probe.message)。以后按参考图风格生成图片会直接使用这个服务。",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: []
                    ))
                    if let prompt = self.pendingReferencePrompt, let data = self.pendingReferenceImageData {
                        _ = self.runReferenceStyleGeneration(prompt: prompt, imageData: data, thread: thread, taskId: taskId)
                    } else {
                        self.endTask(taskId)
                    }
                } else {
                    self.awaitingComfyConfiguration = true
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "地址已经自动填好，但连接检测失败：\(probe.message)。请确认服务商给的地址和密钥是否完整，也可以把新的接入信息再发我。",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["读取剪贴板并接入", "先不用"]
                    ))
                    self.endTask(taskId)
                }
            }
        }
    }

    private func startReferenceStyleFlow(prompt: String, imageData: Data, thread: String, taskId: String) -> Bool {
        pendingReferencePrompt = prompt
        pendingReferenceImageData = imageData
        guard ComfyImageStore.isConfigured else {
            awaitingComfyConfiguration = true
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: """
                我识别到你想让我参考这张图片的风格来生成新图。这个功能需要接入一个图像生成服务（ComfyUI 或第三方兼容 API）。

                不用去设置里慢慢找：把服务商给你的接入信息整段复制，直接粘贴到对话框发给我，或者复制后点下面的按钮，我会自动识别地址和密钥并填好。

                示例：ComfyUI地址：http://100.118.184.70:8189 密钥：sk-xxxx
                """,
                threadId: thread,
                taskId: taskId,
                quickReplies: ["读取剪贴板并接入", "先不用"]
            ))
            endTask(taskId)
            return true
        }
        return runReferenceStyleGeneration(prompt: prompt, imageData: imageData, thread: thread, taskId: taskId)
    }

    private func runReferenceStyleGeneration(prompt: String, imageData: Data, thread: String, taskId: String) -> Bool {
        appendAssistantMessage(ChatMessage(
            role: "assistant",
            assistantId: "content",
            text: "正在识别参考图风格并生成新图…",
            threadId: thread,
            taskId: taskId,
            quickReplies: []
        ))
        let settingsSnapshot = self.settings
        let imageBase64 = imageData.base64EncodedString()
        let isPNG = imageData.starts(with: [0x89, 0x50, 0x4E, 0x47])
        let mimeType = isPNG ? "image/png" : "image/jpeg"
        let lawyer = settingsSnapshot.lawyerName
        let firm = settingsSnapshot.firmName
        Task {
            let brief = await Self.analyzeReferenceStyle(
                settings: settingsSnapshot,
                requestText: prompt,
                imageBase64: imageBase64,
                mimeType: mimeType
            )
            let raw = await Task.detached(priority: .userInitiated) {
                LocalMediaRenderer.generateReferenceStyleImage(
                    prompt: brief.stylePrompt,
                    negative: brief.negativePrompt.isEmpty
                        ? "文字, 汉字, 字母, 数字, logo, 水印, 低清晰度, 变形, 血腥"
                        : brief.negativePrompt,
                    referenceImageData: imageData
                )
            }.value
            let warning = ComfyImageClient.lastError
            let wantsCover = prompt.contains("封面") || prompt.contains("海报")
                || prompt.contains("标题") || !brief.title.isEmpty
            let composeTitle = brief.title.isEmpty ? (wantsCover ? "封面" : "") : brief.title
            var finalURL = raw
            if let raw, !composeTitle.isEmpty {
                let subtitle = brief.subtitle
                finalURL = await Task.detached(priority: .userInitiated) {
                    LocalMediaRenderer.composeCover(
                        background: raw,
                        title: composeTitle,
                        subtitle: subtitle,
                        footer: firm
                    ) ?? raw
                }.value
            }
            await MainActor.run {
                if let url = finalURL {
                    self.pendingReferencePrompt = nil
                    self.pendingReferenceImageData = nil
                    let name = composeTitle.isEmpty ? "参考风格图片" : composeTitle
                    self.recordDeliverable(type: "poster", title: name, path: url.path)
                    let note = warning.isEmpty ? "" : "（\(warning)）"
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: composeTitle.isEmpty
                            ? "已参考你上传图片的风格生成新图。\(note)"
                            : "已参考你上传图片的风格生成新封面。\(note)",
                        mediaPath: url.path,
                        mediaKind: "image",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["再生成一张", "先这样"]
                    ))
                } else {
                    let reason = ComfyImageClient.lastError
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "参考图风格生成失败：\(reason.isEmpty ? "请检查图片素材或稍后重试" : reason)。可以到 设置 → 媒体模型 检查 ComfyUI API 地址和密钥。",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["重试一次", "先不用"]
                    ))
                }
                self.endTask(taskId)
            }
        }
        return true
    }

    private struct ReferenceStylePayload: Decodable {
        let style_prompt: String?
        let negative_prompt: String?
        let title: String?
        let subtitle: String?
    }

    nonisolated private static func analyzeReferenceStyle(
        settings: AppSettings,
        requestText: String,
        imageBase64: String,
        mimeType: String
    ) async -> ReferenceStyleBrief {
        let fallback = ReferenceStyleBrief.fallback(request: requestText)
        guard settings.isModelConfigured else { return fallback }
        let system = """
        你是一名律师新媒体视觉编辑。请看律师上传的参考图，并阅读律师要求。请提炼参考图中可迁移的视觉风格（色调、光线、构图、材质、景深、摄影或插画风格、氛围），结合律师的用途，写一段用于图像生成模型的纯视觉提示词。
        规则：
        - 只迁移风格、色彩、光线、构图和质感，不复制参考图里的人物身份、品牌、标志、水印或文字。
        - 生成的画面必须完全无文字、无汉字、无字母、无数字、无 logo、无水印。
        - 如果律师要求做封面、海报、配图，请给出简洁中文主标题（不超过16字）和副标题（不超过24字，可为空）；如果律师只是要照这个风格生成一张普通图片，title 和 subtitle 留空。
        - 只输出合法 JSON，不要 Markdown 代码块，不要解释：{"style_prompt":"...","negative_prompt":"...","title":"...","subtitle":"..."}
        """
        let user = "律师的要求：\(requestText)"
        do {
            let raw = try await LLMClient().complete(
                settings: settings,
                system: system,
                user: user,
                imageBase64: imageBase64,
                mimeType: mimeType,
                temperature: 0.2
            )
            var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}") {
                text = String(text[start...end])
            }
            guard let data = text.data(using: .utf8),
                  let payload = try? JSONDecoder().decode(ReferenceStylePayload.self, from: data) else {
                return fallback
            }
            let stylePrompt = (payload.style_prompt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let negative = (payload.negative_prompt ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let title = (payload.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let subtitle = (payload.subtitle ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if stylePrompt.isEmpty { return fallback }
            return ReferenceStyleBrief(
                stylePrompt: stylePrompt,
                negativePrompt: negative.isEmpty ? fallback.negativePrompt : negative,
                title: title,
                subtitle: subtitle
            )
        } catch {
            return fallback
        }
    }

    private func taskSnapshot(thread: String, taskId: String) -> ChatTaskSnapshot? {
        // 同一任务的消息可能分布在群聊和助理私聊里，快照始终从全部消息取。
        ChatTaskResolver.task(taskId: taskId, in: messages)
    }

    private func handleProductionIntent(_ text: String, thread: String, taskId: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = taskSnapshot(thread: thread, taskId: taskId)
        let lastReply = snapshot?.lastReply
        let lastIsContentScript = lastReply?.assistantId == "content"
            && ["文案", "口播", "逐字稿", "分镜"].contains { lastReply?.text.contains($0) == true }
            && !(lastReply?.text.contains("请审片") ?? false)
            && !(lastReply?.text.contains("开始按律师专属墨金风格制作成片") ?? false)
        let wantsProduction = trimmed.contains("直接进成片")
            || trimmed == "可拍"
            || (lastIsContentScript && [
                "批准", "确认这版", "确认文案", "开始制作", "出片",
                "对，立刻做", "立刻做", "开始做", "进入成片", "开始生成", "确认制作",
                "制作吧", "开始制作"
            ].contains { trimmed.contains($0) })
        guard wantsProduction else { return false }
        let script = latestProductionScript(thread: thread, taskId: taskId)
        let started = startProduction(script: script, thread: thread, taskId: taskId, requirements: trimmed)
        if started {
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "开始按你的要求制作成片（\(lastProductionSummary)），完成后我第一时间发到这里，请你审片。",
                threadId: thread,
                taskId: taskId,
                quickReplies: []
            ))
        } else if production != nil {
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "已有一条成片正在制作中，完成后会发到对应对话里，请稍候。",
                threadId: thread,
                taskId: taskId,
                quickReplies: []
            ))
        } else {
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "没有找到可用文案，暂时不能出片。",
                threadId: thread,
                taskId: taskId,
                quickReplies: ["重新出文案", "换个主题", "先不做"]
            ))
        }
        endTask(taskId)
        return true
    }

    private func handleBrandingResponse(_ text: String, thread: String, taskId: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lastText = taskSnapshot(thread: thread, taskId: taskId)?.lastReply?.text ?? ""
        let asked = lastText.contains("片头片尾")
            || lastText.contains("请直接发：片头")
            || lastText.contains("片头用本期标题")
            || lastText.contains("回复「直接进成片」")
            || lastText.contains("视频要求")
        let explicitLines = trimmed.components(separatedBy: .newlines).contains {
            let line = $0.trimmingCharacters(in: .whitespaces)
            return line.hasPrefix("片头：") || line.hasPrefix("片头:")
                || line.hasPrefix("片尾：") || line.hasPrefix("片尾:")
        }
        guard asked || explicitLines else { return false }

        // 律师在确认文案时同时提交风格/配音/背景音乐/不要片头片尾等要求时，
        // 记录片头片尾后交给 handleProductionIntent 统一解析约束并出片。
        let productionWithRequirements = trimmed.contains("直接进成片")
            || trimmed.contains("确认文案")
            || trimmed.contains("确认这版")
            || trimmed.contains("不要片头")
            || trimmed.contains("不要片尾")
            || trimmed.contains("去掉片头")
            || trimmed.contains("去掉片尾")
            || trimmed.contains("无片头")
            || trimmed.contains("无片尾")
        if productionWithRequirements {
            var intro = VideoBrandingStore.intro
            var outro = VideoBrandingStore.outro
            var changed = false
            for line in trimmed.components(separatedBy: .newlines) {
                let clean = line.trimmingCharacters(in: .whitespaces)
                if clean.hasPrefix("片头：") || clean.hasPrefix("片头:") {
                    intro = String(clean.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    changed = true
                }
                if clean.hasPrefix("片尾：") || clean.hasPrefix("片尾:") {
                    outro = String(clean.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                    changed = true
                }
            }
            if changed { VideoBrandingStore.save(intro: intro, outro: outro) }
            return false
        }

        if asked && trimmed.contains("默认") {
            VideoBrandingStore.save(intro: "", outro: "")
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "好的，片头用本期标题，片尾用律师专属关注页。回复「直接进成片」开始制作。",
                threadId: thread,
                taskId: taskId,
                quickReplies: ChatQuickReplies.videoReady
            ))
            endTask(taskId)
            return true
        }

        if trimmed.contains("片头") || trimmed.contains("片尾") {
            var intro = VideoBrandingStore.intro
            var outro = VideoBrandingStore.outro
            for line in trimmed.components(separatedBy: .newlines) {
                let clean = line.trimmingCharacters(in: .whitespaces)
                if clean.hasPrefix("片头：") || clean.hasPrefix("片头:") {
                    intro = String(clean.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
                if clean.hasPrefix("片尾：") || clean.hasPrefix("片尾:") {
                    outro = String(clean.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                }
            }
            if intro.isEmpty && outro.isEmpty {
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "请直接发：片头：…… / 片尾：……",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ["用默认片头片尾", "先不做"]
                ))
            } else {
                VideoBrandingStore.save(intro: intro, outro: outro)
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "片头片尾已记录。你也可以同时说明配音音色、语速、背景音乐、画面风格（墨金/红金/墨绿）或不要 AI 配图；回复「直接进成片」开始制作。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ChatQuickReplies.videoReady
                ))
            }
            endTask(taskId)
            return true
        }
        return false
    }

    private func handleContentDecision(_ text: String, thread: String, taskId: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = taskSnapshot(thread: thread, taskId: taskId)
        let lastAssistantText = snapshot?.lastReply?.text ?? ""
        let hasContentReply = snapshot?.messages.contains {
            $0.role == "assistant" && $0.assistantId == "content"
        } ?? false
        let inReview = lastAssistantText.contains("请审片")
            || (lastAssistantText.contains("成片已生成") && lastAssistantText.contains("审片"))
            || lastAssistantText.contains("审片已通过")
            || lastAssistantText.contains("选择要发布的平台")
            || lastAssistantText.contains("全部发布 /")
            || lastAssistantText.contains("已暂停发布")
        let contentContext = inReview || hasContentReply
        // 短口令才按阶段控制处理；长段落（如把今日选题粘贴进对话）不得被“驳回/取消”等字眼误判。
        let isShortCommand = trimmed.count <= 30 && !trimmed.contains("\n")

        if isShortCommand && (trimmed.contains("审片通过") || trimmed == "确认成片") {
            guard contentContext else { return false }
            guard let video = latestReviewVideo(thread: thread, taskId: taskId) else {
                updateContentTask("等待成片")
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "当前任务还没有可审的成片，我先按这条需求的文案生成，出片后再请你确认。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: []
                ))
                endTask(taskId)
                let started = startProduction(script: latestProductionScript(thread: thread, taskId: taskId),
                                              thread: thread, taskId: taskId)
                if !started {
                    appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "没有找到可用文案，暂时不能出片。",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ["重新出文案", "先不做"]
                    ))
                }
                return true
            }
            let review = pendingApprovals
                .filter { $0.title.contains("审片") }
                .max { $0.createdAt < $1.createdAt }
            if let review, abs(review.createdAt.timeIntervalSince(video.createdAt)) < 300 {
                try? store.decideApproval(id: review.id, status: "approved")
            }
            finishWorkflow(id: "review", result: "审片通过", announce: false)
            startWorkflow(id: "publish", title: "发布 · \(latestContentTitle(thread: thread, taskId: taskId))",
                          threadId: thread, taskId: taskId)
            updateContentTask("审片通过，正在自动发布")
            let publish = Approval(
                title: "发布：内容成片",
                detail: "审片已通过，系统自动发布到已登录平台。",
                kind: "publish"
            )
            try? store.addApproval(publish)
            reload()
            updateContentTask("待选择发布平台")
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "审片已通过。请选择要发布的平台，直接输入即可：\n全部发布 / 抖音 / 小红书 / 视频号 / 快手",
                threadId: thread,
                taskId: taskId,
                quickReplies: ChatQuickReplies.platformSelection
            ))
            endTask(taskId)
            return true
        }

        let isMediaRequest = ["海报", "封面", "图片", "PPT", "ppt", "H5", "h5", "合同", "文档"].contains { trimmed.contains($0) }
        if isShortCommand && (trimmed == "重做" || trimmed.contains("重新做") || trimmed.contains("重新生成")) && !isMediaRequest {
            guard contentContext else { return false }
            updateContentTask("重新生成成片")
            let started = startProduction(thread: thread, taskId: taskId)
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: started ? "收到，重新生成一版成片。" : "已有一条成片正在制作中，完成后会发到对应对话里。",
                threadId: thread,
                taskId: taskId,
                quickReplies: []
            ))
            endTask(taskId)
            return true
        }

        if isShortCommand && (trimmed.contains("先不发布") || trimmed.contains("稍后发布")) {
            guard contentContext else { return false }
            updateContentTask("已暂停发布")
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "已暂停发布，成片保留在对话里，随时可以继续。",
                threadId: thread,
                taskId: taskId,
                quickReplies: ["继续发布", "先不做"]
            ))
            endTask(taskId)
            return true
        }

        if isShortCommand && (trimmed == "继续发布" || trimmed.contains("继续发布")) {
            guard contentContext else { return false }
            if latestReviewVideo(thread: thread, taskId: taskId) == nil {
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "这条任务还没有可发布的成片，先出片后再继续发布。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ["直接进成片", "先不做"]
                ))
            } else {
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "继续发布。请选择要发布的平台：\n全部发布 / 抖音 / 小红书 / 视频号 / 快手",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ChatQuickReplies.platformSelection
                ))
            }
            endTask(taskId)
            return true
        }

        if isShortCommand && (trimmed.contains("先不做") || trimmed.contains("先不拍")
            || trimmed.contains("先暂停") || trimmed.contains("先不出这条")
            || trimmed.contains("驳回") || trimmed.contains("取消内容")) {
            guard contentContext else { return false }
            updateContentTask("已结束当前内容任务")
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: "已结束当前内容任务，文案和成片都保留在对话里，需要时随时继续。",
                threadId: thread,
                taskId: taskId,
                quickReplies: ["重新开始", "先不做"]
            ))
            endTask(taskId)
            return true
        }

        let askedPlatforms = lastAssistantText.contains("选择要发布的平台")
            || lastAssistantText.contains("全部发布 /")
        if askedPlatforms {
            if trimmed.contains("全部发布") || trimmed.contains("全平台") {
                updateContentTask("正在发布全部平台")
                let started = publishLatestContent(platforms: nil, thread: thread, taskId: taskId)
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: started ? "好，开始发布到全部已登录平台，完成后把结果发回这里。" : "已有发布任务正在执行，稍后把结果发回这里。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: []
                ))
                endTask(taskId)
                return true
            }
            let mapping: [(String, PlatformTarget)] = [
                ("抖音", .douyin), ("小红书", .xiaohongshu),
                ("视频号", .wechat), ("快手", .kuaishou)
            ]
            if let match = mapping.first(where: { trimmed.contains($0.0) }) {
                updateContentTask("正在发布\(match.0)")
                let started = publishLatestContent(platforms: [match.1], thread: thread, taskId: taskId)
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: started ? "好，开始发布到\(match.0)，完成后把结果发回这里。" : "已有发布任务正在执行，稍后把结果发回这里。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: []
                ))
                endTask(taskId)
                return true
            }
        }

        if trimmed.contains("确认发布") {
            guard contentContext else { return false }
            guard latestReviewVideo(thread: thread, taskId: taskId) != nil else {
                updateContentTask("等待成片")
                appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "还没有可发布的成片，不能进入发布环节。",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ["直接进成片", "先不做"]
                ))
                endTask(taskId)
                return true
            }
            if let approval = pendingApprovals.first(where: { $0.title.contains("发布") && $0.isPending }) {
                try? store.decideApproval(id: approval.id, status: "approved")
            }
            updateContentTask("正在发布")
            reload()
            let started = publishLatestContent(platforms: nil, thread: thread, taskId: taskId)
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: "content",
                text: started ? "发布已确认，正在上传到已登录平台并完成发布。完成后我会把结果发回这里。" : "已有发布任务正在执行，完成后把结果发回这里。",
                threadId: thread,
                taskId: taskId,
                quickReplies: []
            ))
            endTask(taskId)
            return true
        }

        return false
    }

    private func latestReviewVideo(thread: String? = nil, taskId: String? = nil) -> ChatMessage? {
        let pool: [ChatMessage]
        if let thread, let taskId, let snapshot = taskSnapshot(thread: thread, taskId: taskId) {
            pool = snapshot.messages
        } else {
            pool = messages
        }
        return pool.last {
            $0.mediaKind == "video"
                && ($0.text.contains("请审片") || $0.text.contains("成片已生成"))
                && FileManager.default.fileExists(atPath: $0.mediaPath ?? "")
        }
    }

    private func latestContentTitle(thread: String? = nil, taskId: String? = nil) -> String {
        let pool: [ChatMessage]
        if let thread, let taskId, let snapshot = taskSnapshot(thread: thread, taskId: taskId) {
            pool = snapshot.messages
        } else {
            pool = messages
        }
        let candidates = pool.filter { $0.role == "assistant" && $0.assistantId == "content" }
        for message in candidates.reversed() {
            if let title = ContentText.extractTitle(
                from: message.text,
                lawyerName: settings.lawyerName
            ), !title.isEmpty {
                return String(title.prefix(30))
            }
        }
        return "律师说法"
    }

    private func latestContentDescription(thread: String? = nil, taskId: String? = nil) -> String {
        let script = productionScript(thread: thread, taskId: taskId)
        return String(script.prefix(160))
    }

    @discardableResult
    func publishLatestContent(platforms: [PlatformTarget]? = nil,
                              thread: String = "group",
                              taskId: String? = nil) -> Bool {
        guard !contentPublishing else { return false }
        guard let video = latestReviewVideo(thread: thread, taskId: taskId),
              let path = video.mediaPath else {
            showToast("还没有可发布的成片")
            return false
        }
        contentPublishing = true
        let title = latestContentTitle(thread: thread, taskId: taskId)
        let desc = latestContentDescription(thread: thread, taskId: taskId)

        Task {
            var lines: [String] = []
            for target in (platforms ?? PlatformTarget.allCases) {
                let session = await PlatformSessionChecker.check(target, interactive: true)
                guard session.loggedIn else {
                    lines.append("\(target.name)：登录失效，未发布")
                    continue
                }
                let result = await PlatformAdapter.publish(
                    target,
                    video: path,
                    title: title,
                    desc: desc,
                    confirm: true
                )
                lines.append(result.ok ? "\(target.name)：已发布" : "\(target.name)：发布失败")
            }
            await MainActor.run {
                self.contentPublishing = false
                self.finishWorkflow(id: "publish", result: lines.joined(separator: "；"), announce: false)
                self.updateContentTask("发布结果已返回")
                self.appendAssistantMessage(ChatMessage(
                    role: "assistant",
                    assistantId: "content",
                    text: "多平台发布结果：\n" + lines.joined(separator: "\n"),
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ["查看新媒体数据", "再做一条", "先这样"]
                ))
                self.showToast("发布流程已执行")
            }
        }
        return true
    }

    private func answerWithRecipe(_ payload: ContractRecipeCodec.Payload, thread: String, taskId: String) {
        Task {
            do {
                let text = try await ContractDrafter.draft(
                    template: payload.template,
                    values: [:],
                    reference: "",
                    settings: settings,
                    instructions: payload.instruction
                )
                let assistant = assistants.first { $0.roleKey == "document" }
                    ?? assistants.first
                let reply = ChatMessage(
                    role: "assistant",
                    assistantId: assistant?.id ?? "document",
                    text: "已按配方《\(payload.template.name)》生成合同。右键这条消息可导出 PDF。\n\n\(text)",
                    threadId: thread,
                    taskId: taskId
                )
                appendAssistantMessage(reply)
                if let assistant { selectedAssistantID = assistant.id }
                endTask(taskId)
            } catch {
                let reply = ChatMessage(
                    role: "assistant",
                    assistantId: assistants.first { $0.roleKey == "document" }?.id ?? "document",
                    text: "配方已识别，但生成失败：\(error.localizedDescription)",
                    threadId: thread,
                    taskId: taskId,
                    quickReplies: ["重试一次", "先不做"]
                )
                appendAssistantMessage(reply)
                endTask(taskId)
                showToast("合同生成失败")
            }
        }
    }

    private func implicitContentAssistant(in text: String) -> String? {
        let contentWords = ["视频", "口播", "文案", "选题", "成片", "分镜", "封面"]
        guard contentWords.contains(where: { text.contains($0) }) else { return nil }
        let otherRoles = ["合同", "律师函", "客户", "日程", "预约", "法规", "案例"]
        guard !otherRoles.contains(where: { text.contains($0) }) else { return nil }
        return assistants.first(where: { $0.roleKey == "content" })?.id
    }

    private func preferredAssistantId(in text: String) -> String? {
        let labels = [
            "chief": "总控", "content": "内容", "client": "客户",
            "document": "文书", "schedule": "日程", "intel": "资讯"
        ]

        for assistant in assistants {
            if text.contains("@\(assistant.name)") || text.contains(assistant.name) {
                return assistant.id
            }
            let label = labels[assistant.roleKey] ?? ""
            if !label.isEmpty, text.contains(label) {
                return assistant.id
            }
        }
        return nil
    }

    struct ProductionState {
        var title: String
        var stage: String
        var progress: Double
        var eta: Date
    }

    private var lastProductionOptions: VideoGenerationOptions?
    private var lastProductionSummary: String {
        lastProductionOptions?.summary ?? "当前默认设置"
    }

    private func videoInstructionText(thread: String?, taskId: String?, extra: String = "") -> String {
        var parts: [String] = []
        if let thread, let taskId, let snapshot = taskSnapshot(thread: thread, taskId: taskId) {
            parts.append(contentsOf: snapshot.messages.filter { $0.role == "user" }.map(\.text))
        } else if thread != nil {
            let list = messages.filter { $0.role == "user" }
            parts.append(contentsOf: list.suffix(4).map(\.text))
        } else {
            let list = messages.filter { $0.role == "user" && ($0.threadId == "content" || $0.threadId == "group") }
            parts.append(contentsOf: list.suffix(4).map(\.text))
        }
        if !extra.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(extra)
        }
        return parts.joined(separator: "\n")
    }

    @discardableResult
    func startProduction(script providedScript: String? = nil,
                         thread overrideThread: String? = nil,
                         taskId explicitTaskId: String? = nil,
                         requirements: String = "") -> Bool {
        guard production == nil else { return false }
        let replyThread = overrideThread ?? (chatThread == "content" ? "content" : "group")
        let taskId = explicitTaskId
        let script = (providedScript ?? productionScript(thread: replyThread, taskId: taskId))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard script.count >= 8 else {
            updateContentTask("缺少可用文案，未生成成片")
            showToast("没有找到完整口播文案")
            return false
        }
        let baseImages: String
        if VideoStyleStore.images == "off" {
            baseImages = "off"
        } else if VideoStyleStore.images == "on" {
            baseImages = "auto"
        } else {
            baseImages = MediaProviderStore.selected(.textToImage) == MediaProviderStore.comfyImage ? "auto" : "off"
        }
        let instruction = videoInstructionText(thread: replyThread, taskId: taskId, extra: requirements)
        let options = VideoGenerationOptions.resolve(
            instruction: instruction,
            baseStyle: selectedContentStyle.visualStyle,
            baseMusic: selectedContentStyle.music ?? VideoStyleStore.music,
            baseImages: baseImages,
            baseVoice: selectedContentStyle.voice ?? TTSVoiceStore.voice,
            baseRate: selectedContentStyle.rate.map { TTSVoiceStore.defaultRate + 20 * $0 } ?? TTSVoiceStore.rate,
            baseIntro: VideoBrandingStore.intro,
            baseOutro: VideoBrandingStore.outro
        )
        lastProductionOptions = options
        let eta = Date().addingTimeInterval(3 * 60)
        let title = latestContentTitle(thread: replyThread, taskId: taskId)
        production = ProductionState(title: title, stage: "按律师要求合成画面与配音", progress: 0.35, eta: eta)
        startWorkflow(id: "production", title: "成片制作 · \(title)", threadId: replyThread, taskId: taskId)
        updateContentTask("生成成片（\(options.summary)）· 预计 \(Self.timeString(eta))")
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let videoDir = base.appendingPathComponent("OpenLawyer/videos", isDirectory: true)
        try? FileManager.default.createDirectory(at: videoDir, withIntermediateDirectories: true)
        let out = videoDir.appendingPathComponent("OpenLawyer-\(Int(Date().timeIntervalSince1970)).mp4")
        let lawyerName = settings.lawyerName
        let firmName = settings.firmName
        let areas = PracticeAreaStore.load().sorted().prefix(3).joined(separator: " · ")

        DispatchQueue.global(qos: .userInitiated).async {
            DispatchQueue.main.async {
                self.production?.stage = "准备配音与渲染环境（首次会自动安装依赖）"
                self.production?.progress = 0.2
            }
            // 使用默认神经网络音色时先确保 edge-tts 可用；失败则由 make_video.py 用经过校验的系统中文语音兜底。
            if options.voice.hasPrefix("edge:") {
                _ = Toolbox.ensureTTSRuntime()
            }
            let runtime: VideoRuntime
            switch Toolbox.ensureVideoRuntime() {
            case .success(let value):
                runtime = value
            case .failure(let error):
                let detail = error.localizedDescription
                DispatchQueue.main.async {
                    self.production = nil
                    self.updateContentTask("成片生成失败")
                    self.finishWorkflow(id: "production", result: "生成失败", announce: false)
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "成片生成失败：\(detail)",
                        threadId: replyThread,
                        taskId: taskId,
                        quickReplies: ["重试制作", "先不做"]
                    ))
                    self.showToast("成片生成失败：\(detail.prefix(50))")
                }
                return
            }
            DispatchQueue.main.async {
                self.production?.stage = "按律师要求合成画面与配音"
                self.production?.progress = 0.35
            }
            let videoScript = Toolbox.path("video/make_video.py")
                ?? FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Library/Application Support/OpenLawyer/tools/video/make_video.py").path
            var arguments = [
                "--title", title,
                "--script", script,
                "--out", out.path,
                "--voice", options.voice,
                "--rate", "\(options.rate)",
                "--intro", options.intro,
                "--outro", options.outro,
                "--images", options.images,
                "--image-endpoint", ComfyImageStore.endpoint,
                "--lawyer", lawyerName,
                "--firm", firmName,
                "--areas", areas,
                "--style", options.style,
                "--music", options.music
            ]
            if options.skipTitle { arguments.append("--skip-title") }
            if options.skipOutro { arguments.append("--skip-outro") }
            let result = Toolbox.runVideoScript(
                python: runtime.python,
                script: videoScript,
                arguments: arguments,
                environment: runtime.environment,
                timeout: 1800
            )
            let ok = result.status == 0 && FileManager.default.fileExists(atPath: out.path)
            let detail = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            let shortDetail: String = {
                guard !detail.isEmpty else { return "退出码 \(result.status)" }
                let tail = String(detail.suffix(400))
                let lines = tail.split(separator: "\n").suffix(4).joined(separator: "\n")
                return lines.count > 400 ? String(lines.suffix(400)) : lines
            }()

            DispatchQueue.main.async {
                self.production = nil
                if ok {
                    self.updateContentTask("成片已生成，等待审片")
                    let thread = replyThread
                    let message = ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "成片已生成（\(self.lastProductionSummary)），请审片。确认通过后我再安排发布。",
                        mediaPath: out.path,
                        mediaKind: "video",
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: ChatQuickReplies.videoReview
                    )
                    self.appendAssistantMessage(message)
                    self.finishWorkflow(id: "production", result: "成片已生成，等待审片", announce: false)
                    self.startWorkflow(id: "review", title: "审片 · \(title)", threadId: thread, taskId: taskId)
                    let approval = Approval(
                        title: "审片：内容成片",
                        detail: "成片已生成，请确认画面、字幕和配音。文件：\(out.lastPathComponent)",
                        kind: "publish"
                    )
                    try? self.store.addApproval(approval)
                    self.approvals = (try? self.store.approvals()) ?? self.approvals
                    self.showToast("成片已生成，已加入待审批")
                } else {
                    self.updateContentTask("成片生成失败")
                    self.finishWorkflow(id: "production", result: "生成失败", announce: false)
                    self.appendAssistantMessage(ChatMessage(
                        role: "assistant",
                        assistantId: "content",
                        text: "成片生成失败，请重试或检查配音与渲染环境。\n\n错误信息：\(shortDetail)",
                        threadId: replyThread,
                        taskId: taskId,
                        quickReplies: ["重试制作", "先不做"]
                    ))
                    self.showToast("成片生成失败：\(shortDetail.prefix(60))")
                }
            }
        }
        return true
    }

    private func isContentStatusText(_ text: String) -> Bool {
        let statusMarkers = [
            "成片已生成", "请审片", "开始按律师专属墨金风格", "已收到，正在执行",
            "片头用本期标题", "片头片尾已记录",
            "审片已通过", "已暂停发布", "发布已确认", "当前还没有可审", "没有找到可用文案",
            "重新生成一版成片", "⏰", "✅ 成片制作", "已发布", "发布失败", "正在上传",
            "请选择要发布的平台", "选择要发布的平台"
        ]
        if statusMarkers.contains(where: { text.contains($0) }) { return true }
        // 只有纯流程提示（没有正文/标题/发布标题等口播稿特征）才算状态消息；
        // 正常口播稿末尾附带的“回复「直接进成片」”不能把整条文案误判成状态文本。
        if text.contains("回复「")
            && !text.contains("正文")
            && !text.contains("口播标题")
            && !text.contains("发布标题") {
            return true
        }
        return false
    }

    private func scriptLikeScore(_ text: String) -> Int {
        var score = 0
        if text.contains("发布标题") { score += 4 }
        if text.contains("推荐：") { score += 2 }
        if text.contains("备选：") { score += 1 }
        if text.contains("标题：") || text.contains("标题:") { score += 3 }
        if text.contains("口播") || text.contains("逐字稿") { score += 2 }
        if text.contains("文案") { score += 1 }
        if text.contains("。") { score += 1 }
        if text.count >= 80 { score += 1 }
        return score
    }

    private func latestScriptMessage(thread: String? = nil, taskId: String? = nil) -> ChatMessage? {
        var pool = messages
        if let thread, let taskId, let snapshot = taskSnapshot(thread: thread, taskId: taskId) {
            pool = snapshot.messages
        }
        func pick(from source: [ChatMessage]) -> ChatMessage? {
            let candidates = source.filter {
                $0.role == "assistant"
                    && $0.assistantId == "content"
                    && !isContentStatusText($0.text)
                    && !ContentText.looksLikeProductionMeta($0.text)
                    && !$0.text.contains("标题已锁定")
                    && !$0.text.contains("标题锁定")
                    && !$0.text.contains("分镜脚本")
                    && !$0.text.contains("| 时间 |")
            }
            if let latest = candidates.last(where: { scriptLikeScore($0.text) >= 4 }) {
                return latest
            }
            return candidates.last(where: {
                $0.text.count > 60
                    && $0.text.contains("。")
                    && scriptLikeScore($0.text) >= 3
            })
        }
        if let scoped = pick(from: pool) { return scoped }
        // 指定了任务就只在任务内找文案；绝不跨任务抓上一条文案来配音。
        return nil
    }

    private func latestProductionScript(thread: String? = nil, taskId: String? = nil) -> String {
        guard let message = latestScriptMessage(thread: thread, taskId: taskId) else { return "" }
        let script = productionScript(from: message.text)
        return script.count >= 8 ? script : ""
    }

    private func productionScript(thread: String? = nil, taskId: String? = nil) -> String {
        guard let message = latestScriptMessage(thread: thread, taskId: taskId) else { return "" }
        return productionScript(from: message.text)
    }

    private func productionScript(from text: String) -> String {
        // 流程确认/规格说明不是口播稿，禁止被拿来配音。
        if ContentText.looksLikeProductionMeta(text)
            && !text.contains("发布标题")
            && !text.contains("口播稿")
            && !text.contains("逐字稿") {
            return ""
        }
        let cleaned = ContentText.cleanSpokenScript(text, lawyerName: settings.lawyerName)
        let flat = cleaned
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(flat.prefix(1200))
    }

    private func updateContentTask(_ task: String) {
        guard var content = assistants.first(where: { $0.roleKey == "content" }) else { return }
        content.currentTask = task
        try? store.updateAssistant(content)
        if let index = assistants.firstIndex(where: { $0.id == content.id }) {
            assistants[index] = content
        }
    }

    static func timeString(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    // MARK: - Assistants

    func rename(_ assistant: Assistant, to newName: String) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        var updated = assistant
        updated.name = name
        try? store.updateAssistant(updated)
        reload()
        selectedAssistantID = assistant.id
        showToast("已重命名为「\(name)」")
    }

    func setTrust(_ assistant: Assistant, _ level: TrustLevel) {
        var updated = assistant
        updated.trustLevel = level
        try? store.updateAssistant(updated)
        reload()
        showToast("\(assistant.name) · 信任级别：\(level.label)")
    }

    func saveTeam(_ updated: [Assistant]) {
        for assistant in updated {
            try? store.updateAssistant(assistant)
        }
        try? store.setTeamConfigured(true)
        teamConfigured = true
        reload()
        showToast("团队设置已保存")
    }

    func toggle(_ assistant: Assistant) {
        var updated = assistant
        updated.enabled.toggle()
        try? store.updateAssistant(updated)
        reload()
    }

    // MARK: - Contacts

    func addContact(_ contact: Contact) {
        try? store.addContact(contact)
        reload()
        selectedContactID = contact.id
        showToast("客户已添加")
    }

    func updateContact(_ contact: Contact) {
        try? store.updateContact(contact)
        reload()
        showToast("客户资料已更新")
    }

    func recordContact(_ contact: Contact, note: String = "") {
        guard let updated = try? store.recordContact(contactId: contact.id, note: note) else { return }
        reload()
        let next = updated.nextFollowupAt.map { BriefBuilder.displayDate($0) } ?? "—"
        showToast("已记录联系 · 下次维护 \(next)")
    }

    func deleteContact(_ contact: Contact) {
        try? store.deleteContact(id: contact.id)
        reload()
        showToast("客户已删除")
    }

    // MARK: - Matters

    func addMatter(_ matter: Matter) {
        try? store.addMatter(matter)
        reload()
        showToast("事项已建立")
    }

    func updateMatter(_ matter: Matter) {
        try? store.updateMatter(matter)
        reload()
        showToast("事项已更新")
    }

    func deleteMatter(_ matter: Matter) {
        try? store.deleteMatter(id: matter.id)
        reload()
        showToast("事项已删除")
    }

    func matters(for contactID: String) -> [Matter] {
        matters.filter { $0.contactId == contactID }
    }

    // MARK: - Events

    func addEvent(_ event: WorkEvent) {
        try? store.addEvent(event)
        reload()
        showToast("已加入日历")
    }

    func updateEvent(_ event: WorkEvent) {
        try? store.updateEvent(event)
        reload()
        showToast(event.status == "done" ? "日程已完成" : "日程已更新")
    }

    func deleteEvent(_ event: WorkEvent) {
        try? store.deleteEvent(id: event.id)
        reload()
        showToast("日程已删除")
    }

    func toggleEventDone(_ event: WorkEvent) {
        var updated = event
        updated.status = event.status == "done" ? "scheduled" : "done"
        try? store.updateEvent(updated)
        reload()
    }

    /// 工作台快速指令：能结构化执行就直接落库，否则交给对话里的模型处理。
    @discardableResult
    func quickCommand(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if let outcome = WorkbenchActions.handle(text: trimmed, store: store, defaultContactId: selectedContactID) {
            let userMessage = ChatMessage(role: "user", text: trimmed, threadId: "group")
            messages.append(userMessage)
            try? store.appendMessage(userMessage)
            appendAssistantMessage(ChatMessage(
                role: "assistant",
                assistantId: outcome.assistantId,
                text: outcome.reply,
                threadId: "group"
            ))
            reload()
            showToast(String(outcome.reply.prefix(42)))
            return true
        }
        send(trimmed, imageData: nil, thread: "group", echoUserMessage: true)
        openChat(threadId: "group")
        return false
    }

    // MARK: - Knowledge

    func addDocument(_ document: KnowledgeDocument) {
        try? store.addDocument(document)
        reload()
        showToast("文档已入库")
    }

    func deleteDocument(_ document: KnowledgeDocument) {
        try? store.deleteDocument(id: document.id)
        reload()
        showToast("文档已删除")
    }

    func exportPDF(title: String, body: String, reference: String = "") {
        let isChatDocument = title == "法律文书" || title == "对话记录"
            || title == "证据阅卷报告" || MarkdownDocumentExporter.looksLikeMarkdown(body)
        if isChatDocument,
           let url = MarkdownDocumentExporter.exportPDF(
                title: title,
                body: body,
                lawyerName: settings.lawyerName,
                firmName: settings.firmName
           ) {
            WorkDocumentHistoryStore.shared.scanNow()
            NSWorkspace.shared.open(url)
            showToast("PDF 已导出到工作文档")
            return
        }
        let options = ContractPDFExporter.Options(
            title: title,
            body: body,
            lawyerName: settings.lawyerName,
            firmName: settings.firmName,
            reference: reference
        )
        guard let url = ContractPDFExporter.export(options) else {
            showToast("PDF 导出失败")
            return
        }
        WorkDocumentHistoryStore.shared.scanNow()
        NSWorkspace.shared.open(url)
        showToast("PDF 已导出到工作文档")
    }

    func exportWord(title: String, body: String, redRanges: [NSRange] = []) {
        if let url = MarkdownDocumentExporter.exportWord(
            title: title,
            body: body,
            lawyerName: settings.lawyerName,
            firmName: settings.firmName,
            redRanges: redRanges
        ) {
            WorkDocumentHistoryStore.shared.scanNow()
            NSWorkspace.shared.open(url)
            showToast("Word 已导出到工作文档")
            return
        }
        showToast("Word 导出失败")
    }

    // MARK: - 文书模板库

    func saveDocumentTemplate(_ template: LegalDocumentTemplate) {
        var updated = template
        updated.updatedAt = Date()
        if let index = documentTemplates.firstIndex(where: { $0.id == updated.id }) {
            documentTemplates[index] = updated
        } else {
            documentTemplates.append(updated)
        }
        LegalDocumentTemplateLibrary.saveCustom(documentTemplates)
        showToast("文书模板已保存")
    }

    func deleteDocumentTemplate(_ template: LegalDocumentTemplate) {
        guard !template.builtin else {
            showToast("内置模板不可删除")
            return
        }
        documentTemplates.removeAll { $0.id == template.id }
        LegalDocumentTemplateLibrary.saveCustom(documentTemplates)
        showToast("文书模板已删除")
    }

    @discardableResult
    func addImportedDocumentTemplates(_ templates: [LegalDocumentTemplate]) -> Int {
        var added = 0
        for var template in templates {
            template.builtin = false
            template.updatedAt = Date()
            if documentTemplates.contains(where: { $0.id == template.id }) { continue }
            if documentTemplates.contains(where: { $0.name == template.name }) {
                let base = template.name
                var suffix = 2
                var candidate = "\(base)（我的模板）"
                while documentTemplates.contains(where: { $0.name == candidate }) {
                    candidate = "\(base)（我的模板 \(suffix)）"
                    suffix += 1
                }
                template.name = candidate
            }
            documentTemplates.append(template)
            added += 1
        }
        if added > 0 {
            LegalDocumentTemplateLibrary.saveCustom(documentTemplates)
        }
        return added
    }

    func saveContractTemplate(_ template: ContractTemplate) {
        if let index = contractTemplates.firstIndex(where: { $0.id == template.id }) {
            contractTemplates[index] = template
        } else {
            contractTemplates.append(template)
        }
        ContractTemplateLibrary.saveCustom(contractTemplates)
        syncContractTemplatesToHub()
        showToast("合同模板已保存")
    }

    func syncContractTemplatesToHub() {
        let payload = contractTemplates.map { template in
            HubContractTemplate(
                id: template.id,
                name: template.name,
                category: template.category,
                summary: template.summary,
                fields: template.fields.map {
                    HubContractField(key: $0.key, label: $0.label,
                                     placeholder: $0.placeholder, multiline: $0.multiline)
                },
                sections: template.sections.map {
                    HubContractSection(heading: $0.heading, guidance: $0.guidance)
                },
                checklist: template.checklist,
                recipeText: ContractRecipeCodec.encode(template),
                source: template.source
            )
        }
        HubServer.shared.updateContractTemplates(payload)
    }

    func deleteContractTemplate(_ template: ContractTemplate) {
        guard !template.builtin else {
            showToast("内置模板不可删除")
            return
        }
        contractTemplates.removeAll { $0.id == template.id }
        ContractTemplateLibrary.saveCustom(contractTemplates)
        syncContractTemplatesToHub()
        showToast("模板已删除")
    }

    @discardableResult
    func importContractDocuments(
        _ items: [(title: String, body: String)],
        makeRecipes: Bool
    ) -> (documents: Int, recipes: Int) {
        var imported = 0
        var recipes = 0
        for item in items {
            let document = KnowledgeDocument(
                title: item.title,
                type: "合同",
                body: item.body,
                tags: "批量导入"
            )
            if (try? store.addDocument(document)) != nil {
                imported += 1
            }
            guard makeRecipes else { continue }
            var template = ContractTemplateExtractor.heuristic(from: document)
            let baseName = template.name
            if contractTemplates.contains(where: { $0.name == baseName }) {
                var candidate = "\(baseName)（我的范本）"
                var suffix = 2
                while contractTemplates.contains(where: { $0.name == candidate }) {
                    candidate = "\(baseName)（我的范本 \(suffix)）"
                    suffix += 1
                }
                template.name = candidate
            }
            contractTemplates.append(template)
            recipes += 1
        }
        if makeRecipes {
            ContractTemplateLibrary.saveCustom(contractTemplates)
            syncContractTemplatesToHub()
        }
        reload()
        showToast("已导入 \(imported) 份合同，生成 \(recipes) 个配方")
        return (imported, recipes)
    }

    func learnContractTemplate(from document: KnowledgeDocument) {
        showToast("正在提炼模板…")
        Task {
            let template = await ContractTemplateExtractor.extract(from: document, settings: settings)
            self.saveContractTemplate(template)
            self.showToast("已提炼模板：\(template.name)")
        }
    }

    func logClientActivity(
        contactID: String,
        kind: String,
        title: String,
        detail: String = ""
    ) {
        guard !contactID.isEmpty else { return }
        try? store.addActivity(ClientActivity(
            contactId: contactID,
            kind: kind,
            title: title,
            detail: detail
        ))
        reload()
    }

    func addRecipe(_ recipe: Recipe) {
        try? store.addRecipe(recipe)
        reload()
        showToast("配方已保存")
    }

    func execute(recipe: Recipe, inputs: [String: String]) {
        Task {
            let (output, model) = await orchestrator.generate(recipe: recipe, inputs: inputs)
            let run = GenerationRun(
                recipeId: recipe.id,
                recipeName: recipe.name,
                inputs: inputs,
                output: output,
                model: model,
                status: "done"
            )
            try? self.store.addRun(run)
            self.runs = (try? self.store.runs()) ?? []
            self.lastOutput = output
            self.lastOutputTitle = recipe.name
            self.showOutput = true
        }
    }

    // MARK: - Approvals

    func decide(_ approval: Approval, status: String) {
        try? store.decideApproval(id: approval.id, status: status)
        reload()
        showToast(status == "approved" ? "已批准：\(approval.title)" : "已驳回：\(approval.title)")
    }

    // MARK: - Content

    func generateTopicsBundle() async -> HotTopicsResponse {
        let settingsSnapshot = settings
        let directions = settingsSnapshot.effectiveHotTopicDirections
        let range = settingsSnapshot.effectiveHotTopicRange
        let limit = settingsSnapshot.effectiveHotTopicLimit
        let previousDraft = contentDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let excluded = Array(Set(hotTopicSeenTitles + hotTopics.map(\.title)))
        var fetched = await HotTopicsFetcher.fetch(
            directions: directions,
            range: range,
            limit: limit,
            excluding: excluded
        )
        if fetched.isEmpty && !excluded.isEmpty {
            hotTopicSeenTitles.removeAll()
            fetched = await HotTopicsFetcher.fetch(
                directions: directions,
                range: range,
                limit: limit,
                excluding: hotTopics.map(\.title)
            )
        }
        hotTopicSeenTitles.append(contentsOf: fetched.map(\.title))
        if hotTopicSeenTitles.count > 80 {
            hotTopicSeenTitles.removeFirst(hotTopicSeenTitles.count - 80)
        }
        hotTopics = fetched

        guard settingsSnapshot.isModelConfigured else {
            let text = "模型未配置，请先在 设置 → 模型 填写接口地址、模型名称和 API Key。"
            return HotTopicsResponse(ok: false, text: text, hotTopics: fetched, message: text)
        }
        let areas = PracticeAreaStore.load().sorted()
        let areaText = areas.isEmpty ? "通用法律" : areas.joined(separator: "、")
        let directionText = directions.joined(separator: "、")
        let rangeText = range == "today" ? "当天" : "本周"
        let hotText: String
        if fetched.isEmpty {
            hotText = "（本次未抓取到公开热榜结果。请如实告知律师未抓取到热点，不要编造热点事件。）"
        } else {
            hotText = fetched.enumerated().map { index, item in
                let heat = item.snippet.isEmpty ? "" : "（\(item.snippet)）"
                return "\(index + 1). [\(item.platformName)] \(item.title)\(heat)"
            }.joined(separator: "\n")
        }

        let user = """
        律师执业方向：\(areaText)。
        本次热点方向：\(directionText)
        时间范围：\(rangeText)
        抓取上限：\(limit) 条（实际抓取到 \(fetched.count) 条）

        当前热点（公开热榜，已按上述方向筛选；不要求与律师行业相关）：
        \(hotText)
        \(previousDraft.isEmpty ? "" : """

        上一批已生成选题（本次是换一批，必须使用全新热点、全新案例与全新切入角度，不能重复上一批标题、事件或结论）：
        \(String(previousDraft.prefix(700)))
        """)

        请直接输出 3 个短视频选题结果。本次必须是一批全新的选题。要求：
        - 只围绕本次热点方向挑选当前最热、时效最强的话题；
        - 只输出选题结果本身，禁止输出热点筛选过程、适配判断、铺垫、寒暄、总结或结尾追问；
        - 每个选题固定包含：标题（不超过20字，强钩子但不虚假标题党）、切入角度、核心事实、可引用法条、合规边界；
        - 只依据上面的热点标题与热度，不得编造事件细节、案件、数据或法条；不确定的地方标【待核实】；不承诺办案结果。
        """
        let contentName = assistants.first { $0.roleKey == "content" }?.name ?? "内容助理"
        let system = """
        你是\(contentName)，中国执业律师的新媒体内容主编。你只输出可直接使用的短视频选题结果，不解释抓取、筛选或分析过程，不复述热点列表，不写开场白、过程判断或结尾追问。严格围绕律师指定的热点方向，从热点中挑选最适合律师结合专业做新闻的 3 个选题。只依据提供的热点标题，不得编造热点事件、案件细节、法条或数据；不确定的内容标注【待核实】。不要写“标题已锁定”等流程话术，不要以律师称呼开头。
        """
        do {
            let reply = try await LLMClient().complete(
                settings: settingsSnapshot,
                system: system,
                user: user,
                temperature: 0.35
            )
            return HotTopicsResponse(ok: true, text: trimTopicProcess(reply), hotTopics: fetched)
        } catch {
            let text = "模型调用失败：\(error.localizedDescription)"
            return HotTopicsResponse(ok: false, text: text, hotTopics: fetched, message: error.localizedDescription)
        }
    }

    /// 只保留选题结果，去掉模型偶尔输出的热点筛选/适配判断等过程铺垫。
    private func trimTopicProcess(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        let markers = ["选题一", "选题1", "选题 1", "### 选题一", "**选题一", "## 选题一", "1. 选题一"]
        var earliest: String.Index?
        for marker in markers {
            if let range = trimmed.range(of: marker) {
                if earliest == nil || range.lowerBound < earliest! {
                    earliest = range.lowerBound
                }
            }
        }
        guard let markerIndex = earliest, markerIndex > trimmed.startIndex else {
            return trimmed
        }
        let lineStart = trimmed[..<markerIndex].lastIndex(of: "\n").map { trimmed.index(after: $0) } ?? markerIndex
        return String(trimmed[lineStart...]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func generateTopics(scheduled: Bool = false, openChat: Bool = true) {
        guard !topicsGenerating else { return }
        let taskId = UUID().uuidString
        beginTask(taskId, thread: "group")
        topicsGenerating = true
        let contentId = assistants.first { $0.roleKey == "content" }?.id ?? "content"
        Task {
            let response = await self.generateTopicsBundle()
            let text = response.text.trimmingCharacters(in: .whitespacesAndNewlines)
            let displayText = text.isEmpty ? (response.message.isEmpty ? "未能生成今日选题" : response.message) : text
            let message = ChatMessage(
                role: "assistant",
                assistantId: contentId,
                text: displayText,
                threadId: "group",
                taskId: taskId,
                quickReplies: response.ok ? [] : ["重试一次", "先不做"]
            )
            self.appendAssistantMessage(message)
            self.contentDraft = displayText
            self.topicsGenerating = false
            self.endTask(taskId)
            if !scheduled && openChat {
                self.openChat(threadId: "group")
            }
            if response.ok {
                self.showToast(scheduled ? "定时选题已生成" : "内容助理已生成 3 个选题")
            } else {
                self.showToast(displayText)
            }
        }
    }

    func previewMedia(kind: String) {
        let candidates = messages.filter {
            $0.mediaKind == kind
                && (kind != "video" || $0.text.contains("请审片"))
        }
        guard let message = candidates.last,
              let path = message.mediaPath,
              FileManager.default.fileExists(atPath: path) else {
            showToast(kind == "video" ? "还没有生成成片" : "还没有生成图文封面")
            return
        }
        NSWorkspace.shared.open(URL(fileURLWithPath: path))
    }

    // MARK: - Deliverables

    func recordDeliverable(
        type: String,
        title: String,
        path: String? = nil,
        url: String? = nil,
        contactID: String? = nil
    ) {
        let item = DeliverableItem(type: type, title: title, path: path, url: url,
                                   contactId: contactID, createdAt: Date())
        if type == "h5", let newURL = url, !newURL.hasPrefix("http://100.") {
            let legacy = ((try? store.deliverables()) ?? []).filter { old in
                old.type == "h5" && (old.url ?? "").hasPrefix("http://100.")
            }
            for old in legacy {
                try? store.deleteDeliverable(id: old.id)
            }
        }
        try? store.addDeliverable(item)
        deliverables = (try? store.deliverables()) ?? [item]
        HubServer.shared.updateDeliverables(deliverables)
    }

    func deleteDeliverable(_ item: DeliverableItem) {
        try? store.deleteDeliverable(id: item.id)
        reload()
        HubServer.shared.updateDeliverables(deliverables)
        showToast("交付物已删除")
    }

    private var deliverablesDirectory: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/OpenLawyer/deliverables", isDirectory: true)
    }

    func generatePoster(title: String, subtitle: String) {
        let prompt = subtitle.isEmpty ? title : "\(title) \(subtitle)"
        startWorkflow(id: "poster", title: "海报 · \(title)")
        Task {
            let firm = settings.firmName
            let url = await Task.detached(priority: .userInitiated) { () -> URL? in
                let raw = LocalMediaRenderer.generateImage(prompt: prompt, source: nil)
                guard let raw else { return nil }
                return LocalMediaRenderer.composeCover(background: raw,
                                                       title: title,
                                                       subtitle: subtitle,
                                                       footer: firm) ?? raw
            }.value
            await MainActor.run {
                guard let url else {
                    self.finishWorkflow(id: "poster", result: "生成失败")
                    self.showToast("海报生成失败")
                    return
                }
                self.recordDeliverable(type: "poster", title: title, path: url.path)
                self.finishWorkflow(id: "poster", result: "已生成，可打开查看")
                NSWorkspace.shared.open(url)
                self.showToast("海报已生成")
            }
        }
    }

    func generatePPT(title: String, subtitle: String, name: String, firm: String, areas: String, phone: String, email: String) {
        guard let script = deliverableScript("make-ppt.mjs") else {
            showToast("PPT 生成工具未安装")
            return
        }
        let out = deliverablesDirectory.appendingPathComponent("profile-\(Int(Date().timeIntervalSince1970)).pptx")
        startWorkflow(id: "ppt", title: "介绍 PPT · \(title)")
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Self.runNode(script: script, arguments: [
                    "--title", title, "--name", name, "--firm", firm,
                    "--areas", areas, "--phone", phone, "--email", email, "--out", out.path
                ])
            }.value
            await MainActor.run {
                if result, FileManager.default.fileExists(atPath: out.path) {
                    self.finishWorkflow(id: "ppt", result: "已生成，可打开查看")
                    NSWorkspace.shared.open(out)
                    self.showToast("介绍 PPT 已生成")
                } else {
                    self.finishWorkflow(id: "ppt", result: "生成失败")
                    self.showToast("PPT 生成失败")
                }
            }
        }
    }

    func generateH5(title: String, subtitle: String, name: String, firm: String, areas: String, phone: String, email: String) {
        guard let script = deliverableScript("make-h5.mjs") else {
            showToast("H5 生成工具未安装")
            return
        }
        let site = deliverablesDirectory.appendingPathComponent("site", isDirectory: true)
        startWorkflow(id: "h5", title: "对外 H5 · \(title)")
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Self.runNode(script: script, arguments: [
                    "--title", title, "--subtitle", subtitle, "--name", name,
                    "--firm", firm, "--areas", areas, "--phone", phone,
                    "--email", email, "--outDir", site.path
                ])
            }.value
            await MainActor.run {
                guard result, let url = self.webServer.start(directory: site) else {
                    self.finishWorkflow(id: "h5", result: "生成失败")
                    self.showToast("H5 生成失败")
                    return
                }
                self.h5URL = url
                self.h5Running = true
                Task { @MainActor in
                    let poster = await self.makeH5Poster(
                        url: url, title: title, subtitle: subtitle, firm: firm, areas: areas
                    )
                    self.recordDeliverable(type: "h5", title: "对外 H5", path: poster?.path, url: url)
                    self.finishWorkflow(id: "h5", result: "已启动：\(url)")
                    let label = self.webServer.isPublic ? "Tailscale 公网 HTTPS" : "Tailscale HTTPS/本地地址"
                    self.showToast("H5 已启动（\(label)）：\(url)")
                }
            }
        }
    }

    func stopH5() {
        webServer.stop()
        h5URL = ""
        h5Running = false
        showToast("H5 服务已停止")
    }

    func setWenshuBrowser(_ value: String) {
        wenshuBrowser = value
        UserDefaults.standard.set(value, forKey: "openlawyer.wenshu_browser")
    }

    nonisolated private static func wenshuBrowserKey() -> String {
        let value = UserDefaults.standard.string(forKey: "openlawyer.wenshu_browser") ?? "system"
        return value.isEmpty ? "system" : value
    }

    func openWenshuLogin() {
        BuiltInWenshu.openLogin()
        showToast("已打开内置浏览器，请完成中国裁判文书网登录；后续检索会自动复用登录态")
    }

    private func deliverableScript(_ name: String) -> String? {
        if let installed = Toolbox.path("deliverables/\(name)") { return installed }
        let path = deliverablesDirectory.appendingPathComponent(name).path
        return FileManager.default.fileExists(atPath: path) ? path : nil
    }

    nonisolated private static func runNode(script: String, arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", script] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: script).deletingLastPathComponent()
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }

    nonisolated private static func runNodeCapture(script: String, arguments: [String]) -> (status: Int32, stdout: String, stderr: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", script] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: script).deletingLastPathComponent()
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe
        do {
            try process.run()
            process.waitUntilExit()
            let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            return (
                process.terminationStatus,
                String(data: outData, encoding: .utf8) ?? "",
                String(data: errData, encoding: .utf8) ?? ""
            )
        } catch {
            return (1, "", error.localizedDescription)
        }
    }

    // MARK: - Settings

    func setAppearance(_ value: AppAppearance) {
        appearance = value
        AppearanceStore.save(value)
        applyAppearance()
    }

    func applyAppearance() {
        NSApp.appearance = appearance.nsAppearance
    }

    func setFontSize(_ value: AppFontSize) {
        fontSize = value
        FontSizeStore.save(value)
    }

    func saveSettings() {
        settings.practiceAreas = Array(PracticeAreaStore.load()).sorted()
        settings.legalRegion = settings.effectiveLegalRegion
        LegalRegions.setCurrentCode(settings.effectiveLegalRegion)
        try? store.saveSettings(settings)
        showToast("设置已保存")
    }

    func setLegalRegion(_ code: String) {
        let normalized = LegalRegions.region(code: code).code
        settings.legalRegion = normalized
        LegalRegions.setCurrentCode(normalized)
        try? store.saveSettings(settings)
    }

    func testModel() {
        modelTestResult = "正在连接…"
        Task {
            do {
                let reply = try await LLMClient().complete(
                    settings: settings,
                    system: "你是一个连通性测试助手，只回复 OK。",
                    user: "ping"
                )
                try? self.store.saveSettings(self.settings)
                self.modelTestResult = "连接成功 · \(reply.prefix(40)) · 已自动保存"
            } catch {
                self.modelTestResult = "连接失败 · \(error.localizedDescription)"
            }
        }
    }

    /// 首次引导：实际调用模型接口验证通过后才保存配置并允许进入下一步。
    func verifyModelForOnboarding() async -> (success: Bool, message: String) {
        var candidate = settings
        candidate.baseURL = candidate.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        candidate.model = candidate.model.trimmingCharacters(in: .whitespacesAndNewlines)
        candidate.apiKey = candidate.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard candidate.isModelConfigured else {
            let missing: LLMError
            if candidate.baseURL.isEmpty { missing = .missingBaseURL }
            else if candidate.model.isEmpty { missing = .missingModel }
            else { missing = .missingAPIKey }
            return (false, missing.localizedDescription)
        }
        do {
            let reply = try await LLMClient().complete(
                settings: candidate,
                system: "你是一个连通性测试助手，只回复 OK。",
                user: "ping"
            )
            settings.baseURL = candidate.baseURL
            settings.model = candidate.model
            settings.apiKey = candidate.apiKey
            try? store.saveSettings(settings)
            modelTestResult = "连接成功 · \(reply.prefix(40))"
            return (true, modelTestResult)
        } catch {
            let message = "连接失败 · \(error.localizedDescription)"
            modelTestResult = message
            return (false, message)
        }
    }

    func completeOnboarding() {
        onboardingComplete = true
        UserDefaults.standard.set(true, forKey: "openlawyer.onboarding_complete")
    }

    // MARK: - Evidence review persistence & follow-up

    func saveEvidenceReview(_ record: EvidenceReviewRecord?) {
        evidenceReview = record
        EvidenceReviewStore.save(record)
        if record == nil {
            evidenceFollowUpError = nil
            evidenceFollowUpStatus = ""
            evidenceFollowUpCurrentQuestion = ""
            evidenceFollowUpProgress = 0
        }
    }

    /// 追加补卷：旧 L2 编号冻结不变，新文件切片续编；新切片自动撞回 open_clues。
    @discardableResult
    func appendEvidenceSupplement(files: [EvidenceLedgerSourceFile]) -> Bool {
        guard !files.isEmpty, var record = evidenceReview, let ledger = record.ledger else { return false }
        let mapping = record.privacyMapping
            ?? EvidenceLawMapStore.load(recordID: record.id, fileName: record.privacyVaultFile)
            ?? [:]
        let updatedLedger = EvidenceLedgerBuilder.append(
            previous: ledger,
            newFiles: files,
            facts: record.facts,
            report: record.result,
            privacyMapping: mapping,
            privacyRedacted: record.privacyRedacted ?? false
        )
        record.ledger = updatedLedger
        let addition = files.map { "【补充证据：\($0.name)】\n\($0.text)" }.joined(separator: "\n\n")
        if !addition.isEmpty {
            record.evidenceContext = String((record.evidenceContext + "\n\n" + addition).prefix(150_000))
        }
        record.updatedAt = Date()
        evidenceReview = record
        EvidenceReviewStore.save(record)
        return true
    }

    /// 记录四路融合检索未命中产生的 open clues，补卷后自动撞回。
    func recordEvidenceOpenClues(_ clues: [EvidenceOpenClue]) {
        guard !clues.isEmpty, var record = evidenceReview, var ledger = record.ledger else { return }
        var existing = ledger.openClues ?? []
        for clue in clues {
            if let idx = existing.firstIndex(where: { $0.query == clue.query }) {
                if !existing[idx].resolved, clue.resolved {
                    existing[idx].resolved = true
                    existing[idx].relatedChunkIDs = Array(Set(existing[idx].relatedChunkIDs + clue.relatedChunkIDs)).sorted()
                }
            } else {
                existing.append(clue)
            }
        }
        ledger.openClues = existing
        record.ledger = ledger
        evidenceReview = record
        EvidenceReviewStore.save(record)
    }

    /// 生成或按选中文字追加要求修订《律师代理意见》，自动保存 Word 到工作目录并同步到阅卷窗口右侧。
    func generateEvidenceOpinion(instruction: String, selectedText: String? = nil, isRevision: Bool = false) {
        guard !evidenceOpinionGenerating else {
            showToast("代理意见正在生成，请稍候…")
            return
        }
        guard let current = evidenceReview else { return }
        let snapshot = settings
        guard snapshot.isModelConfigured else {
            evidenceOpinionError = "模型尚未配置，请先到 设置 → 模型 填写接口地址、模型名称和 API Key。"
            return
        }
        let recordID = current.id
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let mapping = current.privacyMapping
            ?? EvidenceLawMapStore.load(recordID: current.id, fileName: current.privacyVaultFile)
            ?? [:]
        func mask(_ text: String) -> String { mapping.isEmpty ? text : PrivacyGate.mask(text, mapping: mapping) }
        let legalRule = LegalRegions.promptRule(code: current.legalRegion.code)
        let caseTypeTitle = current.caseTypeTitle
        let reportText = mask(String(current.result.prefix(55_000)))
        let evidenceText = mask(String(current.evidenceContext.prefix(15_000)))
        let factsText = mask(String(current.facts.prefix(8_000)))
        let existingOpinion = mask(current.opinion?.text ?? "")
        let selected = mask(selectedText ?? "")
        let isSelectedRevision = isRevision && !selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        let system = """
        你是一名严谨的中国执业律师，受律师委托起草/修订《律师代理意见》。
        \(legalRule)
        写作规则：
        1. 只能依据提供的阅卷分析报告、案情说明、证据材料摘录与律师要求写作，不得编造证据、人物、时间、金额、法条、案号、裁判结论或程序节点；
        2. 无法确认的事实、法条、案号、日期统一标注【待核实：需核对原始材料】；引用法律条文必须准确、现行有效，不确定条文号时写清法律名称并标注【待核实条文号】；
        3. 按律师实务文书体例输出：标题、致送法院、前言（接受委托/代理阶段）、案件基本情况、争议焦点、代理意见（分点充分论证，结合证据、事实与法律适用，回应一审败诉原因或二审上诉理由）、结论与请求、落款；语言直接、专业、克制，避免空洞套话与 AI 腔；
        4. 只输出完整《律师代理意见》正文 Markdown，不要解释写作过程。
        """
        let opinionKeywords = ["代理意见", "代理词", "辩护词", "法律意见"]
        let promptRequestedOpinion = opinionKeywords.contains { trimmed.contains($0) }
        let lawyerRequestText: String
        if promptRequestedOpinion || isSelectedRevision {
            lawyerRequestText = trimmed.isEmpty ? "请根据已阅卷材料，起草一份全新的《律师代理意见》。" : trimmed
        } else {
            // 提示词未点名代理意见：按流程追加任务，基于阅卷材料生成代理意见，避免与原始分析提示词混淆。
            lawyerRequestText = "律师未在提示词中单独要求代理意见，系统按流程追加任务：请根据已阅卷材料和案件情况，起草一份完整、可直接提交的《律师代理意见》。（律师原始提示词：\(trimmed)）"
        }
        let user: String
        if isSelectedRevision {
            user = """
            案件类型：\(caseTypeTitle)
            律师要求：\(factsText)

            当前完整《律师代理意见》：
            \(existingOpinion)

            律师在代理意见中选中的文字：
            \(selected)

            律师对选中文字的追加提示词/修改要求：
            \(trimmed.isEmpty ? "请优化选中部分的表述与论证，使其更严谨、具体、可提交法院。" : trimmed)

            请按追加提示词修改/补强选中文字，并将修改自然融合回全文；除选中内容及其必要的上下文衔接外，其余原文必须逐字保留，不得重写、删减或改变未选中部分。输出修改后的完整《律师代理意见》正文（Markdown）。
            """
        } else {
            user = """
            案件类型：\(caseTypeTitle)
            律师的提示词与案件背景：
            \(factsText.isEmpty ? "（未填写）" : factsText)

            阅卷分析报告：
            \(reportText.isEmpty ? "（暂无阅卷报告，仅依据以下案情与证据材料）" : reportText)

            证据材料摘录：
            \(evidenceText.isEmpty ? "（无）" : evidenceText)

            律师本次要求：
            \(lawyerRequestText)

            请起草一份全新的《律师代理意见》（若律师明确要求“全新”，不得复用此前已有的代理意见版本；如涉及二审，请以二审诉讼阶段代理人身份撰写）。直接输出完整正文 Markdown。
            """
        }

        evidenceOpinionGenerating = true
        evidenceOpinionError = nil
        evidenceOpinionStatus = isSelectedRevision ? "正在按选中内容修改代理意见…" : (promptRequestedOpinion ? "正在按提示词起草律师代理意见…" : "正在追加任务：起草律师代理意见…")
        let runID = UUID()
        evidenceOpinionRunID = runID
        let opinionStartedAt = Date()
        LargeCaseDistiller.appendLog("opinion generation start: explicit=\(promptRequestedOpinion), prompt=\(user.count) chars, revision=\(isSelectedRevision)")
        Task { @MainActor in
            do {
                let reply = try await LLMClient().completeLong(
                    settings: snapshot,
                    system: system,
                    user: user,
                    temperature: 0.2,
                    maxTokens: 8192,
                    maxRounds: 2,
                    allowReasoningFallback: false,
                    requestTimeout: 240,
                    disableThinking: true
                )
                LargeCaseDistiller.appendLog("opinion generation done in \(String(format: "%.1f", Date().timeIntervalSince(opinionStartedAt)))s: \(reply.count) chars")
                guard evidenceOpinionRunID == runID else { return }
                var restored = mapping.isEmpty ? reply : PrivacyGate.restore(reply, mapping: mapping)
                restored = restored.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !restored.isEmpty else {
                    evidenceOpinionGenerating = false
                    evidenceOpinionStatus = ""
                    evidenceOpinionError = "代理意见生成失败：模型返回为空，请重试。"
                    return
                }
                let attributed = EvidenceDocumentRenderer.markdownAttributed(restored)
                let plain = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
                let docText = plain.isEmpty ? restored : plain
                let rtf = EvidenceDocumentRenderer.cleanRTF(from: attributed)

                guard var latest = evidenceReview, latest.id == recordID else {
                    evidenceOpinionGenerating = false
                    evidenceOpinionStatus = ""
                    return
                }
                var opinion = latest.opinion ?? EvidenceOpinionDocument()
                opinion.text = docText
                opinion.rtfBase64 = rtf
                opinion.updatedAt = Date()
                opinion.lastInstruction = trimmed
                if let saved = EvidenceOpinionStore.writeDocx(
                    record: latest,
                    text: docText,
                    fileName: opinion.fileName,
                    lawyerName: snapshot.lawyerName,
                    firmName: snapshot.firmName
                ) {
                    opinion.fileName = saved.fileName
                    opinion.lastFileModifiedAt = saved.modifiedAt
                }
                latest.opinion = opinion
                evidenceReview = latest
                EvidenceReviewStore.save(latest)
                evidenceOpinionGenerating = false
                evidenceOpinionStatus = "已生成并自动保存到工作目录：\(opinion.fileName ?? "律师代理意见.docx")"
                evidenceOpinionError = nil
                showToast(isSelectedRevision ? "已按选中内容修改代理意见并自动保存 Word" : "律师代理意见已生成并自动保存到工作目录")
            } catch {
                guard evidenceOpinionRunID == runID else { return }
                evidenceOpinionGenerating = false
                evidenceOpinionStatus = ""
                evidenceOpinionError = "代理意见生成失败：\(error.localizedDescription)"
            }
        }
    }

    /// 阅卷窗口内编辑代理意见后的防抖自动保存（同一 Word 文件，不改 updatedAt 避免打断左侧报告）。
    func saveEvidenceOpinionDraft(recordID: String, text: String, rtfBase64: String?) {
        guard var latest = evidenceReview, latest.id == recordID else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var opinion = latest.opinion ?? EvidenceOpinionDocument()
        guard opinion.text != text || opinion.rtfBase64 != rtfBase64 else { return }
        opinion.text = trimmed
        opinion.rtfBase64 = rtfBase64
        if let saved = EvidenceOpinionStore.writeDocx(
            record: latest,
            text: trimmed,
            fileName: opinion.fileName,
            lawyerName: settings.lawyerName,
            firmName: settings.firmName
        ) {
            opinion.fileName = saved.fileName
            opinion.lastFileModifiedAt = saved.modifiedAt
        }
        latest.opinion = opinion
        evidenceReview = latest
        EvidenceReviewStore.save(latest)
        evidenceOpinionStatus = "已自动保存到工作目录：\(opinion.fileName ?? "律师代理意见.docx")"
    }

    /// 检测律师在外部 Word 中独立编辑并保存代理意见，自动把最新内容同步回应用内。
    func syncEvidenceOpinionFromDiskIfChanged(recordID: String) async {
        guard var latest = evidenceReview, latest.id == recordID, let opinion = latest.opinion, opinion.fileName != nil else { return }
        let url = EvidenceOpinionStore.fileURL(for: latest, fileName: opinion.fileName)
        guard let mtime = EvidenceOpinionStore.fileModificationDate(url) else { return }
        if let last = opinion.lastFileModifiedAt, mtime <= last + 0.5 { return }
        let snapshotRecord = latest
        guard let read = await Task.detached(priority: .utility) { EvidenceOpinionStore.readExternalText(record: snapshotRecord) }.value else { return }
        guard var currentLatest = evidenceReview, currentLatest.id == recordID, var op = currentLatest.opinion else { return }
        if read.text == op.text.trimmingCharacters(in: .whitespacesAndNewlines) {
            op.lastFileModifiedAt = read.modifiedAt
            currentLatest.opinion = op
            evidenceReview = currentLatest
            EvidenceReviewStore.save(currentLatest)
            return
        }
        op.text = read.text
        op.rtfBase64 = EvidenceDocumentRenderer.cleanRTF(from: EvidenceDocumentRenderer.plainAttributed(read.text))
        op.updatedAt = Date()
        op.lastFileModifiedAt = read.modifiedAt
        currentLatest.opinion = op
        evidenceReview = currentLatest
        EvidenceReviewStore.save(currentLatest)
        evidenceOpinionStatus = "检测到 Word 外部保存，已自动更新代理意见"
        showToast("检测到代理意见 Word 已由外部编辑保存，已自动更新")
    }

    /// 对已生成的阅卷分析结果继续追问：在保留原报告的基础上追加/最小修改，并保存为新版本。
    func followUpEvidenceReview(question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !evidenceFollowUpRunning, let current = evidenceReview else { return }
        let snapshot = settings
        guard snapshot.isModelConfigured else {
            evidenceFollowUpError = "模型尚未配置，请先到 设置 → 模型 填写接口地址、模型名称和 API Key。"
            return
        }
        evidenceFollowUpRunning = true
        evidenceFollowUpError = nil
        evidenceFollowUpCurrentQuestion = trimmed
        evidenceFollowUpProgress = 0.06
        evidenceFollowUpStatus = "正在提交追问并读取原报告…"
        let runID = UUID()
        evidenceFollowUpRunID = runID
        let baseText = current.result
        let privacyMap = current.privacyMapping
            ?? EvidenceLawMapStore.load(recordID: current.id, fileName: current.privacyVaultFile)
            ?? [:]
        var promptRecord = current
        if !privacyMap.isEmpty {
            promptRecord.result = PrivacyGate.mask(current.result, mapping: privacyMap)
            promptRecord.evidenceContext = PrivacyGate.mask(current.evidenceContext, mapping: privacyMap)
            promptRecord.facts = PrivacyGate.mask(current.facts, mapping: privacyMap)
        }
        let skillContext = (current.skillRefs ?? [])
            .compactMap { skillPromptContext(kind: $0.kind, id: $0.refId) }
            .joined(separator: "\n\n")
        let isAdditive = EvidenceReviewFollowUp.isAdditiveRequest(trimmed) && !EvidenceReviewCompleteness.allowsDestructiveRewrite(question: trimmed)
        let system = isAdditive
            ? EvidenceReviewFollowUp.additiveSystemPrompt(record: promptRecord, skillContext: skillContext)
            : EvidenceReviewFollowUp.systemPrompt(record: promptRecord, skillContext: skillContext)
        let user = isAdditive
            ? EvidenceReviewFollowUp.additiveUserPrompt(record: promptRecord, question: trimmed)
            : EvidenceReviewFollowUp.userPrompt(record: promptRecord, question: trimmed)
        Task { @MainActor in
            let ticker = Task { @MainActor in
                var tick = 0
                while !Task.isCancelled {
                    try? await Task.sleep(nanoseconds: 800_000_000)
                    guard !Task.isCancelled else { return }
                    guard evidenceFollowUpRunning, evidenceFollowUpRunID == runID else { return }
                    tick += 1
                    let next = min(0.86, max(evidenceFollowUpProgress + 0.045, 0.12))
                    evidenceFollowUpProgress = next
                    if next < 0.32 {
                        evidenceFollowUpStatus = "正在发送追问并读取原报告…"
                    } else if next < 0.70 {
                        evidenceFollowUpStatus = "AI 正在保留原报告并追加本次追问内容…（\(Int(next * 100))%）"
                    } else {
                        evidenceFollowUpStatus = "正在整理新增内容并生成新版本…（\(Int(next * 100))%）"
                    }
                }
            }
            let outcome = await Self.performEvidenceFollowUp(
                settings: snapshot,
                system: system,
                user: user,
                timeout: 240
            )
            ticker.cancel()
            guard evidenceFollowUpRunID == runID else { return }
            switch outcome {
            case .success(let raw):
                var cleaned = DocumentTextCleaner.clean(raw).trimmingCharacters(in: .whitespacesAndNewlines)
                var finalText = cleaned.isEmpty ? raw.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned
                if isAdditive, !finalText.isEmpty {
                    // 纯追加模式：程序化把 AI 新增章节追加到原报告全文后，确保原报告一字不丢。
                    var addition = finalText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if addition.hasPrefix("```") {
                        addition = addition
                            .replacingOccurrences(of: #"^```(?:markdown|md)?\s*"#, with: "", options: .regularExpression)
                            .replacingOccurrences(of: #"\s*```$"#, with: "", options: .regularExpression)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                    let base = baseText.trimmingCharacters(in: .whitespacesAndNewlines)
                    finalText = base + "\n\n" + addition
                }
                if !privacyMap.isEmpty, !finalText.isEmpty {
                    finalText = PrivacyGate.restore(finalText, mapping: privacyMap)
                    cleaned = finalText
                }
                guard !finalText.isEmpty else {
                    evidenceFollowUpRunning = false
                    evidenceFollowUpProgress = 0
                    evidenceFollowUpStatus = ""
                    evidenceFollowUpError = "追问更新失败：模型返回为空，请重试。"
                    return
                }
                let allowDestructive = EvidenceReviewCompleteness.allowsDestructiveRewrite(question: trimmed)
                var check = EvidenceReviewCompleteness.preservation(of: baseText, in: finalText)
                if !check.isPreserved, !allowDestructive, !isAdditive {
                    evidenceFollowUpStatus = "检测到原报告内容可能被改写，正在重新生成：保留原文并追加本次追问内容…"
                    evidenceFollowUpProgress = max(evidenceFollowUpProgress, 0.88)
                    let retrySystem = system + "\n\n" + EvidenceReviewFollowUp.incrementalReminder
                    let retryVisible = privacyMap.isEmpty ? finalText : PrivacyGate.mask(finalText, mapping: privacyMap)
                    let retryUser = user + """

                    上一次输出（丢失了原报告部分内容，不能直接采用）：
                    \(String(retryVisible.prefix(20_000)))

                    请重新输出：原报告全文原样保留 + 律师本次追问新增/修改内容。输出前自检原报告每个章节是否仍然存在。
                    """ + "\n\n" + EvidenceReviewFollowUp.incrementalReminder
                    if case .success(let raw2) = await Self.performEvidenceFollowUp(
                        settings: snapshot,
                        system: retrySystem,
                        user: retryUser,
                        timeout: 240
                    ) {
                        guard evidenceFollowUpRunID == runID else { return }
                        let cleaned2 = DocumentTextCleaner.clean(raw2).trimmingCharacters(in: .whitespacesAndNewlines)
                        var candidate2 = cleaned2.isEmpty ? raw2.trimmingCharacters(in: .whitespacesAndNewlines) : cleaned2
                        if !privacyMap.isEmpty, !candidate2.isEmpty {
                            candidate2 = PrivacyGate.restore(candidate2, mapping: privacyMap)
                        }
                        if !candidate2.isEmpty {
                            let check2 = EvidenceReviewCompleteness.preservation(of: baseText, in: candidate2)
                            if check2.isPreserved || (!check.isPreserved && check2.lineRatio + check2.headingRatio > check.lineRatio + check.headingRatio) {
                                finalText = candidate2
                                check = check2
                                cleaned = candidate2
                            }
                        }
                    }
                }
                // 若两次仍未保留原报告，则采用确定性的“原文 + 新增内容”合并，绝不覆盖丢失原报告。
                if !check.isPreserved, !allowDestructive, !isAdditive, (check.headingRatio < 0.5 || check.lineRatio < 0.5) {
                    let combined = baseText.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + finalText.trimmingCharacters(in: .whitespacesAndNewlines)
                    finalText = combined
                    check = EvidenceReviewCompleteness.preservation(of: baseText, in: finalText)
                }
                guard var latest = evidenceReview, latest.id == current.id else {
                    evidenceFollowUpRunning = false
                    evidenceFollowUpProgress = 0
                    evidenceFollowUpStatus = ""
                    return
                }
                evidenceFollowUpProgress = 0.96
                evidenceFollowUpStatus = "正在保存新版本并同步到工作文档…"
                let previousText = latest.latestVersion?.text ?? latest.result
                let attributed = EvidenceDocumentRenderer.markdownAttributed(finalText)
                let plain = attributed.string.trimmingCharacters(in: .whitespacesAndNewlines)
                let docText = plain.isEmpty ? finalText : plain
                let rtf = EvidenceDocumentRenderer.cleanRTF(from: attributed)
                let ranges = EvidenceDocumentRenderer.storedRanges(from: previousText, to: docText)
                var versions = latest.versionList
                if versions.isEmpty, !latest.result.isEmpty {
                    versions = [
                        EvidenceReviewVersion(
                            timestamp: latest.createdAt,
                            text: latest.result,
                            summary: "AI 生成阅卷分析报告",
                            source: "generated"
                        )
                    ]
                }
                versions.append(
                    EvidenceReviewVersion(
                        timestamp: Date(),
                        text: docText,
                        summary: "追问更新：\(String(trimmed.prefix(30)))",
                        source: "followup",
                        changedRanges: ranges
                    )
                )
                latest.result = docText
                latest.documentRTF = rtf
                latest.versions = versions
                latest.updatedAt = Date()
                if let ledger = latest.ledger {
                    latest.ledger = EvidenceLedgerBuilder.refresh(ledger: ledger, report: docText)
                }
                latest.legalSnapshot = LegalSourceVerifier.snapshot(for: docText, regionCode: latest.legalRegionCode ?? snapshot.legalRegion ?? LegalRegions.currentCode)
                latest.followUps.append(EvidenceFollowUpEntry(question: trimmed, createdAt: Date()))
                if latest.documentFileName == nil {
                    latest.documentFileName = EvidenceReviewDocumentStore.defaultFileName(for: latest)
                }
                let synced = EvidenceReviewDocumentStore.syncWord(
                    record: latest,
                    lawyerName: snapshot.lawyerName,
                    firmName: snapshot.firmName,
                    redRanges: ranges.map(\.nsRange)
                )
                evidenceReview = latest
                EvidenceReviewStore.save(latest)
                evidenceFollowUpRunning = false
                evidenceFollowUpProgress = 1.0
                evidenceFollowUpCurrentQuestion = ""
                evidenceFollowUpStatus = synced == nil
                    ? "已按追问追加更新并保存新版本（原报告内容已保留）"
                    : "已按追问追加更新、保存新版本并同步到工作文档"
                evidenceFollowUpError = nil
            case .failure(let error):
                evidenceFollowUpRunning = false
                evidenceFollowUpProgress = 0
                evidenceFollowUpStatus = ""
                evidenceFollowUpError = "追问更新失败：\(error.localizedDescription)"
            }
        }
    }

    nonisolated private static func performEvidenceFollowUp(
        settings: AppSettings,
        system: String,
        user: String,
        timeout: TimeInterval
    ) async -> Result<String, Error> {
        let client = LLMClient()
        let seconds = max(2, timeout)
        let outcome: (reply: String?, error: Error?) = await withTaskGroup(of: (String?, Error?).self) { group in
            group.addTask {
                do {
                    let reply = try await client.completeLong(
                        settings: settings,
                        system: system,
                        user: user,
                        temperature: 0.25,
                        maxTokens: 8192,
                        maxRounds: 3,
                        allowReasoningFallback: false,
                        requestTimeout: 200,
                        disableThinking: true
                    )
                    return (reply, nil)
                } catch {
                    return (nil, error)
                }
            }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return (nil, nil)
            }
            let first = await group.next() ?? (nil, nil)
            group.cancelAll()
            return (first.0, first.1)
        }
        if let error = outcome.error { return .failure(error) }
        guard let reply = outcome.reply else {
            return .failure(NSError(domain: "OpenLawyer", code: -1, userInfo: [NSLocalizedDescriptionKey: "追问更新超时，请稍后重试"]))
        }
        return .success(reply)
    }

    // MARK: - Toast

    func showToast(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self.toast == message { self.toast = nil }
        }
    }
}
