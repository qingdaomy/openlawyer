import AppKit
import Foundation

enum TTSVoiceStore {
    static let defaultVoice = "Tingting (中文（中国大陆）)"
    static let defaultRate = 130

    static var voice: String {
        let saved = UserDefaults.standard.string(forKey: "openlawyer.tts_voice") ?? ""
        return saved.isEmpty ? defaultVoice : saved
    }

    static var rate: Int {
        let saved = UserDefaults.standard.integer(forKey: "openlawyer.tts_rate")
        return saved == 0 ? defaultRate : saved
    }

    static func save(voice: String, rate: Int) {
        UserDefaults.standard.set(voice, forKey: "openlawyer.tts_voice")
        UserDefaults.standard.set(rate, forKey: "openlawyer.tts_rate")
    }

    static let knownVoices = [
        "Tingting (中文（中国大陆）)",
        "Flo (中文（中国大陆）)",
        "Meijia (中文（台湾）)",
        "Eddy (中文（中国大陆）)",
        "Reed (中文（中国大陆）)",
        "Sandy (中文（中国大陆）)",
        "Shelley (中文（中国大陆）)",
        "Grandma (中文（中国大陆）)",
        "Grandpa (中文（中国大陆）)"
    ]

    static func voices() -> [String] {
        knownVoices
    }

    static func preview(voice: String, rate: Int) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", voice, "-r", "\(rate)", "这是配音试听，律师可以在这里选择自己的声音。"]
        try? process.run()
    }
}
