import Foundation

/// 阅卷文档中的一个段落/章节摘要，用于右侧「段落分析与跳转」面板。
struct EvidenceSectionSummary: Identifiable, Hashable {
    let id: String
    let index: Int
    let title: String
    let summary: String
    let range: NSRange
    let anchorRange: NSRange
    let paragraphCount: Int
    let charCount: Int
    let hasChanges: Bool
}

enum EvidenceDocumentAnalyzer {
    private struct RawSection {
        var heading: String?
        var bodyLines: [String] = []
        var startLocation: Int = 0
        var anchorRange: NSRange = NSRange(location: 0, length: 0)
    }

    private static let numberedHeadingPatterns: [NSRegularExpression] = [
        #"^[一二三四五六七八九十百]+[、.．]\s*.+"#,
        #"^[（(][一二三四五六七八九十百]+[）)]\s*.+"#,
        #"^第[一二三四五六七八九十百零0-9]+[章节部分]\s*.+"#,
        #"^\d+[、.．]\s*[^\d].{0,28}$"#
    ].compactMap { try? NSRegularExpression(pattern: $0) }

    private static let listPrefixRegex = try? NSRegularExpression(pattern: #"^\s*(?:[-•·*]\s+|\d+[.)、．]\s*)"#)

    static func sections(from text: String, changedRanges: [NSRange] = []) -> [EvidenceSectionSummary] {
        let nsText = text as NSString
        let totalLength = nsText.length
        guard totalLength > 0 else { return [] }

        var rawSections: [RawSection] = []
        var current = RawSection()
        var hasContent = false
        var location = 0

        func flush(endLocation: Int) {
            guard hasContent else { return }
            let bodyLines = current.bodyLines.filter {
                !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            let finalEnd = max(endLocation, current.startLocation)
            let range = NSRange(location: current.startLocation, length: max(0, finalEnd - current.startLocation))
            let title: String
            if let heading = current.heading, !heading.isEmpty {
                title = heading
            } else {
                title = bodyLines.first.map { String($0.prefix(24)) } ?? "文档开头"
            }
            let anchor = current.anchorRange.length > 0
                ? current.anchorRange
                : NSRange(location: current.startLocation, length: min(1, max(1, range.length)))
            rawSections.append(RawSection(
                heading: title,
                bodyLines: bodyLines,
                startLocation: current.startLocation,
                anchorRange: anchor
            ))
            _ = range
            current = RawSection()
            hasContent = false
        }

        while location < totalLength {
            let lineRange = nsText.lineRange(for: NSRange(location: location, length: 0))
            let rawLine = nsText.substring(with: lineRange)
            let line = rawLine.trimmingCharacters(in: .newlines)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let contentLength = (trimmed as NSString).length
            let lineEnd = NSMaxRange(lineRange)

            if trimmed.isEmpty {
                location = lineEnd
                continue
            }

            if let heading = headingText(from: trimmed) {
                if hasContent {
                    flush(endLocation: lineRange.location)
                }
                current = RawSection(
                    heading: heading,
                    bodyLines: [],
                    startLocation: lineRange.location,
                    anchorRange: NSRange(location: lineRange.location, length: max(1, contentLength))
                )
                hasContent = true
            } else {
                if !hasContent {
                    current = RawSection(
                        heading: nil,
                        bodyLines: [],
                        startLocation: lineRange.location,
                        anchorRange: NSRange(location: lineRange.location, length: max(1, min(contentLength, 60)))
                    )
                    hasContent = true
                }
                current.bodyLines.append(trimmed)
            }
            location = lineEnd
        }
        if hasContent {
            flush(endLocation: totalLength)
        }

        // 没有识别到标题时，按空行/段落切分为最多 12 个段落摘要。
        if rawSections.count <= 1 {
            let paragraphSections = splitByParagraphs(text: text, changedRanges: changedRanges)
            if !paragraphSections.isEmpty {
                return paragraphSections
            }
        }

        let nonEmptySections = rawSections.filter { !$0.bodyLines.isEmpty }
        let targetSections = nonEmptySections.isEmpty ? rawSections : nonEmptySections
        var result: [EvidenceSectionSummary] = []
        for (offset, raw) in targetSections.enumerated() {
            let nextStart = offset + 1 < targetSections.count ? targetSections[offset + 1].startLocation : totalLength
            let range = NSRange(location: raw.startLocation, length: max(0, nextStart - raw.startLocation))
            let title = raw.heading ?? "文档开头"
            let bodyText = raw.bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            let summary = makeSummary(from: bodyText)
            let paragraphCount = countParagraphs(in: bodyText)
            let charCount = ((nsText.substring(with: range)) as NSString)
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .count
            let hasChanges = intersects(range: range, with: changedRanges)
            result.append(EvidenceSectionSummary(
                id: "section-\(offset)-\(title.prefix(12))",
                index: offset + 1,
                title: title,
                summary: summary,
                range: range,
                anchorRange: clamp(raw.anchorRange, to: totalLength),
                paragraphCount: paragraphCount,
                charCount: charCount,
                hasChanges: hasChanges
            ))
        }
        return result
    }

    private static func headingText(from trimmed: String) -> String? {
        guard trimmed.count <= 60 else { return nil }
        if trimmed.hasPrefix("|") || trimmed.hasPrefix("-") || trimmed.hasPrefix("•") || trimmed.hasPrefix("*") && !trimmed.hasPrefix("**") {
            return nil
        }
        if trimmed.hasPrefix("#") {
            let cleaned = trimmed.replacingOccurrences(of: "^#+\\s*", with: "", options: .regularExpression)
            return cleaned.isEmpty ? nil : cleaned
        }
        if trimmed.contains("。") || trimmed.contains("；") {
            return nil
        }
        let ns = trimmed as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        let numbered = numberedHeadingPatterns.contains { regex in
            regex.firstMatch(in: trimmed, range: fullRange) != nil
        }
        if numbered {
            // 避免把带逗号/冒号的长句误判为标题
            if trimmed.count <= 42 { return trimmed }
        }
        // 短标题行，例如「时间轴」「证据清单」「案件基本情况」
        let hasSentencePunctuation = trimmed.contains("，") || trimmed.contains(",") || trimmed.contains("：") || trimmed.contains(":")
        if trimmed.count <= 22, !hasSentencePunctuation, !trimmed.contains("|") {
            return trimmed
        }
        return nil
    }

    private static func splitByParagraphs(text: String, changedRanges: [NSRange]) -> [EvidenceSectionSummary] {
        let ns = text as NSString
        let totalLength = ns.length
        var result: [EvidenceSectionSummary] = []
        var location = 0
        var paragraphIndex = 0
        while location < totalLength && result.count < 12 {
            // 跳过空行
            while location < totalLength {
                let line = ns.lineRange(for: NSRange(location: location, length: 0))
                let content = ns.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
                if !content.isEmpty { break }
                location = NSMaxRange(line)
            }
            guard location < totalLength else { break }
            let start = location
            var end = location
            while end < totalLength {
                let line = ns.lineRange(for: NSRange(location: end, length: 0))
                let content = ns.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines)
                if content.isEmpty { break }
                end = NSMaxRange(line)
            }
            if end <= start { break }
            let range = NSRange(location: start, length: end - start)
            let body = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
            paragraphIndex += 1
            let firstLine = body.components(separatedBy: .newlines).first ?? body
            let title = String(firstLine.prefix(22))
            result.append(EvidenceSectionSummary(
                id: "paragraph-\(paragraphIndex)",
                index: paragraphIndex,
                title: title.isEmpty ? "第 \(paragraphIndex) 段" : title,
                summary: makeSummary(from: body),
                range: range,
                anchorRange: NSRange(location: start, length: min(max(1, (firstLine as NSString).length), max(1, range.length))),
                paragraphCount: 1,
                charCount: body.count,
                hasChanges: intersects(range: range, with: changedRanges)
            ))
            location = end
        }
        return result
    }

    private static func makeSummary(from body: String) -> String {
        let lines = body.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return "本段暂无正文内容" }
        var picked: [String] = []
        for raw in lines {
            var line = raw
            if let regex = listPrefixRegex {
                let range = NSRange(location: 0, length: (line as NSString).length)
                if let match = regex.firstMatch(in: line, range: range) {
                    line = (line as NSString).replacingCharacters(in: match.range, with: "")
                }
            }
            line = line.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }
            // 跳过表格分隔行
            if line.replacingOccurrences(of: "|", with: "").trimmingCharacters(in: .whitespaces).allSatisfy({ $0 == "-" || $0 == ":" || $0 == " " }) {
                continue
            }
            // 表格行压缩连续空格分隔符
            line = line.replacingOccurrences(of: "\\s*\\|\\s*", with: " ｜ ", options: .regularExpression)
            picked.append(line)
            if picked.joined(separator: "；").count >= 90 { break }
            if picked.count >= 3 { break }
        }
        let text = picked.joined(separator: "；")
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return "本段暂无正文内容" }
        return clean.count > 120 ? String(clean.prefix(120)) + "…" : clean
    }

    private static func countParagraphs(in body: String) -> Int {
        let lines = body.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return max(1, lines.count)
    }

    private static func intersects(range: NSRange, with changedRanges: [NSRange]) -> Bool {
        for changed in changedRanges where changed.length > 0 {
            if NSIntersectionRange(range, changed).length > 0 { return true }
        }
        return false
    }

    private static func clamp(_ range: NSRange, to length: Int) -> NSRange {
        let location = min(max(0, range.location), length)
        let maxLength = max(0, length - location)
        let safeLength = min(max(0, range.length), maxLength)
        return NSRange(location: location, length: safeLength)
    }
}
