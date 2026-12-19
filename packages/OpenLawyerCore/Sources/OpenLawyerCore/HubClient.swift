import Foundation

public enum HubError: Error, LocalizedError {
    case invalidURL
    case http(Int, String)
    case decoding

    public var errorDescription: String? {
        switch self {
        case .invalidURL: return "Hub 地址格式不正确"
        case .http(let code, let message): return "Hub 返回 \(code)：\(message)"
        case .decoding: return "Hub 响应解析失败"
        }
    }
}

public struct HubClient: Sendable {
    public let baseURL: URL
    public let token: String
    public let timeout: TimeInterval

    public init?(baseURL: String, token: String, timeout: TimeInterval = 120) {
        var trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") { trimmed.removeLast() }
        guard !trimmed.isEmpty, let url = URL(string: trimmed) else { return nil }
        self.baseURL = url
        self.token = token
        self.timeout = timeout
    }

    public func bootstrap() async throws -> BootstrapPayload {
        try await get("/api/bootstrap", as: BootstrapPayload.self)
    }

    public func send(
        text: String,
        messageId: String? = nil,
        imageBase64: String? = nil,
        mimeType: String = "image/jpeg",
        assistantId: String? = nil,
        threadId: String? = nil,
        contactId: String? = nil,
        taskId: String? = nil
    ) async throws -> ChatResponse {
        try await post(
            "/api/messages",
            body: ChatRequest(
                text: text,
                messageId: messageId,
                imageBase64: imageBase64,
                mimeType: mimeType,
                assistantId: assistantId,
                threadId: threadId,
                contactId: contactId,
                taskId: taskId
            ),
            as: ChatResponse.self
        )
    }
    public func decide(approvalId: String, status: String) async throws {
        _ = try await post(
            "/api/approvals/\(approvalId)/decide",
            body: DecisionRequest(status: status),
            as: EmptyResponse.self
        )
    }

    public func addContact(_ contact: Contact) async throws {
        _ = try await post("/api/contacts", body: contact, as: Contact.self)
    }

    public func updateContact(_ contact: Contact) async throws -> Contact {
        try await post("/api/contacts/update", body: contact, as: Contact.self)
    }

    public func recordContact(contactId: String, note: String = "") async throws -> Contact {
        try await post("/api/contacts/contact",
                       body: RecordContactRequest(contactId: contactId, note: note),
                       as: Contact.self)
    }

    public func deleteContact(id: String) async throws {
        _ = try await post("/api/contacts/delete", body: IDRequest(id: id), as: EmptyResponse.self)
    }

    public func matters(contactId: String? = nil) async throws -> [Matter] {
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent("api/matters"),
            resolvingAgainstBaseURL: false
        ) else { throw HubError.invalidURL }
        if let contactId, !contactId.isEmpty {
            components.queryItems = [URLQueryItem(name: "contactId", value: contactId)]
        }
        guard let url = components.url else { throw HubError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw HubError.http((response as? HTTPURLResponse)?.statusCode ?? 0, "")
        }
        return try JSONDecoder().decode(MatterListPayload.self, from: data).matters
    }

    public func saveMatter(_ matter: Matter) async throws -> Matter {
        try await post("/api/matters", body: matter, as: Matter.self)
    }

    public func deleteMatter(id: String) async throws {
        _ = try await post("/api/matters/delete", body: IDRequest(id: id), as: EmptyResponse.self)
    }

    public func addEvent(_ event: WorkEvent) async throws {
        _ = try await post("/api/events", body: event, as: WorkEvent.self)
    }

    public func updateEvent(_ event: WorkEvent) async throws -> WorkEvent {
        try await post("/api/events/update", body: event, as: WorkEvent.self)
    }

    public func deleteEvent(id: String) async throws {
        _ = try await post("/api/events/delete", body: IDRequest(id: id), as: EmptyResponse.self)
    }

    public func downloadMedia(path: String) async throws -> Data {
        guard var components = URLComponents(url: baseURL.appendingPathComponent("api/media"), resolvingAgainstBaseURL: false) else {
            throw HubError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "path", value: path)]
        guard let url = components.url else { throw HubError.invalidURL }

        var request = URLRequest(url: url)
        request.timeoutInterval = 120
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw HubError.http((response as? HTTPURLResponse)?.statusCode ?? 0, "")
        }
        return data
    }

    public func workDirectory(path: String = "") async throws -> WorkDirectoryListing {
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent("api/workdir"),
            resolvingAgainstBaseURL: false
        ) else { throw HubError.invalidURL }
        if !path.isEmpty {
            components.queryItems = [URLQueryItem(name: "path", value: path)]
        }
        guard let url = components.url else { throw HubError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let detail = String(data: data, encoding: .utf8) ?? ""
            throw HubError.http(code, detail.isEmpty ? "读取工作目录失败" : String(detail.prefix(200)))
        }
        guard let listing = try? JSONDecoder().decode(WorkDirectoryListing.self, from: data) else {
            throw HubError.decoding
        }
        return listing
    }

    public func downloadWorkFile(path: String) async throws -> Data {
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent("api/workdir/download"),
            resolvingAgainstBaseURL: false
        ) else { throw HubError.invalidURL }
        components.queryItems = [URLQueryItem(name: "path", value: path)]
        guard let url = components.url else { throw HubError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 300
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            let detail = String(data: data, encoding: .utf8) ?? ""
            throw HubError.http(code, detail.isEmpty ? "文件下载失败" : String(detail.prefix(200)))
        }
        return data
    }

    public func profileAvatar() async throws -> Data {
        let url = baseURL.appendingPathComponent("api/profile/avatar")
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw HubError.http((response as? HTTPURLResponse)?.statusCode ?? 0, "")
        }
        return data
    }

    public func updateProfileAvatar(data: Data) async throws {
        _ = try await post(
            "/api/profile/avatar",
            body: AvatarUploadRequest(imageBase64: data.base64EncodedString()),
            as: EmptyResponse.self
        )
    }

    public func updateAssistant(_ assistant: Assistant) async throws -> Assistant {
        try await post("/api/assistants/update", body: assistant, as: Assistant.self)
    }

    public func saveSettings(_ settings: AppSettings, syncModel: Bool = false) async throws -> AppSettings {
        try await post(
            "/api/settings",
            body: SettingsUpdateRequest(settings: settings, syncModel: syncModel),
            as: AppSettings.self
        )
    }

    public func searchLegal(query: String) async throws -> [LegalSearchResult] {
        let payload = try await post(
            "/api/legal/search",
            body: LegalSearchRequest(query: query),
            as: LegalSearchPayload.self
        )
        return payload.results
    }

    public func searchCases(query: String, limit: Int = 5) async throws -> CaseSearchResponse {
        try await searchCases(request: CaseSearchRequest(query: query, limit: limit))
    }

    public func searchCases(request: CaseSearchRequest) async throws -> CaseSearchResponse {
        try await post("/api/cases/search", body: request, as: CaseSearchResponse.self)
    }

    public func openCaseSearchLogin() async throws {
        _ = try await post("/api/cases/open", body: EmptyRequest(), as: EmptyResponse.self)
    }

    public func uploadScan(fileName: String, pdfData: Data) async throws -> ScanUploadResponse {
        try await post(
            "/api/scans/upload",
            body: ScanUploadRequest(fileName: fileName, pdfBase64: pdfData.base64EncodedString()),
            as: ScanUploadResponse.self
        )
    }

    public func generateTopics() async throws -> HotTopicsResponse {
        try await post("/api/topics/generate", body: EmptyRequest(), as: HotTopicsResponse.self)
    }

    public func caseArticle(url: String) async throws -> CaseArticleResponse {
        try await post("/api/cases/article", body: CaseArticleRequest(url: url), as: CaseArticleResponse.self)
    }

    public func deliverables() async throws -> [DeliverableItem] {
        let payload = try await get("/api/deliverables", as: DeliverablesPayload.self)
        return payload.items
    }

    public func deleteDeliverable(id: String) async throws {
        _ = try await post("/api/deliverables/delete", body: IDRequest(id: id), as: EmptyResponse.self)
    }

    public func makePoster(title: String, subtitle: String) async throws -> DeliverableResponse {
        try await post("/api/deliverables/poster", body: PosterRequest(title: title, subtitle: subtitle), as: DeliverableResponse.self)
    }

    public func makePPT(title: String, name: String, firm: String, areas: String, phone: String, email: String) async throws -> DeliverableResponse {
        try await post("/api/deliverables/ppt", body: PPTRequest(title: title, name: name, firm: firm, areas: areas, phone: phone, email: email), as: DeliverableResponse.self)
    }

    public func makeH5(title: String, subtitle: String, name: String, firm: String, areas: String, phone: String, email: String) async throws -> DeliverableResponse {
        try await post("/api/deliverables/h5", body: H5Request(title: title, subtitle: subtitle, name: name, firm: firm, areas: areas, phone: phone, email: email), as: DeliverableResponse.self)
    }

    public func stopH5() async throws {
        _ = try await post("/api/deliverables/h5/stop", body: EmptyRequest(), as: DeliverableResponse.self)
    }

    private struct EmptyRequest: Encodable {}

    public func socialMetrics() async throws -> SocialMetricsPayload {
        try await get("/api/metrics", as: SocialMetricsPayload.self)
    }

    public func activities(contactId: String) async throws -> [ClientActivity] {
        guard var components = URLComponents(
            url: baseURL.appendingPathComponent("api/activities"),
            resolvingAgainstBaseURL: false
        ) else {
            throw HubError.invalidURL
        }
        components.queryItems = [URLQueryItem(name: "contactId", value: contactId)]
        guard let url = components.url else { throw HubError.invalidURL }
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw HubError.http((response as? HTTPURLResponse)?.statusCode ?? 0, "")
        }
        return try JSONDecoder().decode(ClientActivitiesPayload.self, from: data).activities
    }

    public func contractTemplates() async throws -> [HubContractTemplate] {
        let payload = try await get("/api/contracts", as: ContractTemplatesPayload.self)
        return payload.templates
    }

    public func contractPDF(
        title: String,
        body: String,
        reference: String,
        contactId: String? = nil
    ) async throws -> Data {
        let request = ContractPDFRequest(title: title, body: body, reference: reference, contactId: contactId)
        return try await postRaw("/api/contracts/pdf", body: request)
    }

    public func sendContract(
        recipient: String,
        recipientName: String,
        title: String,
        body: String,
        reference: String,
        subject: String,
        message: String,
        contactId: String? = nil
    ) async throws -> (ok: Bool, message: String) {
        let request = ContractSendRequest(
            recipient: recipient,
            recipientName: recipientName,
            title: title,
            body: body,
            reference: reference,
            subject: subject,
            message: message,
            contactId: contactId
        )
        let response = try await post(
            "/api/contracts/send",
            body: request,
            as: ContractSendResult.self
        )
        return (response.ok, response.message)
    }

    private struct ContractSendResult: Codable {
        let ok: Bool
        let message: String
    }

    private func postRaw<T: Encodable>(_ path: String, body: T) async throws -> Data {
        guard let url = URL(string: baseURL.absoluteString + path) else {
            throw HubError.invalidURL
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONEncoder().encode(body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw HubError.http((response as? HTTPURLResponse)?.statusCode ?? 0,
                                String(data: data, encoding: .utf8) ?? "")
        }
        return data
    }

    public func runRecipe(id: String, inputs: [String: String]) async throws -> RecipeRunResponse {
        try await post("/api/recipes/\(id)/run", body: RecipeRunRequest(inputs: inputs), as: RecipeRunResponse.self)
    }

    public func health() async throws -> Bool {
        struct Health: Decodable { let ok: Bool }
        let health = try await get("/api/health", as: Health.self)
        return health.ok
    }

    // MARK: - Transport

    private func get<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        try await request(path: path, method: "GET", body: nil, as: type)
    }

    private func post<B: Encodable, T: Decodable>(_ path: String, body: B, as type: T.Type) async throws -> T {
        let data = try JSONEncoder().encode(body)
        return try await request(path: path, method: "POST", body: data, as: type)
    }

    private func request<T: Decodable>(path: String, method: String, body: Data?, as type: T.Type) async throws -> T {
        guard let url = URL(string: path, relativeTo: baseURL) else { throw HubError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw HubError.decoding }
        guard (200..<300).contains(http.statusCode) else {
            let message = String(data: data, encoding: .utf8) ?? ""
            throw HubError.http(http.statusCode, message)
        }
        guard let decoded = try? JSONDecoder().decode(T.self, from: data) else {
            throw HubError.decoding
        }
        return decoded
    }
}

public struct EmptyResponse: Codable, Sendable {
    public init() {}
}
