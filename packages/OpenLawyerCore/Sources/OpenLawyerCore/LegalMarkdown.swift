import Foundation

public struct LegalMarkdownItem: Equatable, Sendable {
    public let marker: String
    public let text: String

    public init(marker: String, text: String) {
        self.marker = marker
        self.text = text
    }
}

public enum LegalMarkdownBlock: Equatable, Sendable {
    case heading(level: Int, text: String)
    case paragraph(String)
    case list([LegalMarkdownItem])
    case quote(String)
    case code(String)
    case table([[String]])
    case divider
}

/// Lightweight block parser for legal SKILL.md / EXPERT.md documents.
/// It covers headings, paragraphs, lists, quotes, fenced code, simple tables
/// and horizontal rules so macOS and iOS can share the same structure.
public enum LegalMarkdownParser {
    public static func parse(_ raw: String) -> [LegalMarkdownBlock] {
        let lines = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .components(separatedBy: "\n")
        var blocks: [LegalMarkdownBlock] = []
        var index = 0

        func trimmedLine(_ i: Int) -> String {
            lines[i].trimmingCharacters(in: .whitespaces)
        }

        func isFence(_ line: String) -> Bool {
            line.hasPrefix("```") || line.hasPrefix("~~~")
        }

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                index += 1
                continue
            }

            if isFence(trimmed) {
                let fence = trimmed.hasPrefix("```") ? "```" : "~~~"
                index += 1
                var codeLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    if candidate.hasPrefix(fence) {
                        index += 1
                        break
                    }
                    codeLines.append(lines[index])
                    index += 1
                }
                blocks.append(.code(codeLines.joined(separator: "\n")))
                continue
            }

            if let heading = headingParts(trimmed) {
                blocks.append(.heading(level: heading.level, text: heading.text))
                index += 1
                continue
            }

            if trimmed == "---" || trimmed == "***" || trimmed == "___" {
                blocks.append(.divider)
                index += 1
                continue
            }

            if trimmed.hasPrefix("|") {
                var rows: [[String]] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    guard candidate.hasPrefix("|") else { break }
                    let cells = tableCells(candidate)
                    if !isTableSeparator(cells) {
                        rows.append(cells)
                    }
                    index += 1
                }
                if !rows.isEmpty {
                    blocks.append(.table(rows))
                }
                continue
            }

            if trimmed.hasPrefix(">") {
                var quoteLines: [String] = []
                while index < lines.count {
                    let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                    guard candidate.hasPrefix(">") else { break }
                    var content = String(candidate.dropFirst())
                    if content.hasPrefix(" ") { content.removeFirst() }
                    quoteLines.append(content)
                    index += 1
                }
                blocks.append(.quote(joinParagraphLines(quoteLines)))
                continue
            }

            if let firstItem = listItem(from: lines[index]) {
                var items: [LegalMarkdownItem] = [firstItem]
                index += 1
                while index < lines.count {
                    let candidateRaw = lines[index]
                    let candidate = candidateRaw.trimmingCharacters(in: .whitespaces)
                    if candidate.isEmpty { break }
                    if let item = listItem(from: candidateRaw) {
                        items.append(item)
                        index += 1
                    } else if candidateRaw.hasPrefix("  ") || candidateRaw.hasPrefix("\t") {
                        let last = items.removeLast()
                        let joined = joinParagraphLines([last.text, candidate])
                        items.append(LegalMarkdownItem(marker: last.marker, text: joined))
                        index += 1
                    } else {
                        break
                    }
                }
                blocks.append(.list(items))
                continue
            }

            var paragraphLines: [String] = []
            while index < lines.count {
                let candidate = lines[index].trimmingCharacters(in: .whitespaces)
                if candidate.isEmpty { break }
                if !paragraphLines.isEmpty && isBlockStart(candidate) { break }
                paragraphLines.append(candidate)
                index += 1
            }
            if paragraphLines.isEmpty {
                blocks.append(.paragraph(trimmed))
                index += 1
            } else {
                blocks.append(.paragraph(joinParagraphLines(paragraphLines)))
            }
        }
        return blocks
}

private static func headingParts(_ trimmed: String) -> (level: Int, text: String)? {
    let hashes = trimmed.prefix(while: { $0 == "#" }).count
    guard hashes >= 1, hashes <= 4 else { return nil }
    let remainder = trimmed.dropFirst(hashes)
    guard remainder.hasPrefix(" ") else { return nil }
    let text = remainder.trimmingCharacters(in: .whitespaces)
    guard !text.isEmpty else { return nil }
    return (hashes, text)
    }

    private static func isBlockStart(_ trimmed: String) -> Bool {
        if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") { return true }
        if trimmed.hasPrefix("|") || trimmed.hasPrefix(">") { return true }
        if trimmed == "---" || trimmed == "***" || trimmed == "___" { return true }
        if headingParts(trimmed) != nil { return true }
        if listItem(from: trimmed) != nil { return true }
        return false
    }

    private static func listItem(from rawLine: String) -> LegalMarkdownItem? {
        let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
        for prefix in ["- ", "* ", "+ ", "• "] {
            if trimmed.hasPrefix(prefix) {
                let text = String(trimmed.dropFirst(prefix.count))
                return LegalMarkdownItem(marker: "•", text: text)
            }
        }
        guard let range = trimmed.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) else {
            return nil
        }
        let marker = String(trimmed[..<range.upperBound]).trimmingCharacters(in: .whitespaces)
        let text = String(trimmed[range.upperBound...])
        return LegalMarkdownItem(marker: marker, text: text)
    }

    private static func tableCells(_ line: String) -> [String] {
        var body = line.trimmingCharacters(in: .whitespaces)
        if body.hasPrefix("|") { body.removeFirst() }
        if body.hasSuffix("|") { body.removeLast() }
        // 保留转义竖线，避免被拆成多列
        let placeholder = "\u{0001}"
        body = body.replacingOccurrences(of: "\\|", with: placeholder)
        return body.split(separator: "|", omittingEmptySubsequences: false).map { cell in
            String(cell).replacingOccurrences(of: placeholder, with: "|")
                .trimmingCharacters(in: .whitespaces)
        }
    }

    private static func isTableSeparator(_ cells: [String]) -> Bool {
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            let compact = cell.replacingOccurrences(of: " ", with: "")
            return !compact.isEmpty && compact.allSatisfy { $0 == "-" || $0 == ":" }
        }
    }

    private static func joinParagraphLines(_ lines: [String]) -> String {
        var result = ""
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            if let last = result.last, let first = trimmed.first,
               isASCIIAlnum(last), isASCIIAlnum(first) {
                result += " "
            }
            result += trimmed
        }
        return result
    }

    private static func isASCIIAlnum(_ character: Character) -> Bool {
        guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else { return false }
        return (scalar.value >= 48 && scalar.value <= 57)
            || (scalar.value >= 65 && scalar.value <= 90)
            || (scalar.value >= 97 && scalar.value <= 122)
    }
}
