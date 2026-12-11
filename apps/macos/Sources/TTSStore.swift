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

    static func voices() -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", "?"]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8) ?? ""
            var names: [String] = []
            for line in text.components(separatedBy: .newlines) {
                guard line.contains("zh_CN") || line.contains("zh_TW") || line.contains("zh_HK") else { continue }
                if let range = line.range(of: #"\s{2,}zh_(CN|TW|HK)"#, options: .regularExpression) {
                    let name = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty { names.append(name) }
                }
            }
            let unique = Array(Set(names)).sorted()
            return unique.isEmpty ? [defaultVoice, "Tingting"] : unique
        } catch {
            return [defaultVoice, "Tingting"]
        }
    }

    static func preview(voice: String, rate: Int) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/say")
        process.arguments = ["-v", voice, "-r", "\(rate)", "这是配音试听，律师可以在这里选择自己的声音。"]
        try? process.run()
    }
}
