import Foundation

// MARK: - 电子数据治理：先全量脱敏入 SQLite，命中涉案关键词才升入 L2

public struct ElectronicDataSummary: Codable, Hashable, Sendable {
    public var totalFiles: Int
    public var totalRows: Int
    public var matchedRows: Int
    public var storedPath: String
    public var sourceFiles: [String]
    public var matchedKeywords: [String]
    public var redactionCount: Int

    public init(totalFiles: Int = 0, totalRows: Int = 0, matchedRows: Int = 0, storedPath: String = "", sourceFiles: [String] = [], matchedKeywords: [String] = [], redactionCount: Int = 0) {
        self.totalFiles = totalFiles
        self.totalRows = totalRows
        self.matchedRows = matchedRows
        self.storedPath = storedPath
        self.sourceFiles = sourceFiles
        self.matchedKeywords = matchedKeywords
        self.redactionCount = redactionCount
    }

    public var summaryText: String {
        guard totalFiles > 0 else { return "本次未发现电子数据文件" }
        return "电子数据底表 \(totalRows) 条（全量脱敏入 SQLite），命中涉案关键词 \(matchedRows) 条升入 L2；来源 \(totalFiles) 个文件；脱敏 \(redactionCount) 项。"
    }
}

public struct ElectronicDataRow: Hashable, Sendable {
    public var sourceFile: String
    public var rowIndex: Int
    public var fields: [String: String]
    public var rawText: String
    public var redactedText: String
    public var matched: Bool
    public var matchedKeywords: [String]
}

public enum ElectronicDataGovernor {
    public static let electronicExtensions: Set<String> = ["csv", "tsv", "json", "html", "htm", "xlsx"]
    private static let defaultKeywords = [
        "借款", "还款", "转账", "利息", "本金", "合同", "协议", "违约", "赔偿", "担保", "抵押",
        "微信", "聊天", "短信", "通话", "录音", "威胁", "诈骗", "骗取", "货物", "发票", "账户", "银行",
        "时间", "金额", "付款", "收款", "交易", "聊天记录", "身份", "证言", "供述", "扣押", "查封"
    ]

    public static func isElectronicFile(_ fileName: String) -> Bool {
        electronicExtensions.contains((fileName as NSString).pathExtension.lowercased())
    }

    public static func parseRows(fileName: String, text: String) -> [ElectronicDataRow] {
        let ext = (fileName as NSString).pathExtension.lowercased()
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var rows: [(fields: [String: String], raw: String)] = []
        switch ext {
        case "csv", "tsv":
            let delimiter: Character = ext == "tsv" ? "\t" : ","
            let lines = parseDelimited(normalized, delimiter: delimiter)
            guard !lines.isEmpty else { break }
            let headers = lines[0].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            for line in lines.dropFirst() where !line.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                var fields: [String: String] = [:]
                for (i, value) in line.enumerated() {
                    let key = i < headers.count && !headers[i].isEmpty ? headers[i] : "列\(i + 1)"
                    fields[key] = value.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                rows.append((fields, line.joined(separator: " | ")))
            }
        case "json":
            if let data = normalized.data(using: .utf8),
               let object = try? JSONSerialization.jsonObject(with: data) {
                let dicts = extractDictionaries(from: object)
                for dict in dicts {
                    var fields: [String: String] = [:]
                    for (k, v) in dict {
                        if v is NSNull { continue }
                        if let s = v as? String { fields[k] = s }
                        else if let n = v as? NSNumber { fields[k] = n.stringValue }
                        else if let arr = v as? [Any] { fields[k] = arr.map { String(describing: $0) }.joined(separator: "、") }
                        else if let d = v as? [String: Any] { fields[k] = d.map { "\($0.key)=\($0.value)" }.sorted().joined(separator: "; ") }
                    }
                    guard !fields.isEmpty else { continue }
                    let raw = fields.keys.sorted().map { "\($0): \(fields[$0] ?? "")" }.joined(separator: " | ")
                    rows.append((fields, raw))
                }
            }
        case "html", "htm":
            let trMatches = matches(of: #"<tr[^>]*>([\s\S]*?)</tr>"#, in: normalized, options: [.caseInsensitive])
            for tr in trMatches {
                let cells = matches(of: #"<t[dh][^>]*>([\s\S]*?)</t[dh]>"#, in: tr, options: [.caseInsensitive]).map { stripHTML($0) }
                if !cells.isEmpty, !cells.allSatisfy({ $0.isEmpty }) {
                    rows.append(([:], cells.joined(separator: " | ")))
                }
            }
            if rows.isEmpty {
                let plain = stripHTML(normalized)
                for line in plain.components(separatedBy: .newlines) {
                    let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { rows.append(([:], t)) }
                }
            }
        default:
            // xlsx 由界面先用 DocumentAttachmentReader 读取为制表符文本；按行解析。
            for line in normalized.components(separatedBy: .newlines) {
                let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if !t.isEmpty { rows.append(([:], t)) }
            }
        }
        // 行号从 1 开始；空文件返回空数组
        return rows.enumerated().map { idx, item in
            ElectronicDataRow(sourceFile: fileName, rowIndex: idx + 1, fields: item.fields, rawText: item.raw, redactedText: item.raw, matched: false, matchedKeywords: [])
        }
    }

    private static func extractDictionaries(from object: Any) -> [[String: Any]] {
        if let arr = object as? [[String: Any]], !arr.isEmpty { return arr }
        if let dict = object as? [String: Any] {
            // 优先找最大的字典数组（如 records/list/rows/data）
            var best: [[String: Any]] = []
            for key in ["records", "rows", "list", "data", "items", "messages", "chats"] {
                if let arr = dict[key] as? [[String: Any]], arr.count > best.count { best = arr }
            }
            if !best.isEmpty { return best }
            for value in dict.values {
                if let arr = value as? [[String: Any]], arr.count > best.count { best = arr }
                else if let nested = value as? [String: Any], let arr = extractDictionaryArray(nested), arr.count > best.count { best = arr }
            }
            return best.isEmpty ? [dict] : best
        }
        if let arr = object as? [Any] {
            return arr.compactMap { $0 as? [String: Any] }
        }
        return []
    }

    private static func extractDictionaryArray(_ dict: [String: Any]) -> [[String: Any]]? {
        var best: [[String: Any]] = []
        for value in dict.values {
            if let arr = value as? [[String: Any]], arr.count > best.count { best = arr }
        }
        return best.isEmpty ? nil : best
    }

    private static func parseDelimited(_ text: String, delimiter: Character) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if ch == "\"" {
                if inQuotes, i + 1 < chars.count, chars[i + 1] == "\"" {
                    field.append("\"")
                    i += 2
                    continue
                }
                inQuotes.toggle()
            } else if ch == delimiter, !inQuotes {
                row.append(field)
                field = ""
            } else if ch == "\n", !inQuotes {
                row.append(field)
                field = ""
                if !row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                    rows.append(row)
                }
                row = []
            } else {
                field.append(ch)
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            if !row.allSatisfy({ $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) {
                rows.append(row)
            }
        }
        return rows
    }

    private static func matches(of pattern: String, in text: String, options: NSRegularExpression.Options) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { match in
            match.numberOfRanges > 1 ? ns.substring(with: match.range(at: 1)) : ns.substring(with: match.range)
        }
    }

    private static func stripHTML(_ html: String) -> String {
        var text = html
        text = text.replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: " ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: " ", options: [.regularExpression, .caseInsensitive])
        text = text.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        text = text.replacingOccurrences(of: "&nbsp;", with: " ")
        text = text.replacingOccurrences(of: "&amp;", with: "&")
        text = text.replacingOccurrences(of: "&lt;", with: "<")
        text = text.replacingOccurrences(of: "&gt;", with: ">")
        text = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func keywords(facts: String, caseTypeRaw: String) -> [String] {
        var result = defaultKeywords
        switch caseTypeRaw.lowercased() {
        case "criminal", "刑事":
            result += ["讯问", "询问", "供述", "辩解", "被害人", "证人", "鉴定", "扣押", "搜查", "辨认"]
        case "admin", "行政":
            result += ["行政处罚", "行政许可", "复议", "听证", "送达", "程序", "职权", "决定书"]
        default:
            result += ["原告", "被告", "起诉", "欠款", "货款", "违约金", "履行", "解除"]
        }
        // 从案情中提取 2-4 字的高频名词候选（去掉标点），数量受限。
        let cleaned = facts.replacingOccurrences(of: "[，。；：、,.!?！？\\s“”\"'（）()【】\\[\\]]+", with: " ", options: .regularExpression)
        for token in cleaned.split(separator: " ").map(String.init) where token.count >= 2 && token.count <= 8 {
            if !result.contains(token), result.count < 120 { result.append(token) }
        }
        return result
    }

    /// 全量脱敏入 SQLite；仅命中关键词的记录生成 L2 文本。
    /// - Parameter mapping: 已有本地脱敏映射；为空时对电子数据自动本地脱敏并返回新映射。
    public static func ingest(
        fileName: String,
        text: String,
        facts: String,
        caseTypeRaw: String,
        caseDbURL: URL,
        mapping: [String: String] = [:],
        privacyRedacted: Bool = true
    ) -> (rows: [ElectronicDataRow], summary: ElectronicDataSummary, matchedText: String, mapping: [String: String]) {
        let parsed = parseRows(fileName: fileName, text: text)
        guard !parsed.isEmpty else {
            return ([], ElectronicDataSummary(totalFiles: 1, totalRows: 0, matchedRows: 0, storedPath: caseDbURL.path, sourceFiles: [fileName], matchedKeywords: [], redactionCount: mapping.count), "", mapping)
        }
        var usedMapping = mapping
        var redactedTexts: [String]
        if !usedMapping.isEmpty {
            redactedTexts = parsed.map { PrivacyGate.mask($0.rawText, mapping: usedMapping) }
        } else if privacyRedacted {
            let batch = PrivacyGate.redactBatch(parsed.map(\.rawText))
            redactedTexts = batch.texts
            usedMapping = batch.mapping
        } else {
            // 即使关闭模型脱敏，也先做本地电子数据脱敏落库；映射保存供本机还原。
            let batch = PrivacyGate.redactBatch(parsed.map(\.rawText))
            redactedTexts = batch.texts
            usedMapping = batch.mapping
        }
        let keys = keywords(facts: facts, caseTypeRaw: caseTypeRaw)
        var rows: [ElectronicDataRow] = []
        var matchedLines: [String] = []
        var matchedKinds = Set<String>()
        for (idx, row) in parsed.enumerated() {
            let redacted = redactedTexts[idx]
            let hitKeys = keys.filter { redacted.contains($0) }
            let matched = !hitKeys.isEmpty
            let updated = ElectronicDataRow(
                sourceFile: fileName,
                rowIndex: row.rowIndex,
                fields: row.fields,
                rawText: row.rawText,
                redactedText: redacted,
                matched: matched,
                matchedKeywords: hitKeys
            )
            rows.append(updated)
            if matched {
                matchedLines.append("第\(row.rowIndex)行：\(redacted)")
                hitKeys.forEach { matchedKinds.insert($0) }
            }
        }
        let stored = store(rows: rows, caseDbURL: caseDbURL)
        let summary = ElectronicDataSummary(
            totalFiles: 1,
            totalRows: rows.count,
            matchedRows: matchedLines.count,
            storedPath: stored ? caseDbURL.path : "",
            sourceFiles: [fileName],
            matchedKeywords: Array(matchedKinds).sorted(),
            redactionCount: usedMapping.count
        )
        let matchedText = matchedLines.joined(separator: "\n")
        return (rows, summary, matchedText, usedMapping)
    }

    @discardableResult
    public static func store(rows: [ElectronicDataRow], caseDbURL: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: caseDbURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            let db = try Database(path: caseDbURL.path)
            try db.exec("""
            CREATE TABLE IF NOT EXISTS electronic_records (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                source_file TEXT NOT NULL,
                row_index INTEGER NOT NULL,
                raw_text TEXT NOT NULL,
                redacted_text TEXT NOT NULL,
                matched INTEGER NOT NULL,
                matched_keywords TEXT NOT NULL,
                created_at REAL NOT NULL
            );
            """)
            try db.exec("DELETE FROM electronic_records;")
            for row in rows {
                try db.run(
                    "INSERT INTO electronic_records (source_file,row_index,raw_text,redacted_text,matched,matched_keywords,created_at) VALUES (?,?,?,?,?,?,?)",
                    [row.sourceFile, row.rowIndex, row.rawText, row.redactedText, row.matched ? 1 : 0, row.matchedKeywords.joined(separator: ","), Date().timeIntervalSince1970]
                )
            }
            return true
        } catch {
            return false
        }
    }
}
