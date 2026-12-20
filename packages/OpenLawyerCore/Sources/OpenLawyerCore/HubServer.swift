import Foundation
import Network

public extension Notification.Name {
    static let openLawyerDataChanged = Notification.Name("OpenLawyerDataChanged")
    static let openLawyerRemoteClientConnected = Notification.Name("OpenLawyerRemoteClientConnected")
}

public struct HubInfo: Codable, Sendable {
    public let url: String
    public let token: String
    public let port: UInt16

    public init(url: String, token: String, port: UInt16) {
        self.url = url
        self.token = token
        self.port = port
    }
}

public struct BootstrapPayload: Codable, Sendable {
    public var assistants: [Assistant]
    public var contacts: [Contact]
    public var approvals: [Approval]
    public var events: [WorkEvent]
    public var matters: [Matter]
    public var brief: Brief?
    public var messages: [ChatMessage]
    public var settings: AppSettings

    public init(
        assistants: [Assistant],
        contacts: [Contact],
        approvals: [Approval],
        events: [WorkEvent],
        matters: [Matter] = [],
        brief: Brief?,
        messages: [ChatMessage],
        settings: AppSettings
    ) {
        self.assistants = assistants
        self.contacts = contacts
        self.approvals = approvals
        self.events = events
        self.matters = matters
        self.brief = brief
        self.messages = messages
        self.settings = settings
    }
}

public struct HubContractField: Codable, Sendable {
    public let key: String
    public let label: String
    public let placeholder: String
    public let multiline: Bool

    public init(key: String, label: String, placeholder: String, multiline: Bool) {
        self.key = key
        self.label = label
        self.placeholder = placeholder
        self.multiline = multiline
    }
}

public struct HubContractSection: Codable, Sendable {
    public let heading: String
    public let guidance: String

    public init(heading: String, guidance: String) {
        self.heading = heading
        self.guidance = guidance
    }
}

public struct HubContractTemplate: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let category: String
    public let summary: String
    public let fields: [HubContractField]
    public let sections: [HubContractSection]
    public let checklist: [String]
    public let recipeText: String
    public let source: String

    public init(
        id: String,
        name: String,
        category: String,
        summary: String,
        fields: [HubContractField],
        sections: [HubContractSection],
        checklist: [String],
        recipeText: String,
        source: String
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.summary = summary
        self.fields = fields
        self.sections = sections
        self.checklist = checklist
        self.recipeText = recipeText
        self.source = source
    }
}

public struct ContractPDFRequest: Codable, Sendable {
    public let title: String
    public let body: String
    public let reference: String
    public let contactId: String?
    public init(title: String, body: String, reference: String = "", contactId: String? = nil) {
        self.title = title
        self.body = body
        self.reference = reference
        self.contactId = contactId
    }
}

public struct ContractSendRequest: Codable, Sendable {
    public let recipient: String
    public let recipientName: String
    public let title: String
    public let body: String
    public let reference: String
    public let subject: String
    public let message: String
    public let contactId: String?
    public init(
        recipient: String,
        recipientName: String,
        title: String,
        body: String,
        reference: String = "",
        subject: String,
        message: String,
        contactId: String? = nil
    ) {
        self.recipient = recipient
        self.recipientName = recipientName
        self.title = title
        self.body = body
        self.reference = reference
        self.subject = subject
        self.message = message
        self.contactId = contactId
    }
}

public struct HubMetricStats: Codable, Sendable {
    public let play_count: Int
    public let comment_count: Int
    public let digg_count: Int
    public let share_count: Int
    public let collect_count: Int

    public init(play_count: Int, comment_count: Int, digg_count: Int, share_count: Int, collect_count: Int) {
        self.play_count = play_count
        self.comment_count = comment_count
        self.digg_count = digg_count
        self.share_count = share_count
        self.collect_count = collect_count
    }
}

public struct HubMetricItem: Codable, Sendable, Identifiable {
    public let aweme_id: String
    public let desc: String
    public let create_time: Double
    public let stats: HubMetricStats
    public var id: String { aweme_id }

    public init(aweme_id: String, desc: String, create_time: Double, stats: HubMetricStats) {
        self.aweme_id = aweme_id
        self.desc = desc
        self.create_time = create_time
        self.stats = stats
    }
}

public struct HubMetricSnapshot: Codable, Sendable {
    public let ts: Double
    public let items: [HubMetricItem]

    public init(ts: Double, items: [HubMetricItem]) {
        self.ts = ts
        self.items = items
    }
}

public struct HubMetricsFile: Codable, Sendable {
    public let snapshots: [HubMetricSnapshot]
}

public struct DeliverableItem: Codable, Sendable, Identifiable {
    public let id: String
    public let type: String
    public let title: String
    public let path: String?
    public let url: String?
    public let contactId: String?
    public let createdAt: Date
    public init(
        id: String = UUID().uuidString,
        type: String,
        title: String,
        path: String? = nil,
        url: String? = nil,
        contactId: String? = nil,
        createdAt: Date = Date()
    ) {
        self.id = id
        self.type = type
        self.title = title
        self.path = path
        self.url = url
        self.contactId = contactId
        self.createdAt = createdAt
    }
}

public struct IDRequest: Codable, Sendable {
    public let id: String
    public init(id: String) { self.id = id }
}

public struct RecordContactRequest: Codable, Sendable {
    public let contactId: String
    public let note: String?
    public init(contactId: String, note: String? = nil) {
        self.contactId = contactId
        self.note = note
    }
}

public struct DeliverablesPayload: Codable, Sendable {
    public let items: [DeliverableItem]
    public init(items: [DeliverableItem]) { self.items = items }
}

public struct PosterRequest: Codable, Sendable {
    public let title: String
    public let subtitle: String
    public init(title: String, subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }
}

public struct PPTRequest: Codable, Sendable {
    public let title: String
    public let name: String
    public let firm: String
    public let areas: String
    public let phone: String
    public let email: String
    public init(title: String, name: String, firm: String, areas: String, phone: String, email: String) {
        self.title = title; self.name = name; self.firm = firm
        self.areas = areas; self.phone = phone; self.email = email
    }
}

public struct H5Request: Codable, Sendable {
    public let title: String
    public let subtitle: String
    public let name: String
    public let firm: String
    public let areas: String
    public let phone: String
    public let email: String
    public init(title: String, subtitle: String, name: String, firm: String, areas: String, phone: String, email: String) {
        self.title = title; self.subtitle = subtitle; self.name = name
        self.firm = firm; self.areas = areas; self.phone = phone; self.email = email
    }
}

public struct H5DeliverableResult: Sendable {
    public let url: String
    public let posterPath: String?
    public init(url: String, posterPath: String? = nil) {
        self.url = url
        self.posterPath = posterPath
    }
}

public struct DeliverableResponse: Codable, Sendable {
    public let ok: Bool
    public let path: String?
    public let url: String?
    public let message: String?
    public init(ok: Bool, path: String? = nil, url: String? = nil, message: String? = nil) {
        self.ok = ok; self.path = path; self.url = url; self.message = message
    }
}

public struct ContentProduceRequest: Codable, Sendable {
    public let title: String?
    public let script: String?
    public init(title: String? = nil, script: String? = nil) {
        self.title = title
        self.script = script
    }
}

public struct LegalSearchRequest: Codable, Sendable {
    public let query: String
    public init(query: String) { self.query = query }
}

public struct LegalSearchResult: Codable, Sendable, Identifiable {
    public let lawName: String
    public let articleNo: String
    public let text: String
    public let status: String
    public var id: String { "\(lawName)#\(articleNo)" }
    public init(lawName: String, articleNo: String, text: String, status: String) {
        self.lawName = lawName
        self.articleNo = articleNo
        self.text = text
        self.status = status
    }
}

public struct LegalSearchPayload: Codable, Sendable {
    public let results: [LegalSearchResult]
    public init(results: [LegalSearchResult]) { self.results = results }
}

public struct HubPlatformSession: Codable, Sendable {
    public let platform: String
    public let loggedIn: Bool
    public let reason: String
    public let url: String?
    public let checkedAt: Date?
    public init(platform: String, loggedIn: Bool, reason: String, url: String?, checkedAt: Date?) {
        self.platform = platform
        self.loggedIn = loggedIn
        self.reason = reason
        self.url = url
        self.checkedAt = checkedAt
    }
}

public struct SocialMetricsFile: Codable, Sendable {
    public let updatedAt: Double?
    public let platforms: [String: HubMetricSnapshot]
    public init(updatedAt: Double?, platforms: [String: HubMetricSnapshot]) {
        self.updatedAt = updatedAt
        self.platforms = platforms
    }
}

public struct SocialMetricsPayload: Codable, Sendable {
    public let latest: HubMetricSnapshot?
    public let previous: HubMetricSnapshot?
    public let platforms: [SocialBinding]
    /// 预留：后续视频号、小红书、快手的采集快照按平台 key 返回。
    public let byPlatform: [String: HubMetricSnapshot]?
    public let sessions: [HubPlatformSession]?
    public init(
        latest: HubMetricSnapshot?,
        previous: HubMetricSnapshot?,
        platforms: [SocialBinding],
        byPlatform: [String: HubMetricSnapshot]? = nil,
        sessions: [HubPlatformSession]? = nil
    ) {
        self.latest = latest
        self.previous = previous
        self.platforms = platforms
        self.byPlatform = byPlatform
        self.sessions = sessions
    }
}

public struct MatterListPayload: Codable, Sendable {
    public let matters: [Matter]
    public init(matters: [Matter]) { self.matters = matters }
}

public struct ClientActivitiesPayload: Codable, Sendable {
    public let activities: [ClientActivity]
    public init(activities: [ClientActivity]) {
        self.activities = activities
    }
}

public struct ContractTemplatesPayload: Codable, Sendable {
    public let templates: [HubContractTemplate]
    public init(templates: [HubContractTemplate]) {
        self.templates = templates
    }
}

public struct SettingsUpdateRequest: Codable, Sendable {
    public let settings: AppSettings
    public let syncModel: Bool

    public init(settings: AppSettings, syncModel: Bool = false) {
        self.settings = settings
        self.syncModel = syncModel
    }
}

public struct ChatRequest: Codable, Sendable {
    public let text: String
    public let messageId: String?
    public let imageBase64: String?
    public let mimeType: String?
    public let assistantId: String?
    public let threadId: String?
    public let contactId: String?
    public let taskId: String?

    public init(
        text: String,
        messageId: String? = nil,
        imageBase64: String? = nil,
        mimeType: String? = nil,
        assistantId: String? = nil,
        threadId: String? = nil,
        contactId: String? = nil,
        taskId: String? = nil
    ) {
        self.text = text
        self.messageId = messageId
        self.imageBase64 = imageBase64
        self.mimeType = mimeType
        self.assistantId = assistantId
        self.threadId = threadId
        self.contactId = contactId
        self.taskId = taskId
    }
}

public struct ScanUploadRequest: Codable, Sendable {
    public let fileName: String
    public let pdfBase64: String
    public init(fileName: String, pdfBase64: String) {
        self.fileName = fileName
        self.pdfBase64 = pdfBase64
    }
}

public struct ScanUploadResponse: Codable, Sendable {
    public let ok: Bool
    public let fileName: String
    public let path: String
    public let message: String
    public init(ok: Bool, fileName: String = "", path: String = "", message: String = "") {
        self.ok = ok
        self.fileName = fileName
        self.path = path
        self.message = message
    }
}

public struct ChatResponse: Codable, Sendable {
    public let assistantId: String
    public let text: String
    public let messageId: String
    public init(assistantId: String, text: String, messageId: String) {
        self.assistantId = assistantId
        self.text = text
        self.messageId = messageId
    }
}

public struct DecisionRequest: Codable, Sendable {
    public let status: String
    public init(status: String) { self.status = status }
}

public struct RecipeRunRequest: Codable, Sendable {
    public let inputs: [String: String]
    public init(inputs: [String: String]) { self.inputs = inputs }
}

public struct RecipeRunResponse: Codable, Sendable {
    public let output: String
    public let model: String
    public init(output: String, model: String) {
        self.output = output
        self.model = model
    }
}

public struct APIError: Codable, Sendable {
    public let error: String
    public init(error: String) { self.error = error }
}

// MARK: - Server

public final class HubServer {
    public static let shared = HubServer()

    private let queue = DispatchQueue(label: "com.openlawyer.hub")
    private var listener: NWListener?
    private var store: Store?
    private var orchestrator: Orchestrator?
    private var info: HubInfo?
    private var contractTemplates: [HubContractTemplate] = []
    private var deliverables: [DeliverableItem] = []
    public var contractPDFHandler: ((ContractPDFRequest) -> Data?)?
    public var legalSearchHandler: ((String) -> [LegalSearchResult])?
    public var caseSearchHandler: ((CaseSearchRequest) async -> CaseSearchResponse)? {
        didSet { orchestrator?.caseSearchHandler = caseSearchHandler }
    }
    public var caseLoginHandler: (() -> Void)?
    public var caseArticleHandler: ((String) async -> CaseArticleResponse)?
    public var scanUploadHandler: ((ScanUploadRequest) async -> ScanUploadResponse)?
    /// Mac 端「工作文档」根目录提供者，用于移动端远程查看/下载/分享。
    public var workDirectoryRootProvider: (() -> URL?)?
    public var topicsGenerateHandler: (() async -> HotTopicsResponse?)?
    public var contentProduceHandler: ((ContentProduceRequest) -> Void)?
    /// Lets the host app intercept a remote chat message (poster/PPT/H5/video
    /// intents) before the generic model reply. Returning true means handled.
    public var messageHandler: ((ChatRequest) -> Bool)?
    public var posterHandler: ((PosterRequest) -> String?)?
    public var pptHandler: ((PPTRequest) -> String?)?
    public var h5Handler: ((H5Request) -> H5DeliverableResult?)?
    public var h5StopHandler: (() -> Void)?
    public var contractSendHandler: ((ContractSendRequest) -> String?)?

    public private(set) var isRunning = false
    public private(set) var lastError: String?

    private init() {}

    public func updateContractTemplates(_ templates: [HubContractTemplate]) {
        queue.sync { self.contractTemplates = templates }
    }

    public func updateDeliverables(_ items: [DeliverableItem]) {
        queue.sync { self.deliverables = items }
    }

    @discardableResult
    public func start(store: Store, port: UInt16 = 8787) throws -> HubInfo {
        if isRunning, let info { return info }

        self.store = store
        self.orchestrator = Orchestrator(store: store)
        self.orchestrator?.caseSearchHandler = caseSearchHandler

        let token = HubTokenStore.token()

        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        guard let nwPort = NWEndpoint.Port(rawValue: port) else {
            throw NSError(domain: "OpenLawyer", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "端口不合法"])
        }

        let listener = try NWListener(using: parameters, on: nwPort)
        listener.newConnectionHandler = { [weak self] connection in
            self?.accept(connection)
        }
        listener.stateUpdateHandler = { [weak self] state in
            if case .failed(let error) = state {
                self?.lastError = error.localizedDescription
                self?.isRunning = false
            }
        }
        listener.start(queue: queue)

        self.listener = listener
        self.isRunning = true

        #if os(macOS)
        let host = (Host.current().localizedName ?? "localhost")
            .replacingOccurrences(of: " ", with: "-")
        #else
        let host = "localhost"
        #endif
        let url = "http://\(host).local:\(port)"
        let hubInfo = HubInfo(url: url, token: token, port: port)
        self.info = hubInfo
        return hubInfo
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        isRunning = false
    }

    // MARK: Connection

    private func accept(_ connection: NWConnection) {
        connection.start(queue: queue)
        receive(connection, buffer: Data())
    }

    private func receive(_ connection: NWConnection, buffer: Data) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1_048_576) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var accumulated = buffer
            if let data { accumulated.append(data) }

            if let request = HTTPRequest.parse(accumulated) {
                self.route(request, on: connection)
                return
            }
            if isComplete || error != nil {
                connection.cancel()
                return
            }
            if accumulated.count > 40_000_000 {
                connection.cancel()
                return
            }
            self.receive(connection, buffer: accumulated)
        }
    }

    // MARK: Routing

    private func route(_ request: HTTPRequest, on connection: NWConnection) {
        guard let store, let orchestrator else {
            respondError(connection, status: 503, message: "服务未就绪")
            return
        }

        if request.method == "GET", request.path == "/api/health" {
            let settings = (try? store.loadSettings()) ?? .default
            respondJSON(connection, status: 200, value: [
                "ok": true,
                "name": "OpenLawyer",
                "model": settings.model,
                "hasKey": !settings.apiKey.isEmpty,
                "db": store.path
            ])
            return
        }

        guard authorized(request) else {
            respondError(connection, status: 401, message: "配对令牌无效")
            return
        }

        NotificationCenter.default.post(name: .openLawyerRemoteClientConnected, object: nil)

        if request.method == "GET", request.path == "/api/media" {
            let home = NSHomeDirectory()
            guard let file = request.query["path"],
                  file.hasPrefix(home),
                  let data = FileManager.default.contents(atPath: file) else {
                respondError(connection, status: 404, message: "文件不存在")
                return
            }
            let ext = (file as NSString).pathExtension.lowercased()
            let type: String
            switch ext {
            case "mp4": type = "video/mp4"
            case "png": type = "image/png"
            case "pptx": type = "application/vnd.openxmlformats-officedocument.presentationml.presentation"
            case "pdf": type = "application/pdf"
            default: type = "image/jpeg"
            }
            respondRaw(connection, status: 200, data: data, contentType: type)
            return
        }

        switch (request.method, request.path) {
        case ("GET", "/api/workdir"):
            guard let root = workDirectoryRootProvider?() else {
                respondError(connection, status: 503, message: "工作目录尚未就绪")
                return
            }
            do {
                let listing = try WorkDirectoryStore.listing(root: root, path: request.query["path"] ?? "")
                respondEncodable(connection, status: 200, value: listing)
            } catch let error as WorkDirectoryAccessError {
                respondError(connection, status: error.statusCode, message: error.localizedDescription)
            } catch {
                respondError(connection, status: 500, message: "读取工作目录失败")
            }

        case ("GET", "/api/workdir/download"):
            guard let root = workDirectoryRootProvider?() else {
                respondError(connection, status: 503, message: "工作目录尚未就绪")
                return
            }
            do {
                let file = try WorkDirectoryStore.download(root: root, path: request.query["path"] ?? "")
                respondRaw(connection, status: 200, data: file.data, contentType: file.mimeType)
            } catch let error as WorkDirectoryAccessError {
                respondError(connection, status: error.statusCode, message: error.localizedDescription)
            } catch {
                respondError(connection, status: 500, message: "文件下载失败")
            }

        case ("GET", "/api/profile/avatar"):
            guard let data = ProfileAvatarStore.loadData(), !data.isEmpty else {
                respondError(connection, status: 404, message: "尚未设置头像")
                return
            }
            respondRaw(connection, status: 200, data: data, contentType: "image/png")

        case ("POST", "/api/profile/avatar"):
            guard let body = try? JSONDecoder().decode(AvatarUploadRequest.self, from: request.body),
                  let data = Data(base64Encoded: body.imageBase64),
                  !data.isEmpty,
                  data.count <= 5_000_000 else {
                respondError(connection, status: 400, message: "头像图片格式不正确或过大")
                return
            }
            guard ProfileAvatarStore.save(data: data) else {
                respondError(connection, status: 500, message: "头像保存失败")
                return
            }
            NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
            NotificationCenter.default.post(name: .openLawyerAvatarChanged, object: nil)
            respondJSON(connection, status: 200, value: ["ok": true])

        case ("GET", "/api/bootstrap"):
            let settings = (try? store.loadSettings()) ?? .default
            var safeSettings = settings
            safeSettings.apiKey = ""
            let brief = BriefBuilder.build(store: store, settings: settings)
            let payload = BootstrapPayload(
                assistants: (try? store.assistants()) ?? [],
                contacts: (try? store.contacts()) ?? [],
                approvals: (try? store.approvals()) ?? [],
                events: (try? store.events()) ?? [],
                matters: (try? store.matters()) ?? [],
                brief: brief,
                messages: (try? store.messages()) ?? [],
                settings: safeSettings
            )
            respondEncodable(connection, status: 200, value: payload)

        case ("POST", "/api/topics/generate"):
            guard let handler = topicsGenerateHandler else {
                respondEncodable(connection, status: 200,
                                 value: HotTopicsResponse(ok: false, message: "今日选题生成未配置"))
                return
            }
            Task {
                let result = await handler() ?? HotTopicsResponse(ok: false, message: "今日选题生成未配置")
                self.respondEncodable(connection, status: 200, value: result)
            }

        case ("POST", "/api/scans/upload"):
            guard let body = try? JSONDecoder().decode(ScanUploadRequest.self, from: request.body),
                  let data = Data(base64Encoded: body.pdfBase64),
                  !data.isEmpty,
                  data.count <= 24_000_000 else {
                respondEncodable(connection, status: 200,
                                 value: ScanUploadResponse(ok: false, message: "扫描件 PDF 格式不正确或过大"))
                return
            }
            guard let handler = scanUploadHandler else {
                respondEncodable(connection, status: 200,
                                 value: ScanUploadResponse(ok: false, message: "扫描件保存未配置"))
                return
            }
            Task {
                let result = await handler(body)
                self.respondEncodable(connection, status: 200, value: result)
            }
            return

        case ("POST", "/api/cases/open"):
            caseLoginHandler?()
            respondJSON(connection, status: 200, value: ["ok": true])

        case ("POST", "/api/cases/article"):
            guard let body = try? JSONDecoder().decode(CaseArticleRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            guard let handler = caseArticleHandler else {
                respondEncodable(connection, status: 200,
                                 value: CaseArticleResponse(ok: false, message: "原文打开未配置"))
                return
            }
            Task {
                let result = await handler(body.url)
                self.respondEncodable(connection, status: 200, value: result)
            }
            return

        case ("POST", "/api/cases/search"):
            guard let body = try? JSONDecoder().decode(CaseSearchRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            guard let handler = caseSearchHandler else {
                respondEncodable(connection, status: 200,
                                 value: CaseSearchResponse(ok: false, message: "案例检索未配置"))
                return
            }
            Task {
                let result = await handler(body)
                self.respondEncodable(connection, status: 200, value: result)
            }
            return

        case ("POST", "/api/legal/search"):
            guard let body = try? JSONDecoder().decode(LegalSearchRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            let results = legalSearchHandler?(body.query) ?? []
            respondEncodable(connection, status: 200,
                             value: LegalSearchPayload(results: results))

        case ("POST", "/api/deliverables/poster"):
            guard let body = try? JSONDecoder().decode(PosterRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误"); return
            }
            if let path = posterHandler?(body) {
                respondEncodable(connection, status: 200, value: DeliverableResponse(ok: true, path: path))
            } else {
                respondEncodable(connection, status: 200, value: DeliverableResponse(ok: false, message: "海报生成失败"))
            }

        case ("POST", "/api/deliverables/ppt"):
            guard let body = try? JSONDecoder().decode(PPTRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误"); return
            }
            if let path = pptHandler?(body) {
                respondEncodable(connection, status: 200, value: DeliverableResponse(ok: true, path: path))
            } else {
                respondEncodable(connection, status: 200, value: DeliverableResponse(ok: false, message: "PPT 生成失败"))
            }

        case ("POST", "/api/deliverables/h5"):
            guard let body = try? JSONDecoder().decode(H5Request.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误"); return
            }
            if let result = h5Handler?(body) {
                respondEncodable(connection, status: 200,
                                 value: DeliverableResponse(ok: true, path: result.posterPath, url: result.url))
            } else {
                respondEncodable(connection, status: 200, value: DeliverableResponse(ok: false, message: "H5 生成失败"))
            }

        case ("POST", "/api/deliverables/h5/stop"):
            h5StopHandler?()
            respondEncodable(connection, status: 200, value: DeliverableResponse(ok: true))

        case ("POST", "/api/content/produce"):
            guard let body = try? JSONDecoder().decode(ContentProduceRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            contentProduceHandler?(body)
            respondJSON(connection, status: 200,
                        value: ["ok": true, "message": "已开始生成"])
            return

        case ("GET", "/api/metrics"):
            let file = NSHomeDirectory() + "/Library/Application Support/OpenLawyer/douyin-metrics.json"
            var latest: HubMetricSnapshot?
            var previous: HubMetricSnapshot?
            if let data = FileManager.default.contents(atPath: file),
               let decoded = try? JSONDecoder().decode(HubMetricsFile.self, from: data) {
                latest = decoded.snapshots.last
                previous = decoded.snapshots.dropLast().last
            }
            var byPlatform: [String: HubMetricSnapshot] = [:]
            let socialFile = NSHomeDirectory() + "/Library/Application Support/OpenLawyer/social-metrics.json"
            if let data = FileManager.default.contents(atPath: socialFile),
               let decoded = try? JSONDecoder().decode(SocialMetricsFile.self, from: data) {
                byPlatform = decoded.platforms
            }
            if let latest {
                byPlatform["douyin"] = latest
            }
            var platforms: [SocialBinding] = []
            if let data = UserDefaults.standard.data(forKey: "openlawyer.social_bindings"),
               let bindings = try? JSONDecoder().decode([String: SocialBinding].self, from: data) {
                platforms = Array(bindings.values)
            }
            var sessions: [HubPlatformSession] = []
            if let data = UserDefaults.standard.data(forKey: "openlawyer.platform_sessions"),
               let saved = try? JSONDecoder().decode([String: HubPlatformSession].self, from: data) {
                sessions = Array(saved.values)
            }
            respondEncodable(connection, status: 200,
                             value: SocialMetricsPayload(
                                latest: latest,
                                previous: previous,
                                platforms: platforms,
                                byPlatform: byPlatform,
                                sessions: sessions
                             ))

        case ("GET", "/api/deliverables"):
            let stored = (try? store.deliverables()) ?? []
            respondEncodable(connection, status: 200,
                             value: DeliverablesPayload(items: stored))

        case ("POST", "/api/deliverables/delete"):
            guard let body = try? JSONDecoder().decode(IDRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误"); return
            }
            try? store.deleteDeliverable(id: body.id)
            NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
            respondJSON(connection, status: 200, value: ["ok": true])

        case ("GET", "/api/activities"):
            let contactId = request.query["contactId"] ?? ""
            let activities = (try? store.activities(for: contactId)) ?? []
            respondEncodable(connection, status: 200,
                             value: ClientActivitiesPayload(activities: activities))

        case ("GET", "/api/contracts"):
            respondEncodable(connection, status: 200,
                             value: ContractTemplatesPayload(templates: contractTemplates))

        case ("POST", "/api/contracts/pdf"):
            guard let body = try? JSONDecoder().decode(ContractPDFRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            guard let data = contractPDFHandler?(body) else {
                respondError(connection, status: 500, message: "PDF 生成失败")
                return
            }
            if let contactId = body.contactId, !contactId.isEmpty {
                try? store.addActivity(ClientActivity(
                    contactId: contactId,
                    kind: "document",
                    title: "合同 PDF 下载 · \(body.title)",
                    detail: "来自 iPhone"
                ))
            }
            respondRaw(connection, status: 200, data: data, contentType: "application/pdf")

        case ("POST", "/api/contracts/send"):
            guard let body = try? JSONDecoder().decode(ContractSendRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            guard let error = contractSendHandler?(body) else {
                if let contactId = body.contactId, !contactId.isEmpty {
                    try? store.addActivity(ClientActivity(
                        contactId: contactId,
                        kind: "email",
                        title: "合同发送 · \(body.title)",
                        detail: "已通过邮件发送至 \(body.recipient)，来自 iPhone"
                    ))
                }
                respondJSON(connection, status: 200,
                            value: ["ok": true, "message": "已发送"])
                return
            }
            respondJSON(connection, status: 200,
                        value: ["ok": false, "message": error])

        case ("GET", "/api/messages"):
            respondEncodable(connection, status: 200,
                             value: ["messages": (try? store.messages()) ?? []])

        case ("POST", "/api/messages"):
            guard let body = try? JSONDecoder().decode(ChatRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            let thread = body.threadId ?? "group"
            let userMessageId = body.messageId.flatMap { $0.isEmpty ? nil : $0 } ?? UUID().uuidString
            let taskId = body.taskId.flatMap { $0.isEmpty ? nil : $0 } ?? userMessageId
            let skillUse = body.imageBase64 == nil ? LegalSkillCodec.decode(body.text) : nil
            let displayText = skillUse?.displayText ?? body.text
            let userMessage = ChatMessage(
                id: userMessageId,
                role: "user",
                text: displayText,
                threadId: thread,
                taskId: taskId
            )
            try? store.appendMessage(userMessage)
            let scopedRequest = ChatRequest(
                text: displayText,
                messageId: userMessageId,
                imageBase64: body.imageBase64,
                mimeType: body.mimeType,
                assistantId: body.assistantId,
                threadId: thread,
                contactId: body.contactId,
                taskId: taskId
            )
            if let contactId = body.contactId, !contactId.isEmpty {
                let firstLine = displayText
                    .components(separatedBy: .newlines)
                    .first ?? displayText
                try? store.addActivity(ClientActivity(
                    contactId: contactId,
                    kind: "note",
                    title: "远程指令 · \(String(firstLine.prefix(36)))",
                    detail: "来自 iPhone"
                ))
            }

            if skillUse == nil, let outcome = WorkbenchActions.handle(
                text: body.text,
                store: store,
                defaultContactId: body.contactId
            ) {
                let replyMessage = ChatMessage(
                    role: "assistant",
                    assistantId: outcome.assistantId,
                    text: outcome.reply,
                    threadId: thread,
                    taskId: taskId
                )
                try? store.appendMessage(replyMessage)
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                respondEncodable(connection, status: 200,
                                 value: ChatResponse(assistantId: outcome.assistantId,
                                                     text: outcome.reply,
                                                     messageId: replyMessage.id))
                return
            }

            if skillUse == nil, let messageHandler {
                let beforeIDs = Set(((try? store.messages()) ?? [])
                    .filter { $0.role == "assistant" && $0.taskId == taskId }
                    .map(\.id))
                if messageHandler(scopedRequest) {
                    // handler 可能已经同步写入了本轮回复；复用那条新消息，避免返回用户消息 ID
                    // 导致客户端出现重复 ID / 错行。
                    let allMessages = (try? store.messages()) ?? []
                    let replyMessage: ChatMessage
                    if let produced = allMessages.last(where: {
                        $0.role == "assistant" && $0.taskId == taskId && !beforeIDs.contains($0.id)
                    }) {
                        replyMessage = produced
                    } else {
                        let ack = ChatMessage(
                            role: "assistant",
                            assistantId: body.assistantId ?? "content",
                            text: "已收到，正在处理，完成后我会发到这里。",
                            threadId: thread,
                            taskId: taskId
                        )
                        try? store.appendMessage(ack)
                        replyMessage = ack
                    }
                    NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                    respondEncodable(connection, status: 200,
                                     value: ChatResponse(assistantId: replyMessage.assistantId ?? body.assistantId ?? "content",
                                                         text: replyMessage.text,
                                                         messageId: replyMessage.id))
                    return
                }
            }

            Task {
                let allMessages = (try? store.messages()) ?? []
                let threadMessages = allMessages.filter { $0.threadId == thread }
                let history = ChatTaskResolver.history(
                    for: taskId,
                    in: threadMessages,
                    excludingMessageId: userMessage.id
                )
                let skillContext = skillUse.flatMap {
                    LegalSkillLibrary.promptContext(kind: $0.kind, id: $0.id)
                }
                let taskPreferred = ChatTaskResolver.lastAssistantId(forTaskId: taskId, in: threadMessages)
                let preferred: String? = skillUse != nil
                    ? "document"
                    : (body.assistantId ?? taskPreferred)
                if skillUse == nil, let request = CaseSearchIntent.extractRequest(from: body.text, limit: 50) {
                    let result: CaseSearchResponse
                    let labelParts: [String?] = [
                        request.query, request.cause, request.caseNo, request.party,
                        request.lawFirm, request.lawyer, request.courtName,
                        request.province, request.city, request.dateFrom, request.dateTo
                    ]
                    let label = labelParts
                        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    if label.isEmpty {
                        result = CaseSearchResponse(ok: false, message: "请告诉我要检索的关键词、案由或案号")
                    } else if let handler = self.caseSearchHandler {
                        result = await handler(request)
                    } else {
                        result = CaseSearchResponse(ok: false, message: "案例检索未配置")
                    }
                    let replyText = label.isEmpty
                        ? "你想检索什么案例？请给出关键词、案由或案号。"
                        : result.formattedReply()
                    let replyMessage = ChatMessage(
                        role: "assistant",
                        assistantId: "document",
                        text: replyText,
                        threadId: thread,
                        taskId: taskId,
                        quickReplies: result.items.isEmpty ? ["再检索一次"] : ["分析这些案例", "提炼裁判规则", "排查不利判例", "再检索一次"],
                        caseItems: result.items.isEmpty ? nil : result.items
                    )
                    try? store.appendMessage(replyMessage)
                    NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                    self.respondEncodable(connection, status: 200,
                                          value: ChatResponse(assistantId: "document", text: replyText, messageId: replyMessage.id))
                    return
                }
                let result = await orchestrator.respondDetailed(
                    to: skillUse?.promptText ?? body.text,
                    history: history,
                    imageBase64: body.imageBase64,
                    mimeType: body.mimeType ?? "image/jpeg",
                    preferredAssistantId: preferred,
                    skillContext: skillContext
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
                try? store.appendMessage(replyMessage)
                if let contactId = body.contactId, !contactId.isEmpty {
                    try? store.addActivity(ClientActivity(
                        contactId: contactId,
                        kind: result.assistant.roleKey == "document" ? "document" : "note",
                        title: "远程任务完成 · \(result.assistant.name)",
                        detail: String(result.text.prefix(80))
                    ))
                }
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                self.respondEncodable(connection, status: 200,
                                      value: ChatResponse(assistantId: result.assistant.id, text: result.text, messageId: replyMessage.id))
            }

        case ("POST", "/api/assistants/update"):
            guard let assistant = try? JSONDecoder().decode(Assistant.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            do {
                try store.updateAssistant(assistant)
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                respondEncodable(connection, status: 200, value: assistant)
            } catch {
                respondError(connection, status: 500, message: error.localizedDescription)
            }

        case ("POST", "/api/settings"):
            let decoder = JSONDecoder()
            let incoming: AppSettings
            let syncModel: Bool
            if let envelope = try? decoder.decode(SettingsUpdateRequest.self, from: request.body) {
                incoming = envelope.settings
                syncModel = envelope.syncModel
            } else if let direct = try? decoder.decode(AppSettings.self, from: request.body) {
                incoming = direct
                syncModel = true
            } else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            var merged = (try? store.loadSettings()) ?? .default
            merged.lawyerName = incoming.lawyerName
            merged.firmName = incoming.firmName
            merged.autoPublish = incoming.autoPublish
            merged.dailyIntelLimit = incoming.dailyIntelLimit
            if let areas = incoming.practiceAreas {
                merged.practiceAreas = areas
            }
            // 手机只改个人资料时不得覆盖 Mac 上的模型配置；只有明确提交模型设置才合并。
            if syncModel {
                if !incoming.baseURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    merged.baseURL = incoming.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if !incoming.model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    merged.model = incoming.model.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                if !incoming.apiKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    merged.apiKey = incoming.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
            do {
                try store.saveSettings(merged)
                if let areas = merged.practiceAreas {
                    UserDefaults.standard.set(areas, forKey: "openlawyer.practice_areas")
                }
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                var safe = merged
                safe.apiKey = ""
                respondEncodable(connection, status: 200, value: safe)
            } catch {
                respondError(connection, status: 500, message: error.localizedDescription)
            }

        case ("POST", "/api/contacts"):
            guard let contact = try? JSONDecoder().decode(Contact.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            do {
                try store.addContact(contact)
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                let saved = (try? store.contact(id: contact.id)) ?? contact
                respondEncodable(connection, status: 200, value: saved)
            } catch {
                respondError(connection, status: 500, message: error.localizedDescription)
            }

        case ("POST", "/api/contacts/update"):
            guard let contact = try? JSONDecoder().decode(Contact.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            do {
                try store.updateContact(contact)
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                respondEncodable(connection, status: 200, value: contact)
            } catch {
                respondError(connection, status: 500, message: error.localizedDescription)
            }

        case ("POST", "/api/contacts/contact"):
            guard let body = try? JSONDecoder().decode(RecordContactRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            do {
                guard let updated = try store.recordContact(contactId: body.contactId, note: body.note ?? "") else {
                    respondError(connection, status: 404, message: "客户不存在")
                    return
                }
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                respondEncodable(connection, status: 200, value: updated)
            } catch {
                respondError(connection, status: 500, message: error.localizedDescription)
            }

        case ("POST", "/api/contacts/delete"):
            guard let body = try? JSONDecoder().decode(IDRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            try? store.deleteContact(id: body.id)
            NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
            respondJSON(connection, status: 200, value: ["ok": true])

        case ("GET", "/api/matters"):
            let contactId = request.query["contactId"]
            let items = (try? store.matters(contactId: (contactId?.isEmpty ?? true) ? nil : contactId)) ?? []
            respondEncodable(connection, status: 200, value: MatterListPayload(matters: items))

        case ("POST", "/api/matters"):
            guard let matter = try? JSONDecoder().decode(Matter.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            do {
                let existing = (try? store.matters())?.contains { $0.id == matter.id } ?? false
                if existing {
                    try store.updateMatter(matter)
                } else {
                    try store.addMatter(matter)
                }
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                respondEncodable(connection, status: 200, value: matter)
            } catch {
                respondError(connection, status: 500, message: error.localizedDescription)
            }

        case ("POST", "/api/matters/delete"):
            guard let body = try? JSONDecoder().decode(IDRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            try? store.deleteMatter(id: body.id)
            NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
            respondJSON(connection, status: 200, value: ["ok": true])

        case ("POST", "/api/events"):
            guard let event = try? JSONDecoder().decode(WorkEvent.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            do {
                try store.addEvent(event)
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                respondEncodable(connection, status: 200, value: event)
            } catch {
                respondError(connection, status: 500, message: error.localizedDescription)
            }

        case ("POST", "/api/events/update"):
            guard let event = try? JSONDecoder().decode(WorkEvent.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            do {
                try store.updateEvent(event)
                NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                respondEncodable(connection, status: 200, value: event)
            } catch {
                respondError(connection, status: 500, message: error.localizedDescription)
            }

        case ("POST", "/api/events/delete"):
            guard let body = try? JSONDecoder().decode(IDRequest.self, from: request.body) else {
                respondError(connection, status: 400, message: "请求格式错误")
                return
            }
            try? store.deleteEvent(id: body.id)
            NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
            respondJSON(connection, status: 200, value: ["ok": true])

        case ("GET", "/api/brief"):
            let settings = (try? store.loadSettings()) ?? .default
            let brief = BriefBuilder.build(store: store, settings: settings)
            respondEncodable(connection, status: 200, value: brief)

        default:
            if request.method == "POST",
               request.path.hasPrefix("/api/approvals/"),
               request.path.hasSuffix("/decide") {
                let id = request.path
                    .replacingOccurrences(of: "/api/approvals/", with: "")
                    .replacingOccurrences(of: "/decide", with: "")
                guard let body = try? JSONDecoder().decode(DecisionRequest.self, from: request.body) else {
                    respondError(connection, status: 400, message: "请求格式错误")
                    return
                }
                do {
                    try store.decideApproval(id: id, status: body.status)
                    NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                    respondJSON(connection, status: 200, value: ["ok": true])
                } catch {
                    respondError(connection, status: 500, message: error.localizedDescription)
                }
                return
            }

            if request.method == "POST",
               request.path.hasPrefix("/api/recipes/"),
               request.path.hasSuffix("/run") {
                let id = request.path
                    .replacingOccurrences(of: "/api/recipes/", with: "")
                    .replacingOccurrences(of: "/run", with: "")
                guard let body = try? JSONDecoder().decode(RecipeRunRequest.self, from: request.body),
                      let recipe = (try? store.recipes())?.first(where: { $0.id == id }) else {
                    respondError(connection, status: 404, message: "配方不存在")
                    return
                }
                Task {
                    let (output, model) = await orchestrator.generate(recipe: recipe, inputs: body.inputs)
                    let run = GenerationRun(
                        recipeId: recipe.id,
                        recipeName: recipe.name,
                        inputs: body.inputs,
                        output: output,
                        model: model,
                        status: "done"
                    )
                    try? store.addRun(run)
                    NotificationCenter.default.post(name: .openLawyerDataChanged, object: nil)
                    self.respondEncodable(connection, status: 200,
                                          value: RecipeRunResponse(output: output, model: model))
                }
                return
            }

            respondError(connection, status: 404, message: "接口不存在")
        }
    }

    private func authorized(_ request: HTTPRequest) -> Bool {
        guard let token = info?.token else { return false }
        return request.headers["authorization"] == "Bearer \(token)"
    }

    // MARK: Responses

    private func respondJSON(_ connection: NWConnection, status: Int, value: [String: Any]) {
        let body = (try? JSONSerialization.data(withJSONObject: value)) ?? Data("{}".utf8)
        respond(connection, status: status, body: body)
    }

    private func respondEncodable<T: Encodable>(_ connection: NWConnection, status: Int, value: T) {
        let body = (try? JSONEncoder().encode(value)) ?? Data("{}".utf8)
        respond(connection, status: status, body: body)
    }

    private func respondError(_ connection: NWConnection, status: Int, message: String) {
        respondEncodable(connection, status: status, value: APIError(error: message))
    }

    private func respondRaw(_ connection: NWConnection, status: Int, data: Data, contentType: String) {
        var head = "HTTP/1.1 \(status) OK\r\n"
        head += "Content-Type: \(contentType)\r\n"
        head += "Content-Length: \(data.count)\r\n"
        head += "Connection: close\r\n\r\n"
        var payload = Data(head.utf8)
        payload.append(data)
        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func respond(_ connection: NWConnection, status: Int, body: Data) {
        let reason: String
        switch status {
        case 200: reason = "OK"
        case 400: reason = "Bad Request"
        case 401: reason = "Unauthorized"
        case 404: reason = "Not Found"
        case 500: reason = "Internal Server Error"
        case 503: reason = "Service Unavailable"
        default: reason = "OK"
        }

        var head = "HTTP/1.1 \(status) \(reason)\r\n"
        head += "Content-Type: application/json; charset=utf-8\r\n"
        head += "Content-Length: \(body.count)\r\n"
        head += "Connection: close\r\n"
        head += "Access-Control-Allow-Origin: *\r\n"
        head += "Access-Control-Allow-Headers: Authorization, Content-Type\r\n"
        head += "\r\n"

        var payload = Data(head.utf8)
        payload.append(body)

        connection.send(content: payload, completion: .contentProcessed { _ in
            connection.cancel()
        })
    }
}

// MARK: - HTTP parsing

struct HTTPRequest {
    let method: String
    let path: String
    let query: [String: String]
    let headers: [String: String]
    let body: Data

    static func parse(_ data: Data) -> HTTPRequest? {
        guard let separator = data.range(of: Data("\r\n\r\n".utf8)) else { return nil }
        let headerData = data[..<separator.lowerBound]
        guard let headerString = String(data: headerData, encoding: .utf8) else { return nil }

        let lines = headerString.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else { return nil }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else { return nil }

        let method = String(parts[0]).uppercased()
        let rawPath = String(parts[1])
        let path = rawPath.split(separator: "?").first.map(String.init) ?? rawPath
        var query: [String: String] = [:]
        if let queryString = rawPath.split(separator: "?", maxSplits: 1).dropFirst().first {
            for pair in queryString.split(separator: "&") {
                let parts = pair.split(separator: "=", maxSplits: 1)
                if parts.count == 2,
                   let key = String(parts[0]).removingPercentEncoding,
                   let value = String(parts[1]).removingPercentEncoding {
                    query[key] = value
                }
            }
        }

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            guard let index = line.firstIndex(of: ":") else { continue }
            let key = line[..<index].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: index)...].trimmingCharacters(in: .whitespaces)
            headers[key] = value
        }

        let length = Int(headers["content-length"] ?? "0") ?? 0
        let start = separator.upperBound
        guard data.count - start >= length else { return nil }
        let body = data.subdata(in: start..<(start + length))

        return HTTPRequest(method: method, path: path, query: query, headers: headers, body: body)
    }
}
