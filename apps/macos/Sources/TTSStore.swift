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

    static func preview(voice: String, rate: Int) {
        if voice.hasPrefix("edge:") {
            Task.detached(priority: .userInitiated) {
                let voiceID = String(voice.dropFirst(5))
                let venv = FileManager.default.homeDirectoryForCurrentUser
                    .appendingPathComponent("Library/Application Support/OpenLawyer/tts-venv/bin/edge-tts")
                guard FileManager.default.isExecutableFile(atPath: venv.path) else { return }
                let output = FileManager.default.temporaryDirectory
                    .appendingPathComponent("openlawyer-preview.mp3")
                let process = Process()
                process.executableURL = venv
                process.arguments = [
                    "--voice", voiceID,
                    "--rate=\(edgeRate(rate))",
                    "--text", "这是配音试听，律师可以选择更自然的声音。",
                    "--write-media", output.path
                ]
                process.standardOutput = Pipe()
                process.standardError = Pipe()
                try? process.run()
                process.waitUntilExit()
                guard process.terminationStatus == 0 else { return }
                let player = Process()
                player.executableURL = URL(fileURLWithPath: "/usr/bin/afplay")
                player.arguments = [output.path]
                try? player.run()
            }
        } else {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
            process.arguments = ["-v", voice, "-r", "\(rate)", "这是配音试听，律师可以选择更自然的声音。"]
            try? process.run()
        }
    }

    static func edgeRate(_ rate: Int) -> String {
        let percent = max(-30, min(40, (rate - defaultRate) / 2))
        return percent >= 0 ? "+\(percent)%" : "\(percent)%"
    }
}
