import Foundation

public enum LLMError: Error, LocalizedError {
    case notConfigured
    case missingBaseURL
    case missingModel
    case missingAPIKey
    case invalidURL
    case http(Int, String)
    case empty
    case decoding

    public var errorDescription: String? {
        switch self {
        case .notConfigured: return "尚未配置模型"
        case .missingBaseURL: return "尚未填写模型接口地址"
        case .missingModel: return "尚未填写模型名称"
        case .missingAPIKey: return "尚未填写模型 API Key"
        case .invalidURL: return "模型地址格式不正确"
        case .http(let code, let body): return "模型返回 \(code)：\(body.prefix(160))"
        case .empty: return "模型返回为空"
        case .decoding: return "模型响应解析失败"
        }
    }
}

public final class LLMClient {
    public init() {}

    public func complete(
        settings: AppSettings,
        system: String,
        user: String,
        imageBase64: String? = nil,
        mimeType: String = "image/jpeg",
        temperature: Double = 0.3
    ) async throws -> String {
        var base = settings.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { throw LLMError.missingBaseURL }
        let model = settings.model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty else { throw LLMError.missingModel }
        let apiKey = settings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else { throw LLMError.missingAPIKey }
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + "/chat/completions") else { throw LLMError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 90
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("openlawyer-team", forHTTPHeaderField: "x-opencode-session")

        let userContent: Any
        if let imageBase64, !imageBase64.isEmpty {
            userContent = [
                ["type": "text", "text": user],
                ["type": "image_url", "image_url": ["url": "data:\(mimeType);base64,\(imageBase64)"]]
            ]
        } else {
            userContent = user
        }

        let payload: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": userContent]
            ],
            "temperature": temperature,
            "stream": false
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw LLMError.decoding }
        guard (200..<300).contains(http.statusCode) else {
            throw LLMError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }

        struct Response: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable { let content: String }
                let message: Message
            }
            let choices: [Choice]
        }

        guard let decoded = try? JSONDecoder().decode(Response.self, from: data) else {
            throw LLMError.decoding
        }
        guard let content = decoded.choices.first?.message.content,
              !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw LLMError.empty
        }
        return content
    }
}
