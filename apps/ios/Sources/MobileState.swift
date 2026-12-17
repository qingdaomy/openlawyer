import SwiftUI
import UIKit
import OpenLawyerCore

enum MobileTab: Hashable {
    case dashboard
    case chat
    case clients
    case me
}

@MainActor
final class MobileState: ObservableObject {
    @Published var tab: MobileTab = .chat
    @Published var chatThread: String = "group"
    @Published var assistants: [Assistant] = []
    @Published var contacts: [Contact] = []
    @Published var approvals: [Approval] = []
    @Published var events: [WorkEvent] = []
    @Published var matters: [Matter] = []
    @Published var brief: Brief?
    @Published var messages: [ChatMessage] = []
    @Published var settings: AppSettings = .default
    @Published var appearance: AppAppearance = AppearanceStore.load()
    @Published var fontSize: AppFontSize = FontSizeStore.load()
    @Published var pendingTasks: [String: String] = [:]
    var isThinking: Bool { !pendingTasks.isEmpty }
    func isThinking(in thread: String) -> Bool {
        pendingTasks.values.contains(thread)
    }
    func beginTask(_ taskId: String, thread: String) {
        pendingTasks[taskId] = thread
    }
    func endTask(_ taskId: String) {
        pendingTasks.removeValue(forKey: taskId)
    }
    func endAllThinking() {
        pendingTasks.removeAll()
    }
    @Published var toast: String?
    @Published var selectedAssistantID: String?
    @Published var modelTestResult = ""

    @Published var hubURL: String = UserDefaults.standard.string(forKey: "hubURL") ?? ""
    @Published var hubToken: String = UserDefaults.standard.string(forKey: "hubToken") ?? ""
    @Published var hubConnected = false
    @Published var hubStatus = "未连接"
    @Published var hubError: String?
    @Published var teamConfigured = false
    @Published var contractTemplates: [HubContractTemplate] = []
    @Published var contractsLoading = false
    @Published var socialMetrics: SocialMetricsPayload?
    @Published var unreadThreads: Set<String> = []
    @Published var deliverables: [DeliverableItem] = []
    @Published var chatSeed: ChatComposerSeed?
    @Published var openDocumentChat = false

    struct ChatComposerSeed: Identifiable, Equatable {
        let id = UUID()
        let threadId: String
        let skillKind: String
        let skillId: String
        let skillName: String
    }
    private var knownMessageIDs: Set<String> = []
    private var didLoadMessages = false

    let store: Store
    let orchestrator: Orchestrator

    init() {
        var loaded: Store
        do {
            loaded = try Store.defaultStore()
        } catch {
            loaded = try! Store.inMemory()
        }
        store = loaded
        orchestrator = Orchestrator(store: loaded)
        reload()
        if brief == nil {
            brief = BriefBuilder.build(store: loaded, settings: settings)
        }
        if !hubURL.isEmpty && !hubToken.isEmpty {
            connectHub()
        }
    }

    var hubClient: HubClient? {
        HubClient(baseURL: hubURL, token: hubToken)
    }

    func loadContracts() async {
        guard let client = hubClient else { return }
        await MainActor.run { contractsLoading = true }
        do {
            let templates = try await client.contractTemplates()
            await MainActor.run {
                contractTemplates = templates
                contractsLoading = false
            }
        } catch {
            await MainActor.run { contractsLoading = false }
        }
    }

    func loadDeliverables() async {
        guard let client = hubClient else { return }
        if let items = try? await client.deliverables() {
            await MainActor.run { deliverables = items }
        }
    }

    func loadMetrics() async {
        guard let client = hubClient else { return }
        do {
            let payload = try await client.socialMetrics()
            await MainActor.run { socialMetrics = payload }
        } catch {
            // 数据采集尚未产生快照时保持为空
        }
    }

    func reload() {
        assistants = (try? store.assistants()) ?? []
        contacts = (try? store.contacts()) ?? []
        approvals = (try? store.approvals()) ?? []
        events = (try? store.events()) ?? []
        matters = (try? store.matters()) ?? []
        messages = (try? store.messages()) ?? []
        settings = (try? store.loadSettings()) ?? .default
        teamConfigured = (try? store.teamConfigured()) ?? false
        if selectedAssistantID == nil {
            selectedAssistantID = assistants.first?.id
        }
    }

    var pending: [Approval] { approvals.filter(\.isPending) }

    var threadMessages: [ChatMessage] {
        messages.filter { $0.threadId == chatThread }
    }

    func openChat(threadId: String) {
        chatThread = threadId
        tab = .chat
        unreadThreads.remove(threadId)
    }

    /// 从知识库携带技能/专家进入小文对话；与 Mac 端一致，点击“在对话中使用”后直接聚焦输入。
    func useLegalSkill(kind: String, id: String, name: String) {
        let document = assistants.first { $0.roleKey == "document" }
        let thread = document?.id ?? "document"
        chatThread = thread
        unreadThreads.remove(thread)
        chatSeed = ChatComposerSeed(threadId: thread, skillKind: kind, skillId: id, skillName: name)
        openDocumentChat = true
        tab = .chat
    }

    var lastWork: (assistant: Assistant?, message: ChatMessage)? {
        guard let message = messages.last(where: { $0.role == "assistant" }) else { return nil }
        return (assistants.first { $0.id == message.assistantId }, message)
    }

    func saveTeam(_ updated: [Assistant]) {
        for assistant in updated {
            try? store.updateAssistant(assistant)
        }
        try? store.setTeamConfigured(true)
        teamConfigured = true
        reload()
        show(ToastText: "团队设置已保存")
    }

    private func appendUnique(_ message: ChatMessage) {
        var incoming = message
        // 防御：服务端若意外返回用户消息 ID，绝不覆盖用户自己的消息。
        if incoming.role == "assistant",
           messages.contains(where: { $0.id == incoming.id && $0.role == "user" }) {
            incoming.id = UUID().uuidString
        }
        if let index = messages.firstIndex(where: { $0.id == incoming.id }) {
            messages[index] = incoming
        } else {
            messages.append(incoming)
        }
    }

    func send(_ text: String, imageData: Data? = nil, contactId: String? = nil, taskId explicitTaskId: String? = nil) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty || imageData != nil else { return }

        let prompt = trimmed.isEmpty ? "请看这张图片" : trimmed
        let skillUse = imageData == nil ? LegalSkillCodec.decode(prompt) : nil
        let display: String
        if let skillUse {
            display = skillUse.displayText
        } else {
            display = imageData == nil ? prompt : "\(prompt) [图片]"
        }
        let base64 = imageData?.base64EncodedString()
        let mime = "image/jpeg"
        let thread = chatThread
        let threadMessages = messages.filter { $0.threadId == thread }
        let scopedTaskId: String? = {
            if let explicit = explicitTaskId?.trimmingCharacters(in: .whitespacesAndNewlines), !explicit.isEmpty {
                return explicit
            }
            return ChatTaskResolver.resolveTaskId(for: prompt, in: threadMessages, assistants: assistants)
        }()
        let taskId = scopedTaskId ?? UUID().uuidString
        let messageId = scopedTaskId == nil ? taskId : UUID().uuidString
        let userMessage = ChatMessage(
            id: messageId,
            role: "user",
            text: display,
            threadId: thread,
            taskId: taskId
        )
        messages.append(userMessage)
        beginTask(taskId, thread: thread)

        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    let response = try await client.send(
                        text: prompt,
                        messageId: messageId,
                        imageBase64: base64,
                        mimeType: mime,
                        assistantId: thread == "group" ? nil : thread,
                        threadId: thread,
                        contactId: contactId,
                        taskId: taskId
                    )
                    let reply = ChatMessage(
                        id: response.messageId,
                        role: "assistant",
                        assistantId: response.assistantId,
                        text: response.text,
                        threadId: thread,
                        taskId: taskId
                    )
                    await MainActor.run {
                        self.appendUnique(reply)
                        self.knownMessageIDs.insert(reply.id)
                        if self.tab != .chat || self.chatThread != thread {
                            self.unreadThreads.insert(thread)
                        }
                        self.endTask(taskId)
                    }
                } catch {
                    await MainActor.run {
                        self.endTask(taskId)
                        self.hubConnected = false
                        self.hubStatus = "连接中断：\(error.localizedDescription)"
                        self.appendUnique(ChatMessage(
                            role: "assistant",
                            assistantId: "chief",
                            text: "Hub 连接中断，消息没有送达。请检查 Mac 是否在线后重连。",
                            threadId: thread,
                            taskId: taskId
                        ))
                    }
                }
            }
            return
        }

        try? store.appendMessage(userMessage)

        Task {
            let history = ChatTaskResolver.history(
                for: taskId,
                in: self.messages.filter { $0.threadId == thread },
                excludingMessageId: messageId
            )
            let skillContext = skillUse.flatMap {
                LegalSkillLibrary.promptContext(kind: $0.kind, id: $0.id)
            }
            let (assistant, reply) = await orchestrator.respond(
                to: skillUse?.promptText ?? prompt,
                history: history,
                imageBase64: base64,
                mimeType: mime,
                preferredAssistantId: skillUse != nil ? "document" : (thread == "group" ? nil : thread),
                skillContext: skillContext
            )
            let message = ChatMessage(
                role: "assistant",
                assistantId: assistant.id,
                text: reply,
                threadId: thread,
                taskId: taskId
            )
            await MainActor.run {
                self.appendUnique(message)
                try? self.store.appendMessage(message)
                self.endTask(taskId)
            }
        }
    }

    func decide(_ approval: Approval, status: String) {
        approvals.removeAll { $0.id == approval.id }

        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    try await client.decide(approvalId: approval.id, status: status)
                    await self.refreshFromHub()
                    self.show(ToastText: status == "approved" ? "已批准" : "已驳回")
                } catch {
                    self.hubStatus = "操作失败：\(error.localizedDescription)"
                }
            }
            return
        }

        try? store.decideApproval(id: approval.id, status: status)
        reload()
        show(ToastText: status == "approved" ? "已批准" : "已驳回")
    }

    func addEvent(_ event: WorkEvent) {
        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    try await client.addEvent(event)
                    await self.refreshFromHub()
                    self.show(ToastText: "已加入日历")
                } catch {
                    self.hubStatus = "添加日程失败：\(error.localizedDescription)"
                }
            }
            return
        }

        try? store.addEvent(event)
        reload()
        show(ToastText: "已加入日历")
    }

    func addContact(_ contact: Contact) {
        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    try await client.addContact(contact)
                    await self.refreshFromHub()
                    self.show(ToastText: "客户已添加")
                } catch {
                    self.hubStatus = "添加失败：\(error.localizedDescription)"
                }
            }
            return
        }

        try? store.addContact(contact)
        reload()
        show(ToastText: "客户已添加")
    }

    func updateContact(_ contact: Contact) {
        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    _ = try await client.updateContact(contact)
                    await self.refreshFromHub()
                    self.show(ToastText: "客户资料已更新")
                } catch {
                    self.hubStatus = "更新失败：\(error.localizedDescription)"
                }
            }
            return
        }
        try? store.updateContact(contact)
        reload()
        show(ToastText: "客户资料已更新")
    }

    func recordContact(_ contact: Contact, note: String = "") {
        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    let updated = try await client.recordContact(contactId: contact.id, note: note)
                    await self.refreshFromHub()
                    let next = updated.nextFollowupAt?.formatted(date: .abbreviated, time: .omitted) ?? "—"
                    self.show(ToastText: "已记录联系 · 下次维护 \(next)")
                } catch {
                    self.hubStatus = "记录失败：\(error.localizedDescription)"
                }
            }
            return
        }
        if let updated = try? store.recordContact(contactId: contact.id, note: note) {
            reload()
            let next = updated.nextFollowupAt?.formatted(date: .abbreviated, time: .omitted) ?? "—"
            show(ToastText: "已记录联系 · 下次维护 \(next)")
        }
    }

    func matters(for contactId: String) -> [Matter] {
        matters.filter { $0.contactId == contactId }
    }

    func saveMatter(_ matter: Matter) {
        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    _ = try await client.saveMatter(matter)
                    await self.refreshFromHub()
                    self.show(ToastText: "事项已保存")
                } catch {
                    self.hubStatus = "保存失败：\(error.localizedDescription)"
                }
            }
            return
        }
        let existing = (try? store.matters())?.contains { $0.id == matter.id } ?? false
        if existing { try? store.updateMatter(matter) } else { try? store.addMatter(matter) }
        reload()
        show(ToastText: "事项已保存")
    }

    func deleteMatter(_ matter: Matter) {
        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    try await client.deleteMatter(id: matter.id)
                    await self.refreshFromHub()
                    self.show(ToastText: "事项已删除")
                } catch {
                    self.hubStatus = "删除失败：\(error.localizedDescription)"
                }
            }
            return
        }
        try? store.deleteMatter(id: matter.id)
        reload()
        show(ToastText: "事项已删除")
    }

    func updateEvent(_ event: WorkEvent) {
        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    _ = try await client.updateEvent(event)
                    await self.refreshFromHub()
                    self.show(ToastText: "日程已更新")
                } catch {
                    self.hubStatus = "更新失败：\(error.localizedDescription)"
                }
            }
            return
        }
        try? store.updateEvent(event)
        reload()
        show(ToastText: "日程已更新")
    }

    func deleteEvent(_ event: WorkEvent) {
        if hubConnected, let client = HubClient(baseURL: hubURL, token: hubToken) {
            Task {
                do {
                    try await client.deleteEvent(id: event.id)
                    await self.refreshFromHub()
                    self.show(ToastText: "日程已删除")
                } catch {
                    self.hubStatus = "删除失败：\(error.localizedDescription)"
                }
            }
            return
        }
        try? store.deleteEvent(id: event.id)
        reload()
        show(ToastText: "日程已删除")
    }

    func rename(_ assistant: Assistant, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var updated = assistant
        updated.name = trimmed
        try? store.updateAssistant(updated)
        reload()
        show(ToastText: "已重命名为「\(trimmed)」")
    }

    func setTrust(_ assistant: Assistant, _ level: TrustLevel) {
        var updated = assistant
        updated.trustLevel = level
        try? store.updateAssistant(updated)
        reload()
    }

    func setAppearance(_ value: AppAppearance) {
        appearance = value
        AppearanceStore.save(value)
        applyAppearance()
    }

    func setFontSize(_ value: AppFontSize) {
        fontSize = value
        FontSizeStore.save(value)
    }

    func applyAppearance() {
        let style: UIUserInterfaceStyle
        switch appearance {
        case .system: style = .unspecified
        case .light: style = .light
        case .dark: style = .dark
        }
        for scene in UIApplication.shared.connectedScenes {
            guard let windowScene = scene as? UIWindowScene else { continue }
            for window in windowScene.windows {
                window.overrideUserInterfaceStyle = style
            }
        }
    }

    func saveSettings() {
        try? store.saveSettings(settings)
        guard let client = hubClient else {
            show(ToastText: "设置已保存")
            return
        }
        let snapshot = settings
        Task {
            do {
                let saved = try await client.saveSettings(snapshot)
                await MainActor.run {
                    self.settings.lawyerName = saved.lawyerName
                    self.settings.firmName = saved.firmName
                    show(ToastText: "设置已同步到 Mac")
                }
            } catch {
                await MainActor.run { show(ToastText: "本机已保存，Mac 同步失败") }
            }
        }
    }

    func renameAssistant(_ assistant: Assistant, name: String) {
        var updated = assistant
        updated.name = name
        try? store.updateAssistant(updated)
        if let index = assistants.firstIndex(where: { $0.id == assistant.id }) {
            assistants[index] = updated
        }
        guard let client = hubClient else { return }
        Task {
            do {
                _ = try await client.updateAssistant(updated)
                await MainActor.run { show(ToastText: "助理名字已同步") }
            } catch {
                await MainActor.run { show(ToastText: "本机已改名，Mac 同步失败") }
            }
        }
    }

    func testModel() {
        modelTestResult = "正在连接…"
        Task {
            do {
                let reply = try await LLMClient().complete(
                    settings: settings,
                    system: "只回复 OK。",
                    user: "ping"
                )
                self.modelTestResult = "连接成功 · \(reply.prefix(30))"
            } catch {
                self.modelTestResult = "连接失败 · \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Hub

    func connectHub() {
        guard let client = HubClient(baseURL: hubURL, token: hubToken, timeout: 10) else {
            hubConnected = false
            hubStatus = "未连接"
            hubError = "Hub 地址格式不正确。请重新配对，或手动填写完整地址。"
            return
        }
        hubStatus = "连接中…"
        hubError = nil

        Task {
            do {
                let payload = try await client.bootstrap()
                self.apply(payload)
                UserDefaults.standard.set(self.hubURL, forKey: "hubURL")
                UserDefaults.standard.set(self.hubToken, forKey: "hubToken")
                self.hubConnected = true
                self.hubStatus = "已连接 · \(payload.assistants.count) 位助理"
                self.startPolling()
                await self.loadContracts()
                await self.loadMetrics()
                await self.loadDeliverables()
                self.show(ToastText: "已连接 Mac")
            } catch {
                self.hubConnected = false
                self.hubStatus = "未连接"
                self.hubError = """
                连不上这台 Mac。

                请确认：
                1. Mac 上的 OpenLawyer 正在运行
                2. 手机与 Mac 在同一个 Tailscale 网络
                3. Mac 防火墙已允许 OpenLawyer

                \(error.localizedDescription)
                """
            }
        }
    }

    func pair(with code: String) {
        guard let components = URLComponents(string: code),
              components.scheme == "openlawyer",
              components.host == "pair" else {
            hubError = "这不是 OpenLawyer 的绑定二维码。请在 Mac 的设置 → Hub 服务 → 绑定手机 中重新生成。"
            return
        }

        let items = components.queryItems ?? []
        guard let url = items.first(where: { $0.name == "url" })?.value,
              let token = items.first(where: { $0.name == "token" })?.value,
              !url.isEmpty, !token.isEmpty else {
            hubError = "二维码缺少 Mac 地址或配对令牌，请重新生成。"
            return
        }

        hubURL = url
        hubToken = token
        connectHub()
    }

    func disconnectHub() {
        hubConnected = false
        hubStatus = "未连接"
        reload()
    }

    private var lastSync = Date.distantPast

    private var pollTimer: Timer?

    func startPolling() {
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 45, repeats: true) { [weak self] _ in
            self?.lastSync = Date.distantPast
            self?.syncNow()
        }
    }

    func syncNow() {
        guard hubConnected || !hubURL.isEmpty else { return }
        let now = Date()
        guard now.timeIntervalSince(lastSync) > 20 else { return }
        lastSync = now
        Task {
            await refreshFromHub()
            await loadMetrics()
            await loadDeliverables()
            await loadContracts()
        }
    }

    func refreshFromHub() async {
        guard let client = HubClient(baseURL: hubURL, token: hubToken) else { return }
        do {
            let payload = try await client.bootstrap()
            apply(payload)
        } catch {
            hubStatus = "同步失败：\(error.localizedDescription)"
        }
    }

    private func apply(_ payload: BootstrapPayload) {
        assistants = payload.assistants
        contacts = payload.contacts
        approvals = payload.approvals
        events = payload.events
        matters = payload.matters
        brief = payload.brief
        let loaded = payload.messages
        if didLoadMessages {
            for message in loaded
            where !knownMessageIDs.contains(message.id) && message.role == "assistant" {
                if tab != .chat || chatThread != message.threadId {
                    unreadThreads.insert(message.threadId)
                }
            }
        }
        knownMessageIDs = Set(loaded.map(\.id))
        didLoadMessages = true
        messages = loaded
        settings.lawyerName = payload.settings.lawyerName
        settings.firmName = payload.settings.firmName
        settings.autoPublish = payload.settings.autoPublish
        settings.dailyIntelLimit = payload.settings.dailyIntelLimit
    }

    func show(ToastText message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.toast == message { self.toast = nil }
        }
    }
}
