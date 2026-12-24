import Foundation
import UniformTypeIdentifiers

/// 读取聊天中律师上传的 Word / PDF / Excel / 文本文件为纯文本，供小媒等助理读取内容后输出文案。
enum DocumentAttachmentReader {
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
            raw = readXLSX(url)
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
        let limit = 80_000
        let truncated = text.count > limit
        return .success((String(text.prefix(limit)), truncated))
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

    private static func decodeXML(_ raw: String) -> String {
        var text = raw
        // 解码 &#65307; / &#xFF1B; 等数字字符引用（Excel 常把中文全角标点编码成数字实体）
        if let regex = try? NSRegularExpression(pattern: #"&#(x?[0-9A-Fa-f]+);"#, options: []) {
            let ns = text as NSString
            let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
            for match in matches.reversed() {
                let token = ns.substring(with: match.range(at: 1))
                let value: UInt32?
                if token.lowercased().hasPrefix("x") {
                    value = UInt32(token.dropFirst(), radix: 16)
                } else {
                    value = UInt32(token)
                }
                guard let value, let scalar = Unicode.Scalar(value) else { continue }
                if let range = Range(match.range, in: text) {
                    text.replaceSubrange(range, with: String(Character(scalar)))
                }
            }
        }
        return text.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&amp;", with: "&")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func readXLSX(_ url: URL) -> String? {
        // 共享字符串表
        var shared: [String] = []
        if let xml = unzipEntry(url, "xl/sharedStrings.xml"),
           let regex = try? NSRegularExpression(pattern: #"<si[^>]*>(.*?)</si>"#, options: [.dotMatchesLineSeparators]) {
            let ns = xml as NSString
            for match in regex.matches(in: xml, range: NSRange(location: 0, length: ns.length)) {
                let item = ns.substring(with: match.range(at: 1))
                let texts = matches(in: item, pattern: #"<t[^>]*>(.*?)</t>"#).map(decodeXML)
                shared.append(texts.joined())
            }
        }
        // 逐个工作表（优先 sheet1..sheetN 排序）
        var sheetNames: [String] = []
        if let xml = unzipEntry(url, "xl/workbook.xml") {
            sheetNames = matches(in: xml, pattern: #"<sheet[^>]*name="([^"]+)""#).map(decodeXML)
        }
        var output: [String] = []
        for index in 1...12 {
            guard let sheet = unzipEntry(url, "xl/worksheets/sheet\(index).xml") else { break }
            var rows: [String] = []
            if let rowRegex = try? NSRegularExpression(pattern: #"<row[^>]*>(.*?)</row>"#, options: [.dotMatchesLineSeparators]) {
                let ns = sheet as NSString
                for rowMatch in rowRegex.matches(in: sheet, range: NSRange(location: 0, length: ns.length)) {
                    let rowXML = ns.substring(with: rowMatch.range(at: 1))
                    var cells: [String] = []
                    if let cellRegex = try? NSRegularExpression(pattern: #"<c([^>]*)>(.*?)</c>"#, options: [.dotMatchesLineSeparators]) {
                        let rns = rowXML as NSString
                        for cell in cellRegex.matches(in: rowXML, range: NSRange(location: 0, length: rns.length)) {
                            let attrs = rns.substring(with: cell.range(at: 1))
                            let inner = rns.substring(with: cell.range(at: 2))
                            if attrs.contains(#"t="s""#), let v = matches(in: inner, pattern: #"<v[^>]*>(.*?)</v>"#).first, let idx = Int(v), shared.indices.contains(idx) {
                                cells.append(shared[idx])
                            } else if attrs.contains("inlineStr") {
                                cells.append(matches(in: inner, pattern: #"<t[^>]*>(.*?)</t>"#).map(decodeXML).joined())
                            } else if let v = matches(in: inner, pattern: #"<v[^>]*>(.*?)</v>"#).first {
                                cells.append(decodeXML(v))
                            }
                        }
                    }
                    if !cells.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                        rows.append(cells.joined(separator: " | "))
                    }
                }
            }
            if !rows.isEmpty {
                let title = index - 1 < sheetNames.count ? "【工作表：\(sheetNames[index - 1])】" : "【工作表 \(index)】"
                output.append(title + "\n" + rows.joined(separator: "\n"))
            }
        }
        return output.isEmpty ? nil : output.joined(separator: "\n\n")
    }

    private static func matches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        return regex.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { ns.substring(with: $0.range(at: 1)) }
    }
}

enum AttachmentReadError: Error {
    case message(String)
    var localizedDescription: String {
        switch self { case .message(let text): return text }
    }
}
