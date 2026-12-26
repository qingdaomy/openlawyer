import Foundation

/// 零信任隐私门：把材料中可识别的机构名、证件号、手机号、银行卡号、邮箱及律师指定的敏感名称替换为代号，
/// 模型上下文中只出现代号与统计信息；在本地生成交付前再按映射还原真实名称。
public struct PrivacyRedactionResult: Sendable {
    public let text: String
    /// 代号 -> 原文
    public let mapping: [String: String]

    public init(text: String, mapping: [String: String]) {
        self.text = text
        self.mapping = mapping
    }
}

/// 预编译映射的正则脱敏器：一次性扫描替换，避免大案卷分账时对每段文本反复循环全部代号。
public struct PrivacyMasker: Sendable {
    private let codeByOriginal: [String: String]
    private let regex: NSRegularExpression?

    public init(mapping: [String: String]) {
        var dict: [String: String] = [:]
        for (code, original) in mapping where original.count >= 2 && original != code {
            if dict[original] == nil { dict[original] = code }
        }
        self.codeByOriginal = dict
        let pattern = dict.keys
            .sorted { $0.count > $1.count }
            .map { NSRegularExpression.escapedPattern(for: $0) }
            .joined(separator: "|")
        self.regex = pattern.isEmpty ? nil : try? NSRegularExpression(pattern: pattern, options: [])
    }

    public func mask(_ text: String) -> String {
        guard !text.isEmpty, let regex else { return text }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        let matches = regex.matches(in: text, range: full)
        guard !matches.isEmpty else { return text }
        let mutable = NSMutableString(string: text)
        for match in matches.reversed() {
            let original = ns.substring(with: match.range)
            if let code = codeByOriginal[original] {
                mutable.replaceCharacters(in: match.range, with: code)
            }
        }
        return mutable as String
    }
}

public enum PrivacyGate {
    private static let companyPattern = try? NSRegularExpression(
        pattern: #"[\u4e00-\u9fa5A-Za-z0-9（）()·]{2,36}(?:有限责任公司|股份有限公司|有限公司|集团公司|公司|律师事务所|律师事务所分所|律所|商业银行|银行|支行|分行|合伙企业（有限合伙）|合伙企业|个体工商户)"#,
        options: []
    )
    private static let patterns: [(name: String, regex: NSRegularExpression?)] = [
        ("证件号", try? NSRegularExpression(pattern: #"\b[1-9]\d{5}(?:19|20)\d{2}(?:0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])\d{3}[\dXx]\b"#, options: [])),
        ("手机号", try? NSRegularExpression(pattern: #"(?<!\d)1[3-9]\d{9}(?!\d)"#, options: [])),
        ("银行卡号", try? NSRegularExpression(pattern: #"(?<!\d)\d{16,19}(?!\d)"#, options: [])),
        ("邮箱", try? NSRegularExpression(pattern: #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#, options: []))
    ]

    private static func code(for index: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        if index < letters.count { return "主体\(letters[index])" }
        return "主体\(index + 1)"
    }

    public static func redact(_ text: String, extraSensitive: [String] = []) -> PrivacyRedactionResult {
        guard !text.isEmpty else { return PrivacyRedactionResult(text: text, mapping: [:]) }
        var mapping: [String: String] = [:]
        var originalToCode: [String: String] = [:]
        var counter = 0
        var output = text

        func assignCode(_ original: String) -> String? {
            let key = original.trimmingCharacters(in: .whitespacesAndNewlines)
            guard key.count >= 2 else { return nil }
            if let existing = originalToCode[key] { return existing }
            // 避免把已经是代号的内容再次替换
            if key.hasPrefix("主体") && mapping.values.contains(key) { return nil }
            let c = code(for: counter)
            counter += 1
            mapping[c] = key
            originalToCode[key] = c
            return c
        }

        /// 一次性扫描并逆序替换所有匹配，避免对每个唯一名称反复扫描整篇大文本（O(N*M)）。
        func replaceMatches(in source: String, regex: NSRegularExpression, label: String = "") -> String {
            let ns = source as NSString
            let matches = regex.matches(in: source, range: NSRange(location: 0, length: ns.length))
            guard !matches.isEmpty else { return source }
            let mutable = NSMutableString(string: source)
            var replacements: [(NSRange, String)] = []
            for match in matches {
                let value = ns.substring(with: match.range)
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                if let c = assignCode(trimmed) {
                    replacements.append((match.range, c))
                } else if !label.isEmpty, trimmed.count >= 5 {
                    replacements.append((match.range, "【\(label)】"))
                }
            }
            for (range, replacement) in replacements.reversed() {
                mutable.replaceCharacters(in: range, with: replacement)
            }
            return mutable as String
        }

        // 1) 律师指定的敏感名称最优先（一次正则扫描替换）
        let extras = extraSensitive
            .flatMap { $0.components(separatedBy: CharacterSet(charactersIn: ",，、\n;；")) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 }
            .sorted { $0.count > $1.count }
        if !extras.isEmpty {
            let escaped = extras.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "|")
            if let regex = try? NSRegularExpression(pattern: escaped, options: []) {
                output = replaceMatches(in: output, regex: regex)
            }
        }

        // 2) 机构名称（一次扫描逆序替换）
        if let regex = companyPattern {
            output = replaceMatches(in: output, regex: regex)
        }

        // 3) 证件号、手机号、银行卡号、邮箱（每个类别一次扫描逆序替换）
        for (label, regex) in patterns {
            guard let regex else { continue }
            output = replaceMatches(in: output, regex: regex, label: label)
        }

        return PrivacyRedactionResult(text: output, mapping: mapping)
    }

    /// 批量脱敏：多份文件与案情共用同一套代号，便于后续报告还原与追加追问。
    public static func redactBatch(_ texts: [String], extraSensitive: [String] = []) -> (texts: [String], mapping: [String: String]) {
        guard texts.count > 1 else {
            if let only = texts.first {
                let result = redact(only, extraSensitive: extraSensitive)
                return ([result.text], result.mapping)
            }
            return ([], [:])
        }
        let marker = "\n__OPENLAWYER_FILE_BREAK_7F3A__\n"
        let joined = texts.joined(separator: marker)
        let result = redact(joined, extraSensitive: extraSensitive)
        let parts = result.text.components(separatedBy: marker)
        if parts.count == texts.count { return (parts, result.mapping) }
        // 极端情况下分隔符被改写，退化为逐份脱敏并在本地合并映射。
        var mapping: [String: String] = [:]
        var output: [String] = []
        for text in texts {
            let one = redact(text, extraSensitive: extraSensitive)
            output.append(one.text)
            for (code, original) in one.mapping where mapping[code] == nil { mapping[code] = original }
        }
        return (output, mapping)
    }

    /// 用已有映射把后续追问中的原文重新替换为代号，避免再次把真名发送给模型。
    public static func mask(_ text: String, mapping: [String: String]) -> String {
        guard !text.isEmpty, !mapping.isEmpty else { return text }
        return PrivacyMasker(mapping: mapping).mask(text)
    }

    public static func restore(_ text: String, mapping: [String: String]) -> String {
        guard !mapping.isEmpty else { return text }
        var output = text
        for (code, original) in mapping.sorted(by: { $0.key.count > $1.key.count }) {
            output = output.replacingOccurrences(of: code, with: original)
        }
        return output
    }

    public static func sensitiveSummary(mapping: [String: String]) -> String {
        if mapping.isEmpty { return "本次未识别到需脱敏的敏感主体（或已关闭脱敏）" }
        return "已在模型调用前脱敏 \(mapping.count) 项敏感信息（机构名 / 证件号 / 手机号 / 银行卡号 / 邮箱 / 指定名称）；模型上下文中只出现代号，生成结果已在本机还原真实名称。"
    }
}
