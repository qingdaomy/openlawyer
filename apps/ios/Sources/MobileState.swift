import SwiftUI
import OpenLawyerCore

enum MobileTab: Hashable {
    case dashboard
    case team
    case chat
    case clients
    case settings
}

@MainActor
final class MobileState: ObservableObject {
    @Published var tab: MobileTab = .dashboard
    @Published var assistants: [Assistant] = []
    @Published var contacts: [Contact] = []
    @Published var approvals: [Approval] = []
    @Published var brief: Brief?
    @Published var messages: [ChatMessage] = []
    @Published var settings: AppSettings = .default
    @Published var isThinking = false
    @Published var toast: String?
    @Published var selectedAssistantID: String?
    @Published var modelTestResult = ""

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
    }

    func reload() {
        assistants = (try? store.assistants()) ?? []
        contacts = (try? store.contacts()) ?? []
        approvals = (try? store.approvals()) ?? []
        messages = (try? store.messages()) ?? []
        settings = (try? store.loadSettings()) ?? .default
        if selectedAssistantID == nil {
            selectedAssistantID = assistants.first?.id
        }
    }

    var pending: [Approval] { approvals.filter(\.isPending) }

    func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isThinking else { return }

        let user = ChatMessage(role: "user", text: trimmed)
        messages.append(user)
        try? store.appendMessage(user)
        isThinking = true

        Task {
            let (assistant, reply) = await orchestrator.respond(to: trimmed)
            let message = ChatMessage(role: "assistant", assistantId: assistant.id, text: reply)
            self.messages.append(message)
            try? self.store.appendMessage(message)
            self.isThinking = false
        }
    }

    func decide(_ approval: Approval, status: String) {
        try? store.decideApproval(id: approval.id, status: status)
        reload()
        show(ToastText: status == "approved" ? "已批准" : "已驳回")
    }

    func addContact(_ contact: Contact) {
        try? store.addContact(contact)
        reload()
        show(ToastText: "客户已添加")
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

    func saveSettings() {
        try? store.saveSettings(settings)
        show(ToastText: "设置已保存")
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

    private func show(ToastText message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if self.toast == message { self.toast = nil }
        }
    }
}
