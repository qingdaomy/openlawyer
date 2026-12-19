import Foundation

enum VideoBrandingStore {
    static var intro: String {
        UserDefaults.standard.string(forKey: "openlawyer.video_intro") ?? ""
    }

    static var outro: String {
        UserDefaults.standard.string(forKey: "openlawyer.video_outro") ?? ""
    }

    static func save(intro: String, outro: String) {
        UserDefaults.standard.set(intro, forKey: "openlawyer.video_intro")
        UserDefaults.standard.set(outro, forKey: "openlawyer.video_outro")
    }
}

enum VideoStyleStore {
    static let styles: [(id: String, title: String, detail: String)] = [
        ("gold", "墨金律师", "深墨蓝 + 香槟金"),
        ("crimson", "红金", "酒红 / 中国红 + 暖金"),
        ("ink", "墨绿冷静", "墨绿 + 浅金")
    ]

    static let imageModes: [(id: String, title: String)] = [
        ("auto", "自动"),
        ("off", "关闭"),
        ("on", "开启")
    ]

    static var style: String {
        let value = UserDefaults.standard.string(forKey: "openlawyer.video_style") ?? "gold"
        return styles.contains { $0.id == value } ? value : "gold"
    }

    static var music: String {
        UserDefaults.standard.string(forKey: "openlawyer.video_music") == "off" ? "off" : "soft"
    }

    static var images: String {
        let value = UserDefaults.standard.string(forKey: "openlawyer.video_images") ?? "auto"
        return imageModes.contains { $0.id == value } ? value : "auto"
    }

    static func saveStyle(_ value: String) {
        UserDefaults.standard.set(value, forKey: "openlawyer.video_style")
    }

    static func saveMusic(_ value: String) {
        UserDefaults.standard.set(value == "off" ? "off" : "soft", forKey: "openlawyer.video_music")
    }

    static func saveImages(_ value: String) {
        let normalized = imageModes.contains { $0.id == value } ? value : "auto"
        UserDefaults.standard.set(normalized, forKey: "openlawyer.video_images")
    }

    static func styleTitle(_ value: String) -> String {
        styles.first { $0.id == value }?.title ?? "墨金律师"
    }
}

struct VideoGenerationOptions: Sendable {
    var style: String
    var music: String
    var images: String
    var voice: String
    var rate: Int
    var intro: String
    var outro: String
    var skipTitle: Bool
    var skipOutro: Bool

    var summary: String {
        var parts: [String] = []
        parts.append("\(VideoStyleStore.styleTitle(style))画面")
        parts.append(TTSVoiceStore.label(for: voice))
        parts.append("语速 \(rate)")
        parts.append(music == "off" ? "无背景音乐" : "轻音乐")
        parts.append(images == "off" ? "不使用 AI 配图" : "AI 配图")
        if skipTitle {
            parts.append("不要片头")
        } else if !intro.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append("自定义片头")
        }
        if skipOutro {
            parts.append("不要片尾")
        } else if !outro.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append("自定义片尾")
        }
        return parts.joined(separator: " · ")
    }

    /// 从律师自然语言要求中解析视频约束，覆盖设置里的默认风格。
    static func resolve(
        instruction: String,
        baseStyle: String,
        baseMusic: String,
        baseImages: String,
        baseVoice: String,
        baseRate: Int,
        baseIntro: String,
        baseOutro: String
    ) -> VideoGenerationOptions {
        let text = instruction
        var style = baseStyle
        var music = baseMusic == "off" ? "off" : "soft"
        var images = baseImages
        var voice = baseVoice
        var rate = baseRate
        var intro = baseIntro
        var outro = baseOutro
        var skipTitle = false
        var skipOutro = false

        func containsAny(_ words: [String]) -> Bool {
            words.contains { text.contains($0) }
        }

        if containsAny(["红金", "中国红", "酒红", "暗红", "喜庆红", "红色风格", "用红色", "红色画面"]) {
            style = "crimson"
        } else if containsAny(["墨绿", "深绿", "青绿", "绿色风格", "用绿色", "冷静绿"]) {
            style = "ink"
        } else if containsAny(["墨金", "深蓝", "金色风格", "金色画面", "默认画面"]) {
            style = "gold"
        }

        if containsAny(["不要背景音乐", "不要音乐", "无音乐", "去掉背景音乐", "关闭背景音乐", "关闭音乐", "不用配乐", "不要配乐", "静音", "不要bgm", "无bgm", "去掉音乐"]) {
            music = "off"
        } else if containsAny(["要背景音乐", "加背景音乐", "轻音乐", "加配乐", "保留背景音乐", "有音乐"]) {
            music = "soft"
        }

        if containsAny(["不要AI配图", "不要 AI 配图", "不要ai配图", "不用AI配图", "不要AI画面", "不用AI画面", "不要AI生成", "不要生成图片", "不要配图", "不用配图", "纯色背景", "关闭AI配图", "关闭配图", "不要生图"]) {
            images = "off"
        } else if containsAny(["要AI配图", "用AI配图", "开启AI配图", "生成配图", "使用配图", "要配图"]) {
            images = "auto"
        }

        if text.contains("云扬") || text.contains("稳重男声") || (text.contains("男声") && text.contains("稳")) {
            voice = "edge:zh-CN-YunyangNeural"
        } else if text.contains("云健") || text.contains("有力男声") {
            voice = "edge:zh-CN-YunjianNeural"
        } else if text.contains("云希") || text.contains("阳光男声") || text.contains("年轻男声") {
            voice = "edge:zh-CN-YunxiNeural"
        } else if text.contains("云夏") {
            voice = "edge:zh-CN-YunxiaNeural"
        } else if text.contains("晓伊") || text.contains("活泼女声") {
            voice = "edge:zh-CN-XiaoyiNeural"
        } else if text.contains("晓晓") || text.contains("自然女声") {
            voice = "edge:zh-CN-XiaoxiaoNeural"
        } else if containsAny(["男声", "男音", "男性声音", "用男生", "男播音"]) {
            voice = "edge:zh-CN-YunyangNeural"
        } else if containsAny(["女声", "女音", "女性声音", "用女声"]) {
            voice = "edge:zh-CN-XiaoxiaoNeural"
        }

        if let regex = try? NSRegularExpression(pattern: "(?:语速|rate)\\s*(?:调到|设为|用|为|[:：=])?\\s*(\\d{2,3})", options: [.caseInsensitive]),
           let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)) {
            let raw = (text as NSString).substring(with: match.range(at: 1))
            if let value = Int(raw), (80...180).contains(value) {
                rate = value
            }
        } else if containsAny(["语速慢", "慢一点", "慢速", "放慢", "语速不要太快", "不要说得太快", "沉稳一点", "慢些", "说得慢"]) {
            rate = max(80, baseRate - 25)
        } else if containsAny(["语速快", "快一点", "加快", "节奏快", "快些", "说得快"]) {
            rate = min(180, baseRate + 25)
        } else if containsAny(["正常语速", "标准语速", "默认语速", "语速正常"]) {
            rate = TTSVoiceStore.defaultRate
        }

        if containsAny(["不要片头片尾", "不要片头、片尾", "不要片头和片尾", "片头片尾都不要", "片头片尾不要", "无片头片尾", "去掉片头片尾", "去掉片头和片尾"]) {
            skipTitle = true
            skipOutro = true
        }
        if containsAny(["不要片头", "去掉片头", "无片头", "跳过片头", "不要开场", "不要标题卡", "去掉标题卡", "不要片头卡"]) {
            skipTitle = true
        }
        if containsAny(["不要片尾", "去掉片尾", "无片尾", "跳过片尾", "不要关注页", "不加关注", "去掉片尾关注页", "不要片尾关注页"]) {
            skipOutro = true
        }

        // 支持律师直接写“片头：xxx / 片尾：xxx / 片头：无 / 片尾：无”。
        for rawLine in text.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            for prefix in ["片头：", "片头:"] where line.hasPrefix(prefix) {
                let tail = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if tail == "无" || tail == "不要" || tail == "去掉" || tail == "跳过" {
                    skipTitle = true
                } else if !tail.isEmpty && tail != "默认" {
                    intro = tail
                }
            }
            for prefix in ["片尾：", "片尾:"] where line.hasPrefix(prefix) {
                let tail = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if tail == "无" || tail == "不要" || tail == "去掉" || tail == "跳过" {
                    skipOutro = true
                } else if !tail.isEmpty && tail != "默认" {
                    outro = tail
                }
            }
        }

        return VideoGenerationOptions(
            style: style,
            music: music,
            images: images == "on" ? "auto" : images,
            voice: voice,
            rate: min(180, max(80, rate)),
            intro: skipTitle ? "" : intro,
            outro: skipOutro ? "" : outro,
            skipTitle: skipTitle,
            skipOutro: skipOutro
        )
    }
}
