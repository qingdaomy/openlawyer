#if os(macOS)
import Foundation

public struct MCPTool: Codable, Sendable, Identifiable {
    public let name: String
    public let description: String
    public var id: String { name }

    public init(name: String, description: String) {
        self.name = name
        self.description = description
    }
}

public enum MCPError: Error, LocalizedError {
    case notStarted
    case invalidResponse
    case server(String)

    public var errorDescription: String? {
        switch self {
        case .notStarted: return "MCP 服务未启动"
        case .invalidResponse: return "MCP 响应格式错误"
        case .server(let message): return message
        }
    }
}

/// 极简 MCP stdio 客户端：newline-delimited JSON-RPC。
public final class MCPClient {
    private let scriptPath: String
    private let process = Process()
    private let input = Pipe()
    private let output = Pipe()
    private let errorOutput = Pipe()
    private let lock = NSLock()
    private var buffer = Data()
    private var nextID = 1
    private var started = false

    public init(scriptPath: String) {
        self.scriptPath = scriptPath
    }

    public func start() throws -> [MCPTool] {
        guard !started else { return [] }
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["node", scriptPath]
        process.standardInput = input
        process.standardOutput = output
        process.standardError = errorOutput
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin")
        process.environment = environment
        try process.run()
        started = true
        _ = try request(
            method: "initialize",
            params: [
                "protocolVersion": "2024-11-05",
                "capabilities": [:],
                "clientInfo": ["name": "openlawyer-macos", "version": "0.2.1"]
            ]
        )
        sendNotification(method: "notifications/initialized", params: [:])
        return try listTools()
    }

    public func listTools() throws -> [MCPTool] {
        let result = try request(method: "tools/list", params: [:])
        guard let rawTools = result["tools"] as? [[String: Any]] else {
            throw MCPError.invalidResponse
        }
        return rawTools.compactMap { item in
            guard let name = item["name"] as? String else { return nil }
            return MCPTool(name: name, description: item["description"] as? String ?? "")
        }
    }

    public func callTool(_ name: String, arguments: [String: Any]) throws -> String {
        let result = try request(
            method: "tools/call",
            params: ["name": name, "arguments": arguments]
        )
        guard let content = result["content"] as? [[String: Any]] else {
            throw MCPError.invalidResponse
        }
        return content.compactMap { $0["text"] as? String }.joined(separator: "\n")
    }

    public func stop() {
        if process.isRunning { process.terminate() }
        started = false
    }

    private func sendNotification(method: String, params: [String: Any]) {
        let payload: [String: Any] = ["jsonrpc": "2.0", "method": method, "params": params]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              var line = String(data: data, encoding: .utf8) else { return }
        line += "\n"
        input.fileHandleForWriting.write(Data(line.utf8))
    }

    private func request(method: String, params: [String: Any]) throws -> [String: Any] {
        guard started else { throw MCPError.notStarted }
        lock.lock()
        defer { lock.unlock() }

        let id = nextID
        nextID += 1
        let payload: [String: Any] = [
            "jsonrpc": "2.0",
            "id": id,
            "method": method,
            "params": params
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              var line = String(data: data, encoding: .utf8) else {
            throw MCPError.invalidResponse
        }
        line += "\n"
        input.fileHandleForWriting.write(Data(line.utf8))

        while let responseLine = readLine() {
            guard let responseData = responseLine.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: responseData) as? [String: Any] else {
                continue
            }
            guard let responseID = object["id"] as? Int, responseID == id else { continue }
            if let error = object["error"] as? [String: Any] {
                throw MCPError.server(error["message"] as? String ?? "MCP 调用失败")
            }
            return object["result"] as? [String: Any] ?? [:]
        }
        throw MCPError.invalidResponse
    }

    private func readLine() -> String? {
        while true {
            if let newline = buffer.firstIndex(of: 10) {
                let lineData = buffer[..<newline]
                buffer.removeSubrange(...newline)
                return String(data: Data(lineData), encoding: .utf8)
            }
            let chunk = output.fileHandleForReading.availableData
            if chunk.isEmpty { return nil }
            buffer.append(chunk)
        }
    }
}

#endif
