import AppKit
import Foundation

/// Remote ComfyUI text-to-image client.
///
/// The endpoint is configurable in Settings (媒体模型 → 远程文生图). The client
/// asks the server which GGUF models actually exist, builds a Z-Image/ERNIE
/// style workflow and returns a local file URL.
enum ComfyImageStore {
    static let endpointKey = "openlawyer.comfy.endpoint"
    static let modelKey = "openlawyer.comfy.unet"
    static let stepsKey = "openlawyer.comfy.steps"
    static let defaultEndpoint = "http://100.118.184.70:8189"

    static var endpoint: String {
        let saved = UserDefaults.standard.string(forKey: endpointKey) ?? ""
        let trimmed = saved.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? defaultEndpoint : trimmed
    }

    static func save(endpoint value: String) {
        UserDefaults.standard.set(value.trimmingCharacters(in: .whitespacesAndNewlines),
                                  forKey: endpointKey)
    }

    static var preferredModel: String {
        UserDefaults.standard.string(forKey: modelKey) ?? ""
    }

    static var steps: Int {
        let value = UserDefaults.standard.integer(forKey: stepsKey)
        return value > 0 ? value : 8
    }
}

struct ComfyProbeResult: Equatable {
    var ok: Bool
    var endpoint: String
    var message: String
    var unets: [String]
    var clips: [String]
    var vaes: [String]
    var version: String
}

enum ComfyImageClient {
    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        // Tailscale 地址必须直连；系统开启 SOCKS 代理时 URLSession 默认会把
        // 100.x 流量送进代理，表现为 “The network connection was lost.”。
        config.connectionProxyDictionary = [:]
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 900
        config.waitsForConnectivity = false
        return URLSession(configuration: config)
    }()

    // MARK: - HTTP

    private static func getJSON(_ url: URL, timeout: TimeInterval = 30) throws -> Any {
        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.cachePolicy = .reloadIgnoringLocalCacheData

        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<Any, Error> = .failure(URLError(.unknown))
        session.dataTask(with: request) { data, _, error in
            defer { semaphore.signal() }
            if let error {
                result = .failure(error)
                return
            }
            guard let data else {
                result = .failure(URLError(.badServerResponse))
                return
            }
            do {
                result = .success(try JSONSerialization.jsonObject(with: data))
            } catch {
                result = .failure(error)
            }
        }.resume()
        semaphore.wait()
        return try result.get()
    }

    private static func postJSON(_ url: URL, body: [String: Any], timeout: TimeInterval = 60) throws -> Any {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.timeoutInterval = timeout

        let semaphore = DispatchSemaphore(value: 0)
        var result: Result<Any, Error> = .failure(URLError(.unknown))
        var statusCode = 0
        var rawBody = Data()

        session.dataTask(with: request) { data, response, error in
            defer { semaphore.signal() }
            if let error {
                result = .failure(error)
                return
            }
            statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0
            rawBody = data ?? Data()
            guard (200..<300).contains(statusCode) else {
                let text = String(data: rawBody, encoding: .utf8) ?? ""
                result = .failure(ComfyError.http(statusCode, text))
                return
            }
            guard let data,
                  let object = try? JSONSerialization.jsonObject(with: data) else {
                result = .failure(URLError(.cannotParseResponse))
                return
            }
            result = .success(object)
        }.resume()
        semaphore.wait()
        return try result.get()
    }

    private static func download(_ url: URL, to destination: URL) throws {
        let semaphore = DispatchSemaphore(value: 0)
        var failure: Error?

        session.downloadTask(with: url) { location, _, error in
            defer { semaphore.signal() }
            if let error {
                failure = error
                return
            }
            guard let location else {
                failure = URLError(.badServerResponse)
                return
            }
            do {
                let manager = FileManager.default
                try manager.createDirectory(at: destination.deletingLastPathComponent(),
                                            withIntermediateDirectories: true)
                if manager.fileExists(atPath: destination.path) {
                    try manager.removeItem(at: destination)
                }
                try manager.moveItem(at: location, to: destination)
            } catch {
                failure = error
            }
        }.resume()
        semaphore.wait()
        if let failure { throw failure }
    }

    // MARK: - Probe

    static func probe(endpoint: String? = nil) -> ComfyProbeResult {
        let base = (endpoint ?? ComfyImageStore.endpoint).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let root = URL(string: base) else {
            return ComfyProbeResult(ok: false, endpoint: base, message: "地址格式不正确",
                                    unets: [], clips: [], vaes: [], version: "")
        }

        var version = ""
        do {
            if let stats = try getJSON(root.appendingPathComponent("system_stats"), timeout: 12) as? [String: Any],
               let system = stats["system"] as? [String: Any],
               let v = system["comfyui_version"] as? String {
                version = v
            }
        } catch {
            return ComfyProbeResult(ok: false, endpoint: base,
                                    message: "连接失败：\(shortError(error))",
                                    unets: [], clips: [], vaes: [], version: "")
        }

        var unets: [String] = []
        var clips: [String] = []
        var vaes: [String] = []

        if let info = try? getJSON(root.appendingPathComponent("object_info"), timeout: 120) as? [String: Any] {
            unets = options(info, node: "UnetLoaderGGUF", field: "unet_name")
            clips = options(info, node: "CLIPLoader", field: "clip_name")
            if clips.isEmpty { clips = options(info, node: "CLIPLoaderGGUF", field: "clip_name") }
            vaes = options(info, node: "VAELoader", field: "vae_name")
        }

        // Only trust the live file index when it actually lists something; some
        // deployments answer it from another process and return empty arrays.
        if let disk = try? getJSON(root.appendingPathComponent("api/experiment/models/unet_gguf"), timeout: 30) as? [[String: Any]] {
            let names = disk.compactMap { $0["name"] as? String }
            if !names.isEmpty { unets = names }
        }

        if unets.isEmpty {
            return ComfyProbeResult(
                ok: false,
                endpoint: base,
                message: "服务在线（ComfyUI \(version)），但服务端 unet 目录里没有扩散模型。把 ERNIE / Z-Image 的 GGUF 放进去后即可生图。",
                unets: unets, clips: clips, vaes: vaes, version: version
            )
        }

        let family = (unets.first ?? "").lowercased().contains("ernie")
            || clips.contains { $0.lowercased().contains("ministral") }
            ? "ERNIE-Image" : "Z-Image"
        return ComfyProbeResult(ok: !clips.isEmpty && !vaes.isEmpty,
                                endpoint: base,
                                message: "服务在线（ComfyUI \(version)），\(family)：\(unets.first ?? "")",
                                unets: unets, clips: clips, vaes: vaes, version: version)
    }

    private static func options(_ info: [String: Any], node: String, field: String) -> [String] {
        guard let spec = info[node] as? [String: Any],
              let input = spec["input"] as? [String: Any],
              let required = input["required"] as? [String: Any],
              let entry = required[field] as? [Any],
              let values = entry.first as? [String] else { return [] }
        return values
    }

    // MARK: - Generate

    /// Last failure reason, surfaced in Settings and chat so the lawyer knows
    /// whether the GPU box is missing a model or simply unreachable.
    private(set) static var lastError = ""

    static func generate(prompt: String,
                         negative: String = "",
                         width: Int = 1024,
                         height: Int = 1024,
                         steps: Int? = nil,
                         timeout: TimeInterval = 600) -> URL? {
        let base = ComfyImageStore.endpoint
        guard let root = URL(string: base), !prompt.isEmpty else { return nil }

        let info = probe()
        guard info.ok, let unet = info.unets.first else {
            lastError = info.message
            return nil
        }
        let ernieFamily = unet.lowercased().contains("ernie")
            || info.clips.contains { $0.lowercased().contains("ministral") }
        let clip = ernieFamily
            ? (info.clips.first { $0.lowercased().contains("ministral") } ?? info.clips.first ?? "")
            : (info.clips.first ?? "qwen_3_4b_fp8_mixed.safetensors")
        let vae = ernieFamily
            ? (info.vaes.first { $0.lowercased().contains("flux") } ?? info.vaes.first ?? "")
            : (info.vaes.first ?? "ae.safetensors")
        let resolvedSteps = steps ?? (ernieFamily ? 4 : ComfyImageStore.steps)

        let workflow: [String: Any] = ernieFamily ? ([
            "1": ["class_type": "UnetLoaderGGUF", "inputs": ["unet_name": unet]],
            "2": ["class_type": "CLIPLoader",
                  "inputs": ["clip_name": clip, "type": "flux2", "device": "default"]],
            "3": ["class_type": "VAELoader", "inputs": ["vae_name": vae]],
            "4": ["class_type": "CLIPTextEncode",
                  "inputs": ["clip": ["2", 0], "text": prompt]],
            "5": ["class_type": "EmptyFlux2LatentImage",
                  "inputs": ["width": width, "height": height, "batch_size": 1]],
            "6": ["class_type": "KSampler",
                  "inputs": [
                    "model": ["1", 0], "positive": ["4", 0], "negative": ["4", 0],
                    "latent_image": ["5", 0], "seed": Int.random(in: 1...2_000_000_000),
                    "steps": resolvedSteps, "cfg": 1.0,
                    "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0
                  ]],
            "7": ["class_type": "VAEDecode",
                  "inputs": ["samples": ["6", 0], "vae": ["3", 0]]],
            "8": ["class_type": "SaveImage",
                   "inputs": ["images": ["7", 0], "filename_prefix": "openlawyer"]]
        ] as [String: Any]) : ([
            "1": ["class_type": "UnetLoaderGGUF", "inputs": ["unet_name": unet]],
            "2": ["class_type": "CLIPLoader",
                  "inputs": ["clip_name": clip, "type": "lumina2", "device": "default"]],
            "3": ["class_type": "VAELoader", "inputs": ["vae_name": vae]],
            "4": ["class_type": "ModelSamplingAuraFlow",
                  "inputs": ["model": ["1", 0], "shift": 3.0]],
            "5": ["class_type": "CLIPTextEncode",
                  "inputs": ["clip": ["2", 0], "text": prompt]],
            "6": ["class_type": "ConditioningZeroOut",
                  "inputs": ["conditioning": ["5", 0]]],
            "7": ["class_type": "EmptySD3LatentImage",
                  "inputs": ["width": width, "height": height, "batch_size": 1]],
            "8": ["class_type": "KSampler",
                  "inputs": [
                    "model": ["4", 0], "positive": ["5", 0], "negative": ["6", 0],
                    "latent_image": ["7", 0], "seed": Int.random(in: 1...2_000_000_000),
                    "steps": resolvedSteps, "cfg": 1.0,
                    "sampler_name": "euler", "scheduler": "simple", "denoise": 1.0
                  ]],
            "9": ["class_type": "VAEDecode",
                  "inputs": ["samples": ["8", 0], "vae": ["3", 0]]],
            "10": ["class_type": "SaveImage",
                   "inputs": ["images": ["9", 0], "filename_prefix": "openlawyer"]]
        ] as [String: Any])

        do {
            let payload: [String: Any] = ["prompt": workflow, "client_id": "openlawyer"]
            var submitted: [String: Any]?
            do {
                submitted = try postJSON(root.appendingPathComponent("api/prompt"),
                                         body: payload, timeout: 60) as? [String: Any]
            } catch {
                if let comfy = error as? ComfyError, case let .http(code, _) = comfy, code == 404 || code == 405 {
                    submitted = try postJSON(root.appendingPathComponent("prompt"),
                                             body: payload, timeout: 60) as? [String: Any]
                } else {
                    throw error
                }
            }
            guard let promptID = submitted?["prompt_id"] as? String else {
                lastError = "服务端没有返回任务编号"
                return nil
            }
            return try awaitResult(root: root, promptID: promptID, timeout: timeout)
        } catch {
            lastError = shortError(error)
            return nil
        }
    }

    private static func awaitResult(root: URL, promptID: String, timeout: TimeInterval) throws -> URL? {

        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            guard let history = try? getJSON(root.appendingPathComponent("history/\(promptID)"),
                                             timeout: 30) as? [String: Any],
                  let entry = history[promptID] as? [String: Any] else {
                Thread.sleep(forTimeInterval: 1.2)
                continue
            }

            if let status = entry["status"] as? [String: Any],
               status["status_str"] as? String == "error" {
                return nil
            }

            if let outputs = entry["outputs"] as? [String: Any] {
                for node in outputs.values {
                    guard let node = node as? [String: Any],
                          let images = node["images"] as? [[String: Any]],
                          let image = images.first,
                          let filename = image["filename"] as? String else { continue }

                    var components = URLComponents(url: root.appendingPathComponent("view"),
                                                   resolvingAgainstBaseURL: false)
                    components?.queryItems = [
                        URLQueryItem(name: "filename", value: filename),
                        URLQueryItem(name: "subfolder", value: image["subfolder"] as? String ?? ""),
                        URLQueryItem(name: "type", value: image["type"] as? String ?? "output")
                    ]
                    guard let viewURL = components?.url else { return nil }

                    let folder = MediaOutput.directory
                    let out = folder.appendingPathComponent("comfy-\(Int(Date().timeIntervalSince1970)).png")
                    do {
                        try download(viewURL, to: out)
                        lastError = ""
                        return out
                    } catch {
                        lastError = shortError(error)
                        return nil
                    }
                }
            }
            Thread.sleep(forTimeInterval: 1.2)
        }
        lastError = "等待出图超时"
        return nil
    }

    private static func shortError(_ error: Error) -> String {
        if let comfy = error as? ComfyError {
            return comfy.description
        }
        let ns = error as NSError
        return ns.localizedDescription
    }
}

enum ComfyError: Error, CustomStringConvertible {
    case http(Int, String)

    var description: String {
        switch self {
        case let .http(code, body):
            let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
            return "HTTP \(code) \(trimmed.prefix(120))"
        }
    }
}

enum MediaOutput {
    static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("OpenLawyer/media", isDirectory: true)
    }
}
