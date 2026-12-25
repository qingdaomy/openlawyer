import AppKit
import PDFKit
import UniformTypeIdentifiers

enum ContractFileImporter {
    static var allowedTypes: [UTType] {
        var types: [UTType] = [.pdf, .plainText, .rtf, .text]
        if let docx = UTType(filenameExtension: "docx") { types.append(docx) }
        if let doc = UTType(filenameExtension: "doc") { types.append(doc) }
        if let md = UTType(filenameExtension: "md") { types.append(md) }
        return types
    }

    enum PDFReadResult {
        case success(String)
        case passwordRequired
        case wrongPassword
        case noText
        case unreadable
        case cancelled
    }

    /// 解析 PDF；加密 PDF 需提供密码。可区分未提供密码、密码错误与无文字层（扫描件）。
    static func readPDF(_ url: URL, password: String? = nil, isCancelled: () -> Bool = { false }) -> PDFReadResult {
        if isCancelled() { return .cancelled }
        guard let document = PDFDocument(url: url) else { return .unreadable }
        if document.isLocked {
            guard let password = password?.trimmingCharacters(in: .whitespacesAndNewlines), !password.isEmpty else {
                return .passwordRequired
            }
            guard document.unlock(withPassword: password) else { return .wrongPassword }
        }
        var parts: [String] = []
        for index in 0..<document.pageCount {
            if isCancelled() { return .cancelled }
            if let text = document.page(at: index)?.string, !text.isEmpty {
                parts.append(text)
            }
        }
        guard let cleaned = cleanup(parts.joined(separator: "\n")), isMeaningfulPDFText(cleaned) else { return .noText }
        return .success(cleaned)
    }

    /// 识别只有水印/页码文字层的扫描件 PDF：重复出现少量相同行时视为没有有效正文，改走 OCR。
    private static func isMeaningfulPDFText(_ text: String) -> Bool {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return false }
        if lines.count < 12 { return text.count >= 10 }
        let unique = Set(lines)
        if unique.count <= 6 && unique.count * 5 < lines.count { return false }
        let counts = Dictionary(grouping: lines, by: { $0 }).mapValues(\.count)
        if let top = counts.values.max(), lines.count >= 20, Double(top) / Double(lines.count) >= 0.7 {
            return false
        }
        return true
    }

    static func read(_ url: URL, isCancelled: @escaping () -> Bool = { false }) -> String? {
        if isCancelled() { return nil }
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf":
            if case .success(let text) = readPDF(url, isCancelled: isCancelled) { return text }
            return nil
        case "docx":
            if let text = readDocx(url, isCancelled: isCancelled) { return cleanup(text) }
            if isCancelled() { return nil }
            return readAttributed(url, isCancelled: isCancelled)
        case "doc", "rtf", "rtfd":
            return readAttributed(url, isCancelled: isCancelled)
        default:
            if let text = try? String(contentsOf: url, encoding: .utf8) {
                return cleanup(text)
            }
            var encoding: String.Encoding = .utf8
            if let text = try? String(contentsOf: url, usedEncoding: &encoding) {
                return cleanup(text)
            }
            return nil
        }
    }

    private static func readAttributed(_ url: URL, isCancelled: () -> Bool = { false }) -> String? {
        if isCancelled() { return nil }
        guard let attributed = try? NSAttributedString(
            url: url,
            options: [:],
            documentAttributes: nil
        ) else {
            return nil
        }
        if isCancelled() { return nil }
        return cleanup(attributed.string)
    }

    private final class DocxXMLParser: NSObject, XMLParserDelegate {
        let isCancelled: () -> Bool
        private(set) var output = ""
        private var inText = false

        init(isCancelled: @escaping () -> Bool) {
            self.isCancelled = isCancelled
        }

        private func local(_ name: String) -> String {
            if let colon = name.lastIndex(of: ":") {
                return String(name[name.index(after: colon)...])
            }
            return name
        }

        func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
            if isCancelled() {
                parser.abortParsing()
                return
            }
            switch local(elementName) {
            case "t":
                inText = true
            case "tab":
                output += "\t"
            case "br", "cr":
                output += "\n"
            default:
                break
            }
        }

        func parser(_ parser: XMLParser, foundCharacters string: String) {
            if inText { output += string }
        }

        func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
            switch local(elementName) {
            case "t":
                inText = false
            case "p":
                if !output.hasSuffix("\n") { output += "\n" }
            default:
                break
            }
        }
    }

    private static func readDocx(_ url: URL, isCancelled: @escaping () -> Bool = { false }) -> String? {
        if isCancelled() { return nil }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/unzip")
        process.arguments = ["-p", url.path, "word/document.xml"]
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            return nil
        }
        // 先排空管道再 waitUntilExit；否则大 Word（document.xml 超过管道缓冲区）会死锁卡住。
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0, !isCancelled() else { return nil }
        let parser = XMLParser(data: data)
        let delegate = DocxXMLParser(isCancelled: isCancelled)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        let ok = parser.parse()
        if isCancelled() { return nil }
        if !ok, delegate.output.isEmpty { return nil }
        return delegate.output
    }

    private static func cleanup(_ text: String) -> String? {
        var result = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        result = result.replacingOccurrences(
            of: "[ \\t]+\\n",
            with: "\n",
            options: .regularExpression
        )
        result = result.replacingOccurrences(
            of: "\\n{3,}",
            with: "\n\n",
            options: .regularExpression
        )
        result = result.trimmingCharacters(in: .whitespacesAndNewlines)
        guard result.count >= 30 else { return nil }
        return String(result.prefix(200_000))
    }
}
