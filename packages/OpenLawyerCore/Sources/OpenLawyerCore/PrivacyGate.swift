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

        // 1) 律师指定的敏感名称最优先
        let extras = extraSensitive
            .flatMap { $0.components(separatedBy: CharacterSet(charactersIn: ",，、\n;；")) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 }
            .sorted { $0.count > $1.count }
        for name in extras {
            if let c = assignCode(name) {
                output = output.replacingOccurrences(of: name, with: c)
            }
        }

        // 2) 机构名称
        if let regex = companyPattern {
            let ns = output as NSString
            let matches = regex.matches(in: output, range: NSRange(location: 0, length: ns.length))
            var found: [String] = []
            for m in matches {
                let value = ns.substring(with: m.range).trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { found.append(value) }
            }
            // 避免匹配到已有代号，按长度从长到短替换，防止短名先替换破坏长名
            for name in Set(found).sorted(by: { $0.count > $1.count }) {
                if mapping.values.contains(name) { continue }
                if let c = assignCode(name) {
                    output = output.replacingOccurrences(of: name, with: c)
                }
            }
        }

        // 3) 证件号、手机号、银行卡号、邮箱
        for (label, regex) in patterns {
            guard let regex else { continue }
            let ns = output as NSString
            let matches = regex.matches(in: output, range: NSRange(location: 0, length: ns.length))
            var values: [String] = []
            for m in matches {
                let value = ns.substring(with: m.range)
                if !value.isEmpty { values.append(value) }
            }
            for value in Set(values).sorted(by: { $0.count > $1.count }) {
                if mapping.values.contains(value) { continue }
                if let c = assignCode(value) {
                    output = output.replacingOccurrences(of: value, with: c)
                } else if value.count >= 5 {
                    // 长度不足时代号化仍保留类别提示
                    let placeholder = "【\(label)】"
                    output = output.replacingOccurrences(of: value, with: placeholder)
                }
            }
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
        var output = text
        for (code, original) in mapping.sorted(by: { $0.value.count > $1.value.count }) {
            guard original.count >= 2, original != code else { continue }
            output = output.replacingOccurrences(of: original, with: code)
        }
        return output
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
