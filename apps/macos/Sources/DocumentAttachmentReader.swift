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
            raw = readXLSX(url, limit: textLimit)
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

    private static func unzipEntry(_ archive: URL, _ entry: String) -> String? {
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
            return String(data: data, encoding: .utf8)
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
            return (String(data: data, encoding: .utf8) ?? "")
                .split(separator: "\n")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        } catch {
            return []
        }
    }

    // 预编译正则，避免多单元格 Excel 每格重复编译导致读取卡死。
    private static let entityRegex = try! NSRegularExpression(pattern: #"&(#x[0-9A-Fa-f]+|#[0-9]+|lt|gt|quot|apos|amp);"#)
    private static let sharedItemRegex = try! NSRegularExpression(pattern: #"<si[^>]*>(.*?)</si>"#, options: [.dotMatchesLineSeparators])
    private static let textNodeRegex = try! NSRegularExpression(pattern: #"<t[^>]*>(.*?)</t>"#, options: [.dotMatchesLineSeparators])
    private static let sheetNameRegex = try! NSRegularExpression(pattern: #"<sheet[^>]*name="([^"]+)""#)
    private static let rowRegex = try! NSRegularExpression(pattern: #"<row[^>]*>(.*?)</row>"#, options: [.dotMatchesLineSeparators])
    private static let cellRegex = try! NSRegularExpression(pattern: #"<c([^>]*)>(.*?)</c>"#, options: [.dotMatchesLineSeparators])
    private static let valueRegex = try! NSRegularExpression(pattern: #"<v[^>]*>(.*?)</v>"#, options: [.dotMatchesLineSeparators])
    private static let sheetEntryRegex = try! NSRegularExpression(pattern: #"^xl/worksheets/sheet(\d+)\.xml$"#)

    private static func decodeXML(_ raw: String) -> String {
        guard raw.contains("&") else {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        let ns = raw as NSString
        let matches = entityRegex.matches(in: raw, range: NSRange(location: 0, length: ns.length))
        if matches.isEmpty {
            return raw.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var result = String()
        result.reserveCapacity(raw.count)
        var cursor = 0
        for match in matches {
            if match.range.location > cursor {
                result += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
            }
            let token = ns.substring(with: match.range(at: 1))
            switch token {
            case "lt": result.append("<")
            case "gt": result.append(">")
            case "quot": result.append("\"")
            case "apos": result.append("'")
            case "amp": result.append("&")
            default:
                let value: UInt32?
                if token.hasPrefix("#x") || token.hasPrefix("#X") {
                    value = UInt32(token.dropFirst(2), radix: 16)
                } else if token.hasPrefix("#") {
                    value = UInt32(token.dropFirst())
                } else {
                    value = nil
                }
                if let value, let scalar = Unicode.Scalar(value), value != 0 {
                    result.append(Character(scalar))
                } else {
                    result += ns.substring(with: match.range)
                }
            }
            cursor = match.range.location + match.range.length
        }
        if cursor < ns.length {
            result += ns.substring(with: NSRange(location: cursor, length: ns.length - cursor))
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func captures(_ regex: NSRegularExpression, in text: String) -> [String] {
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range(at: 1)) }
    }

    private static func readXLSX(_ url: URL, limit: Int) -> String? {
        var shared: [String] = []
        if let xml = unzipEntry(url, "xl/sharedStrings.xml") {
            let ns = xml as NSString
            for match in sharedItemRegex.matches(in: xml, range: NSRange(location: 0, length: ns.length)) {
                let item = ns.substring(with: match.range(at: 1))
                let texts = captures(textNodeRegex, in: item).map(decodeXML)
                shared.append(texts.joined())
            }
        }
        var sheetNames: [String] = []
        if let xml = unzipEntry(url, "xl/workbook.xml") {
            sheetNames = captures(sheetNameRegex, in: xml).map(decodeXML)
        }
        // 一次列出压缩包内的工作表，避免为不存在的工作表反复启动 unzip。
        var sheetEntries: [(index: Int, entry: String)] = []
        for entry in unzipEntries(url) {
            guard let match = sheetEntryRegex.firstMatch(in: entry, range: NSRange(location: 0, length: (entry as NSString).length)),
                  let range = Range(match.range(at: 1), in: entry),
                  let index = Int(entry[range]) else { continue }
            sheetEntries.append((index, entry))
        }
        sheetEntries.sort { $0.index < $1.index }

        var output: [String] = []
        var outputCount = 0
        for item in sheetEntries {
            guard item.index <= 12, let sheet = unzipEntry(url, item.entry) else { continue }
            var rows: [String] = []
            let ns = sheet as NSString
            for rowMatch in rowRegex.matches(in: sheet, range: NSRange(location: 0, length: ns.length)) {
                let rowXML = ns.substring(with: rowMatch.range(at: 1))
                var cells: [String] = []
                let rns = rowXML as NSString
                for cell in cellRegex.matches(in: rowXML, range: NSRange(location: 0, length: rns.length)) {
                    let attrs = rns.substring(with: cell.range(at: 1))
                    let inner = rns.substring(with: cell.range(at: 2))
                    if attrs.contains(#"t="s""#),
                       let v = captures(valueRegex, in: inner).first,
                       let idx = Int(v), shared.indices.contains(idx) {
                        cells.append(shared[idx])
                    } else if attrs.contains("inlineStr") {
                        cells.append(captures(textNodeRegex, in: inner).map(decodeXML).joined())
                    } else if let v = captures(valueRegex, in: inner).first {
                        cells.append(decodeXML(v))
                    }
                }
                if !cells.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                    let line = cells.joined(separator: " | ")
                    rows.append(line)
                    outputCount += line.count + 1
                    if outputCount >= limit + 2_000 {
                        break
                    }
                }
            }
            if !rows.isEmpty {
                let title = item.index - 1 < sheetNames.count ? "【工作表：\(sheetNames[item.index - 1])】" : "【工作表 \(item.index)】"
                output.append(title + "\n" + rows.joined(separator: "\n"))
            }
            if outputCount >= limit + 2_000 { break }
        }
        return output.isEmpty ? nil : output.joined(separator: "\n\n")
    }
}

enum AttachmentReadError: Error {
    case message(String)
    var localizedDescription: String {
        switch self { case .message(let text): return text }
    }
}
