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
        threadId: String? = nil
    ) async throws -> ChatResponse {
        try await post(
            "/api/messages",
            body: ChatRequest(
                text: text,
                messageId: messageId,
                imageBase64: imageBase64,
                mimeType: mimeType,
                assistantId: assistantId,
                threadId: threadId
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

    public func addEvent(_ event: WorkEvent) async throws {
        _ = try await post("/api/events", body: event, as: WorkEvent.self)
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
