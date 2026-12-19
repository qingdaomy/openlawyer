import Foundation

/// 统一清理模型回复与标题中的称呼、流程元话术，避免“王闪电律师，标题已锁定：……”这类内容
/// 进入对话、成片配音或发布标题。
public enum ContentText {
    /// 去掉回复开头的律师称呼，以及“标题已锁定”“文案已锁定”等状态词。
    public static func sanitizeAssistantReply(_ text: String, lawyerName: String = "") -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        result = stripLeadingAddress(result, lawyerName: lawyerName)

        let metaPatterns = [
            "(?:这个|该)?标题已(?:经)?锁定\\s*[：:]?\\s*",
            "(?:这个|该)?标题锁定\\s*[：:]?\\s*",
            "(?:文案|内容)已(?:经)?锁定\\s*[：:]?\\s*"
        ]
        for pattern in metaPatterns {
            result = result.replacingOccurrences(of: pattern, with: "", options: .regularExpression)
        }
        result = result.replacingOccurrences(
            of: "^[，,：:\\s]+",
            with: "",
            options: .regularExpression
        )
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 只保留标题本身：去掉称呼、标签、Markdown 加粗、书名号/引号与句末标点。
    public static func normalizeTitle(_ raw: String, lawyerName: String = "") -> String {
        var title = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if let newline = title.firstIndex(where: { $0 == "\n" || $0 == "\r" }) {
            title = String(title[..<newline])
        }

        title = sanitizeAssistantReply(title, lawyerName: lawyerName)
            .replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "__", with: "")
            .replacingOccurrences(of: "#", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let prefixes = [
            "口播标题：", "口播标题:", "视频标题：", "视频标题:",
            "文案标题：", "文案标题:",
            "推荐标题：", "推荐标题:", "发布标题：", "发布标题:",
            "备选标题：", "备选标题:",
            "备选一：", "备选一:", "备选二：", "备选二:", "备选三：", "备选三:",
            "标题：", "标题:", "标题为：", "标题为:", "标题是：", "标题是:",
            "推荐：", "推荐:", "备选：", "备选:"
        ]
        var changed = true
        while changed {
            changed = false
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            for prefix in prefixes where trimmed.hasPrefix(prefix) {
                title = String(trimmed.dropFirst(prefix.count))
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                changed = true
                break
            }
        }

        title = title.replacingOccurrences(
            of: "^(?:这个|该)?标题已(?:经)?锁定\\s*[：:]?\\s*",
            with: "",
            options: .regularExpression
        )

        while true {
            let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("《") && trimmed.hasSuffix("》") && trimmed.count >= 2 {
                title = String(trimmed.dropFirst().dropLast())
            } else if trimmed.hasPrefix("“") && trimmed.hasSuffix("”") && trimmed.count >= 2 {
                title = String(trimmed.dropFirst().dropLast())
            } else if trimmed.hasPrefix("\"") && trimmed.hasSuffix("\"") && trimmed.count >= 2 {
                title = String(trimmed.dropFirst().dropLast())
            } else if trimmed.hasPrefix("「") && trimmed.hasSuffix("」") && trimmed.count >= 2 {
                title = String(trimmed.dropFirst().dropLast())
            } else {
                break
            }
        }

        // 标题里不需要句号；如果同一行后面还接了说明，也只读第一句标题。
        if let period = title.firstIndex(of: "。") {
            title = String(title[..<period])
        }
        title = title.trimmingCharacters(
            in: CharacterSet(charactersIn: " \t\u{3000}，,。.!！?？:：、")
        )
        return title
    }

    /// 从一条助理消息中提取真正的标题文本。
    public static func extractTitle(from text: String, lawyerName: String = "") -> String? {
        let lines = text.components(separatedBy: .newlines)

        // 1. “标题已锁定：**标题**”这类行，只取标题本身。
        for line in lines {
            guard let marker = line.range(of: "标题已锁定") ?? line.range(of: "标题锁定") else { continue }
            var tail = String(line[marker.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if tail.hasPrefix("：") || tail.hasPrefix(":") {
                tail = String(tail.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let candidate = normalizeTitle(tail, lawyerName: lawyerName)
            if !candidate.isEmpty { return candidate }
        }

        // 2. 显式标题标签。
        let prefixes = [
            "口播标题：", "口播标题:", "视频标题：", "视频标题:",
            "文案标题：", "文案标题:", "推荐标题：", "推荐标题:", "发布标题：", "发布标题:",
            "备选标题：", "备选标题:", "标题：", "标题:", "推荐：", "推荐:",
            "备选一：", "备选一:", "备选二：", "备选二:", "备选三：", "备选三:", "备选：", "备选:"
        ]
        let nonTitleLines = ["发布标题", "推荐标题", "备选标题", "文案标题", "标题"]
        for rawLine in lines {
            let line = rawLine.replacingOccurrences(of: "**", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if nonTitleLines.contains(line) { continue }
            if prefixes.contains(where: { line.hasPrefix($0) }) {
                let candidate = normalizeTitle(line, lawyerName: lawyerName)
                if !candidate.isEmpty { return candidate }
            }
        }

        // 3. 文案首行/稿名里的《标题》。
        for rawLine in lines {
            let clean = rawLine.replacingOccurrences(of: "**", with: "")
                .trimmingCharacters(in: .whitespaces)
            if clean.hasPrefix("《") && clean.hasSuffix("》") {
                let candidate = normalizeTitle(clean, lawyerName: lawyerName)
                if candidate.count >= 4 { return candidate }
            }
            if clean.contains("口播稿") || clean.contains("口播文案"),
               let start = clean.range(of: "《"),
               let end = clean.range(of: "》", range: start.upperBound..<clean.endIndex) {
                let candidate = normalizeTitle(
                    String(clean[start.upperBound..<end.lowerBound]),
                    lawyerName: lawyerName
                )
                if candidate.count >= 4 { return candidate }
            }
        }

        // 4. 单行加粗标题，例如“**欠款等1095天，法院也帮不了你**”。
        if let first = lines.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
            let trimmed = first.trimmingCharacters(in: .whitespacesAndNewlines)
            let bare = trimmed.replacingOccurrences(of: "**", with: "")
                .replacingOccurrences(of: "__", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.hasPrefix("**") && trimmed.hasSuffix("**"),
               bare.count >= 4 && bare.count <= 30,
               !bare.contains("：") && !bare.contains(":") && !bare.contains("。"),
               !bare.contains("口播稿") && !bare.contains("分镜") {
                return normalizeTitle(bare, lawyerName: lawyerName)
            }
        }

        return nil
    }

    /// 清理真正要进入配音与字幕的口播正文：去掉标题标签、流程说明、AI 过程、分镜/字幕提示、
    /// 以及“口播标题：”“正文：”等模型输出格式词，避免被 TTS 念出来。
    public static func cleanSpokenScript(_ raw: String, lawyerName: String = "") -> String {
        let text = sanitizeAssistantReply(raw, lawyerName: lawyerName)
        var lines: [String] = []
        let metaContains = [
            "标题已锁定", "标题锁定", "文案已锁定", "现在走「生成成片」", "规格如下",
            "回复「直接进成片」", "请审片", "请确认是否", "回复直接进成片"
        ]
        let skipPrefixes = [
            "口播标题", "文案标题", "视频标题", "推荐标题", "发布标题", "备选标题", "标题",
            "封面标题", "分镜脚本", "分镜", "画面", "镜头", "字幕", "角标字幕", "封面",
            "备注", "说明", "提示", "标签", "话题", "关键词", "核心事实", "切入角度",
            "引用法条", "可引用法条", "合规边界", "片头", "片尾"
        ]
        let keepLabels: Set<String> = [
            "口播稿", "口播文案", "口播正文", "正文", "视频文案", "文案",
            "逐字稿", "解说词", "旁白", "配音稿"
        ]
        let bareSkip: Set<String> = [
            "正文", "口播稿", "口播文案", "口播正文", "文案", "标题", "口播标题",
            "分镜脚本", "画面", "字幕", "片头", "片尾"
        ]
        let cutMarkers = ["发布标题", "推荐标题", "备选标题", "分镜脚本", "画面提示词", "生图提示词"]

        let stopLabels = ["发布标题", "推荐标题", "备选标题", "分镜脚本", "画面提示词", "生图提示词"]
        var stopped = false
        for rawLine in text.components(separatedBy: .newlines) {
            if stopped { break }
            var line = rawLine
                .replacingOccurrences(of: "^\\s*#{1,6}\\s*", with: "", options: .regularExpression)
                .replacingOccurrences(of: "\\*\\*|__", with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            if line.range(of: "^[-*_]\\s*([-*_]\\s*){2,}$", options: .regularExpression) != nil {
                continue
            }
            if stopLabels.contains(where: { line.hasPrefix($0) }) { break }
            for marker in cutMarkers {
                if let range = line.range(of: marker) {
                    if range.lowerBound == line.startIndex {
                        stopped = true
                        line = ""
                    } else {
                        line = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                        stopped = true
                    }
                    break
                }
            }
            guard !line.isEmpty else { continue }
            if metaContains.contains(where: { line.contains($0) }) { continue }
            if line.range(of: "^(?:AI|人工智能)\\s*(?:生成|制作|分析)?(?:过程|说明|记录|提示词)\\s*[：:]", options: .regularExpression) != nil {
                continue
            }
            if line.range(of: "^(?:生成|分析|思考|制作)过程\\s*[：:]", options: .regularExpression) != nil { continue }
            if line.range(of: "^(?:以下|下面).{0,20}(?:文案|口播|脚本|视频)", options: .regularExpression) != nil { continue }
            if line.range(of: "^(?:已为|已帮)(?:您|你).{0,20}(?:生成|整理|写好|完成)", options: .regularExpression) != nil { continue }

            var handledLabel = false
            if let colon = line.firstIndex(where: { $0 == "：" || $0 == ":" }) {
                let label = String(line[..<colon])
                    .replacingOccurrences(of: " ", with: "")
                    .replacingOccurrences(of: "\\u{3000}", with: "")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                let tail = String(line[line.index(after: colon)...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if skipPrefixes.contains(where: { label == $0 || label.hasPrefix($0) }) {
                    continue
                }
                if keepLabels.contains(label)
                    || keepLabels.contains(where: { label.hasSuffix($0) && label.count <= $0.count + 4 }) {
                    line = tail
                    if line.isEmpty { continue }
                    handledLabel = true
                }
            }
            if !handledLabel, bareSkip.contains(line) { continue }

            line = line.replacingOccurrences(of: "^\\s*(?:[-*•·]|\\d+[.、．)）])\\s*", with: "", options: .regularExpression)
            line = line.replacingOccurrences(
                of: "[（(【\\[]\\s*(?:AI|人工智能)(?:生成|辅助|制作)?\\s*[）)】\\]]",
                with: "",
                options: .regularExpression
            )
            if trimmedQuotes(line) { line = unwrapQuotes(line) }
            line = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if line.count <= 2 { continue }
            lines.append(line)
        }
        var merged = lines.joined(separator: "\n")
            .replacingOccurrences(of: "\\n{3,}", with: "\\n\\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        // 整段被引号包住时 unwrap。
        if merged.hasPrefix("“"), merged.hasSuffix("”"), merged.count > 2 {
            merged = String(merged.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return merged
    }

    private static func trimmedQuotes(_ line: String) -> Bool {
        (line.hasPrefix("“") && line.hasSuffix("”")) || (line.hasPrefix("\"") && line.hasSuffix("\""))
    }

    private static func unwrapQuotes(_ line: String) -> String {
        guard line.count > 2 else { return line }
        return String(line.dropFirst().dropLast())
    }

    /// 是否是“标题已锁定/进入成片规格”这类流程确认消息，不能拿来当口播稿或配音内容。
    public static func looksLikeProductionMeta(_ text: String) -> Bool {
        if text.contains("标题已锁定") || text.contains("标题锁定") { return true }
        if text.contains("现在走「生成成片」") || text.contains("现在走\"生成成片\"") { return true }
        if text.contains("规格如下") && text.contains("出片") { return true }
        if text.contains("按分镜") && text.contains("画幅") { return true }
        return false
    }

    private static func stripLeadingAddress(_ text: String, lawyerName: String) -> String {
        var result = text
        let trimmedName = lawyerName.trimmingCharacters(in: .whitespacesAndNewlines)
        var names: [String] = []
        if !trimmedName.isEmpty {
            names.append(trimmedName)
            if trimmedName.hasSuffix("律师") {
                let base = String(trimmedName.dropLast(2))
                if !base.isEmpty { names.append(base) }
            } else {
                names.append(trimmedName + "律师")
            }
        }
        let separators = CharacterSet(charactersIn: " \t\u{3000}，,：:、")

        for name in names.sorted(by: { $0.count > $1.count }) {
            guard result.hasPrefix(name) else { continue }
            let rest = result.dropFirst(name.count).drop(while: { $0 == " " || $0 == "\u{3000}" })
            if let first = rest.first, ",，：:、".contains(first) {
                result = String(rest.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
                return result
            }
            // 配置了律师姓名时，“王闪电律师 标题……”这种空格分隔也去掉称呼。
            if !trimmedName.isEmpty && rest.first.map({ separators.contains($0.unicodeScalars.first!) }) == true {
                result = String(rest).trimmingCharacters(in: .whitespacesAndNewlines)
                return result
            }
        }

        // 兜底：模型常自行输出“王闪电律师，”“李律师：”等称呼。
        if let regex = try? NSRegularExpression(pattern: "^[\\p{Han}A-Za-z·]{1,12}律师\\s*[，,：:]\\s*") {
            let range = NSRange(result.startIndex..., in: result)
            if let match = regex.firstMatch(in: result, range: range),
               let swiftRange = Range(match.range, in: result) {
                result = String(result[swiftRange.upperBound...])
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        return result
    }
}
