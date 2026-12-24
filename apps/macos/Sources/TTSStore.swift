import AppKit
import AVFoundation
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
            Task.detached(priority: .userInitiated) {
                let edgePath: String
                if let existing = edgeTTSPath {
                    edgePath = existing
                } else {
                    // 首次点击试听自动安装神经网络语音；失败时用经过校验的系统中文语音回退。
                    switch Toolbox.ensureTTSRuntime() {
                    case .success(let installed):
                        edgePath = installed
                    case .failure(let error):
                        let detail = error.localizedDescription
                        let short = detail.count > 60 ? String(detail.prefix(60)) + "…" : detail
                        playSystemVoice(nil, rate: rate, prefix: "神经网络语音未安装（\(short)），已回退系统语音试听：") { message, ok in
                            completion(message, ok)
                        }
                        return
                    }
                }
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
                process.standardOutput = Pipe()
                process.standardError = Pipe()
                var generated = false
                do {
                    try process.run()
                    process.waitUntilExit()
                    let size = ((try? FileManager.default.attributesOfItem(atPath: output.path))?[.size] as? NSNumber)?.intValue ?? 0
                    generated = process.terminationStatus == 0 && size > 1500
                } catch {
                    generated = false
                }
                if generated {
                    let ok = playAudioFile(output.path)
                    try? FileManager.default.removeItem(at: output)
                    if ok {
                        DispatchQueue.main.async {
                            completion("已用神经网络音色「\(label(for: voice))」试听。", true)
                        }
                        return
                    }
                } else {
                    try? FileManager.default.removeItem(at: output)
                }
                playSystemVoice(nil, rate: rate, prefix: "神经网络语音生成失败，已回退系统语音试听：") { message, ok in
                    completion(message, ok)
                }
            }
        } else {
            playSystemVoice(voice, rate: rate, prefix: "已试听：") { message, ok in
                completion(message, ok)
            }
        }
    }

    private static func systemVoiceCandidates(preferred: String?) -> [String] {
        var candidates: [String] = []
        let voices = AVSpeechSynthesisVoice.speechVoices().filter { $0.language.hasPrefix("zh") }
        if let preferred, !preferred.isEmpty {
            let base = preferred.components(separatedBy: " (").first ?? preferred
            if preferred.hasPrefix("com.apple.") { candidates.append(preferred) }
            if base == "Tingting" { candidates.append("com.apple.voice.compact.zh-CN.Tingting") }
            if base == "Meijia" { candidates.append("com.apple.voice.compact.zh-TW.Meijia") }
            if base == "Flo" { candidates.append("com.apple.eloquence.zh-CN.Flo") }
            let matching = voices.filter {
                $0.name == preferred || $0.name == base || $0.name.hasPrefix(base + " (") || $0.identifier.hasSuffix("." + base)
            }
            candidates += matching.map(\.identifier)
        }
        candidates += [
            "com.apple.voice.compact.zh-CN.Tingting",
            "com.apple.voice.compact.zh-TW.Meijia",
            "com.apple.voice.compact.zh-HK.Sinji"
        ]
        let ordered = voices.sorted { lhs, rhs in
            let lhsCN = lhs.language.hasPrefix("zh-CN") ? 0 : 1
            let rhsCN = rhs.language.hasPrefix("zh-CN") ? 0 : 1
            if lhsCN != rhsCN { return lhsCN < rhsCN }
            return lhs.identifier < rhs.identifier
        }
        candidates += ordered.map(\.identifier)
        candidates += [
            "Tingting (Chinese (China mainland))",
            "Meijia (Chinese (Taiwan))",
            "Eddy (Chinese (China mainland))"
        ]
        var seen = Set<String>()
        return candidates.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    private static func friendlyVoiceLabel(_ voice: String) -> String {
        let lower = voice.lowercased()
        if lower.contains("tingting") { return "Tingting · 系统女声" }
        if lower.contains("meijia") { return "Meijia · 系统女声" }
        if lower.contains("sinji") { return "Sinji · 系统粤语女声" }
        if lower.contains("eddy") { return "Eddy · 系统语音" }
        if lower.contains("flo") { return "Flo · 系统语音" }
        let base = voice.components(separatedBy: " (").first ?? voice
        let last = base.split(separator: ".").last.map(String.init) ?? base
        return "\(last) · 系统语音"
    }

    private static func playSystemVoice(
        _ preferred: String?,
        rate: Int,
        prefix: String,
        completion: @escaping (String, Bool) -> Void
    ) {
        Task.detached(priority: .userInitiated) {
            let candidates = systemVoiceCandidates(preferred: preferred)
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent("openlawyer-say-\(UUID().uuidString).aiff")
            var playedVoice: String?
            for candidate in candidates {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
                process.arguments = ["-v", candidate, "-r", "\(rate)", "-o", tmp.path, "这是配音试听，律师可以选择更自然的声音。"]
                process.standardOutput = Pipe()
                process.standardError = Pipe()
                var valid = false
                do {
                    try process.run()
                    process.waitUntilExit()
                    let size = ((try? FileManager.default.attributesOfItem(atPath: tmp.path))?[.size] as? NSNumber)?.intValue ?? 0
                    // 无效/本地化 voice 名称会让 say 以 0 退出但只生成约 10KB 静音；必须校验文件大小。
                    valid = process.terminationStatus == 0 && size > 30_000
                } catch {
                    valid = false
                }
                if valid {
                    let audioOK = playAudioFile(tmp.path)
                    try? FileManager.default.removeItem(at: tmp)
                    if audioOK {
                        playedVoice = candidate
                        break
                    }
                } else {
                    try? FileManager.default.removeItem(at: tmp)
                }
            }
            let message: String
            let ok: Bool
            if let playedVoice {
                ok = true
                message = "\(prefix)\(friendlyVoiceLabel(playedVoice))"
            } else {
                ok = false
                message = "系统语音试听失败，请在「系统设置 → 辅助功能 → 朗读内容」中下载中文语音后重试。"
            }
            DispatchQueue.main.async { completion(message, ok) }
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

    /// 一键安装 edge-tts 到本机应用支持目录，供神经网络音色试听与成片配音使用。
    static func installEdgeTTS(completion: @escaping (String, Bool) -> Void) {
        if hasEdgeTTS {
            completion("神经网络语音已安装。", true)
            return
        }
        Task.detached(priority: .userInitiated) {
            let result = Toolbox.ensureTTSRuntime()
            DispatchQueue.main.async {
                switch result {
                case .success:
                    completion("神经网络语音已安装，可再次点击试听。", true)
                case .failure(let error):
                    completion("安装神经网络语音失败：\(error.localizedDescription)", false)
                }
            }
        }
    }

    static func edgeRate(_ rate: Int) -> String {
        let percent = max(-30, min(40, (rate - defaultRate) / 2))
        return percent >= 0 ? "+\(percent)%" : "\(percent)%"
    }
}
