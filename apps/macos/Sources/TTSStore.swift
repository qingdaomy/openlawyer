import AppKit
import Foundation
import OpenLawyerCore

struct TTSVoiceOption: Identifiable, Hashable {
    let id: String
    let label: String
    let isNeural: Bool
}

enum TTSVoiceStore {
    static let defaultVoice = "edge:zh-CN-XiaoxiaoNeural"
    static let defaultRate = 130

    static let baseOptions: [TTSVoiceOption] = [
        TTSVoiceOption(id: "edge:zh-CN-XiaoxiaoNeural", label: "晓晓 · 自然女声（推荐）", isNeural: true),
        TTSVoiceOption(id: "edge:zh-CN-YunyangNeural", label: "云扬 · 专业男声", isNeural: true),
        TTSVoiceOption(id: "edge:zh-CN-YunxiNeural", label: "云希 · 阳光男声", isNeural: true),
        TTSVoiceOption(id: "edge:zh-CN-XiaoyiNeural", label: "晓伊 · 活泼女声", isNeural: true),
        TTSVoiceOption(id: "edge:zh-CN-YunjianNeural", label: "云健 · 有力男声", isNeural: true),
        TTSVoiceOption(id: "edge:zh-CN-YunxiaNeural", label: "云夏 · 少年音", isNeural: true),
        TTSVoiceOption(id: "Tingting (中文（中国大陆）)", label: "Tingting · 系统语音", isNeural: false),
        TTSVoiceOption(id: "Flo (中文（中国大陆）)", label: "Flo · 系统语音", isNeural: false),
        TTSVoiceOption(id: "Meijia (中文（台湾）)", label: "Meijia · 系统语音", isNeural: false)
    ]

    static var options: [TTSVoiceOption] {
        var result = baseOptions
        let custom = customVoiceID.trimmingCharacters(in: .whitespacesAndNewlines)
        if !custom.isEmpty, !result.contains(where: { $0.id == custom }) {
            result.insert(TTSVoiceOption(
                id: custom,
                label: "自定义 · \(customLabel)",
                isNeural: true
            ), at: 0)
        }
        return result
    }

    static var customVoiceID: String {
        UserDefaults.standard.string(forKey: "openlawyer.tts_custom_voice") ?? ""
    }

    static var customProvider: String {
        UserDefaults.standard.string(forKey: "openlawyer.tts_custom_provider") ?? "Edge TTS"
    }

    static var customBaseURL: String {
        UserDefaults.standard.string(forKey: "openlawyer.tts_custom_base_url") ?? ""
    }

    static var customAPIKey: String {
        Keychain.get("openlawyer.tts_custom_key") ?? ""
    }

    static var customLabel: String {
        let id = customVoiceID
        if id.hasPrefix("edge:") { return String(id.dropFirst(5)) }
        return id
    }

    static func saveCustom(id: String, provider: String, baseURL: String, apiKey: String) {
        var normalized = id.trimmingCharacters(in: .whitespacesAndNewlines)
        if provider == "Edge TTS", !normalized.isEmpty, !normalized.hasPrefix("edge:") {
            normalized = "edge:" + normalized
        }
        UserDefaults.standard.set(normalized, forKey: "openlawyer.tts_custom_voice")
        UserDefaults.standard.set(provider, forKey: "openlawyer.tts_custom_provider")
        UserDefaults.standard.set(baseURL, forKey: "openlawyer.tts_custom_base_url")
        if apiKey.isEmpty {
            Keychain.delete("openlawyer.tts_custom_key")
        } else {
            Keychain.set(apiKey, for: "openlawyer.tts_custom_key")
        }
    }

    static var voice: String {
        let saved = UserDefaults.standard.string(forKey: "openlawyer.tts_voice") ?? ""
        if !saved.isEmpty { return saved }
        return defaultVoice
    }

    static var rate: Int {
        let saved = UserDefaults.standard.integer(forKey: "openlawyer.tts_rate")
        return saved == 0 ? defaultRate : saved
    }

    static func save(voice: String, rate: Int) {
        UserDefaults.standard.set(voice, forKey: "openlawyer.tts_voice")
        UserDefaults.standard.set(rate, forKey: "openlawyer.tts_rate")
    }

    static func label(for id: String) -> String {
        options.first { $0.id == id }?.label ?? id
    }

    static func voices() -> [String] {
        options.map(\.id)
    }

    static var edgeTTSPath: String? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        var candidates = [
            home.appendingPathComponent("Library/Application Support/OpenLawyer/tts-venv/bin/edge-tts").path,
            home.appendingPathComponent(".local/bin/edge-tts").path,
            "/opt/homebrew/bin/edge-tts",
            "/usr/local/bin/edge-tts"
        ]
        if let env = ProcessInfo.processInfo.environment["PATH"] {
            candidates += env.split(separator: ":").map { "\($0)/edge-tts" }
        }
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0) }
    }

    static var hasEdgeTTS: Bool { edgeTTSPath != nil }

    static func preview(voice: String, rate: Int, completion: @escaping (String, Bool) -> Void) {
        if voice.hasPrefix("edge:") {
            if let edgePath = edgeTTSPath {
                Task.detached(priority: .userInitiated) {
                    let voiceID = String(voice.dropFirst(5))
                    let output = FileManager.default.temporaryDirectory
                        .appendingPathComponent("openlawyer-preview-\(UUID().uuidString).mp3")
                    let process = Process()
                    process.executableURL = URL(fileURLWithPath: edgePath)
                    process.arguments = [
                        "--voice", voiceID,
                        "--rate=\(edgeRate(rate))",
                        "--text", "这是配音试听，律师可以选择更自然的声音。",
                        "--write-media", output.path
                    ]
                    let pipe = Pipe()
                    process.standardOutput = pipe
                    process.standardError = pipe
                    do {
                        try process.run()
                        process.waitUntilExit()
                    } catch {
                        completion("神经网络语音启动失败，已回退系统语音试听。", false)
                        return
                    }
                    let size = (try? FileManager.default.attributesOfItem(atPath: output.path)[.size] as? NSNumber)?.intValue ?? 0
                    if process.terminationStatus == 0, size > 0 {
                        let ok = playAudioFile(output.path)
                        try? FileManager.default.removeItem(at: output)
                        if ok {
                            completion("已用神经网络音色「\(label(for: voice))」试听。", true)
                            return
                        }
                    }
                    try? FileManager.default.removeItem(at: output)
                    DispatchQueue.main.async {
                        playSystemVoiceFallback(rate: rate, prefix: "神经网络语音生成失败，已回退系统语音试听：") { message, ok in
                            completion(message, ok)
                        }
                    }
                }
            } else {
                playSystemVoiceFallback(rate: rate, prefix: "尚未安装神经网络语音，已回退系统语音试听：") { message, ok in
                    completion(message, ok)
                }
            }
        } else {
            playSystemVoice(voice, rate: rate, prefix: "已试听：") { message, ok in
                completion(message, ok)
            }
        }
    }

    private static func playSystemVoiceFallback(rate: Int, prefix: String, completion: @escaping (String, Bool) -> Void) {
        let chosen = resolveSystemVoice(nil) ?? "Tingting"
        playSystemVoice(chosen, rate: rate, prefix: prefix) { message, ok in
            completion(message, ok)
        }
    }

    private static func playSystemVoice(_ voice: String, rate: Int, prefix: String, completion: @escaping (String, Bool) -> Void) {
        let resolved = resolveSystemVoice(voice) ?? voice
        Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
            process.arguments = ["-v", resolved, "-r", "\(rate)", "这是配音试听，律师可以选择更自然的声音。"]
            process.standardOutput = Pipe()
            process.standardError = Pipe()
            var ok = false
            do {
                try process.run()
                process.waitUntilExit()
                ok = process.terminationStatus == 0
            } catch {
                ok = false
            }
            if !ok {
                // 某些 macOS 上 voice 名称带本地化后缀，直接再以无 -v 方式尝试一次。
                let fallback = Process()
                fallback.executableURL = URL(fileURLWithPath: "/usr/bin/say")
                fallback.arguments = ["-r", "\(rate)", "这是配音试听，律师可以选择更自然的声音。"]
                fallback.standardOutput = Pipe()
                fallback.standardError = Pipe()
                do {
                    try fallback.run()
                    fallback.waitUntilExit()
                    ok = fallback.terminationStatus == 0
                } catch {
                    ok = false
                }
            }
            DispatchQueue.main.async {
                if ok {
                    completion("\(prefix)\(resolved)", true)
                } else {
                    completion("系统语音试听失败，请在「系统设置 → 辅助功能 → 朗读内容」中下载中文语音。", false)
                }
            }
        }
    }

    private static func playAudioFile(_ path: String) -> Bool {
        let player = Process()
        player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
        player.arguments = [path]
        player.standardOutput = Pipe()
        player.standardError = Pipe()
        do {
            try player.run()
            player.waitUntilExit()
            return player.terminationStatus == 0
        } catch {
            return false
        }
    }

    /// 从 macOS 实际安装的语音里匹配最接近的选项，避免 voice 名称随系统语言变化导致 say 失败。
    private static func resolveSystemVoice(_ preferred: String?) -> String? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", "?"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
        } catch {
            return preferred
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let output = String(data: data, encoding: .utf8) ?? ""
        let lines = output.split(separator: "\n").map(String.init)
        struct VoiceLine { let name: String; let locale: String }
        let voices: [VoiceLine] = lines.compactMap { line in
            guard let range = line.range(of: #"\s+[a-z]{2}_[A-Z]{2}\b"#, options: .regularExpression) else { return nil }
            let name = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
            let locale = String(line[range]).trimmingCharacters(in: .whitespaces)
            return VoiceLine(name: name, locale: locale)
        }
        if let preferred, !preferred.isEmpty {
            let base = preferred.components(separatedBy: " (").first ?? preferred
            if voices.contains(where: { $0.name == preferred || $0.name == base }) {
                return preferred
            }
            if let match = voices.first(where: { $0.name.hasPrefix(base + " (") && $0.locale.hasPrefix("zh") }) {
                return match.name
            }
        }
        if let zhCN = voices.first(where: { $0.locale == "zh_CN" }) { return zhCN.name }
        if let zh = voices.first(where: { $0.locale.hasPrefix("zh") }) { return zh.name }
        return preferred
    }

    /// 一键安装 edge-tts 到本机应用支持目录，供神经网络音色试听与成片配音使用。
    static func installEdgeTTS(completion: @escaping (String, Bool) -> Void) {
        if hasEdgeTTS {
            completion("神经网络语音已安装。", true)
            return
        }
        Task.detached(priority: .userInitiated) {
            let pythonCandidates = [
                "/opt/homebrew/bin/python3",
                "/usr/local/bin/python3",
                "/usr/bin/python3"
            ]
            guard let python = pythonCandidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) else {
                DispatchQueue.main.async {
                    completion("未找到 python3，无法自动安装；可继续使用系统语音，或手动安装 edge-tts。", false)
                }
                return
            }
            let support = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/OpenLawyer", isDirectory: true)
            let venv = support.appendingPathComponent("tts-venv", isDirectory: true)
            try? FileManager.default.createDirectory(at: support, withIntermediateDirectories: true)

            func run(_ executable: String, _ arguments: [String]) -> (Int32, String) {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: executable)
                process.arguments = arguments
                let pipe = Pipe()
                process.standardOutput = pipe
                process.standardError = pipe
                do {
                    try process.run()
                    process.waitUntilExit()
                } catch {
                    return (-1, error.localizedDescription)
                }
                let data = pipe.fileHandleForReading.readDataToEndOfFile()
                return (process.terminationStatus, String(data: data, encoding: .utf8) ?? "")
            }

            if !FileManager.default.isExecutableFile(atPath: venv.appendingPathComponent("bin/edge-tts").path) {
                let (code, out) = run(python, ["-m", "venv", venv.path])
                guard code == 0 else {
                    DispatchQueue.main.async {
                        completion("创建语音环境失败：\(out.trimmingCharacters(in: .whitespacesAndNewlines).suffix(160))", false)
                    }
                    return
                }
                let pip = venv.appendingPathComponent("bin/pip").path
                let install = run(pip, ["install", "--disable-pip-version-check", "--quiet", "--upgrade", "edge-tts"])
                guard install.0 == 0 else {
                    DispatchQueue.main.async {
                        completion("安装 edge-tts 失败（请检查网络）：\(install.1.trimmingCharacters(in: .whitespacesAndNewlines).suffix(160))", false)
                    }
                    return
                }
            }
            let binary = venv.appendingPathComponent("bin/edge-tts").path
            let ok = FileManager.default.isExecutableFile(atPath: binary)
            DispatchQueue.main.async {
                completion(ok ? "神经网络语音已安装，可再次点击试听。" : "安装未完成，请检查网络后重试。", ok)
            }
        }
    }

    static func edgeRate(_ rate: Int) -> String {
        let percent = max(-30, min(40, (rate - defaultRate) / 2))
        return percent >= 0 ? "+\(percent)%" : "\(percent)%"
    }
}
