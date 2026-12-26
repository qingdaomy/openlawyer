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
        case .http(let code, let body):
            switch code {
            case 401:
                if body.lowercased().contains("api_key_expired") || body.lowercased().contains("expired") {
                    return "模型 API Key 已过期（401），请到模型服务商控制台重新生成 API Key，并在 设置 → 模型 中替换"
                }
                return "模型 API Key 与接口地址不匹配或已失效（401），请核对接口地址和 API Key"
            case 403:
                return "模型拒绝访问（403），请检查 API Key 权限或模型开通状态"
            case 404:
                return "模型接口或模型名称不存在（404），请检查接口地址与模型名称"
            case 429:
                return "模型请求过于频繁或额度不足（429），请稍后重试"
            default:
                return "模型返回 \(code)：\(body.prefix(160))"
            }
        case .empty: return "模型返回为空（可能是服务商把答复放在了 reasoning 字段，或模型未输出正文，请重试）"
        case .decoding: return "模型响应解析失败"
        }
    }
}

public struct LLMCompletion: Sendable {
    public let text: String
    public let finishReason: String?

    public init(text: String, finishReason: String?) {
        self.text = text
        self.finishReason = finishReason
    }

    public var isTruncated: Bool {
        let reason = (finishReason ?? "").lowercased()
        return reason == "length" || reason == "max_tokens" || reason == "max_output_tokens"
    }
}

public final class LLMClient {
    /// 默认直连，避免系统里残留/未启动的本地代理（127.0.0.1:7890 等）导致 URLSession 报
    /// “Could not connect to the server.”；直连失败时再回退系统代理会话。
    private static let directSession: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 240
        config.timeoutIntervalForResource = 600
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    private static func makeSession(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = max(5, timeout)
        config.timeoutIntervalForResource = max(10, timeout * 1.5)
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }

    public init() {}

    public func complete(
        settings: AppSettings,
        system: String,
        user: String,
        imageBase64: String? = nil,
        mimeType: String = "image/jpeg",
        temperature: Double = 0.3,
        maxTokens: Int? = nil,
        allowReasoningFallback: Bool = true,
        disableThinking: Bool = false
    ) async throws -> String {
        let completion = try await completeOnce(
            settings: settings,
            messages: [
                ["role": "system", "content": system],
                ["role": "user", "content": userContent(user: user, imageBase64: imageBase64, mimeType: mimeType)]
            ],
            temperature: temperature,
            maxTokens: maxTokens,
            allowReasoningFallback: allowReasoningFallback,
            disableThinking: disableThinking
        )
        return completion.text
    }

    /// 长文本生成：显式使用足够的 max_tokens，并在模型因长度截断（finish_reason=length）时自动续写并拼接，
    /// 避免阅卷分析汇总、代理词、追问更新等内容被截断丢失。
    public func completeLong(
        settings: AppSettings,
        system: String,
        user: String,
        imageBase64: String? = nil,
        mimeType: String = "image/jpeg",
        temperature: Double = 0.3,
        maxTokens: Int = 8192,
        maxRounds: Int = 8,
        allowReasoningFallback: Bool = true,
        requestTimeout: TimeInterval = 240,
        disableThinking: Bool = false
    ) async throws -> String {
        try await completeLongStatus(
            settings: settings,
            system: system,
            user: user,
            imageBase64: imageBase64,
            mimeType: mimeType,
            temperature: temperature,
            maxTokens: maxTokens,
            maxRounds: maxRounds,
            allowReasoningFallback: allowReasoningFallback,
            requestTimeout: requestTimeout,
            disableThinking: disableThinking
        ).text
    }

    /// 与 completeLong 相同的自动续写，但额外返回最终是否仍因长度上限被截断（truncated=true 表示达到续写轮数仍未写完）。
    public func completeLongStatus(
        settings: AppSettings,
        system: String,
        user: String,
        imageBase64: String? = nil,
        mimeType: String = "image/jpeg",
        temperature: Double = 0.3,
        maxTokens: Int = 8192,
        maxRounds: Int = 8,
        allowReasoningFallback: Bool = true,
        requestTimeout: TimeInterval = 240,
        disableThinking: Bool = false
    ) async throws -> (text: String, truncated: Bool) {
        var messages: [[String: Any]] = [
            ["role": "system", "content": system],
            ["role": "user", "content": userContent(user: user, imageBase64: imageBase64, mimeType: mimeType)]
        ]
        var accumulated = ""
        let rounds = max(1, maxRounds)
        var stillTruncated = false
        for round in 0..<rounds {
            let completion = try await completeOnce(
                settings: settings,
                messages: messages,
                temperature: temperature,
                maxTokens: maxTokens,
                allowReasoningFallback: allowReasoningFallback,
                requestTimeout: requestTimeout,
                disableThinking: disableThinking
            )
            var piece = completion.text
            if round > 0, !accumulated.isEmpty {
                // 保守去重：某些网关续写会重复上一次末尾的一小段，去掉与已输出尾部重叠的部分。
                piece = Self.dropRepeatedOverlap(previous: accumulated, continuation: piece)
            }
            accumulated += piece
            stillTruncated = completion.isTruncated
            guard completion.isTruncated else { break }
            guard round + 1 < rounds else { break }
            guard !piece.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { break }
            messages.append(["role": "assistant", "content": piece])
            messages.append([
                "role": "user",
                "content": "请紧接上文继续输出，从上次中断处直接续写，不要重复已经输出的内容，不要重新开头，不要输出任何解释、标题或省略说明。必须保持原有格式和序号连续，直到完整结束。"
            ])
        }
        return (accumulated, stillTruncated)
    }

    private func userContent(user: String, imageBase64: String?, mimeType: String) -> Any {
        if let imageBase64, !imageBase64.isEmpty {
            return [
                ["type": "text", "text": user],
                ["type": "image_url", "image_url": ["url": "data:\(mimeType);base64,\(imageBase64)"]]
            ]
        }
        return user
    }

    private func completeOnce(
        settings: AppSettings,
        messages: [[String: Any]],
        temperature: Double,
        maxTokens: Int?,
        allowReasoningFallback: Bool,
        requestTimeout: TimeInterval = 240,
        disableThinking: Bool = false
    ) async throws -> LLMCompletion {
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
        request.timeoutInterval = requestTimeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("openlawyer-team", forHTTPHeaderField: "x-opencode-session")

        var payload: [String: Any] = [
            "model": model,
            "messages": messages,
            "temperature": temperature,
            "stream": false
        ]
        if let maxTokens { payload["max_tokens"] = maxTokens }
        if disableThinking { payload["thinking"] = ["type": "disabled"] }
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        var lastNetworkError: Error?
        let sessions: [URLSession] = [Self.makeSession(timeout: requestTimeout), .shared]
        for (sessionIndex, session) in sessions.enumerated() {
            var lastEmptyError: Error?
            var emptyAttempts = 0
            var transientAttempts = 0
            requestLoop: while true {
                let (data, response): (Data, URLResponse)
                do {
                    (data, response) = try await session.data(for: request)
                } catch let error as URLError {
                    // 直连遇到“连不上/代理异常”再回退系统代理会话；超时/取消立即返回，避免把 75 秒拖成 150 秒。
                    if sessionIndex == 0, error.code != .timedOut, error.code != .cancelled {
                        lastNetworkError = error
                        break requestLoop
                    }
                    throw error
                }
                guard let http = response as? HTTPURLResponse else { throw LLMError.decoding }
                guard (200..<300).contains(http.statusCode) else {
                    let body = String(data: data, encoding: .utf8) ?? ""
                    // 并发较高时服务商偶发 429/5xx：短退避重试，避免任务直接失败走兜底。
                    if http.statusCode == 429 || (500...599).contains(http.statusCode), transientAttempts < 2 {
                        transientAttempts += 1
                        let delay = UInt64(900_000_000 * transientAttempts)
                        try? await Task.sleep(nanoseconds: delay)
                        continue requestLoop
                    }
                    throw LLMError.http(http.statusCode, body)
                }

                if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                   let error = object["error"] {
                    if let dict = error as? [String: Any],
                       let message = dict["message"] as? String, !message.isEmpty {
                        throw LLMError.http(http.statusCode, message)
                    }
                    throw LLMError.http(http.statusCode, String(describing: error))
                }

                do {
                    return try Self.extractCompletion(from: data, allowReasoningFallback: allowReasoningFallback)
                } catch LLMError.empty {
                    lastEmptyError = LLMError.empty
                    if emptyAttempts == 0 {
                        emptyAttempts += 1
                        continue requestLoop
                    }
                    throw LLMError.empty
                }
            }
            if let lastEmptyError { throw lastEmptyError }
            if sessionIndex == 0, lastNetworkError != nil { continue }
            throw lastNetworkError ?? LLMError.empty
        }
        throw lastNetworkError ?? LLMError.empty
    }

    /// 兼容续写时模型重复上一段尾部的情况：去掉 continuation 与 previous 后缀重叠的部分。
    static func dropRepeatedOverlap(previous: String, continuation: String) -> String {
        let maxOverlap = min(300, previous.count, continuation.count)
        guard maxOverlap >= 3 else { return continuation }
        for length in stride(from: maxOverlap, through: 3, by: -1) {
            if previous.hasSuffix(String(continuation.prefix(length))) {
                return String(continuation.dropFirst(length))
            }
        }
        return continuation
    }

    /// 兼容不同 OpenAI 兼容网关的响应格式：
    /// - 标准 message.content 字符串
    /// - content 为内容块数组
    /// - DeepSeek V4.1 等思考模型偶发把完整答复放在 reasoning_content、content 为空
    static func extractReply(from data: Data, allowReasoningFallback: Bool = true) throws -> String {
        try extractCompletion(from: data, allowReasoningFallback: allowReasoningFallback).text
    }

    static func extractCompletion(from data: Data, allowReasoningFallback: Bool = true) throws -> LLMCompletion {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let firstChoice = choices.first else {
            throw LLMError.decoding
        }
        let finishReason = firstChoice["finish_reason"] as? String
        let message = firstChoice["message"] as? [String: Any] ?? [:]
        let content = textValue(from: message["content"])
        if !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return LLMCompletion(text: content, finishReason: finishReason)
        }
        // 兼容部分服务商把 reasoning 放在 reasoning_content / reasoning / thinking。
        // 结构化 JSON 任务（allowReasoningFallback=false）不能把思考过程当成最终答案返回，否则会把“Let me carefully build...”这类思考当成业务结果。
        if !allowReasoningFallback {
            throw LLMError.empty
        }
        let reasoning = textValue(from: message["reasoning_content"])
        if !reasoning.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return LLMCompletion(text: reasoning.trimmingCharacters(in: .whitespacesAndNewlines), finishReason: finishReason)
        }
        let reasoningAlt = textValue(from: message["reasoning"])
        if !reasoningAlt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return LLMCompletion(text: reasoningAlt.trimmingCharacters(in: .whitespacesAndNewlines), finishReason: finishReason)
        }
        let thinkingAlt = textValue(from: message["thinking"])
        if !thinkingAlt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return LLMCompletion(text: thinkingAlt.trimmingCharacters(in: .whitespacesAndNewlines), finishReason: finishReason)
        }
        let textChoice = textValue(from: firstChoice["text"])
        if !textChoice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return LLMCompletion(text: textChoice, finishReason: finishReason)
        }
        throw LLMError.empty
    }

    private static func textValue(from value: Any?) -> String {
        switch value {
        case let string as String:
            return string
        case let array as [Any]:
            return array.compactMap { item -> String? in
                if let string = item as? String { return string }
                if let dict = item as? [String: Any] {
                    if let text = dict["text"] as? String { return text }
                    if let content = dict["content"] as? String { return content }
                    return textValue(from: dict["text"])
                }
                return nil
            }.filter { !$0.isEmpty }.joined(separator: "\n")
        case let dict as [String: Any]:
            if let text = dict["text"] { return textValue(from: text) }
            if let content = dict["content"] { return textValue(from: content) }
            return ""
        default:
            return ""
        }
    }
}
