import Foundation
import UniformTypeIdentifiers

/// 读取聊天中律师上传的 Word / PDF / Excel / 文本文件为纯文本，供小媒等助理读取内容后输出文案。
enum DocumentAttachmentReader {
    private static let textLimit = 80_000

    static var allowedTypes: [UTType] {
        var types: [UTType] = [.pdf, .plainText, .spreadsheet, .rtf]
        for ext in ["docx", "doc", "xlsx", "xls", "csv", "md", "markdown"] {
            if let type = UTType(filenameExtension: ext), !types.contains(type) {
                types.append(type)
            }
        }
        return types
    }

    static func read(url: URL) -> Result<(text: String, truncated: Bool), AttachmentReadError> {
        let ext = url.pathExtension.lowercased()
        let raw: String?
        switch ext {
        case "xlsx":
            switch readXLSX(url, limit: textLimit) {
            case .success(let text):
                raw = text
            case .failure(let error):
                return .failure(error)
            }
        case "xls":
            return .failure(.message("暂不支持旧版 .xls，请另存为 .xlsx 或 .csv 后重新上传"))
        case "csv":
            raw = readPlainText(url)
        default:
            raw = ContractFileImporter.read(url)
        }
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return .failure(.message("未能从「\(url.lastPathComponent)」读取到可用文字"))
        }
        let truncated = text.count > textLimit
        return .success((String(text.prefix(textLimit)), truncated))
    }

    private static func readPlainText(_ url: URL) -> String? {
        if let text = try? String(contentsOf: url, encoding: .utf8) { return text }
        var encoding: String.Encoding = .utf8
        return try? String(contentsOf: url, usedEncoding: &encoding)
    }

    private static func decodeBytes(_ data: Data) -> String? {
        if let text = String(data: data, encoding: .utf8) { return text }
        if let text = String(data: data, encoding: .utf16) { return text }
        if let text = String(data: data, encoding: .utf16LittleEndian) { return text }
        if let text = String(data: data, encoding: .utf16BigEndian) { return text }
        return String(data: data, encoding: .isoLatin1)
    }

    private static func unzipEntryData(_ archive: URL, _ entry: String) -> Data? {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", archive.path, entry]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0, !data.isEmpty else { return nil }
            return data
        } catch {
            return nil
        }
    }

    private static func unzipEntries(_ archive: URL) -> [String] {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-Z1", archive.path]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = Pipe()
        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { return [] }
            return (decodeBytes(data) ?? "")
                .split(whereSeparator: { $0 == "\n" || $0 == "\r" })
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        } catch {
            return []
        }
    }

    private static func readXLSX(_ url: URL, limit: Int) -> Result<String, AttachmentReadError> {
        let entries = unzipEntries(url)
        guard !entries.isEmpty else {
            if let fallback = readXLSXFallbackText(url, limit: limit) {
                return .success(fallback)
            }
            return .failure(.message("「\(url.lastPathComponent)」不是标准 .xlsx 文件（可能是加密文件、旧版 .xls 改了扩展名或 HTML/XML 表格格式），请用 Excel/WPS 另存为 .xlsx 后重试"))
        }
        let lowerEntries = entries.map { $0.lowercased().replacingOccurrences(of: "\\", with: "/") }
        func findEntry(suffix: String) -> String? {
            let alternate = suffix.replacingOccurrences(of: "xl/", with: "")
            if let idx = lowerEntries.firstIndex(of: suffix) { return entries[idx] }
            if let idx = lowerEntries.firstIndex(where: { $0.hasSuffix("/" + suffix) }) { return entries[idx] }
            if let idx = lowerEntries.firstIndex(of: alternate) { return entries[idx] }
            if let idx = lowerEntries.firstIndex(where: { $0.hasSuffix("/" + alternate) }) { return entries[idx] }
            return nil
        }

        // 1) 共享字符串表（可选：部分 xlsx 使用 inlineStr）
        var shared: [String] = []
        if let entry = findEntry(suffix: "xl/sharedstrings.xml"),
           let data = unzipEntryData(url, entry),
           let xml = decodeBytes(data) {
            let parser = SharedStringsXMLParser()
            parser.parse(xml)
            shared = parser.strings
        }

        // 2) 工作表名称（可选）
        var sheetNames: [String] = []
        if let entry = findEntry(suffix: "xl/workbook.xml"),
           let data = unzipEntryData(url, entry),
           let xml = decodeBytes(data) {
            let parser = SheetNamesXMLParser()
            parser.parse(xml)
            sheetNames = parser.names
        }

        // 3) 工作表：不依赖固定小写 sheetN.xml，兼容命名空间前缀、内联字符串、共享字符串等变体。
        let sheetEntries = entries.enumerated().compactMap { index, entry -> (order: Int, name: String, entry: String)? in
            let lower = entry.lowercased().replacingOccurrences(of: "\\", with: "/")
            guard lower.hasPrefix("xl/worksheets/") || lower.hasPrefix("worksheets/") || lower.contains("/worksheets/") else { return nil }
            guard lower.hasSuffix(".xml"), !lower.contains("/_rels/"), !lower.contains("comments") else { return nil }
            let digits = entry.reversed().prefix(while: { $0.isNumber }).reversed()
            let order = Int(String(digits)) ?? (1000 + index)
            return (order, entry, entry)
        }.sorted { $0.order < $1.order }

        guard !sheetEntries.isEmpty else {
            if let fallback = readXLSXFallbackText(url, limit: limit) {
                return .success(fallback)
            }
            return .failure(.message("「\(url.lastPathComponent)」中没有找到工作表内容，文件可能已损坏或受密码保护"))
        }

        var output: [String] = []
        var outputCount = 0
        for (sheetIndex, item) in sheetEntries.enumerated() {
            guard let data = unzipEntryData(url, item.entry),
                  let xml = decodeBytes(data) else { continue }
            let parser = WorksheetXMLParser(shared: shared, limit: limit)
            parser.parse(xml)
            guard !parser.rows.isEmpty else { continue }
            let name = sheetIndex < sheetNames.count ? sheetNames[sheetIndex] : "工作表 \(sheetIndex + 1)"
            let block = "【工作表：\(name)】\n" + parser.rows.joined(separator: "\n")
            output.append(block)
            outputCount += block.count + 2
            if outputCount >= limit + 2_000 { break }
        }
        guard !output.isEmpty else {
            if let fallback = readXLSXFallbackText(url, limit: limit) {
                return .success(fallback)
            }
            return .failure(.message("「\(url.lastPathComponent)」中的工作表没有可读取的文字内容"))
        }
        return .success(output.joined(separator: "\n\n"))
    }

    // MARK: - Non-standard "xlsx" fallbacks (Excel often opens these transparently)

    private static func readXLSXFallbackText(_ url: URL, limit: Int) -> String? {
        guard let data = try? Data(contentsOf: url), let raw = decodeBytes(data) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lower = trimmed.lowercased()
        if lower.contains("<table") || lower.contains("<tr") {
            if let html = parseHTMLTable(trimmed, limit: limit) { return html }
        }
        if lower.contains("<workbook") || (lower.contains("<worksheet") && lower.contains("<row")) {
            if let xml = parseXMLSpreadsheet(trimmed, limit: limit) { return xml }
        }
        if !trimmed.hasPrefix("<"), trimmed.contains("\t") || trimmed.contains(",") {
            return String(trimmed.prefix(limit))
        }
        return nil
    }

    private static let htmlRowRegex = try! NSRegularExpression(pattern: #"<tr[^>]*>(.*?)</tr>"#, options: [.caseInsensitive, .dotMatchesLineSeparators])
    private static let htmlCellRegex = try! NSRegularExpression(pattern: #"<t[dh][^>]*>(.*?)</t[dh]>"#, options: [.caseInsensitive, .dotMatchesLineSeparators])
    private static let htmlTagRegex = try! NSRegularExpression(pattern: #"<[^>]+>"#)
    private static let htmlEntityRegex = try! NSRegularExpression(pattern: #"&(#x[0-9A-Fa-f]+|#[0-9]+|nbsp|lt|gt|quot|apos|amp);"#)

    private static func decodeHTMLEntities(_ raw: String) -> String {
        let ns = raw as NSString
        let matches = htmlEntityRegex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return raw }
        var result = ""
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            }
            let token = ns.substring(with: match.range(at: 1))
            switch token.lowercased() {
            case "nbsp": result.append(" ")
            case "lt": result.append("<")
            case "gt": result.append(">")
            case "quot": result.append("\"")
            case "apos": result.append("'")
            case "amp": result.append("&")
            default:
                let value: UInt32?
                if token.lowercased().hasPrefix("#x") { value = UInt32(token.dropFirst(2), radix: 16) }
                else if token.hasPrefix("#") { value = UInt32(token.dropFirst()) }
                else { value = nil }
                if let value, let scalar = Unicode.Scalar(value), value != 0 { result.append(Character(scalar)) }
                else { result += ns.substring(with: match.range) }
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length { result += ns.substring(with: NSRange(location: cursor, length: ns.length - cursor)) }
        return result
    }

    private static func stripHTML(_ raw: String) -> String {
        let noBreak = raw.replacingOccurrences(of: #"(?i)<br\s*/?>"#, with: "\n", options: .regularExpression)
        let noTags = htmlTagRegex.stringByReplacingMatches(in: noBreak, range: NSRange(location: 0, length: (noBreak as NSString).length), withTemplate: "")
        return decodeHTMLEntities(noTags)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func parseHTMLTable(_ html: String, limit: Int) -> String? {
        let ns = html as NSString
        var lines: [String] = []
        var total = 0
        for row in htmlRowRegex.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
            let rowHTML = ns.substring(with: row.range(at: 1))
            let rns = rowHTML as NSString
            let cells = htmlCellRegex.matches(in: rowHTML, range: NSRange(location: 0, length: rns.length))
                .map { stripHTML(rns.substring(with: $0.range(at: 1))) }
            guard !cells.allSatisfy({ $0.isEmpty }) else { continue }
            let line = cells.joined(separator: " | ")
            lines.append(line)
            total += line.count + 1
            if total >= limit + 2_000 { break }
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    private static func parseXMLSpreadsheet(_ xml: String, limit: Int) -> String? {
        let parser = Spreadsheet2003XMLParser(limit: limit)
        parser.parse(xml)
        return parser.rows.isEmpty ? nil : parser.rows.joined(separator: "\n")
    }
}

// MARK: - XML parsers

private func localXMLName(_ name: String) -> String {
    if let colon = name.lastIndex(of: ":") {
        return String(name[name.index(after: colon)...])
    }
    return name
}

private class BaseXMLParser: NSObject, XMLParserDelegate {
    var parseError: String?

    func parse(_ xml: String) {
        guard let data = xml.data(using: .utf8) else { return }
        let parser = XMLParser(data: data)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        if !parser.parse() {
            parseError = parser.parserError?.localizedDescription
        }
    }
}

private final class SharedStringsXMLParser: BaseXMLParser {
    var strings: [String] = []
    private var current = ""
    private var inItem = false
    private var inText = false
    private var phoneticDepth = 0

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = localXMLName(elementName)
        if name == "si" {
            inItem = true
            current = ""
            phoneticDepth = 0
        } else if inItem, name == "rPh" {
            phoneticDepth += 1
        } else if inItem, name == "t", phoneticDepth == 0 {
            inText = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inItem, inText { current += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = localXMLName(elementName)
        if name == "t" {
            inText = false
        } else if name == "rPh", phoneticDepth > 0 {
            phoneticDepth -= 1
        } else if name == "si" {
            strings.append(current)
            current = ""
            inItem = false
            inText = false
        }
    }
}

private final class SheetNamesXMLParser: BaseXMLParser {
    var names: [String] = []

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        guard localXMLName(elementName) == "sheet" else { return }
        if let name = attributeDict["name"], !name.isEmpty {
            names.append(name)
        }
    }
}

private final class WorksheetXMLParser: BaseXMLParser {
    let shared: [String]
    let limit: Int
    var rows: [String] = []
    private var outputCount = 0
    private var inRow = false
    private var rowCells: [String] = []
    private var cellType = ""
    private var cellValue = ""
    private var inlineText = ""
    private var inValue = false
    private var inInlineText = false
    private var inCell = false
    private var phoneticDepth = 0

    init(shared: [String], limit: Int) {
        self.shared = shared
        self.limit = limit
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = localXMLName(elementName)
        if name == "row" {
            inRow = true
            rowCells = []
        } else if inRow, name == "c" {
            inCell = true
            cellType = attributeDict["t"]?.lowercased() ?? ""
            cellValue = ""
            inlineText = ""
            phoneticDepth = 0
        } else if inCell, name == "v" {
            inValue = true
        } else if inCell, name == "rPh" {
            phoneticDepth += 1
        } else if inCell, name == "t", phoneticDepth == 0 {
            inInlineText = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inValue {
            cellValue += string
        } else if inInlineText {
            inlineText += string
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = localXMLName(elementName)
        if name == "v" {
            inValue = false
        } else if name == "rPh", phoneticDepth > 0 {
            phoneticDepth -= 1
        } else if name == "t" {
            inInlineText = false
        } else if name == "c", inCell {
            let value: String
            if cellType == "s" {
                let rawIndex = cellValue.trimmingCharacters(in: .whitespacesAndNewlines)
                if let index = Int(rawIndex), shared.indices.contains(index) {
                    value = shared[index]
                } else {
                    value = ""
                }
            } else if cellType == "inlinestr" {
                value = inlineText
            } else if cellType == "b" {
                value = cellValue.trimmingCharacters(in: .whitespacesAndNewlines) == "1" ? "TRUE" : "FALSE"
            } else {
                value = cellValue
            }
            rowCells.append(value.trimmingCharacters(in: .whitespacesAndNewlines))
            inCell = false
            inValue = false
            inInlineText = false
            phoneticDepth = 0
        } else if name == "row" {
            inRow = false
            if !rowCells.allSatisfy({ $0.isEmpty }) {
                let line = rowCells.joined(separator: " | ")
                rows.append(line)
                outputCount += line.count + 1
                if outputCount >= limit + 2_000 {
                    parser.abortParsing()
                }
            }
        }
    }
}

private final class Spreadsheet2003XMLParser: BaseXMLParser {
    let limit: Int
    var rows: [String] = []
    private var outputCount = 0
    private var currentRow: [String] = []
    private var currentCell = ""
    private var inData = false

    init(limit: Int) { self.limit = limit }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let name = localXMLName(elementName).lowercased()
        if name == "row" {
            currentRow = []
        } else if name == "cell" {
            currentCell = ""
        } else if name == "data" {
            inData = true
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if inData { currentCell += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let name = localXMLName(elementName).lowercased()
        if name == "data" {
            inData = false
        } else if name == "cell" {
            currentRow.append(currentCell.trimmingCharacters(in: .whitespacesAndNewlines))
        } else if name == "row" {
            if !currentRow.allSatisfy({ $0.isEmpty }) {
                let line = currentRow.joined(separator: " | ")
                rows.append(line)
                outputCount += line.count + 1
                if outputCount >= limit + 2_000 { parser.abortParsing() }
            }
            currentRow = []
        }
    }
}

enum AttachmentReadError: Error {
    case message(String)
    var localizedDescription: String {
        switch self { case .message(let text): return text }
    }
}
